import UIKit

enum Appearance: String, CaseIterable, Identifiable {
    case dark
    case light
    case system

    static let standard = Appearance.dark

    var id: String { rawValue }

    var titleKey: L10nKey {
        switch self {
        case .dark: return .themeDark
        case .light: return .themeLight
        case .system: return .themeSystem
        }
    }

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return .unspecified
        }
    }
}
