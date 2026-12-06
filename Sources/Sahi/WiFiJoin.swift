import AppKit
import CoreLocation
import CoreWLAN
import Foundation

/// Location permission. macOS hides Wi-Fi names from apps that do not have it, and a join built
/// from a hidden name is refused as an invalid request. Sahi never reads the location itself.
final class LocationAccess: NSObject, CLLocationManagerDelegate {
    static let shared = LocationAccess()

    /// Called on the main queue when the user allows or denies access.
    var onChange: () -> Void = {}
    private let manager = CLLocationManager()

    override private init() {
        super.init()
        manager.delegate = self
    }

    var isAllowed: Bool {
        let status = manager.authorizationStatus
        return status == .authorizedAlways || status == .authorized
    }

    /// Shows the macOS prompt the first time. After a "no", only System Settings can change it.
    func request() {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
            NSWorkspace.shared.open(url)
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        DispatchQueue.main.async { self.onChange() }
    }
}

extension WiFi {
    enum JoinResult: Equatable {
        case joined
        /// The network is not in range (an idle iPhone hides its hotspot).
        case notFound
        /// macOS hides Wi-Fi names until the user allows Location Services for Sahi.
        case needsLocation
        /// macOS refused the join: wrong or missing password, or the network turned us away.
        case refused(code: Int)
    }

    /// Joins a network by name. Blocks for a few seconds.
    static func join(_ name: String, password: String?) -> JoinResult {
        let result = attemptJoin(name, password: password)
        switch result {
        case .joined: EventLog.write("join \(name): joined")
        case .notFound: EventLog.write("join \(name): not in range")
        case .needsLocation: EventLog.write("join \(name): Wi-Fi names are hidden (no Location permission)")
        case .refused(let code): EventLog.write("join \(name): refused (\(code))")
        }
        return result
    }

    private static func attemptJoin(_ name: String, password: String?) -> JoinResult {
        guard let interface = CWWiFiClient.shared().interface() else { return .notFound }
        // One name is often several radios (2.4 and 5 GHz): start with the strongest.
        let networks = ((try? interface.scanForNetworks(withName: name)) ?? [])
            .sorted { $0.rssiValue > $1.rssiValue }
        guard let strongest = networks.first else { return .notFound }
        guard strongest.ssid != nil else { return .needsLocation }

        var lastCode = 0
        for network in networks.prefix(3) {
            // First the way the Wi-Fi menu does it: the password macOS already saved.
            if SavedNetworkJoin.join(network, on: interface), interface.ssid() == name { return .joined }
            // Then the public call, which needs the password in hand.
            guard let password, !password.isEmpty else { continue }
            do {
                try interface.associate(to: network, password: password)
                return .joined
            } catch {
                lastCode = (error as NSError).code
            }
        }
        return .refused(code: lastCode)
    }
}

/// Joins a network the Mac already knows, with the password macOS saved for it.
///
/// The public CoreWLAN call cannot do this: it needs the password in the calling process, and
/// macOS does not give saved Wi-Fi passwords to apps. The system's own CoreWiFi framework can ask
/// the Wi-Fi daemon to use its saved copy. That call is private, so every step is checked at
/// runtime and the whole thing answers false when a future macOS changes it.
private enum SavedNetworkJoin {
    private static let frameworkLoaded =
        dlopen("/System/Library/PrivateFrameworks/CoreWiFi.framework/CoreWiFi", RTLD_NOW) != nil

    static func join(_ network: CWNetwork, on interface: CWInterface) -> Bool {
        guard frameworkLoaded,
              let core = object(interface, "corewifi"),
              let scanResult = object(network, "coreWiFiScanResult"),
              let profile = savedProfile(for: network, on: interface),
              let knownNetwork = object(profile, "coreWiFiNetworkProfile"),
              let parametersClass = NSClassFromString("CWFAssocParameters") as? NSObject.Type else { return false }

        let parameters = parametersClass.init()
        let setScanResult = Selector(("setScanResult:"))
        let setKnownNetwork = Selector(("setKnownNetworkProfile:"))
        let associate = Selector(("associateWithParameters:error:"))
        guard parameters.responds(to: setScanResult), parameters.responds(to: setKnownNetwork),
              core.responds(to: associate), let implementation = core.method(for: associate) else { return false }
        parameters.perform(setScanResult, with: scanResult)
        parameters.perform(setKnownNetwork, with: knownNetwork)

        typealias Associate = @convention(c) (
            AnyObject, Selector, AnyObject, AutoreleasingUnsafeMutablePointer<NSError?>?
        ) -> Bool
        var error: NSError?
        let joined = unsafeBitCast(implementation, to: Associate.self)(core, associate, parameters, &error)
        if let error { EventLog.write("saved-password join: \(error.domain) \(error.code)") }
        return joined
    }

    private static func savedProfile(for network: CWNetwork, on interface: CWInterface) -> CWNetworkProfile? {
        guard let profiles = interface.configuration()?.networkProfiles.array as? [CWNetworkProfile] else { return nil }
        let matches = profiles.filter { $0.ssidData == network.ssidData && network.supportsSecurity($0.security) }
        return matches.count == 1 ? matches.first : nil
    }

    /// Reads an object property by name, or nil when this macOS does not have it.
    private static func object(_ owner: NSObject, _ property: String) -> NSObject? {
        let selector = Selector(property)
        guard owner.responds(to: selector) else { return nil }
        return owner.perform(selector)?.takeUnretainedValue() as? NSObject
    }
}
