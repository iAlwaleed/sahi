import Combine
import Sparkle
import SwiftUI

/// In-app updates through Sparkle. Checks the feed in `SUFeedURL` once a day and on request.
@MainActor
final class Updates: NSObject, ObservableObject {
    static let shared = Updates()

    @Published private(set) var canCheck = false
    /// Needs the real app bundle with a feed: a bare dev binary has neither.
    let isAvailable = Bundle.main.bundleIdentifier != nil
        && Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil

    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    private var controller: SPUStandardUpdaterController?
    private var watch: AnyCancellable?
    private let driverDelegate = DriverDelegate()

    func start() {
        guard controller == nil, isAvailable else { return }
        let controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: nil, userDriverDelegate: driverDelegate
        )
        self.controller = controller
        watch = controller.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.canCheck = $0 }
    }

    func check() {
        // A menu bar app is never frontmost, so bring the update window forward.
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
    }
}

/// Sahi has no Dock icon, so Sparkle asks background apps to opt in to its quieter scheduled alerts.
private final class DriverDelegate: NSObject, SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }
}
