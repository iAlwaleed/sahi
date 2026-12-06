import Foundation

/// Decides when to switch to the backup Wi-Fi network (a phone hotspot, a second router).
public enum BackupNetworkPolicy {
    /// The internet must be gone this long before we switch, so short drops heal on their own.
    public static let waitBeforeSwitch: TimeInterval = 60
    /// Time between the first tries. A phone hotspot can take a while to show up.
    public static let retryEvery: TimeInterval = 60
    /// After this many tries, slow down. Sahi never gives up while the internet is down.
    public static let fastAttempts = 5
    public static let slowRetryEvery: TimeInterval = 180

    public static func shouldSwitch(
        backup: String,
        keepingAwake: Bool,
        downSince: Date?,
        attempts: Int,
        lastAttempt: Date?,
        now: Date
    ) -> Bool {
        guard !backup.isEmpty, keepingAwake, let downSince else { return false }
        guard now.timeIntervalSince(downSince) >= waitBeforeSwitch else { return false }
        let gap = attempts < fastAttempts ? retryEvery : slowRetryEvery
        if let lastAttempt, now.timeIntervalSince(lastAttempt) < gap { return false }
        return true
    }
}

/// What Sahi knows about the current outage, and what it did about it.
/// A plain value: the app feeds it events and asks it what to do next.
public struct Failover: Equatable, Sendable {
    public private(set) var downSince: Date?
    public private(set) var attempts = 0
    public private(set) var lastAttempt: Date?
    /// The last join of the backup network went through during this outage.
    public private(set) var joinedBackup = false

    public init() {}

    public var isDown: Bool { downSince != nil }

    /// The internet went down. Starts a fresh outage; a repeated call changes nothing.
    public mutating func wentDown(now: Date) {
        guard downSince == nil else { return }
        downSince = now
        attempts = 0
        lastAttempt = nil
        joinedBackup = false
    }

    /// The internet is back. Returns true when the backup network is what brought it back.
    public mutating func cameBack() -> Bool {
        let viaBackup = joinedBackup
        self = Failover()
        return viaBackup
    }

    /// True when it is time to try the backup network. Counts the try.
    public mutating func shouldTryBackup(_ backup: String, keepingAwake: Bool, now: Date) -> Bool {
        guard BackupNetworkPolicy.shouldSwitch(
            backup: backup, keepingAwake: keepingAwake, downSince: downSince,
            attempts: attempts, lastAttempt: lastAttempt, now: now
        ) else { return false }
        attempts += 1
        lastAttempt = now
        return true
    }

    /// The join finished. A result that arrives after the outage ended is ignored.
    public mutating func joinFinished(_ joined: Bool) {
        guard isDown else { return }
        joinedBackup = joined
    }
}

/// Reads the output of `networksetup`.
public enum WiFiParser {
    /// The Wi-Fi device name (usually "en0") from `networksetup -listallhardwareports`.
    public static func wifiDevice(fromHardwarePorts output: String) -> String? {
        let lines = output.components(separatedBy: .newlines)
        for (index, line) in lines.enumerated() where line.hasPrefix("Hardware Port:") {
            let port = line.dropFirst("Hardware Port:".count).trimmingCharacters(in: .whitespaces)
            guard port == "Wi-Fi" || port == "AirPort", index + 1 < lines.count else { continue }
            let next = lines[index + 1]
            guard next.hasPrefix("Device:") else { continue }
            return next.dropFirst("Device:".count).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    /// Saved network names from `networksetup -listpreferredwirelessnetworks <device>`.
    public static func savedNetworks(fromPreferred output: String) -> [String] {
        var seen = Set<String>()
        return output.components(separatedBy: .newlines)
            .dropFirst() // "Preferred networks on en0:"
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}
