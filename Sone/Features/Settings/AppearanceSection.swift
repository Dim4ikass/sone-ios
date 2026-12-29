import SwiftUI

/// Design, color mode and wallpaper.
struct AppearanceSection: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var appearance: AppearanceStore
    @EnvironmentObject private var choiceStore: InterfaceChoice
    @Environment(\.appDesign) private var design

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            DesignPicker().settingsCard()
            if choiceStore.mode == .classic {
                if design == .blockworld {
                    BlockClickSetting().settingsCard()
                } else {
                    choice(.theme, selection: $theme.appearance, items: Array(Appearance.allCases)) { localization[$0.titleKey] }
                        .settingsCard()
                }
            }
            WallpaperPicker().settingsCard()
            choice(.surfaceChoice, selection: $appearance.solidSurfaces, items: [false, true]) {
                localization[$0 ? .surfaceSolid : .surfaceTransparent]
            }
            .settingsCard()
            Toggle(isOn: $appearance.isAdaptive) { Text(localization[.wallpaperAdaptive]) }
                .settingsCard()
                .onChange(of: appearance.isAdaptive) { _, _ in choiceStore.enableStudioWallpaper() }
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
