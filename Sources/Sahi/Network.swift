import Foundation
import Network
import Security
import SahiCore
import UserNotifications

enum Notifier {
    /// Notifications need a real app bundle; a bare binary (dev snapshot mode) has none.
    private static var available: Bool { Bundle.main.bundleIdentifier != nil }

    static func requestPermission(completion: @escaping (Bool) -> Void) {
        guard available else { return completion(false) }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { completion(granted) }
        }
    }

    static func send(title: String, body: String) {
        guard available else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        )
    }
}

/// Watches the internet connection. A dropped connection silently stalls whatever is running.
/// Two signals: the system says there is no network at all, or the network is there but a small
/// request to Apple's connectivity check fails twice in a row (router up, internet dead).
final class NetworkGuard {
    private let monitor = NWPathMonitor()
    private var pending: DispatchWorkItem?
    private var pathDown = false
    private var probeFailures = 0
    private var probing = false
    private var reported = false
    private var onChange: ((Bool) -> Void)?
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    private var isDown: Bool { pathDown || probeFailures >= 2 }

    /// `onChange(down)` on the main queue. A missing network is only reported after `delay` seconds,
    /// so short blips are ignored.
    func start(delay: TimeInterval = 20, onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                guard let self else { return }
                self.pending?.cancel()
                if path.status == .satisfied {
                    self.pathDown = false
                    self.report()
                } else if !self.pathDown {
                    let work = DispatchWorkItem { [weak self] in
                        self?.pathDown = true
                        self?.report()
                    }
                    self.pending = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "io.github.ialwaleed.sahi.network"))
    }

    /// Asks Apple's connectivity check page (the one macOS itself uses). Call from the main queue.
    func probe() {
        guard !probing, let url = URL(string: "https://captive.apple.com/hotspot-detect.html") else { return }
        probing = true
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        session.dataTask(with: request) { [weak self] _, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            DispatchQueue.main.async {
                guard let self else { return }
                self.probing = false
                self.probeFailures = ok ? 0 : self.probeFailures + 1
                self.report()
            }
        }.resume()
    }

    private func report() {
        guard isDown != reported else { return }
        reported = isDown
        onChange?(isDown)
    }
}

/// The Mac's saved Wi-Fi networks, from `networksetup`. Joining one is in WiFiJoin.swift.
enum WiFi {
    private static func run(_ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/networksetup")
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return "failed to run networksetup" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func device() -> String? {
        WiFiParser.wifiDevice(fromHardwarePorts: run(["-listallhardwareports"]))
    }

    static func savedNetworks() -> [String] {
        guard let device = device() else { return [] }
        return WiFiParser.savedNetworks(fromPreferred: run(["-listpreferredwirelessnetworks", device]))
    }
}

/// The backup network's password, kept in the user's keychain. One item per network name.
enum BackupPassword {
    private static let service = "io.github.ialwaleed.sahi.backup-network"

    private static func query(_ network: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: network]
    }

    static func read(for network: String) -> String? {
        var q = query(network)
        q[kSecReturnData] = true
        q[kSecMatchLimit] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Saves the password. An empty one removes the item.
    static func save(_ password: String, for network: String) {
        SecItemDelete(query(network) as CFDictionary)
        guard !password.isEmpty else { return }
        var q = query(network)
        q[kSecValueData] = Data(password.utf8)
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// A small text log of network events, so a failed switch can be explained afterwards.
/// ~/Library/Logs/Sahi.log, kept under about 200 KB.
enum EventLog {
    private static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/Sahi.log")
    private static let queue = DispatchQueue(label: "io.github.ialwaleed.sahi.log")

    static func write(_ message: String) {
        let line = ISO8601DateFormatter().string(from: Date()) + " " + message + "\n"
        queue.async {
            let fm = FileManager.default
            if let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int, size > 200_000 {
                try? fm.removeItem(at: url)
            }
            if let handle = try? FileHandle(forWritingTo: url) {
                handle.seekToEndOfFile()
                handle.write(Data(line.utf8))
                try? handle.close()
            } else {
                try? Data(line.utf8).write(to: url)
            }
        }
    }
}
