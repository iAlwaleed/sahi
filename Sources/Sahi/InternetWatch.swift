import Foundation
import SahiCore

/// Watches the internet while Sahi keeps the Mac awake, and moves to the backup network when it
/// stays down. The decisions live in `Failover`; this class only carries them out.
@MainActor
final class InternetWatch {
    /// The internet is tested on every third tick.
    private static let ticksPerProbe = 3

    /// Saved Wi-Fi network to join when the internet stays down. Empty means off.
    var backupNetwork = ""
    var notify = false
    /// Called with `true` when the internet goes down and `false` when it is back.
    var onChange: (Bool) -> Void = { _ in }

    private let monitor = NetworkGuard()
    private var failover = Failover()
    private var ticks = 0
    private var keepingAwake = false

    func start() {
        monitor.start { [weak self] down in
            MainActor.assumeIsolated { self?.changed(down: down) }
        }
    }

    /// Called on every tick of the main loop.
    func tick(keepingAwake: Bool) {
        self.keepingAwake = keepingAwake
        ticks += 1
        // Only while holding. Also during an outage, so the warning can clear.
        if ticks % Self.ticksPerProbe == 0, keepingAwake || failover.isDown { monitor.probe() }

        guard failover.shouldTryBackup(backupNetwork, keepingAwake: keepingAwake, now: Date()) else { return }
        let name = backupNetwork
        Task.detached(priority: .utility) {
            let joined = WiFi.join(name, password: BackupPassword.read(for: name)) == .joined
            await MainActor.run {
                self.failover.joinFinished(joined)
                if joined { self.monitor.probe() }
            }
        }
    }

    private func changed(down: Bool) {
        if down {
            EventLog.write("internet down")
            failover.wentDown(now: Date())
            if notify, keepingAwake {
                Notifier.send(title: tr("النت مقطوع", "No internet connection"),
                              body: tr("شغلك يمكن واقف.", "Your work may be stalled."))
            }
        } else {
            let viaBackup = failover.cameBack()
            EventLog.write(viaBackup ? "internet back on \(backupNetwork)" : "internet back")
            if viaBackup, notify {
                Notifier.send(title: tr("رجع النت", "Internet is back"),
                              body: tr("حوّلت على \(backupNetwork).", "Switched to \(backupNetwork)."))
            }
        }
        onChange(down)
    }
}
