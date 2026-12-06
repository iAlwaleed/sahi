import Foundation
import IOKit

/// Tells us the moment the lid closes or opens, instead of waiting for the next poll.
final class LidWatcher {
    // iokit_family_msg(sub_iokit_powermanagement, 0x100) from IOKit/pwr_mgt/IOPM.h
    private static let clamshellStateChange: UInt32 = 0xE003_4100
    private static let clamshellClosedBit: UInt = 1 << 0

    private var port: IONotificationPortRef?
    private var notifier: io_object_t = 0
    private let onChange: (Bool) -> Void

    /// `onChange(closed)` is called on the main queue.
    init(onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        defer { IOObjectRelease(root) }
        self.port = port
        IONotificationPortSetDispatchQueue(port, .main)

        let callback: IOServiceInterestCallback = { refcon, _, messageType, argument in
            guard let refcon, messageType == LidWatcher.clamshellStateChange else { return }
            let watcher = Unmanaged<LidWatcher>.fromOpaque(refcon).takeUnretainedValue()
            let bits = UInt(bitPattern: argument)
            watcher.onChange(bits & LidWatcher.clamshellClosedBit != 0)
        }
        IOServiceAddInterestNotification(
            port, root, kIOGeneralInterest, callback,
            Unmanaged.passUnretained(self).toOpaque(), &notifier
        )
    }

    deinit {
        if notifier != 0 { IOObjectRelease(notifier) }
        if let port { IONotificationPortDestroy(port) }
    }
}

enum ScreenLock {
    /// Locks the screen right now, the same as Control-Command-Q.
    /// macOS has no public call for this, so it uses the one in the system login framework
    /// and reports false if a future macOS removes it.
    @discardableResult
    static func lockNow() -> Bool {
        let path = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"
        guard let handle = dlopen(path, RTLD_LAZY),
              let symbol = dlsym(handle, "SACLockScreenImmediate") else { return false }
        typealias LockFunction = @convention(c) () -> Int32
        _ = unsafeBitCast(symbol, to: LockFunction.self)()
        return true
    }
}
