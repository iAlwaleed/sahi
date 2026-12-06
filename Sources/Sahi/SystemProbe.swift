import Foundation
import CoreGraphics
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import SahiCore

/// Reads battery, power source, heat and lid state, and asks macOS to sleep. No privileges needed.
enum SystemProbe {
    static func snapshot() -> PowerSnapshot {
        let (percent, onAC) = battery()
        return PowerSnapshot(batteryPercent: percent, onAC: onAC, thermal: thermal(), lidClosed: lidClosed())
    }

    static func battery() -> (percent: Int?, onAC: Bool) {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return (nil, true)
        }
        for source in list {
            guard let info = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  info[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let percent = info[kIOPSCurrentCapacityKey] as? Int
            let onAC = info[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            return (percent, onAC)
        }
        return (nil, true) // desktop Mac
    }

    static func thermal() -> ThermalLevel {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: .nominal
        case .fair: .fair
        case .serious: .serious
        case .critical: .critical
        @unknown default: .nominal
        }
    }

    static func lidClosed() -> Bool {
        let entry = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard entry != 0 else { return false }
        defer { IOObjectRelease(entry) }
        let value = IORegistryEntryCreateCFProperty(entry, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue()
        return value as? Bool ?? false
    }

    /// True when a display other than the built-in one is active (docked, lid may be shut on purpose).
    static func hasExternalDisplay() -> Bool {
        var count: UInt32 = 0
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        guard CGGetActiveDisplayList(16, &displays, &count) == .success else { return false }
        return displays.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }

    /// Ask macOS to sleep right now. No privileges needed.
    static func sleepNow() {
        run("/usr/bin/pmset", ["sleepnow"])
    }

    static func sleepDisplayNow() {
        run("/usr/bin/pmset", ["displaysleepnow"])
    }

    private static func run(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return }
        p.waitUntilExit()
    }
}

/// Idle-sleep assertion: keeps the Mac awake while the lid is open, no privileges needed.
final class IdleAssertion {
    private var id: IOPMAssertionID = 0
    private(set) var isHeld = false

    func set(_ on: Bool) {
        guard on != isHeld else { return }
        if on {
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Sahi: keeping the Mac awake" as CFString,
                &id
            )
            isHeld = result == kIOReturnSuccess
        } else {
            IOPMAssertionRelease(id)
            id = 0
            isHeld = false
        }
    }
}
