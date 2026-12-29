import SwiftUI

/// Import and export of the library, what it takes on the device, and the diagnostic log. `SettingsScreen` shows the file dialogs.
struct BackupSection: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var recommendations: RecommendationStore

    private enum Action {
        case load, save
    }

    @Binding var isImporterPresented: Bool
    let isExporting: Bool
    let isSaved: Bool
    let export: () -> Void
    /// Studio links to these rows directly from its settings list.
    var includesTools = true

    @EnvironmentObject private var reset: DataResetService
    @State private var isResetQuestionPresented = false

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            Text(localization[.backupHint]).font(.footnote).foregroundStyle(Color.primary.opacity(0.82))
            transferBar
            if library.isBusy { ProgressView() }
            if let failure = library.backupError {
                Text(localization[failure]).font(.footnote)
            } else if isSaved {
                Text(localization[.backupExported]).font(.footnote)
            } else if let result = library.summary {
                Text(localization.summary(of: result)).font(.footnote).monospacedDigit()
            }
            if includesTools {
                Divider().padding(.vertical, 4)
                StorageSection()
                Divider().padding(.vertical, 4)
                hiddenRecommendations
                Divider().padding(.vertical, 4)
                DiagnosticsSection()
            }
            Divider().padding(.vertical, 4)
            resetButton
        }
        .alert(localization[.resetAllQuestion], isPresented: $isResetQuestionPresented) {
            Button(localization[.cancel], role: .cancel) {}
            Button(localization[.resetAllConfirm], role: .destructive) { Task { await reset.run() } }
        } message: {
            Text(localization[.resetAllText])
        }
    }

    /// Both ways in one capsule. The lens rests on the import and stays on the export only for as long as it runs.
    private var transferBar: some View {
        LensBar(
            items: [Action.load, .save], selection: isExporting ? .save : .load, height: 56,
            isEnabled: { _ in !library.isBusy && !library.isImporting && !reset.isRunning && !isExporting }, onSelect: select
        ) { action, isMarked in
            Label(
                localization[action == .load ? .importBackup : .exportBackup],
                systemImage: action == .load ? "square.and.arrow.down" : "square.and.arrow.up"
            )
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isMarked ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 10)
        }
        .insetSurface(in: ControlShape())
    }

    private func select(_ action: Action) {
        switch action {
        case .load: isImporterPresented = true
        case .save: export()
        }
    }

    private var hiddenRecommendations: some View {
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink(value: AppRoute.dislikes) {
                HStack(spacing: Metrics.gap) {
                    Image(systemName: "minus.circle")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.tint)
                        .frame(width: 26)
                        .accessibilityHidden(true)
                    Text(localization[.dislikes])
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: Metrics.gap)
                    Text(String(recommendations.dislikes.count))
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, Metrics.margin)
                .frame(minHeight: 54)
                .insetSurface(in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            Text(localization[.dislikesHint]).font(.footnote).foregroundStyle(Color.primary.opacity(0.82))
        }
    }

    private var resetButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { isResetQuestionPresented = true } label: {
                HStack(spacing: 8) {
                    if reset.isRunning { ProgressView() } else { Image(systemName: "trash") }
                    Text(localization[.resetAll])
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(minHeight: Metrics.touchTarget)
                .background(Color.red, in: ControlShape())
                .contentShape(ControlShape())
            }
            .buttonStyle(.pressable(haptic: true))
            .disabled(reset.isRunning)
            Text(localization[.resetAllHint]).font(.footnote).foregroundStyle(Color.primary.opacity(0.82))
        }
    }
}
