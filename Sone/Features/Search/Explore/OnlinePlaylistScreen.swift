import SwiftUI

/// A playlist of Deezer. It can be played as it is or saved to the library.
struct OnlinePlaylistScreen: View {
    @EnvironmentObject private var explore: ExploreService
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let playlist: DeezerPlaylist

    @State private var tracks: [Track]?
    @State private var problem: L10nKey?
    @State private var attempt = 0
    @State private var savedMessage: String?

    var body: some View {
        ScreenScaffold(title: playlist.title) {
            HStack(spacing: Metrics.margin) {
                CoverView(track: .picture(playlist.cover, seed: playlist.title), size: .card, showsProgress: true)
                    .frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 6) {
                    Text(playlist.title).font(.title3.weight(.bold)).lineLimit(3)
                    if let author = playlist.author {
                        Text(author).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Text(String(format: localization[.trackCount], playlist.trackCount))
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            saveButton

            if let tracks {
                if tracks.isEmpty {
                    EmptyStateView(
                        symbolName: "music.note.list",
                        title: localization[.emptyList],
                        text: localization[.playlistEmpty]
                    )
                } else {
                    PlayableList(tracks: tracks)
                }
            } else if let problem {
                EmptyStateView(
                    symbolName: "wifi.slash",
                    title: localization[problem],
                    text: localization[.checkConnection],
                    retry: { attempt += 1 }
                )
            } else {
                LoadingRows()
            }
        }
        .task(id: attempt) {
            guard tracks == nil else { return }
            problem = nil
            do {
                tracks = try await explore.tracks(of: playlist)
            } catch {
                if !Task.isCancelled { problem = ExploreService.message(for: error) }
            }
        }
    }

    private var saveButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                Task { await save() }
            } label: {
                HStack(spacing: 8) {
                    if library.isImporting {
                        ProgressView()
                    } else {
                        Image(systemName: "plus")
                    }
                    Text(localization[.saveToLibrary])
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 18)
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(ControlShape())
            }
            .buttonStyle(.pressable(haptic: true))
            .glassSurface(in: ControlShape(), interactive: true)
            .disabled(library.isBusy || library.isImporting)
            if let savedMessage {
                Text(savedMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
        }
        .animation(Motion.smooth, value: savedMessage)
    }

    private func save() async {
        savedMessage = nil
        let result = await library.importPlaylist(link: playlist.link)
        savedMessage = result.map { localization.summary(of: $0) } ?? library.playlistError.map { localization[$0] }
    }
}
