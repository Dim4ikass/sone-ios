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
            DesignPicker()
            if choiceStore.mode == .classic {
                if design == .blockworld {
                    BlockClickSetting().settingsCard()
                } else {
                    choice(.theme, selection: $theme.appearance, items: Array(Appearance.allCases)) { localization[$0.titleKey] }
                        .settingsCard()
                }
            }
            WallpaperPicker()
            // The black canvas of Studio has nothing to blur, and a photo never takes the colors of a cover.
            if choiceStore.mode == .classic || (choiceStore.showsStudioPhoto && appearance.studio.photo != nil) {
                sharpness.settingsCard()
            }
            if choiceStore.mode == .classic {
                Toggle(isOn: $appearance.isAdaptive) { Text(localization[.wallpaperAdaptive]) }
                    .frame(minHeight: Metrics.touchTarget)
                    .settingsCard(verticalPadding: 8)
            }
        }
    }

    private var sharpness: some View {
        let title = localization[.wallpaperSharpness]
        let studio = choiceStore.mode == .studio
        let selected = studio ? appearance.studio.wallpaperBlurred : appearance.wallpaperBlurred
        return VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold)).accessibilityHidden(true)
            LensBar(items: [false, true], selection: selected, height: Metrics.touchTarget, onSelect: { blurred in
                if studio { appearance.studio.wallpaperBlurred = blurred }
                else if appearance.wallpaperBlurred != blurred { appearance.wallpaperBlurred = blurred }
            }) { blurred, marked in
                Text(localization[blurred ? .wallpaperBlurred : .wallpaperSharp])
                    .font(.subheadline.weight(marked ? .semibold : .medium))
                    .foregroundStyle(marked ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 6)
            }
            .insetSurface(in: ControlShape())
            .sensoryFeedback(.selection, trigger: selected)
            .accessibilityLabel(title)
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
