import SwiftUI

/// The news of a release. A new list needs a new `edition`, otherwise nobody who saw the last one gets to see it.
enum WhatsNew: CaseIterable, Identifiable {
    case designs, radio, sound, playlists, downloads, glass

    /// The builds of one version differ only in their number, and most of them bring no news worth a sheet.
    private static let edition = "designs"

    /// What `UpdatesService` remembers.
    static var version: String { "\(AppVersion.installed?.version ?? "0")-\(edition)" }

    var id: Self { self }

    var titleKey: L10nKey {
        switch self {
        case .designs: return .newDesigns
        case .radio: return .newRadio
        case .sound: return .newSound
        case .playlists: return .newPlaylists
        case .downloads: return .newDownloads
        case .glass: return .newGlass
        }
    }

    var textKey: L10nKey {
        switch self {
        case .designs: return .newDesignsText
        case .radio: return .newRadioText
        case .sound: return .newSoundText
        case .playlists: return .newPlaylistsText
        case .downloads: return .newDownloadsText
        case .glass: return .newGlassText
        }
    }

    var symbolName: String {
        switch self {
        case .designs: return "paintpalette.fill"
        case .radio: return "dot.radiowaves.left.and.right"
        case .sound: return "headphones"
        case .playlists: return "folder.fill"
        case .downloads: return "arrow.down.circle.fill"
        case .glass: return "drop.fill"
        }
    }

    /// White symbols are readable on all of them.
    var color: Color {
        switch self {
        case .designs: return RGB(0x7A4FD0).color
        case .radio: return RGB(0xD03A32).color
        case .sound: return RGB(0xB85A12).color
        case .playlists: return RGB(0x2563C9).color
        case .downloads: return RGB(0x23804A).color
        case .glass: return RGB(0x197A94).color
        }
    }
}

/// Opens by itself once after an update, and at any time from the updates and the settings.
struct WhatsNewSheet: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.gap) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(localization[.whatsNew])
                        .font(.largeTitle.weight(ActiveDesign.tokens.titleWeight))
                        .tracking(ActiveDesign.tokens.titleTracking)
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: "Sone \(AppVersion.installed?.version ?? "")")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .padding(.bottom, 8)
                ForEach(WhatsNew.allCases) { item in card(item) }
            }
            .padding(.horizontal, 20)
            .padding(.top, 32)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) {
            AccentButton(title: localization[.whatsNewDone], symbolName: "checkmark") { dismiss() }
                .padding(.vertical, 12)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .glassSheet()
    }

    private func card(_ item: WhatsNew) -> some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: item.symbolName)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(item.color, in: RoundedRectangle(cornerRadius: min(12, Metrics.cardRadius), style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(localization[item.titleKey]).font(.headline)
                    Text(localization[item.textKey])
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            if item == .designs { designs }
        }
        .padding(14)
        .insetSurface(in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var designs: some View {
        HStack(spacing: 8) {
            ForEach(AppDesignStyle.allCases) { design in
                DesignPreview(design: design, isMini: true)
                    .frame(height: 84)
                    .clipShape(RoundedRectangle(cornerRadius: min(12, Metrics.cardRadius), style: .continuous))
            }
        }
    }
}

/// Belongs to the root of the app, so that the sheet can open above every screen.
struct WhatsNewPresentation: ViewModifier {
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var updates: UpdatesService
    @Environment(\.colorScheme) private var colorScheme

    /// Another question is open, for example about a backup that was tapped in the Files app.
    @Binding var isBlocked: Bool

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $updates.isWhatsNewPresented) {
                WhatsNewSheet()
                    .tint(theme.accent(for: colorScheme))
            }
            .task {
                // After the first frames. When it is blocked, the next launch shows it.
                try? await Task.sleep(for: .milliseconds(700))
                if !Task.isCancelled, !isBlocked { updates.showWhatsNewOnce() }
            }
    }
}

/// Row that opens the sheet.
struct WhatsNewButton: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var updates: UpdatesService

    var body: some View {
        Button { updates.isWhatsNewPresented = true } label: {
            HStack(spacing: Metrics.gap) {
                Image(systemName: "sparkles")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 28)
                Text(localization[.whatsNew]).font(.headline)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(Metrics.margin)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable(haptic: true))
        .glassPanel()
    }
}
