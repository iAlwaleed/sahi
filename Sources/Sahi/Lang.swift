import Foundation

/// Two languages. "system" follows the Mac (or the per-app language setting); the user can
/// also force English or Arabic in the popover.
enum Lang {
    /// "system", "en" or "ar". Kept in sync by PowerController.
    static var choice = UserDefaults.standard.string(forKey: Pref.language.rawValue) ?? "system"

    static var isArabic: Bool {
        if let override = ProcessInfo.processInfo.environment["SAHI_LANG"] { return override == "ar" }
        switch choice {
        case "ar": return true
        case "en": return false
        default: return Bundle.main.preferredLocalizations.first?.hasPrefix("ar") ?? false
        }
    }
}

/// Arabic first, English second.
func tr(_ ar: String, _ en: String) -> String {
    Lang.isArabic ? ar : en
}

/// Arabic-Indic digits in Arabic, plain digits in English.
func num(_ n: Int) -> String {
    Lang.isArabic ? n.formatted(.number.locale(Locale(identifier: "ar_SA@numbers=arab"))) : "\(n)"
}

/// Same idea for digits inside a string such as a version number.
func digits(_ text: String) -> String {
    guard Lang.isArabic else { return text }
    return String(text.map { c in
        guard let v = c.wholeNumberValue, c.isASCII else { return c }
        return Character(UnicodeScalar(0x0660 + UInt32(v))!)
    })
}
