import SwiftUI

/// Import and export of the library. `SettingsScreen` shows the file dialogs.
struct BackupSection: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore

    @Binding var isImporterPresented: Bool
    let isSaved: Bool
    let export: () -> Void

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
        }
    }
}
