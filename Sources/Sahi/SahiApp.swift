import SwiftUI
import SahiCore

@main
enum Main {
    static func main() {
        LidGuard.runIfRequested()
        SahiApp.main()
    }
}

struct SahiApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var power = AppDelegate.power

    var body: some Scene {
        MenuBarExtra {
            MenuView()
                .environmentObject(power)
                .environmentObject(Updates.shared)
                .environment(\.layoutDirection, Lang.isArabic ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: Lang.isArabic ? "ar_SA" : "en_US"))
                // New identity per language, so switching crossfades instead of jumping.
                .id(Lang.isArabic)
                .transition(.opacity)
                .animation(Motion.smooth, value: Lang.isArabic)
        } label: {
            Image(systemName: menuIcon)
        }
        .menuBarExtraStyle(.window)
    }

    private var menuIcon: String {
        if power.outcome.blocked != nil { return "exclamationmark.triangle" }
        if power.outcome.keepAwake { return "apple.terminal.fill" }
        return power.enabled ? "apple.terminal" : "moon.zzz"
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static let power = PowerController()

    /// Dev aid: `SAHI_SNAPSHOT=/path.png` renders the popover to an image and exits.
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let path = ProcessInfo.processInfo.environment["SAHI_SNAPSHOT"] else {
            MainActor.assumeIsolated { Updates.shared.start() }
            return
        }
        MainActor.assumeIsolated {
            let view = MenuView()
                .environmentObject(AppDelegate.power)
                .environmentObject(Updates.shared)
                .environment(\.layoutDirection, Lang.isArabic ? .rightToLeft : .leftToRight)
            let host = NSHostingView(rootView: view)
            let window = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host
            window.setContentSize(host.fittingSize)
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                host.layoutSubtreeIfNeeded()
                if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                }
                exit(0)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { AppDelegate.power.shutdown() }
    }
}
