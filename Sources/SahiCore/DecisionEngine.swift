import Foundation

public enum ThermalLevel: Int, Comparable, Sendable {
    case nominal = 0, fair, serious, critical

    public static func < (a: ThermalLevel, b: ThermalLevel) -> Bool { a.rawValue < b.rawValue }
}

public struct PowerSnapshot: Equatable, Sendable {
    /// nil on Macs without a battery.
    public var batteryPercent: Int?
    public var onAC: Bool
    public var thermal: ThermalLevel
    public var lidClosed: Bool

    public init(batteryPercent: Int?, onAC: Bool, thermal: ThermalLevel, lidClosed: Bool) {
        self.batteryPercent = batteryPercent
        self.onAC = onAC
        self.thermal = thermal
        self.lidClosed = lidClosed
    }
}

public struct SafetySettings: Equatable, Sendable {
    /// Keep running with the lid closed.
    public var lidClosedEnabled = true
    /// On battery, let the Mac sleep at or below this percent. 0 means never stop for battery.
    public var minBattery = 20
    /// After a battery stop, wait until the battery is this far above the limit.
    public var batteryResumeMargin = 5
    public var stopWhenHot = true
    public var chargingOnly = false

    public init() {}
}

public enum BlockReason: String, Equatable, Sendable {
    case battery
    case heat
    case unplugged
}

public struct Outcome: Equatable, Sendable {
    /// Hold the idle-sleep assertion.
    public var keepAwake: Bool
    /// Ask macOS to ignore lid-close sleep.
    public var lidHold: Bool
    /// Set when we wanted to stay awake but a safety guard said no.
    public var blocked: BlockReason?

    public init(keepAwake: Bool, lidHold: Bool, blocked: BlockReason?) {
        self.keepAwake = keepAwake
        self.lidHold = lidHold
        self.blocked = blocked
    }
}

public enum DecisionEngine {
    public static func decide(
        enabled: Bool,
        snapshot: PowerSnapshot,
        settings: SafetySettings,
        previousBlock: BlockReason?
    ) -> Outcome {
        guard enabled else { return Outcome(keepAwake: false, lidHold: false, blocked: nil) }

        if let reason = blockReason(snapshot: snapshot, settings: settings, previous: previousBlock) {
            return Outcome(keepAwake: false, lidHold: false, blocked: reason)
        }
        return Outcome(keepAwake: true, lidHold: settings.lidClosedEnabled, blocked: nil)
    }

    static func blockReason(snapshot: PowerSnapshot, settings: SafetySettings, previous: BlockReason?) -> BlockReason? {
        if settings.stopWhenHot {
            // Stop at serious; once stopped, wait for fully nominal so we do not flap.
            let limit: ThermalLevel = previous == .heat ? .fair : .serious
            if snapshot.thermal >= limit { return .heat }
        }
        if settings.chargingOnly && !snapshot.onAC { return .unplugged }
        if settings.minBattery > 0, !snapshot.onAC, let percent = snapshot.batteryPercent {
            let limit = previous == .battery ? settings.minBattery + settings.batteryResumeMargin : settings.minBattery
            if percent <= limit { return .battery }
        }
        return nil
    }
}

/// What to do around lid events. An external display means the user is working docked with the
/// lid shut on purpose, so we must not lock them out or put the Mac to sleep under them.
public enum LidPolicy {
    /// The lid just closed while we are holding the Mac awake.
    public static func shouldLockAndDim(externalDisplay: Bool) -> Bool { !externalDisplay }

    /// We just stopped holding. A closed Mac does not go back to sleep by itself, so ask for it.
    public static func shouldSleepNow(lidClosed: Bool, externalDisplay: Bool) -> Bool {
        lidClosed && !externalDisplay
    }
}
