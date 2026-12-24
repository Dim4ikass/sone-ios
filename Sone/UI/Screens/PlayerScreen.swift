import SwiftUI

/// Full-screen player, presented as a sheet so that it can be dragged down at any moment.
struct PlayerScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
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
        .background { WallpaperView() }
        .tint(theme.accent(for: colorScheme))
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $isEqualizerPresented) {
            NavigationStack { EqualizerScreen(isSheet: true) }
                .tint(theme.accent(for: colorScheme))
        }
        .sheet(isPresented: $isLyricsPresented) {
            NavigationStack { LyricsScreen() }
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
                headerButton("chevron.down", title: .closePlayer) { dismiss() }
                Spacer()
                headerButton("quote.bubble", title: .lyrics) { isLyricsPresented = true }
                    .disabled(audio.currentTrack == nil || audio.currentTrack == .testTone)
                headerButton("slider.vertical.3", title: .equalizer) { isEqualizerPresented = true }
                    .foregroundStyle(sound.equalizer.isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            }
        }
    }

    private func headerButton(
        _ symbolName: String,
        title: L10nKey,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbolName)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.pressable)
        .glassSurface(in: Circle(), interactive: true)
        .accessibilityLabel(localization[title])
    }

    /// Steps back while paused, like a record that has been put down.
    private func cover(side: CGFloat) -> some View {
        CoverView(track: audio.currentTrack, cornerRadius: Metrics.panelRadius)
            .frame(width: side, height: side)
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.18), radius: 18, y: 10)
            .scaleEffect(audio.isActive || reduceMotion ? 1 : 0.9)
            .animation(Motion.standard, value: audio.isActive)
    }

    private func coverSide(in size: CGSize) -> CGFloat {
        max(160, min(size.width - sideMargin * 2, size.height * 0.38))
    }

    private var titles: some View {
        HStack(alignment: .top, spacing: Metrics.gap) {
            VStack(alignment: .leading, spacing: 4) {
                Text(audio.currentTrack.map { localization.title(of: $0) } ?? localization[.nothingPlaying])
                    .font(.title2.weight(.bold))
                    .lineLimit(2)
                artistName
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let track = audio.currentTrack, track != .testTone {
                DislikeButton(track: track, skips: true)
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
        VStack(spacing: 14) {
            EngineStatusView()
            if audio.currentTrack != .testTone {
                Button {
                    audio.playTestTone()
                } label: {
                    Label(localization[.testToneTitle], systemImage: "waveform")
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget)
                        .insetSurface(in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.pressable)
            }
        }
        .padding(Metrics.margin)
        .glassPanel()
    }
}
