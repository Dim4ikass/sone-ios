import SwiftUI

struct SilkPlayer: View {
    let size: CGSize
    let available: CGFloat
    let header: CGFloat

    var body: some View {
        let side = min(560, size.width, max(200, available - 292))
        let gap = min(24, max(0, available - side - 292) * 0.4)
        ZStack(alignment: .top) {
            SilkPortraitVinyl(side: side)
            SeekBar(diameter: side).modifier(LiftControls())
        }
        .frame(width: max(1, min(560, size.width) - 2 * PlayerSpacing.sideMargin))
        .padding(.top, header + gap)
    }
}

private struct SilkCredits: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        TrackTurn(track: audio.currentTrack, style: .text(duration: 0.16)) { track in
            VStack(alignment: .leading, spacing: 3) {
                MarqueeText(track.map { localization.title(of: $0) } ?? localization[.nothingPlaying])
                    .font(.title3.weight(.bold))
                let name = track.map { localization.artist(of: $0) } ?? " "
                if let artist = track?.artist.flatMap(Credits.primary) {
                    Button { router.open(.artist(ArtistLink(name: artist))) } label: {
                        MarqueeText(name).font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(.pressable)
                    .accessibilityHint(localization[.goToArtist])
                } else {
                    MarqueeText(name).font(.subheadline)
                }
            }
            .modifier(PlayerTextContrast())
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct SilkActions: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    let queue: () -> Void
    let add: (Track) -> Void
    var body: some View {
        Button(action: queue) {
            Image(systemName: "music.note.list").frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.control)
        .accessibilityLabel(localization[.queue])
        Button {
            if let track = audio.currentTrack { add(track) }
        } label: {
            Image(systemName: "text.badge.plus").frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.control)
        .disabled(audio.currentTrack == nil)
        .accessibilityLabel(localization[.addToPlaylist])
        ShuffleButton()
        RepeatButton()
    }
}

private struct SilkFavorites: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    var body: some View {
        HStack(spacing: 3) {
            if let id = audio.currentTrack?.id {
                LikeButton(trackID: id, isLiked: library.data.favorites.contains(id))
                Rectangle().fill(Color.primary.opacity(0.15)).frame(width: 1, height: 18)
            }
            OutputPill(iconOnly: true)
        }
        .padding(.horizontal, 6)
        .background(Color.primary.opacity(0.09), in: Capsule())
    }
}

private struct SilkTransport: View {
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 16) {
            SkipButton(direction: .back, iconSize: 21, targetSize: 48)
            PlayPauseButton(iconSize: 23, targetSize: 54)
                .foregroundStyle(theme.onAccent(for: scheme))
                .background(theme.accent(for: scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            SkipButton(direction: .forward, iconSize: 21, targetSize: 48)
        }
    }
}

struct SilkLandscape: View {
    @ObservedObject var model: LyricsModel
    let size: CGSize
    let insets: EdgeInsets
    let queue: () -> Void
    let add: (Track) -> Void

    var body: some View {
        // PlayerFrame already excludes the side insets and the header.
        let height = max(1, size.height - insets.bottom)
        let side = max(1, min(size.width * 0.46, height - 44))
        HStack(spacing: 12) {
            ZStack(alignment: .top) {
                SilkPortraitVinyl(side: side, landscape: true)
                SeekBar(diameter: side, landscape: true).modifier(LiftControls())
            }
            PlayerColumn {
                InlinePlayerLyrics(model: model)
            } controls: {
                VStack(spacing: 6) {
                    SilkCredits()
                    HStack(spacing: 0) {
                        SilkActions(queue: queue, add: add)
                        Spacer(minLength: 0)
                        SilkFavorites()
                    }
                    .frame(maxWidth: 350)
                    SilkTransport()
                }
            }
            .padding(.trailing, 16)
        }
        .frame(width: size.width, height: height)
        .padding(.bottom, insets.bottom)
    }

}
