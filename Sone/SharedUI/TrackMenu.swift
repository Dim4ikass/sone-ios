import SwiftUI

extension OnlineSite {
    /// A brand, the same in every language.
    var title: String {
        switch self {
        case .youtube: return "YouTube"
        case .soundcloud: return "SoundCloud"
        case .deezer: return "Deezer"
        case .spotify: return "Spotify"
        }
    }
}

/// What only some lists can do with a track.
struct TrackMenuExtras {
    /// Takes the track out of the playlist that is shown.
    var onRemove: (() -> Void)?
    /// Starts choosing several tracks with this one.
    var onSelect: (() -> Void)?
    /// Deletes a file of the user.
    var onDelete: (() -> Void)?
}

/// Context menu of a track.
struct TrackMenu: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var downloads: OfflineDownloadManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var toasts: ToastCenter

    let track: Track
    var linksArtist = true
    var extras = TrackMenuExtras()

    var body: some View {
        let isLiked = library.data.favorites.contains(track.id)
        Button {
            Task { await library.toggle(track.id) }
        } label: {
            Label(localization[isLiked ? .unlike : .like], systemImage: isLiked ? "heart.slash" : "heart")
        }
        .disabled(library.isBusy)

        Menu {
            ForEach(library.data.playlists) { list in
                Button(list.title) { Task { await library.offer([track.id], toPlaylist: list.id) } }
            }
            Button { router.quickAdd = .create } label: {
                Label(localization[.createPlaylist], systemImage: "plus")
            }
        } label: {
            Label(localization[.addToPlaylist], systemImage: "text.badge.plus")
        }
        .disabled(library.isBusy)

        if track.site != nil { download }

        Button(action: startRadio) {
            Label(localization[.startTrackRadio], systemImage: "dot.radiowaves.left.and.right")
        }

        if linksArtist, let artist = track.artist.flatMap(Credits.primary) {
            Button { router.open(.artist(ArtistLink(name: artist))) } label: {
                Label(localization[.goToArtist], systemImage: "music.mic")
            }
        }

        MixTrackActions(track: track)

        if recommendations.isDisliked(track) {
            Button { Task { await recommendations.allow(track) } } label: {
                Label(localization[.allowAgain], systemImage: "arrow.uturn.backward")
            }
        } else {
            Button { recommendations.rate(track, more: true, toasts: toasts, localization: localization) } label: {
                Label(localization[.tasteMore], systemImage: "hand.thumbsup")
            }
            Button { recommendations.rate(track, more: false, toasts: toasts, localization: localization) } label: {
                Label(localization[.tasteLess], systemImage: "hand.thumbsdown")
            }
            Button { hide(blockArtist: false) } label: {
                Label(localization[.dislike], systemImage: "minus.circle")
            }
            Button { hide(blockArtist: true) } label: {
                Label(localization[.blockArtist], systemImage: "nosign")
            }
        }

        if let onRemove = extras.onRemove {
            Button(role: .destructive, action: onRemove) {
                Label(localization[.removeFromPlaylist], systemImage: "text.badge.minus")
            }
        }
        if let onSelect = extras.onSelect {
            Button(action: onSelect) { Label(localization[.select], systemImage: "checkmark.circle") }
        }
        if let onDelete = extras.onDelete, case .file = track.source {
            Button(role: .destructive, action: onDelete) { Label(localization[.delete], systemImage: "trash") }
                .disabled(library.isBusy)
        }
    }

    @ViewBuilder
    private var download: some View {
        if downloads.active.contains(track.id) {
            Button { downloads.cancel([track.id]) } label: {
                Label(localization[.cancelDownload], systemImage: "stop.circle")
            }
        } else if library.data.downloads.contains(track.id) {
            Button(role: .destructive) { Task { await downloads.delete([track]) } } label: {
                Label(localization[.deleteDownload], systemImage: "trash")
            }
        } else {
            Button { downloads.download([track]) } label: {
                Label(localization[.download], systemImage: "arrow.down.circle")
            }
        }
    }

    private func startRadio() {
        guard let audio else { return }
        Task { await recommendations.startTrackRadio(track, audio: audio, toasts: toasts, localization: localization) }
    }

    private func hide(blockArtist: Bool) {
        Task {
            await recommendations.hide(
                track, blockArtist: blockArtist, from: audio, skips: false, toasts: toasts, localization: localization
            )
        }
    }
}

/// "−" button: do not suggest this track again. Pressed again, it takes that back.
struct DislikeButton: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var toasts: ToastCenter

    let track: Track
    /// In the player: go on with the next track.
    var skips = false

    @State private var tapCount = 0

    var driving = false

    init(track: Track, skips: Bool = false, driving: Bool = false) {
        self.driving = driving
        self.track = track
        self.skips = skips
    }

    var body: some View {
        let hidden = recommendations.hiddenSong(track)
        let isDisliked = hidden != nil
        Button {
            tapCount += 1
            Task {
                if let hidden {
                    await recommendations.remove(hidden)
                } else if !recommendations.isDisliked(track) {
                    await recommendations.hide(
                        track, blockArtist: false, from: audio, skips: skips, toasts: toasts, localization: localization
                    )
                }
            }
        } label: {
            Image(systemName: isDisliked ? "minus.circle.fill" : "minus.circle")
                .font(.system(size: driving ? 34 : 20, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isDisliked ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(maxWidth: driving ? .infinity : Metrics.touchTarget, minHeight: driving ? 64 : Metrics.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        // Only a song-level choice can be reversed here. Artist exclusions stay intact.
        .disabled(!isDisliked && recommendations.isDisliked(track))
        .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
        .accessibilityLabel(localization[isDisliked ? .allowAgain : .dislike])
    }
}
