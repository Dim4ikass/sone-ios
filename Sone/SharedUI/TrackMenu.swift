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

        if linksArtist, let artist = track.artist.flatMap(Credits.primary) {
            Button { router.open(.artist(ArtistLink(name: artist))) } label: {
                Label(localization[.goToArtist], systemImage: "music.mic")
            }
        }

        if recommendations.isDisliked(track) {
            Button { Task { await recommendations.allow(track) } } label: {
                Label(localization[.allowAgain], systemImage: "arrow.uturn.backward")
            }
        } else {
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

    private func hide(blockArtist: Bool) {
        guard let audio else { return }
        Task { await recommendations.hide(track, blockArtist: blockArtist, from: audio, skips: false) }
    }
}

/// "−" button: do not suggest this track again. Pressed again, it takes that back.
struct DislikeButton: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore

    let track: Track
    /// In the player: go on with the next track.
    var skips = false

    @State private var tapCount = 0

    var body: some View {
        let isDisliked = recommendations.isDisliked(track)
        Button {
            tapCount += 1
            Task {
                if isDisliked {
                    await recommendations.allow(track)
                } else if let audio {
                    await recommendations.hide(track, blockArtist: false, from: audio, skips: skips)
                }
            }
        } label: {
            Image(systemName: isDisliked ? "minus.circle.fill" : "minus.circle")
                .font(.system(size: 20, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isDisliked ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.pressable)
        .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
        .accessibilityLabel(localization[isDisliked ? .allowAgain : .dislike])
    }
}

extension RecommendationStore {
    /// Stores the dislike and leaves the track. In a mix that is playing, hidden tracks leave the queue too.
    /// - Parameter skips: Go to the next track in any other queue as well.
    func hide(_ track: Track, blockArtist: Bool, from audio: AudioEngineManager, skips: Bool) async {
        let queued = Set(audio.queue.list.map(\.id))
        let isMix = mixes.contains { !queued.isEmpty && queued.isSubset(of: $0.tracks.map(\.id)) }
        guard await dislike(track, blockArtist: blockArtist) else { return }

        if isMix {
            for item in audio.queue.list where item.id != audio.currentTrack?.id && isDisliked(item) { audio.remove(item) }
        }
        guard isMix || skips, let current = audio.currentTrack, isDisliked(current) else { return }
        guard audio.queue.list.count > 1, audio.canSkipForward else {
            audio.pause()
            return
        }
        audio.skipForward()
        if isMix { audio.remove(current) }
    }
}
