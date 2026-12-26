import SwiftUI

struct SettingsScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.libraryActions) private var library
    @EnvironmentObject private var router: AppRouter
    @State private var isAppearanceOpen = true
    @State private var isSoundOpen = false
    @State private var isBackupOpen = false
    @State private var isSyncOpen = false
    @State private var pickingBackup = false
    @State private var backup: BackupDocument?
    /// From the tap until the dialog of the system is closed.
    @State private var isExporting = false
    @State private var isExporterPresented = false
    @State private var isBackupSaved = false

    var body: some View {
        PinnedScaffold(title: localization[.settings], onBack: close) {
            GlassGroup(spacing: 0) {
                VStack(spacing: Metrics.gap) {
                    SettingsAccordion(title: localization[.appearanceSection], symbolName: "paintpalette", isOpen: $isAppearanceOpen) {
                        AppearanceSection()
                    }
                    SettingsAccordion(title: localization[.soundSection], symbolName: "speaker.wave.2", isOpen: $isSoundOpen) {
                        SoundSection()
                    }
                    SettingsAccordion(title: localization[.backupSection], symbolName: "externaldrive", isOpen: $isBackupOpen) {
                        BackupSection(
                            isImporterPresented: $pickingBackup, isExporting: isExporting, isSaved: isBackupSaved, export: export
                        )
                    }
                    SettingsAccordion(title: localization[.syncSection], symbolName: "arrow.triangle.2.circlepath.icloud", isOpen: $isSyncOpen) {
                        SyncSection()
                    }
                    WhatsNewButton()
                }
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
            Task { await library?.restore(result) }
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
        // Without a file `fileExporter` reports nothing, but it always takes back this value.
        .onChange(of: isExporterPresented) { _, isPresented in
            if !isPresented { isExporting = false }
        }
    }

    private func close() {
        withAnimation(Motion.smooth) { router.closeMenuScreen() }
    }

    private func export() {
        isBackupSaved = false
        isExporting = true
        Task {
            backup = await library?.makeBackup()
            isExporterPresented = backup != nil
            if backup == nil { isExporting = false }
        }
    }
}
