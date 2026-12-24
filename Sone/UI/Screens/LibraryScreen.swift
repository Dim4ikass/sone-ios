import SwiftUI
import UniformTypeIdentifiers

struct LibraryScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @State private var section = 0
    @State private var isImporterPresented = false
    @State private var isImportAlertPresented = false
    @State private var isLinkAlertPresented = false
    @State private var link = ""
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

            Button {
                isLinkAlertPresented = true
            } label: {
                Label(localization[.importPlaylist], systemImage: "link")
                    .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget)
                    .glassSurface(in: Capsule(), interactive: true)
            }
            .disabled(library.isBusy)

            Button {
                Task {
                    await library.reload()
                    isImportAlertPresented = !library.failedImports.isEmpty
                }
            } label: {
                Label(localization[.scanFiles], systemImage: "folder.badge.plus")
                    .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget)
                    .glassSurface(in: Capsule(), interactive: true)
            }
            .disabled(library.isBusy)

            if let error = library.playlistError {
                Text(localization[error]).foregroundStyle(.secondary)
            } else if let result = library.importedPlaylist {
                Text(localization.summary(of: result)).foregroundStyle(.secondary)
            }
            if let error = library.problem { Text(localization[error]).foregroundStyle(.secondary) }
            Picker(localization[.library], selection: $section) {
                Text(localization[.libraryTracks]).tag(0)
                Text(localization[.favorites]).tag(1)
                Text(localization[.playlists]).tag(2)
            }
            .pickerStyle(.segmented)

            if section == 2 {
                if library.data.playlists.isEmpty { Text(localization[.emptyList]).foregroundStyle(.secondary) }
                LazyVStack {
                    ForEach(library.data.playlists) { list in
                        NavigationLink {
                            PlaylistScreen(id: list.id)
                        } label: {
                            HStack {
                                Image(systemName: "music.note.list")
                                Text(list.title).lineLimit(1)
                                Spacer()
                                Text(String(list.entries.count)).monospacedDigit()
                                Image(systemName: "chevron.right")
                            }
                            .padding(Metrics.margin)
                            .glassPanel()
                        }
                        .buttonStyle(.pressable)
                    }
                }
            } else if section == 1 {
                LibraryRows(ids: library.data.favorites)
            } else if library.tracks.isEmpty {
                if !library.isBusy {
                    EmptyStateView(symbolName: "music.note", title: localization[.libraryEmptyTitle],
                                   text: localization[.libraryEmptyText])
                }
            } else {
                trackList
            }
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: AudioImporter.contentTypes + PlaylistImporter.contentTypes,
            allowsMultipleSelection: true
        ) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            Task { await importFiles(urls) }
        }
        .alert(localization[.importPlaylist], isPresented: $isLinkAlertPresented) {
            TextField(localization[.playlistLink], text: $link)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button(localization[.importAction]) { importLink() }
            Button(localization[.cancel], role: .cancel) { link = "" }
        } message: {
            Text(localization[.importPlaylistHint])
        }
        .alert(localization[.importFailedTitle], isPresented: $isImportAlertPresented) {
            Button(localization[.ok], role: .cancel) {}
        } message: {
            Text(localization[.importFailedText] + "\n" + library.failedImports.joined(separator: "\n"))
        }
    }

    private var trackList: some View {
        LibraryRows(ids: library.tracks.map(\.id)) { track in
            trackToDelete = track
            isDeleteDialogPresented = true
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

    private func importLink() {
        let address = link
        link = ""
        guard address.contains(where: { !$0.isWhitespace }) else { return }
        Task {
            if await library.importPlaylist(link: address) != nil { section = 2 }
        }
    }

    /// A CSV becomes a playlist, audio files become tracks. Starts the first new track, unless something is
    /// already playing.
    private func importFiles(_ urls: [URL]) async {
        for file in urls where PlaylistImporter.isCSV(file) {
            if await library.importPlaylist(csv: file) != nil { section = 2 }
        }
        let audioFiles = urls.filter { !PlaylistImporter.isCSV($0) }
        guard !audioFiles.isEmpty else { return }
        let imported = await library.importFiles(audioFiles)
        isImportAlertPresented = !library.failedImports.isEmpty
        if let first = imported.first, !audio.isActive {
            audio.play(first, in: library.tracks)
        }
    }

    private func delete(_ track: Track) {
        audio.remove(track)
        Task { await library.delete(track) }
    }
}
