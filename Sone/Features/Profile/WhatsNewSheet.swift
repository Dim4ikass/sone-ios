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
        case .designs: return "paintpalette"
        case .radio: return "dot.radiowaves.left.and.right"
        case .sound: return "headphones"
        case .playlists: return "folder"
        case .downloads: return "arrow.down.circle"
        case .glass: return "drop"
        }
    }
}

/// Opens by itself once after an update, and at any time from the updates and the settings.
struct WhatsNewSheet: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    private static let margin: CGFloat = 24

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header
                designs
                news
            }
            .padding(.horizontal, Self.margin)
            .padding(.top, 40)
            .padding(.bottom, Self.margin)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        // The list ends above this bar, and scrolls away behind a surface instead of behind the button alone.
        .safeAreaInset(edge: .bottom, spacing: 0) { doneBar }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .glassSheet()
    }

    private var header: some View {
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
    }

    private var designs: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(AppDesignStyle.allCases) { design in
                let shape = RoundedRectangle(cornerRadius: min(12, Metrics.cardRadius), style: .continuous)
                VStack(spacing: 6) {
                    DesignPreview(design: design, isMini: true)
                        .frame(height: 96)
                        .clipShape(shape)
                        .overlay { shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5) }
                    Text(localization[design.titleKey])
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
            }
        }
        // The first entry of the list says the same.
        .accessibilityHidden(true)
    }

    private var news: some View {
        VStack(alignment: .leading, spacing: ActiveDesign.tokens.hasRules ? 14 : 22) {
            ForEach(WhatsNew.allCases) { item in
                if ActiveDesign.tokens.hasRules { Rectangle().fill(Color.primary.opacity(0.3)).frame(height: 1) }
                row(item)
            }
        }
    }

    private func row(_ item: WhatsNew) -> some View {
        HStack(spacing: 16) {
            Image(systemName: item.symbolName)
                .font(.system(size: 22, weight: ActiveDesign.tokens.hasRules ? .bold : .regular))
                .foregroundStyle(.tint)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(localization[item.titleKey]).font(.headline)
                Text(localization[item.textKey])
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var doneBar: some View {
        Button { dismiss() } label: {
            Text(localization[.whatsNewDone])
                .font(.headline)
                .foregroundStyle(theme.onAccent(for: colorScheme))
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(theme.accent(for: colorScheme), in: ControlShape())
                .contentShape(ControlShape())
        }
        .buttonStyle(.pressable(haptic: true))
        .padding(.horizontal, Self.margin)
        .padding(.vertical, 12)
        .background { BarBackdrop(edge: .bottom).ignoresSafeArea(edges: .bottom) }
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
