import SwiftUI

/// Full-screen player. It is a sheet, so it can be pulled down at any moment and springs back when
/// the finger changes its mind.
struct PlayerScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var sound: SoundStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @State private var isEqualizerPresented = false
    @State private var isLyricsPresented = false
    @State private var artist: ArtistLink?

    private let sideMargin: CGFloat = 28

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 24) {
                    header
                    cover(side: coverSide(in: geometry.size))
                    titles
                    SeekBar()
                    transport
                    statusPanel
                }
                .padding(.horizontal, sideMargin)
                .padding(.top, 20)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background { PlayerBackdrop() }
        .tint(theme.accent(for: colorScheme))
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $isEqualizerPresented) {
            NavigationStack { EqualizerScreen(isSheet: true) }
                .tint(theme.accent(for: colorScheme))
        }
        .sheet(isPresented: $isLyricsPresented) {
            LyricsScreen()
                .tint(theme.accent(for: colorScheme))
        }
        .sheet(item: $artist) { link in
            NavigationStack { ArtistScreen(link: link, isSheet: true) }
                .tint(theme.accent(for: colorScheme))
        }
    }

    // MARK: - Parts

    private var header: some View {
        ZStack {
            Text(localization[audio.currentTrack == nil ? .nothingPlaying : .nowPlaying])
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack {
                RoundGlassButton(symbolName: "chevron.down", title: localization[.closePlayer], shift: 1) { dismiss() }
                Spacer()
                // The tail of the bubble pulls it down.
                RoundGlassButton(symbolName: "quote.bubble", title: localization[.lyrics], shift: 1) {
                    isLyricsPresented = true
                }
                .disabled(audio.currentTrack == nil || audio.currentTrack == .testTone)
                RoundGlassButton(symbolName: "slider.vertical.3", title: localization[.equalizer]) {
                    isEqualizerPresented = true
                }
                .foregroundStyle(sound.equalizer.isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            }
        }
    }

    /// Steps back while paused, like a record that has been put down.
    private func cover(side: CGFloat) -> some View {
        ZStack {
            CoverView(track: audio.currentTrack, cornerRadius: Metrics.panelRadius, showsProgress: true)
                .id(audio.currentTrack?.id)
                .transition(coverChange)
        }
        .frame(width: side, height: side)
        .animation(Motion.standard, value: audio.currentTrack?.id)
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.18), radius: 18, y: 10)
        .scaleEffect(audio.isActive || reduceMotion ? 1 : 0.9)
        .animation(Motion.standard, value: audio.isActive)
    }

    private var coverChange: AnyTransition {
        if reduceMotion { return .opacity }
        return .scale(scale: 0.94).combined(with: .opacity)
    }

    private func coverSide(in size: CGSize) -> CGFloat {
        max(160, min(size.width - sideMargin * 2, size.height * 0.38))
    }

    private var titles: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(audio.currentTrack.map { localization.title(of: $0) } ?? localization[.nothingPlaying])
                    .font(.title2.weight(.bold))
                    .lineLimit(2)
                artistName
            }
            .contentTransition(.opacity)
            .animation(Motion.standard, value: audio.currentTrack?.id)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let track = audio.currentTrack, track != .testTone {
                DislikeButton(track: track, skips: true)
                LikeButton(trackID: track.id, isLiked: library.data.favorites.contains(track.id), iconSize: 21)
            }
        }
    }

    /// Leads to the page of the artist.
    @ViewBuilder
    private var artistName: some View {
        let label = Text(audio.currentTrack.map { localization.artist(of: $0) } ?? " ")
            .font(.title3)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        if let name = audio.currentTrack?.artist.flatMap(Credits.primary) {
            Button { artist = ArtistLink(name: name) } label: { label.contentShape(Rectangle()) }
                .buttonStyle(.pressable)
                .accessibilityHint(localization[.goToArtist])
        } else {
            label
        }
    }

    private var transport: some View {
        HStack(spacing: 0) {
            ShuffleButton()
            Spacer(minLength: 0)
            SkipButton(direction: .back, iconSize: 26, targetSize: 60)
            Spacer(minLength: 0)
            PlayPauseButton(iconSize: 32, targetSize: 78)
                .glassSurface(in: Circle(), interactive: true)
            Spacer(minLength: 0)
            SkipButton(direction: .forward, iconSize: 26, targetSize: 60)
            Spacer(minLength: 0)
            RepeatButton()
        }
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
    }

    private var statusPanel: some View {
        EngineStatusView()
            .padding(Metrics.margin)
            .glassPanel()
    }
}
