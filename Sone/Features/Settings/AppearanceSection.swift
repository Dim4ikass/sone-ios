import SwiftUI

/// Design, theme, language and wallpaper.
struct AppearanceSection: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var appearance: AppearanceStore
    @EnvironmentObject private var choiceStore: InterfaceChoice
    @Environment(\.appDesign) private var design

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            DesignPicker()
            if choiceStore.mode == .classic {
                if design == .blockworld {
                    BlockClickSetting()
                } else {
                    choice(.theme, selection: $theme.appearance, items: Array(Appearance.allCases)) { localization[$0.titleKey] }
                }
                choice(.language, selection: $localization.language, items: Array(AppLanguage.allCases)) { $0.nativeName }
            }
            choice(.surfaceChoice, selection: $appearance.solidSurfaces, items: [false, true]) {
                localization[$0 ? .surfaceSolid : .surfaceTransparent]
            }
            if choiceStore.mode == .classic {
                HintedToggle(title: localization[.wallpaperAdaptive], hint: localization[.wallpaperAdaptiveHint],
                             isOn: $appearance.isAdaptive)
                WallpaperPicker()
            }
        }
    }

    private func choice<Item: Hashable>(
        _ title: L10nKey, selection: Binding<Item>, items: [Item], name: @escaping (Item) -> String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(localization[title]).font(.subheadline.weight(.semibold)).accessibilityHidden(true)
            LensPicker(title: localization[title], selection: selection, items: items, name: name)
        }
    }
}
