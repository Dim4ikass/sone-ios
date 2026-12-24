import SwiftUI

/// Import and export of the library. `SettingsScreen` shows the file dialogs.
struct BackupSection: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore

    @Binding var isImporterPresented: Bool
    let isSaved: Bool
    let export: () -> Void

    @EnvironmentObject private var reset: DataResetService
    @State private var isResetQuestionPresented = false

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            Text(localization[.backupHint]).font(.footnote).foregroundStyle(.secondary)
            AccentButton(title: localization[.importBackup], symbolName: "square.and.arrow.down") {
                isImporterPresented = true
            }
            .disabled(library.isBusy)
            AccentButton(title: localization[.exportBackup], symbolName: "square.and.arrow.up") { export() }
                .disabled(library.isBusy)
            if library.isBusy { ProgressView() }
            if let failure = library.backupError {
                Text(localization[failure]).font(.footnote)
            } else if isSaved {
                Text(localization[.backupExported]).font(.footnote)
            } else if let result = library.summary {
                Text(localization.summary(of: result)).font(.footnote).monospacedDigit()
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
            Text(localization[.resetAllHint]).font(.footnote).foregroundStyle(.secondary)
        }
    }
}
