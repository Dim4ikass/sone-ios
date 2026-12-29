import SwiftUI

/// Keep transfer state alive until the document picker has actually dismissed.
struct StudioData: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var reset: DataResetService
    @State private var importing = false
    @State private var exporting = false
    @State private var ready = false
    @State private var saved = false
    @State private var backup: BackupDocument?

    private var busy: Bool { library.isBusy || library.isImporting || exporting || reset.isRunning }

    var body: some View {
        BackupSection(isImporterPresented: $importing, isExporting: exporting, isSaved: saved, export: export, includesTools: false)
        .disabled(busy)
        .fileImporter(isPresented: $importing, allowedContentTypes: BackupImporter.contentTypes) { result in
            if case .failure(let error) = result, (error as? CocoaError)?.code == .userCancelled { return }
            saved = false
            Task { await library.restore(result) }
        }
        .fileExporter(isPresented: $ready, document: backup, contentType: .soneBackup,
                      defaultFilename: backup?.file.lastPathComponent) { result in
            if case .success = result { saved = true }
            backup = nil
        }
        .onChange(of: ready) { _, visible in if !visible { exporting = false } }
    }

    private func export() {
        guard !busy else { return }
        saved = false
        exporting = true
        Task {
            backup = await library.makeBackup()
            ready = backup != nil
            if backup == nil { exporting = false }
        }
    }
}
