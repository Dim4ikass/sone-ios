import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case ru
    case de
    case en

    var id: String { rawValue }

    /// Each language is listed under its own name, whatever the current one is.
    var nativeName: String {
        switch self {
        case .ru: return "Русский"
        case .de: return "Deutsch"
        case .en: return "English"
        }
    }

    var locale: Locale { Locale(identifier: rawValue) }

    var strings: [L10nKey: String] {
        switch self {
        case .ru: return Strings.ru
        case .de: return Strings.de
        case .en: return Strings.en
        }
    }

    /// First supported language from the device settings, English otherwise.
    static var deviceDefault: AppLanguage {
        for identifier in Locale.preferredLanguages {
            if let language = AppLanguage(rawValue: String(identifier.prefix(2))) {
                return language
            }
        }
        return .en
    }
}
