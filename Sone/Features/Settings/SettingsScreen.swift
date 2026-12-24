import SwiftUI

struct SettingsScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @State private var pickingBackup = false
    @State private var backup: BackupDocument?
    @State private var isExporterPresented = false
    @State private var isBackupSaved = false

    var body: some View {
        ScreenScaffold(title: localization[.settings]) {
            VStack(spacing: Metrics.gap) {
                SettingsAccordion(title: localization[.appearanceSection], symbolName: "paintpalette", startsOpen: true) {
                    AppearanceSection()
                }
                SettingsAccordion(title: localization[.soundSection], symbolName: "speaker.wave.2") { SoundSection() }
                SettingsAccordion(title: localization[.backupSection], symbolName: "externaldrive") {
                    BackupSection(isImporterPresented: $pickingBackup, isSaved: isBackupSaved, export: export)
                }
                WhatsNewButton()
            }

            Text(verbatim: "Sone · \(localization[.version]) \(AppVersion.installed?.version ?? "–")")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 18)
                .frame(minHeight: 36)
                .glassSurface(in: ControlShape())
                .frame(maxWidth: .infinity)
        }
        .fileImporter(isPresented: $pickingBackup, allowedContentTypes: BackupImporter.contentTypes) { result in
            // Closing the picker without a file is not a failed import.
            if case .failure(let error) = result, (error as? CocoaError)?.code == .userCancelled { return }
            isBackupSaved = false
            Task { await library.restore(result) }
        }
        .fileExporter(
            isPresented: $isExporterPresented,
            document: backup,
            contentType: .soneBackup,
            defaultFilename: backup?.file.lastPathComponent
        ) { result in
            if case .success = result { isBackupSaved = true }
            backup = nil
        }
    }

    private func export() {
        isBackupSaved = false
        Task {
            backup = await library.makeBackup()
            isExporterPresented = backup != nil
        }
    }
}
