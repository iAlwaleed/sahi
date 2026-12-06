import AppKit
import Combine
import ServiceManagement
import SahiCore

enum BackupTest: Equatable {
    case testing
    case finished(WiFi.JoinResult)
}

/// Owns the app state: what the user asked for, what the Mac is doing, and what we are holding.
@MainActor
final class PowerController: ObservableObject {
    // What the user asked for (saved).
    @Published var enabled: Bool { didSet { prefs.set(enabled, for: .enabled); armAutoOff(); tick() } }
    @Published var lidClosed: Bool { didSet { prefs.set(lidClosed, for: .lidClosed); tick() } }
    @Published var lockOnLid: Bool { didSet { prefs.set(lockOnLid, for: .lockOnLid) } }
    @Published var chargingOnly: Bool { didSet { prefs.set(chargingOnly, for: .chargingOnly); tick() } }
    @Published var stopWhenHot: Bool { didSet { prefs.set(stopWhenHot, for: .stopWhenHot); tick() } }
    @Published var minBattery: Int { didSet { prefs.set(minBattery, for: .minBattery); tick() } }
    /// Auto turn off, in minutes. 0 means never.
    @Published var autoOffMinutes: Int { didSet { prefs.set(autoOffMinutes, for: .autoOffMinutes); armAutoOff() } }
    /// Notify when the internet drops or Sahi switches network.
    @Published var notify: Bool { didSet { prefs.set(notify, for: .notify); notifyChanged() } }
    /// Saved Wi-Fi network to join when the internet stays down. Empty means off.
    @Published var backupNetwork: String {
        didSet {
            prefs.set(backupNetwork, for: .backupNetwork)
            internet.backupNetwork = backupNetwork
            backupTest = nil
        }
    }
    /// "system", "en" or "ar".
    @Published var language: String { didSet { prefs.set(language, for: .language); Lang.choice = language } }
    @Published var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled {
        didSet { setLaunchAtLogin(launchAtLogin) }
    }

    // What is happening now.
    @Published private(set) var outcome = Outcome(keepAwake: false, lidHold: false, blocked: nil)
    @Published private(set) var lidHoldActive = false
    /// macOS refused the lid hold (a future macOS may drop the request).
    @Published private(set) var lidHoldFailed = false
    @Published private(set) var offAt: Date?
    @Published private(set) var networkDown = false
    @Published private(set) var savedNetworks: [String] = []
    /// Wi-Fi names are hidden from Sahi until this is true.
    @Published private(set) var locationAllowed = LocationAccess.shared.isAllowed
    /// Result of the last "Test" of the backup network. nil before any test.
    @Published private(set) var backupTest: BackupTest?

    /// Seconds between checks of battery, heat, lid and internet.
    private static let tickInterval: TimeInterval = 10
    /// Dev aid (`SAHI_SNAPSHOT`): draw the popover without touching sleep or the network.
    private static let isSnapshot = ProcessInfo.processInfo.environment["SAHI_SNAPSHOT"] != nil

    private let prefs = Preferences()
    private let assertion = IdleAssertion()
    private let lidHold = LidHold()
    private let internet = InternetWatch()
    private var lidWatcher: LidWatcher?
    private var timer: Timer?
    private var lastBlock: BlockReason?
    private var wasLidClosed = SystemProbe.lidClosed()

