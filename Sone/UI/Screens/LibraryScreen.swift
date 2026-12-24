import SwiftUI
import UniformTypeIdentifiers

struct LibraryScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @State private var isImporterPresented = false
    @State private var isImportAlertPresented = false
    @State private var isDeleteDialogPresented = false
    @State private var trackToDelete: Track?

    var body: some View {
        ScreenScaffold(title: localization[.library]) {
            HStack(spacing: Metrics.gap) {
                AccentButton(title: localization[.importFiles], symbolName: "plus") {
                    isImporterPresented = true
                }
                .disabled(library.isBusy)

                if library.isBusy {
                    ProgressView()
                    Text(localization[.importing])
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if library.tracks.isEmpty {
                if !library.isBusy {
                    EmptyStateView(
                        symbolName: "music.note",
                        title: localization[.libraryEmptyTitle],
                        text: localization[.libraryEmptyText]
                    )
                }
            } else {
                trackList
            }
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: AudioImporter.contentTypes,
            allowsMultipleSelection: true
        ) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            Task { await importFiles(urls) }
        }
        .alert(localization[.importFailedTitle], isPresented: $isImportAlertPresented) {
            Button(localization[.ok], role: .cancel) {}
        } message: {
            Text(localization[.importFailedText] + "\n" + library.failedImports.joined(separator: "\n"))
        }
    }

    private var trackList: some View {
        LazyVStack(spacing: 0) {
            ForEach(library.tracks) { track in
                TrackRow(track: track, queue: library.tracks)
                    .contextMenu {
                        Button(role: .destructive) {
                            trackToDelete = track
                            isDeleteDialogPresented = true
                        } label: {
                            Label(localization[.delete], systemImage: "trash")
                        }
                    }
            }
        }
        .confirmationDialog(
            localization[.deleteQuestion],
            isPresented: $isDeleteDialogPresented,
            titleVisibility: .visible,
            presenting: trackToDelete
        ) { track in
            Button(localization[.delete], role: .destructive) { delete(track) }
            Button(localization[.cancel], role: .cancel) {}
        } message: { track in
            Text(localization.title(of: track))
        }
    }

    /// Starts the first new track, unless something is already playing.
    private func importFiles(_ urls: [URL]) async {
        let imported = await library.importFiles(urls)
        isImportAlertPresented = !library.failedImports.isEmpty
        if let first = imported.first, !audio.isActive {
            audio.play(first, in: library.tracks)
        }
    }

    private func delete(_ track: Track) {
        audio.remove(track)
        library.delete(track)
    }
}
