import MediaPlayer
import SwiftUI
import UIKit

struct SilkPlayer<Effects: View>: View {
    @EnvironmentObject private var audio: AudioEngineManager
    let size: CGSize
    let available: CGFloat
    let queue: () -> Void
    @ViewBuilder let effects: () -> Effects

    var body: some View {
        let side = min(560, size.width)
        ZStack {
            InteractiveCover(side: side) { track in
                SilkPortraitVinyl(track: track, side: side)
            }
            SeekBar(diameter: side)
        }
        .frame(width: max(1, side - 2 * PlayerSpacing.sideMargin))
        .padding(.top, max(0, available - side - 244))
        SilkControls(queue: queue)
        HStack(spacing: 12) {
            if let track = audio.currentTrack { DislikeButton(track: track, skips: true) }
            effects()
        }
        .padding(.top, 12)
    }
}

private struct SilkControls: View {
    let queue: () -> Void
    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 4) { SilkActions(queue: queue) }
            VStack(spacing: 14) {
                SilkCredits()
                SilkFavorites()
                SilkTransport()
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: 4) {
                Image(systemName: "plus").accessibilityHidden(true)
                SilkVolume()
                    .frame(width: 149, height: 44)
                    .rotationEffect(.degrees(-90))
                    .frame(width: 44, height: 149)
                Image(systemName: "minus").accessibilityHidden(true)
            }
            .font(.caption.weight(.semibold))
        }
    }
}

private struct SilkCredits: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        TrackTurn(track: audio.currentTrack, style: .text(duration: 0.16)) { track in
            VStack(spacing: 4) {
                let name = track.map { localization.artist(of: $0) } ?? " "
                if let artist = track?.artist.flatMap(Credits.primary) {
                    Button { router.open(.artist(ArtistLink(name: artist))) } label: {
                        Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityHint(localization[.goToArtist])
                } else {
                    Text(name).font(.subheadline).foregroundStyle(.secondary)
                }
                Text(track.map { localization.title(of: $0) } ?? localization[.nothingPlaying])
                    .font(.title3.weight(.bold)).minimumScaleFactor(0.75)
            }
            .lineLimit(1)
        }
    }
}

private struct SilkActions: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @State private var adding = false
    @State private var tracks: [String] = []
    let queue: () -> Void
    var body: some View {
        Button(action: queue) {
            Image(systemName: "music.note.list").frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.control)
        .accessibilityLabel(localization[.queue])
        Button {
            if let id = audio.currentTrack?.id { tracks = [id]; adding = true }
        } label: {
            Image(systemName: "text.badge.plus").frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.control)
        .disabled(audio.currentTrack == nil)
        .accessibilityLabel(localization[.addToPlaylist])
        .sheet(isPresented: $adding) { PlaylistPickerSheet(tracks: tracks) {} }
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
        HStack(spacing: 6) {
            SkipButton(direction: .back, iconSize: 21, targetSize: 48)
            PlayPauseButton(iconSize: 23, targetSize: 54)
                .foregroundStyle(theme.onAccent(for: scheme))
                .background(theme.accent(for: scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            SkipButton(direction: .forward, iconSize: 21, targetSize: 48)
        }
        .padding(5)
        .background(Color.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 21, style: .continuous))
    }
}

struct SilkLandscape: View {
    @ObservedObject var model: LyricsModel
    let size: CGSize
    let insets: EdgeInsets
    let queue: () -> Void

    var body: some View {
        let side = min(size.width * 0.46 + insets.leading, size.height + PlayerHeader.barHeight)
        HStack(spacing: 0) {
            ZStack {
                InteractiveCover(side: side) { track in
                    SilkPortraitVinyl(track: track, side: side, landscape: true)
                }
                SeekBar(diameter: side, landscape: true)
            }
            .frame(width: side, height: side)
            .clipped()
            .padding(.leading, -insets.leading)
            .padding(.top, -PlayerHeader.barHeight)
            VStack(spacing: 4) {
                HStack(spacing: 0) {
                    SilkCredits().frame(maxWidth: .infinity, alignment: .leading)
                    SilkActions(queue: queue)
                }
                LyricsScreen(model: model, inline: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                HStack(spacing: 8) {
                    SilkFavorites()
                    SilkTransport()
                }
            }
            .padding(.bottom, insets.bottom)
            .padding(.horizontal, 8)
        }
        .frame(width: size.width, height: size.height)
    }
}

private struct SilkVolume: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        MPVolumeView(frame: .zero)
    }

    func updateUIView(_ view: MPVolumeView, context: Context) {}
}

@MainActor func isSilkVolume(_ view: UIView?) -> Bool {
    guard let view else { return false }
    return sequence(first: view) { $0.superview }.contains { $0 is MPVolumeView }
}
