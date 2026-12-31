import SwiftUI

enum PlayerPanel: Identifiable {
    case more, lyrics, queue, playlist, equalizer, speed, timer
    var id: Self { self }
    var requiresTrack: Bool { self == .playlist || self == .lyrics }
}

/// Keep the same actions reachable from every full-player layout, including cover focus.
struct PlayerActions: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var car: CarModeController

    let url: URL?
    let shareText: String
    let present: (PlayerPanel?) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    OutputPill()
                    Spacer(minLength: 0)
                    if let track = audio.currentTrack {
                        DislikeButton(track: track)
                        LikeButton(trackID: track.id, isLiked: library.data.favorites.contains(track.id))
                        RoundShareButton(url: url, text: shareText, title: localization[.share])
                    }
                }
                action(.queue, "list.bullet") { present(.queue) }
                if let track = audio.currentTrack {
                    action(.lyrics, "quote.bubble") { present(.lyrics) }
                    action(.addToPlaylist, "text.badge.plus") { present(.playlist) }
                    radioActions(track)
                }
                action(.equalizer, "slider.horizontal.3") { present(.equalizer) }
                action(.speed, "speedometer") { present(.speed) }
                action(.sleepTimer, "moon") { present(.timer) }
                action(.carMode, "car.fill") { present(nil); car.open() }
                EngineStatusView()
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.vertical, 24)
        }
        .sheetScrollEdges()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .glassSheet()
    }

    @ViewBuilder private func radioActions(_ track: Track) -> some View {
        if let artist = track.artist.flatMap(Credits.primary) {
            action(.goToArtist, "music.mic") {
                present(nil)
                router.open(.artist(ArtistLink(name: artist)))
            }
            action(.artistRadio, "dot.radiowaves.left.and.right") {
                present(nil)
                router.open(.studioRadio(.artist(ArtistLink(name: artist))))
            }
        }
        action(.startTrackRadio, "dot.radiowaves.left.and.right") {
            present(nil)
            router.open(.studioRadio(.track(track)))
        }
    }

    private func action(_ key: L10nKey, _ symbol: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(localization[key], systemImage: symbol)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }
}
