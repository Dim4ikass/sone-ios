import SwiftUI

struct SettingsScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var choice: InterfaceChoice

    let page: SettingsPage

    var body: some View {
        if choice.mode == .studio {
            StudioProfilePage(title: page.title, settingsSymbol: page.symbol) { EmptyView() } content: {
                controls.padding(.horizontal, Studio.margin)
            }
        } else {
            PinnedScaffold(title: localization[page.title], symbol: page.symbol, onBack: close) {
                controls
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            switch page {
            case .appearance: AppearanceSection()
            case .language:
                LensPicker(title: localization[.language], selection: $localization.language,
                           items: Array(AppLanguage.allCases)) { $0.nativeName }
                    .settingsCard(verticalPadding: 8)
            case .playback: SoundSection()
            case .library:
                Button { router.quickAdd = .load } label: {
                    Label(localization[.importMusic], systemImage: "square.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget, alignment: .leading)
                        .settingsCard(verticalPadding: 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                LibraryDataSettings()
            case .sync: SyncSection()
            case .news:
                Text(verbatim: "Sone · \(localization[.version]) \(AppVersion.installed?.version ?? "–")")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(WhatsNew.allCases) { item in
                    WhatsNewRow(item: item).settingsCard()
                }
            }
        }
    }

    private func close() {
        withAnimation(Motion.overlay(reduced: reduced)) { router.closeSettings(page) }
    }
}
