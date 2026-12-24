import SwiftUI

/// Theme, language and wallpaper.
struct AppearanceSection: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            choice(.theme) {
                Picker(localization[.theme], selection: $theme.appearance) {
                    ForEach(Appearance.allCases) { appearance in
                        Text(localization[appearance.titleKey]).tag(appearance)
                    }
                }
            }
            choice(.language) {
                Picker(localization[.language], selection: $localization.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.nativeName).tag(language)
                    }
                }
            }
            WallpaperPicker()
        }
    }

    private func choice<Content: View>(_ title: L10nKey, @ViewBuilder picker: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(localization[title]).font(.subheadline.weight(.semibold)).accessibilityHidden(true)
            picker().pickerStyle(.segmented)
        }
    }
}
