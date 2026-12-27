import SwiftUI

/// Design, theme, language and wallpaper.
struct AppearanceSection: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.appDesign) private var design

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            DesignPicker()
            if design == .blockworld {
                BlockClickSetting()
            } else {
                choice(.theme, selection: $theme.appearance, items: Array(Appearance.allCases)) { localization[$0.titleKey] }
            }
            choice(.language, selection: $localization.language, items: Array(AppLanguage.allCases)) { $0.nativeName }
            WallpaperPicker()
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
