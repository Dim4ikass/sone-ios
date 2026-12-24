import SwiftUI

/// Full-screen player, moved by `PlayerLayer`. The controls fill the first page, lyrics, technical details and the
/// artist follow below.
struct PlayerScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var sound: SoundStore
    @EnvironmentObject private var sleepTimer: SleepTimer
    @Environment(\.colorScheme) private var colorScheme

    /// Space at the edges of the display that the system needs.
    let insets: EdgeInsets
    /// While the player moves, `PlayerLayer` draws the cover.
    let isCoverHidden: Bool
    let onCoverPlace: (CGRect) -> Void

    @State private var isEqualizerPresented = false
    @State private var isLyricsPresented = false
    @State private var isQueuePresented = false
    /// The page of the track on its site.
    @State private var page: URL?
    @StateObject private var lyrics = LyricsModel()

    private struct LyricsRequest: Equatable {
        let track: Track.ID?
        let attempt: Int
    }

    /// Name of the coordinate space of the whole player.
    static let space = "player"
    /// Size of the cover while nothing plays.
    static let pausedScale: CGFloat = 0.9
    private static let sideMargin: CGFloat = 24
    /// Height of everything on the first page except the cover, and the part of the next card that looks out
    /// from below.
    private static let controlsHeight: CGFloat = 388

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 22) {
                        cover(side: coverSide(in: geometry.size))
                        titles
                        SeekBar()
                        transport
                        services
                        if !lyrics.lines.isEmpty {
                            LyricsCard(lines: lyrics.lines, shareTitle: shareText) { isLyricsPresented = true }
                                .id(lyrics.textID)
                                .transition(.opacity)
                        }
                        statusPanel
                        if let name = audio.currentTrack?.artist.flatMap(Credits.primary) { AboutArtistCard(name: name) }
                    }
                    .padding(.horizontal, Self.sideMargin)
                    .padding(.top, 8)
                    .padding(.bottom, 24 + insets.bottom)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .animation(Motion.smooth, value: lyrics.content)
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(.top, insets.top)
        .padding(.leading, insets.leading)
        .padding(.trailing, insets.trailing)
        .tint(theme.accent(for: colorScheme))
        .onChange(of: router.isPlayerPresented) { _, isPresented in
            guard !isPresented else { return }
            isEqualizerPresented = false
            isLyricsPresented = false
            isQueuePresented = false
        }
        .task(id: LyricsRequest(track: audio.currentTrack?.id, attempt: lyrics.attempt)) {
            await lyrics.load(for: audio.currentTrack)
        }
        .task(id: audio.currentTrack?.id) {
            page = nil
            guard let track = audio.currentTrack else { return }
            let found = try? await LibraryDatabase.shared.page(of: track.id)
            if !Task.isCancelled { page = found ?? nil }
        }
        .sheet(isPresented: $isEqualizerPresented) {
            NavigationStack { EqualizerScreen(isSheet: true) }
                .tint(theme.accent(for: colorScheme))
        }
        .sheet(isPresented: $isLyricsPresented) {
            LyricsScreen(model: lyrics)
                .tint(theme.accent(for: colorScheme))
        }
        .sheet(isPresented: $isQueuePresented) {
            QueueSheet()
                .tint(theme.accent(for: colorScheme))
        }
    }

    // MARK: - Parts

    /// The player closes with a swipe down. The bar is a button as well, for everybody who cannot swipe.
    private var header: some View {
        Button { router.isPlayerPresented = false } label: {
            VStack(spacing: 10) {
                Capsule()
                    .fill(Color.primary.opacity(0.35))
                    .frame(width: 38, height: 5)
                Text(localization[audio.currentTrack == nil ? .nothingPlaying : .nowPlaying])
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(localization[.closePlayer])
    }

    /// Steps back while paused, like a record that has been put down.
    private func cover(side: CGFloat) -> some View {
        // The gap lets a cover leave the screen completely before it is taken away.
        TrackSlide(track: audio.currentTrack, gap: Self.sideMargin * 2) { track in
            CoverView(track: track, cornerRadius: Metrics.panelRadius, showsProgress: true)
                .shadow(color: Self.coverShadow(isDark: colorScheme == .dark), radius: 18, y: 10)
        }
        .frame(width: side, height: side)
        .scaleEffect(audio.isActive ? 1 : Self.pausedScale)
        .animation(Motion.smooth, value: audio.isActive)
        .opacity(isCoverHidden ? 0 : 1)
        .onGeometryChange(for: CGRect.self) { geometry in
            geometry.frame(in: .named(Self.space))
        } action: { frame in
            onCoverPlace(frame)
        }
    }

    /// The dark theme separates by lighter edges, a heavy shadow would only make the colors around the cover dirty.
    static func coverShadow(isDark: Bool, part: CGFloat = 1) -> Color {
        .black.opacity((isDark ? 0.2 : 0.18) * part)
    }

    private func coverSide(in size: CGSize) -> CGFloat {
        max(200, min(size.width - Self.sideMargin * 2, 512, size.height - insets.bottom - Self.controlsHeight))
    }

    private var titles: some View {
        HStack(spacing: 0) {
            TrackSlide(track: audio.currentTrack, gap: Self.sideMargin) { track in
                VStack(alignment: .leading, spacing: 4) {
                    MarqueeText(track.map { localization.title(of: $0) } ?? localization[.nothingPlaying])
                        .font(.title2.weight(.bold))
                    artistName(of: track)
                }
            }
            // To the left it may go up to the edge of the screen, to the right the buttons begin.
            .padding(.leading, Self.sideMargin)
            .clipped()
            .padding(.leading, -Self.sideMargin)
            if let track = audio.currentTrack {
                DislikeButton(track: track, skips: true)
                LikeButton(trackID: track.id, isLiked: library.data.favorites.contains(track.id), iconSize: 21)
            }
        }
    }

    /// Leads to the page of the artist.
    @ViewBuilder
    private func artistName(of track: Track?) -> some View {
        let label = MarqueeText(track.map { localization.artist(of: $0) } ?? " ")
            .font(.title3)
            .foregroundStyle(.secondary)
        if let name = track?.artist.flatMap(Credits.primary) {
            Button { router.open(.artist(ArtistLink(name: name))) } label: { label.contentShape(Rectangle()) }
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

    private var services: some View {
        HStack(spacing: 10) {
            OutputPill()
            Spacer(minLength: 0)
            GlassGroup(spacing: 10) {
                HStack(spacing: 10) {
                    RoundGlassButton(symbolName: "slider.vertical.3", title: localization[.equalizer]) {
                        isEqualizerPresented = true
                    }
                    .foregroundStyle(sound.equalizer.isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    RoundShareButton(url: page, text: shareText, title: localization[.share])
                        .disabled(audio.currentTrack == nil)
                    RoundGlassButton(symbolName: "list.bullet", title: localization[.queue]) { isQueuePresented = true }
                        .foregroundStyle(sleepTimer.mode != .off ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                }
            }
            .fixedSize()
        }
    }

    private var shareText: String {
        guard let track = audio.currentTrack else { return "" }
        return "\(localization.title(of: track)) – \(localization.artist(of: track))"
    }

    private var statusPanel: some View {
        EngineStatusView()
            .padding(Metrics.margin)
            .glassPanel()
    }
}
