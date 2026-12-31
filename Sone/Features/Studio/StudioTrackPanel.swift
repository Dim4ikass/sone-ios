import SwiftUI

struct StudioTrackPanel: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: OfflineDownloadManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var toasts: ToastCenter
    @Environment(\.dismiss) private var dismiss
    @State private var choosing: Track?
    let track: Track
    var extras = TrackMenuExtras()
    var playerActions: ((StudioSheet) -> Void)?
    var drive: (() -> Void)?
    var coverFocus: Binding<Bool>?

    var body: some View {
        StudioScroll {
            StudioActionHeader(title: localization.title(of: track), subtitle: localization.artist(of: track)) {
                StudioCover(track: track)
            }
        } content: {
            VStack(spacing: 0) {
                libraryActions
                if let coverFocus {
                    StudioActionRow(symbol: coverFocus.wrappedValue ? "checkmark.circle.fill" : "rectangle.stack",
                                    title: .coverFocus) {
                        coverFocus.wrappedValue.toggle()
                        dismiss()
                    }
                    .accessibilityAddTraits(coverFocus.wrappedValue ? .isSelected : [])
                }
                playbackActions
                if let playerActions, let drive {
                    StudioPlayerOptions(live: false, present: playerActions, drive: drive)
                }
                StudioShare(track: track, menu: true)
                MixTrackActions(track: track, leavePanel: { dismiss() })
                recommendationActions
                if let select = extras.onSelect {
                    StudioActionRow(symbol: "checkmark.circle", title: .select) { dismiss(); select() }
                }
                if let remove = extras.onRemove {
                    StudioActionRow(symbol: "text.badge.minus", title: .removeFromPlaylist, destructive: true) {
                        dismiss()
                        remove()
                    }
                }
            }
            .padding(.bottom, 16)
        }
        .studioPanel()
        .sheet(item: $choosing) { selected in
            StudioPlaylistPicker(ids: [selected.id]) { dismiss() }
        }
    }

    private var libraryActions: some View {
        let liked = library.data.favorites.contains(track.id)
        return Group {
            PlaybackButton {
                dismiss()
                Task { await library.toggle(track.id) }
            } label: {
                StudioActionLabel(symbol: liked ? "checkmark.circle.fill" : "plus.circle",
                                  title: localization[liked ? .unlike : .like])
            }
            StudioActionRow(symbol: "text.badge.plus", title: .addToPlaylist) { choosing = track }
        }
        .disabled(library.isBusy)
    }

    @ViewBuilder private var playbackActions: some View {
        if let current = audio.currentTrack, current.id != track.id {
            StudioActionRow(symbol: "text.line.first.and.arrowtriangle.forward", title: .playNext) {
                dismiss()
                audio.playNext(track)
                toasts.show(localization[.playsNext])
            }
            StudioActionRow(symbol: "text.line.last.and.arrowtriangle.forward", title: .addToQueue) {
                dismiss()
                audio.enqueue(track)
                toasts.show(localization[.playsLast])
            }
        }
        if track.site != nil {
            if downloads.active.contains(track.id) {
                StudioActionRow(symbol: "stop.circle", title: .cancelDownload) {
                    downloads.cancel([track.id])
                    dismiss()
                }
            } else if library.data.downloads.contains(track.id) {
                StudioActionRow(symbol: "arrow.down.circle.fill", title: .deleteDownload, destructive: true) {
                    dismiss()
                    Task { await downloads.delete([track]) }
                }
            } else {
                StudioActionRow(symbol: "arrow.down.circle", title: .download) {
                    downloads.download([track])
                    dismiss()
                }
            }
        }
        StudioActionRow(symbol: "dot.radiowaves.left.and.right", title: .startTrackRadio) {
            dismiss()
            router.open(.studioRadio(.track(track)))
        }
        if let artist = StudioRadioSeed.track(track).artist {
            if playerActions != nil {
                StudioActionRow(symbol: "dot.radiowaves.left.and.right", title: .artistRadio) {
                    dismiss()
                    router.open(.studioRadio(.artist(artist)))
                }
            }
            StudioActionRow(symbol: "music.mic", title: .goToArtist) {
                dismiss()
                router.open(.artist(artist))
            }
        }
    }

    @ViewBuilder private var recommendationActions: some View {
        if recommendations.isDisliked(track) {
            StudioActionRow(symbol: "arrow.uturn.backward", title: .allowAgain) {
                dismiss()
                Task { await recommendations.allow(track) }
            }
        } else {
            StudioActionRow(symbol: "hand.thumbsup", title: .tasteMore) {
                dismiss()
                recommendations.rate(track, more: true, toasts: toasts, localization: localization)
            }
            StudioActionRow(symbol: "hand.thumbsdown", title: .tasteLess) {
                dismiss()
                recommendations.rate(track, more: false, toasts: toasts, localization: localization)
            }
            StudioActionRow(symbol: "minus.circle", title: .dislike) { hide(false) }
            if track.artist.flatMap(Credits.primary) != nil {
                StudioActionRow(symbol: "nosign", title: .blockArtist) { hide(true) }
            }
        }
    }

    private func hide(_ artist: Bool) {
        dismiss()
        Task {
            await recommendations.hide(track, blockArtist: artist, from: audio, skips: false,
                                       toasts: toasts, localization: localization)
        }
    }
}

struct StudioPlayerOptions: View {
    let live: Bool
    let present: (StudioSheet) -> Void
    let drive: () -> Void

    var body: some View {
        ForEach(StudioSheet.options(live: live)) { item in
            StudioActionRow(symbol: item.label.symbol, title: item.label.title) { present(item) }
        }
        StudioOutput(menu: true)
        StudioActionRow(symbol: "car", title: .carOpen, action: drive)
        if !live { EngineStatusView().padding(.horizontal, 20) }
    }
}

struct StudioPlaylistPicker: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var naming = false
    @State private var name = ""
    let ids: [String]
    var excluded: String? = nil
    let done: () -> Void

    var body: some View {
        StudioScroll {
            HStack {
                Text(localization[excluded == nil ? .addToPlaylist : .addToOtherPlaylist])
                    .font(.headline.weight(.bold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                StudioButton(symbol: "xmark", title: .cancel) { dismiss() }
            }
            .padding(.horizontal, 16).padding(.top, 16)
        } content: {
            LazyVStack(spacing: 0) {
                StudioActionRow(symbol: "plus.circle", title: .createPlaylist) { naming = true }
                ForEach(library.data.playlists.filter { $0.id != excluded }) { list in
                    Button {
                        Task { await library.offer(ids, toPlaylist: list.id, onDone: finish) }
                    } label: {
                        StudioRow(title: list.title, subtitle: String(format: localization[.trackCount], list.entries.count)) {
                            StudioPlaylistArt(list: list, radius: 4)
                        }
                    }
                    .buttonStyle(.pressable)
                    .padding(.horizontal, 16)
                }
            }
            .disabled(library.isBusy)
        }
        .studioPanel()
        .duplicateQuestions()
        .alert(localization[.createPlaylist], isPresented: $naming) {
            TextField(localization[.playlistName], text: $name)
            Button(localization[.cancel], role: .cancel) {}
            Button(localization[.create]) {
                let title = name
                Task { if await library.createPlaylist(title, with: ids) != nil { finish() } }
            }
            .disabled(name.allSatisfy(\.isWhitespace))
        }
    }

    private func finish() {
        dismiss()
        done()
    }
}
