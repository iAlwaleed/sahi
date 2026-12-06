import Foundation

/// Every saved setting, by name. One place, so a key cannot be misspelled.
enum Pref: String {
    case enabled, lidClosed, lockOnLid
    case chargingOnly, stopWhenHot, minBattery, autoOffMinutes
    case notify, backupNetwork, language
}

/// Typed access to the saved settings.
struct Preferences {
    private let store = UserDefaults.standard

    init() {
        let firstRun: [Pref: Any] = [
            .enabled: false, .lidClosed: true, .lockOnLid: true,
            .chargingOnly: false, .stopWhenHot: true, .minBattery: 20, .autoOffMinutes: 0,
            .notify: false, .backupNetwork: "", .language: "system",
        ]
        store.register(defaults: Dictionary(uniqueKeysWithValues: firstRun.map { ($0.key.rawValue, $0.value) }))
    }

    func bool(_ key: Pref) -> Bool { store.bool(forKey: key.rawValue) }
    func int(_ key: Pref) -> Int { store.integer(forKey: key.rawValue) }
    func string(_ key: Pref) -> String { store.string(forKey: key.rawValue) ?? "" }

    func set(_ value: Any, for key: Pref) { store.set(value, forKey: key.rawValue) }
}
