import SwiftUI

/// The news of a release. A new list needs a new `edition`, otherwise nobody who saw the last one gets to see it.
enum WhatsNew: CaseIterable, Identifiable {
    case aura, start, swipes, search, transitions, repair, autoCache, stats

    /// The builds of one version differ only in their number, and most of them bring no news worth a sheet.
    private static let edition = "swipes"

    /// What `UpdatesService` remembers.
    static var version: String { "\(AppVersion.installed?.version ?? "0")-\(edition)" }

    var id: Self { self }

    var titleKey: L10nKey {
        switch self {
        case .aura: return .newAura
        case .start: return .newStart
        case .swipes: return .newSwipes
        case .search: return .newSearch
        case .transitions: return .newTransitions
        case .repair: return .newRepair
        case .autoCache: return .newAutoCache
        case .stats: return .newStats
        }
    }

    var textKey: L10nKey {
        switch self {
        case .aura: return .newAuraText
        case .start: return .newStartText
        case .swipes: return .newSwipesText
        case .search: return .newSearchText
        case .transitions: return .newTransitionsText
        case .repair: return .newRepairText
        case .autoCache: return .newAutoCacheText
        case .stats: return .newStatsText
        }
    }

    var symbolName: String {
        switch self {
        case .aura: return "rectangle.3.group"
        case .start: return "pin.fill"
        case .swipes: return "hand.draw"
        case .search: return "magnifyingglass"
        case .transitions: return "waveform"
        case .repair: return "wrench.and.screwdriver"
        case .autoCache: return "wifi"
        case .stats: return "chart.xyaxis.line"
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
                news
            }
            .padding(.horizontal, Self.margin)
            .padding(.top, 40)
            .padding(.bottom, Self.margin)
        }
        .sheetScrollEdges()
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

    private var news: some View {
        VStack(alignment: .leading, spacing: ActiveDesign.tokens.hasRules ? 14 : 22) {
            ForEach(WhatsNew.allCases) { item in
                if ActiveDesign.tokens.hasRules { Rectangle().fill(Color.primary.opacity(0.3)).frame(height: 1) }
                WhatsNewRow(item: item)
                if item == .aura { preview }
            }
        }
    }

    /// The new look, no matter which design is on.
    private var preview: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return DesignPreview(design: .silk)
            .frame(width: 150, height: 150)
            .drawingGroup()
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.primary.opacity(0.15), lineWidth: 1) }
            .frame(maxWidth: .infinity)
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

struct WhatsNewRow: View {
    @EnvironmentObject private var localization: LocalizationManager
    let item: WhatsNew

    var body: some View {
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
}

/// Belongs to the root of the app, so that the sheet can open above every screen.
struct WhatsNewPresentation: ViewModifier {
    @EnvironmentObject private var car: CarModeController
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var updates: UpdatesService
    @Environment(\.colorScheme) private var colorScheme

    /// Another question is open, for example about a backup that was tapped in the Files app.
    @Binding var isBlocked: Bool
    /// A link for the sync was opened.
    @Binding var isLinkOpen: Bool

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $updates.isWhatsNewPresented) {
                WhatsNewSheet()
                    .tint(theme.accent(for: colorScheme))
            }
            .task {
                // After the first frames. When it is blocked, the next launch shows it.
                try? await Task.sleep(for: .milliseconds(700))
                if !Task.isCancelled, !isBlocked, !isLinkOpen, !car.isPresented { updates.showWhatsNewOnce() }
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
