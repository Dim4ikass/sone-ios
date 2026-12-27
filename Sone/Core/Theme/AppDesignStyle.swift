import Observation
import SwiftUI

/// The looks of the app. The screens are the same in all of them: shapes, colors and type come from `DesignTokens`.
enum AppDesignStyle: String, CaseIterable, Identifiable {
    case liquidGlass, aura, swiss, scrapbook, blockworld, silk, neon, aero, milk

    // Legacy identifiers remain valid in shared backups and settings.
    static let allCases: [Self] = [.liquidGlass, .scrapbook, .blockworld, .silk, .neon, .aero, .milk]

    var available: Self {
        switch self {
        case .aura: return .silk
        case .swiss: return .neon
        default: return self
        }
    }

    var isStudio: Bool { self == .silk || self == .neon || self == .aero || self == .milk }

    static let standard = AppDesignStyle.liquidGlass

    /// Parses a stored, synced, or backed-up design identifier. Legacy `neumorphism` maps to `aura`.
    init?(stored value: String) {
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        if let exact = Self(rawValue: clean) {
            self = exact
            return
        }
        switch clean.lowercased() {
        case "neumorphism", "aura": self = .aura
        case "liquidglass", "liquid-glass", "liquid_glass": self = .liquidGlass
        case "swiss": self = .swiss
        case "blockworld": self = .blockworld
        case "scrapbook": self = .scrapbook
        default: return nil
        }
    }

    var id: String { rawValue }

    var titleKey: L10nKey {
        switch self {
        case .liquidGlass: return .designLiquidGlass
        case .silk: return .designSilk
        case .neon: return .designNeon
        case .aero: return .designAero
        case .milk: return .designMilk
        case .aura: return .designAura
        case .swiss: return .designSwiss
        case .blockworld: return .designBlockworld
        case .scrapbook: return .designScrapbook
        }
    }

    var hintKey: L10nKey {
        switch self {
        case .liquidGlass: return .designLiquidGlassHint
        case .silk: return .designSilkHint
        case .neon: return .designNeonHint
        case .aero: return .designAeroHint
        case .milk: return .designMilkHint
        case .aura: return .designAuraHint
        case .swiss: return .designSwissHint
        case .blockworld: return .designBlockworldHint
        case .scrapbook: return .designScrapbookHint
        }
    }

    /// Shown when the current wallpaper belongs to another design.
    var defaultWallpaper: Wallpaper {
        switch self {
        case .liquidGlass: return .standard
        case .silk: return .silkIce
        case .neon: return .neonMono
        case .aero: return .aeroMeadow
        case .milk: return .milkPetal
        case .aura: return .auraAmber
        case .swiss: return .swissGrid
        case .blockworld: return .blockAuto
        case .scrapbook: return .scrapbookPaper
        }
    }

    var tokens: DesignTokens {
        switch self {
        case .liquidGlass: return .liquidGlass
        case .silk: return .silk
        case .neon: return .neon
        case .aero: return .aero
        case .milk: return .milk
        case .aura: return .aura
        case .swiss: return .swiss
        case .blockworld: return .blockworld
        case .scrapbook: return .scrapbook
        }
    }
}

/// The design that is shown now. `Metrics` and `ControlShape` read it. SwiftUI notices that, so every view that uses
/// one of their values is drawn again when the design changes. Only `AppearanceStore` writes it.
@Observable
final class ActiveDesign {
    static let shared = ActiveDesign()

    var style = AppDesignStyle.standard

    static var tokens: DesignTokens { shared.style.tokens }
}

private struct AppDesignKey: EnvironmentKey {
    static let defaultValue = AppDesignStyle.standard
}

private struct DesignGlowKey: EnvironmentKey {
    static let defaultValue = Color.gray
}

extension EnvironmentValues {
    /// For surfaces. A preview can show another design than the rest of the app.
    var appDesign: AppDesignStyle {
        get { self[AppDesignKey.self] }
        set { self[AppDesignKey.self] = newValue }
    }

    /// The accent color for gradients, which cannot take `.tint`.
    var designGlow: Color {
        get { self[DesignGlowKey.self] }
        set { self[DesignGlowKey.self] = newValue }
    }
}

/// Hands the design down to all screens, sheets included.
struct DesignRoot: ViewModifier {
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var appearance: AppearanceStore
    @Environment(\.colorScheme) private var colorScheme

    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .environment(\.appDesign, appearance.design)
            .environment(\.blockNightPalette, appearance.resolvedWallpaper == .blockCave || appearance.resolvedWallpaper == .blockSnow)
            .onChange(of: appearance.design, initial: true) { _, _ in theme.applyAppearance() }
            .task(id: appearance.wallpaper == .blockAuto && phase == .active) {
                if phase == .active && appearance.wallpaper == .blockAuto { await appearance.followBlockClock() }
            }
            .environment(\.designGlow, theme.accent(for: colorScheme))
            .fontDesign(appearance.design.tokens.fontDesign)
    }
}

/// Capsule or circle in the designs with round controls, a rectangle with small corners in the others.
struct ControlShape: InsettableShape {
    /// Nil for a capsule.
    private let radius: CGFloat?
    private let amount: CGFloat

    /// - Parameters:
    ///   - style: Nil for the current design.
    ///   - padding: Distance to a control around this one, so that both corners have the same center.
    nonisolated init(_ style: AppDesignStyle? = nil, padding: CGFloat = 0) {
        let tokens = style?.tokens ?? ActiveDesign.tokens
        self.init(radius: tokens.controlRadius.map { max(2, $0 - padding) }, amount: 0)
    }

    nonisolated private init(radius: CGFloat?, amount: CGFloat) {
        self.radius = radius
        self.amount = amount
    }

    nonisolated func path(in rect: CGRect) -> Path {
        let frame = rect.insetBy(dx: amount, dy: amount)
        guard let radius else { return Capsule(style: .continuous).path(in: frame) }
        return RoundedRectangle(cornerRadius: max(0, radius - amount), style: .continuous).path(in: frame)
    }

    nonisolated func inset(by amount: CGFloat) -> ControlShape {
        ControlShape(radius: radius, amount: self.amount + amount)
    }
}