    init() {
        enabled = prefs.bool(.enabled)
        lidClosed = prefs.bool(.lidClosed)
        lockOnLid = prefs.bool(.lockOnLid)
        chargingOnly = prefs.bool(.chargingOnly)
        stopWhenHot = prefs.bool(.stopWhenHot)
        minBattery = prefs.int(.minBattery)
        autoOffMinutes = prefs.int(.autoOffMinutes)
        notify = prefs.bool(.notify)
        backupNetwork = prefs.string(.backupNetwork)
        language = prefs.string(.language)

        armAutoOff()
        guard !Self.isSnapshot else {
            tick()
            return
        }

        // A previous run may have died while holding (power loss, or the guard was killed too).
        LidHold.request(ignoreLid: false)

        internet.backupNetwork = backupNetwork
        internet.notify = notify
        internet.onChange = { [weak self] down in self?.networkDown = down }
        LocationAccess.shared.onChange = { [weak self] in
            MainActor.assumeIsolated { self?.locationAllowed = LocationAccess.shared.isAllowed }
        }
        internet.start()

        lidWatcher = LidWatcher { [weak self] closed in
            MainActor.assumeIsolated { self?.lidChanged(closed: closed) }
        }
        let timer = Timer(timeInterval: Self.tickInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        tick()
    }

    // MARK: Loop

    private var safety: SafetySettings {
        var s = SafetySettings()
        s.lidClosedEnabled = lidClosed
        s.minBattery = minBattery
        s.stopWhenHot = stopWhenHot
        s.chargingOnly = chargingOnly
        return s
    }

    private func tick() {
        if let offAt, Date() >= offAt {
            self.offAt = nil
            enabled = false // re-enters tick through didSet
            return
        }
        let snapshot = SystemProbe.snapshot()
        outcome = DecisionEngine.decide(
            enabled: enabled, snapshot: snapshot, settings: safety, previousBlock: lastBlock
        )
        lastBlock = outcome.blocked
        guard !Self.isSnapshot else {
            lidHoldActive = outcome.lidHold
            return
        }

        assertion.set(outcome.keepAwake)
        applyLidHold(outcome.lidHold)
        // Fallback in case the lid notification was missed.
        lidChanged(closed: snapshot.lidClosed)
        internet.tick(keepingAwake: outcome.keepAwake)
    }

    // MARK: Lid

    /// Tell macOS to ignore (or obey again) lid-close sleep.
    private func applyLidHold(_ want: Bool) {
        let wasHolding = lidHoldActive
        lidHold.set(want)
        lidHoldActive = lidHold.active
        lidHoldFailed = want && !lidHold.active
        // Timer ended or a safety limit hit while the lid is shut: the Mac will not go back to
        // sleep by itself, so ask for it.
        if wasHolding, !lidHoldActive, LidPolicy.shouldSleepNow(
            lidClosed: SystemProbe.lidClosed(),
            externalDisplay: SystemProbe.hasExternalDisplay()
        ) {
            Task.detached { SystemProbe.sleepNow() }
        }
    }

    /// The lid closed or opened. Does nothing when the state is the one we already know.
    private func lidChanged(closed: Bool) {
        guard closed != wasLidClosed else { return }
        wasLidClosed = closed
        if closed, lidHoldActive, LidPolicy.shouldLockAndDim(externalDisplay: SystemProbe.hasExternalDisplay()) {
            // The Mac stays on with the lid shut: lock it and switch the built-in display off.
            if lockOnLid { ScreenLock.lockNow() }
            Task.detached { SystemProbe.sleepDisplayNow() }
        }
    }

    // MARK: User actions

    /// The popover is about to show: refresh the list of saved networks.
    func refreshSavedNetworks() {
        Task.detached(priority: .utility) {
            let names = WiFi.savedNetworks()
            await MainActor.run { self.savedNetworks = names }
        }
    }

    /// Saves the password and joins the backup network right now, so a wrong password shows up
    /// today and not during an outage. On success the Mac stays on the backup network.
    func testBackup(password: String) {
        let name = backupNetwork
        guard !name.isEmpty, backupTest != .testing else { return }
        BackupPassword.save(password, for: name)
        backupTest = .testing
        Task.detached(priority: .userInitiated) {
            let result = WiFi.join(name, password: password)
            await MainActor.run {
                guard self.backupNetwork == name else { return }
                self.backupTest = .finished(result)
            }
        }
    }

    func allowLocation() { LocationAccess.shared.request() }

    /// True when a password is already saved for the chosen backup network.
    var hasBackupPassword: Bool { BackupPassword.read(for: backupNetwork) != nil }

    private func armAutoOff() {
        offAt = enabled && autoOffMinutes > 0 ? Date().addingTimeInterval(Double(autoOffMinutes) * 60) : nil
    }

    private func notifyChanged() {
        internet.notify = notify
        guard notify else { return }
        Notifier.requestPermission { [weak self] granted in
            if !granted { self?.notify = false }
        }
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Sahi: launch at login failed: %@", error.localizedDescription)
        }
    }

    /// Called on quit: never leave the Mac unable to sleep.
    func shutdown() {
        timer?.invalidate()
        assertion.set(false)
        lidHold.set(false)
    }
}
