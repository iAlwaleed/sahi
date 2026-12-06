import Foundation
import IOKit

/// Keeps the Mac running when the lid closes. No root and no helper: it asks the power manager to
/// ignore lid-close sleep.
///
/// This is an undocumented request (selector 12, "set clamshell sleep state", on the IOPMrootDomain
/// user client). If a future macOS drops it, `set(true)` returns false and the popover says so.
///
/// The setting is system wide and stays on after the process that set it is gone. So while Sahi
/// holds it, a small guard process (this same binary, `--lid-guard <pid>`) waits for Sahi to
/// disappear and then switches lid sleep back on. That covers a crash or a force quit.
final class LidHold {
    private static let setClamshellSleepState: UInt32 = 12

    private var guardProcess: Process?
    private(set) var active = false

    /// Returns true when the Mac is now in the wanted state.
    @discardableResult
    func set(_ on: Bool) -> Bool {
        if on == active { return true }
        if on {
            guard Self.request(ignoreLid: true) else { return false }
            startGuard()
            active = true
        } else {
            _ = Self.request(ignoreLid: false)
            guardProcess?.terminate()
            guardProcess = nil
            active = false
        }
        return true
    }

    /// One call to the power manager. true when macOS accepted it.
    @discardableResult
    static func request(ignoreLid: Bool) -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return false }
        defer { IOServiceClose(connection) }
        var input: [UInt64] = [ignoreLid ? 1 : 0]
        return IOConnectCallScalarMethod(connection, setClamshellSleepState, &input, 1, nil, nil) == KERN_SUCCESS
    }

    private func startGuard() {
        guard let path = Bundle.main.executablePath else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = [LidGuard.flag, String(getpid())]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            guardProcess = p
        } catch {
            NSLog("Sahi: lid guard did not start: %@", error.localizedDescription)
        }
    }
}

/// The guard process: started by `LidHold`, it never shows UI.
enum LidGuard {
    static let flag = "--lid-guard"

    /// Runs when the binary was started as a guard. Never returns in that case.
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: flag), i + 1 < args.count, let pid = pid_t(args[i + 1]) else { return }
        // A normal quit sends SIGTERM after Sahi already restored lid sleep: just leave.
        signal(SIGTERM) { _ in _exit(0) }
        while kill(pid, 0) == 0 || errno == EPERM { sleep(2) }
        LidHold.request(ignoreLid: false)
        exit(0)
    }
}
