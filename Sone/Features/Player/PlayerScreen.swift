import SwiftUI

/// Full-screen player, moved by `PlayerLayer`. The controls fill the first page, lyrics, technical details and the
/// artist follow below.
struct PlayerScreen: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var sound: SoundStore
    @Environment(\.colorScheme) private var colorScheme

    /// Space at the edges of the display that the system needs.
    let insets: EdgeInsets

    @State private var isEqualizerPresented = false
    @State private var isLyricsPresented = false
    @State private var isQueuePresented = false
    @State private var isSpeedPresented = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var coverFocus = false
    @State private var page: URL?
    @StateObject private var lyrics = LyricsModel()
    @Environment(\.visualsPaused) private var visualsPaused
    @State private var detailsReady = false

    static let pausedScale: CGFloat = 0.9
    private static let titleChange: TimeInterval = 0.16

    var body: some View {
        PlayerFrame(insets: insets, coverFocus: coverFocus) {
            playerHeader
        } content: { floats, usesScrollHeader in
            GeometryReader { geometry in
                if design == .silk && !coverFocus && geometry.size.width > geometry.size.height + 80 {
                    SilkLandscape(model: lyrics, size: geometry.size, insets: insets,
                                  queue: { isQueuePresented = true })
                } else if geometry.size.width > geometry.size.height + 80 || coverFocus {
                    PlayerFocus(model: lyrics, size: geometry.size, bottom: insets.bottom, coverOnly: coverFocus,
                                artwork: { cover(side: $0) }, services: { services })
                } else {
                    ScrollView {
                        VStack(spacing: design == .blockworld || design.isStudio ? 16 : 22) {
                            let header = usesScrollHeader ? insets.top + PlayerHeader.barHeight : 0
                            let side = PlayerSpacing.coverSide(width: geometry.size.width, height: geometry.size.height - header - insets.bottom, design: design)
                            let extra = PlayerSpacing.extra(height: geometry.size.height - insets.bottom,
                                                            header: floats ? 0 : header, cover: side, design: design)
                            let titleY = floats ? PlayerSpacing.neonTitle(height: geometry.size.height) : nil
                            if design == .silk {
                                SilkPlayer(size: geometry.size, available: geometry.size.height - header - insets.bottom)
                                titles
                                transport
                                services
                            } else {
                                cover(side: side, titleY: titleY)
                                    .padding(.bottom, titleY.map { $0 - side - 16 } ?? 0)
                                titles.padding(.top, floats ? 0 : extra * 0.6)
                                SeekBar().padding(.top, floats ? 12 + extra * 0.6 : 0)
                                transport.padding(.top, extra * 0.4)
                                services
                            }
                            if detailsReady {
                                if audio.currentTrack != nil {
                                    LyricsCard(content: lyrics.content, textID: lyrics.textID, shareTitle: shareText) {
                                        isLyricsPresented = true
                                    }
                                    .padding(.top, 24)
                                }
                                EngineStatusView().padding(Metrics.margin).glassPanel()
                                if let name = audio.currentTrack?.artist.flatMap(Credits.primary) { AboutArtistCard(name: name) }
                            }
                        }
                        .frame(width: design.isStudio ? max(0, min(560, geometry.size.width) - 2 * PlayerSpacing.sideMargin) : nil)
                        .padding(.horizontal, PlayerSpacing.sideMargin)
                        .padding(.top, floats ? -(insets.top + PlayerHeader.barHeight) : 8)
                        .padding(.bottom, 24 + insets.bottom)
                        .frame(maxWidth: 560)
                        .frame(maxWidth: .infinity)
                        .background { FeedMomentum() }
                    }
                    .scrollIndicators(.hidden)
                    .modifier(PlayerScrollEdge(enabled: usesScrollHeader, top: insets.top, header: playerHeader))
                }
            }
        }
        .tint(theme.accent(for: colorScheme))
        // Mount the lower cards after the first opening. Keep their state during interrupted dismissals.
        .onChange(of: visualsPaused, initial: true) { _, paused in
            if !paused { detailsReady = true }
        }
        .onChange(of: router.isPlayerPresented) { _, isPresented in
            guard !isPresented else { return }
            // Focus is discarded with the sheet after the closing animation.
            isEqualizerPresented = false
            isLyricsPresented = false
            isQueuePresented = false
            isSpeedPresented = false
        }
        .task(id: detailsReady ? LyricsModel.Request(track: audio.currentTrack?.id, attempt: lyrics.attempt) : nil) {
            guard detailsReady else { return }
            lyrics.clear()
            await audio.waitForSkips()
            if !Task.isCancelled { await lyrics.load(for: audio.currentTrack) }
        }
        .task(id: audio.currentTrack?.id) {
            page = nil
            await audio.waitForSkips()
            guard !Task.isCancelled, let track = audio.currentTrack else { return }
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
        .sheet(isPresented: $isSpeedPresented) {
            SpeedSheet()
                .tint(theme.accent(for: colorScheme))
        }
        .sheet(isPresented: $isQueuePresented) {
            QueueSheet()
                .tint(theme.accent(for: colorScheme))
        }
    }

    private var playerHeader: some View {
        PlayerHeader(
            title: localization[audio.currentTrack == nil ? .nothingPlaying : .nowPlaying],
            radioTitle: radioTitle,
            onRadioTap: radioArtist.map { link in { router.open(.artist(link)) } }
        )
        .overlay(alignment: .leading) {
            RoundGlassButton(symbolName: coverFocus ? "arrow.down.right.and.arrow.up.left" : "rectangle.stack",
                             title: localization[coverFocus ? .done : .coverFocus]) {
                withAnimation(reduced ? nil : Motion.snappy) { coverFocus.toggle() }
            }
            .padding(.leading, Metrics.margin)
        }
    }

    private func cover(side: CGFloat, titleY: CGFloat? = nil) -> some View {
        InteractiveCover(side: side, peeks: coverFocus) { track in
            if design.isStudio {
                PlayerArtwork(track: track, design: design, side: side, titleY: titleY, headerHeight: insets.top + PlayerHeader.barHeight)
            } else if design == .blockworld {
                CoverView(track: track, cornerRadius: 0, showsProgress: true)
                    .modifier(BlockJukebox(side: side))
            } else {
                CoverView(track: track, cornerRadius: Metrics.panelRadius, showsProgress: true)
            }
        }
        .frame(width: side, height: side)
        .shadow(color: Self.coverShadow(isDark: colorScheme == .dark), radius: design == .neon ? 0 : 18, y: design == .neon ? 0 : 10)
        .scaleEffect(audio.isActive || design.isStudio ? 1 : Self.pausedScale)
        .animation(reduced ? nil : Motion.smooth, value: audio.isActive)
    }

    /// The dark theme separates by lighter edges, a heavy shadow would only make the colors around the cover dirty.
    static func coverShadow(isDark: Bool) -> Color {
        .black.opacity(isDark ? 0.2 : 0.18)
    }

    private var titles: some View {
        HStack(spacing: 0) {
            // The titles change where they stand. The buttons beside them begin where the text is cut off.
            TrackTurn(track: audio.currentTrack, style: .text(duration: Self.titleChange)) { track in
                VStack(alignment: .leading, spacing: 4) {
                    let text = track.map { localization.title(of: $0) } ?? localization[.nothingPlaying]
                    if design == .blockworld && text.count <= 14 {
                        BlockTitle(text: text, size: 20)
                    } else {
                        MarqueeText(text).font(.title2.weight(.bold))
                    }
                    artistName(of: track)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
            if let track = audio.currentTrack {
                DislikeButton(track: track, skips: true)
                LikeButton(trackID: track.id, isLiked: library.data.favorites.contains(track.id), iconSize: 21)
            }
        }
    }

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

    @ViewBuilder
    private var transport: some View {
        if design == .blockworld {
            HStack(spacing: 0) {
                ShuffleButton(iconSize: 22).frame(width: 48, height: 48)
                    .background { BlockSlot() }
                Spacer(minLength: 0)
                SkipButton(direction: .back, iconSize: 24, targetSize: 48)
                    .background { BlockSlot() }
                Spacer(minLength: 0)
                PlayPauseButton(iconSize: 28, targetSize: 64)
                    .foregroundStyle(theme.onAccent(for: colorScheme))
                    .background { BlockSlot(selected: true) }
                Spacer(minLength: 0)
                SkipButton(direction: .forward, iconSize: 24, targetSize: 48)
                    .background { BlockSlot() }
                Spacer(minLength: 0)
                RepeatButton(iconSize: 22).frame(width: 48, height: 48)
                    .background { BlockSlot() }
            }
        } else {
            PlayerTransport()
        }
    }

    private var services: some View {
        HStack(spacing: 6) {
            OutputPill(borderless: design != .silk)
            Spacer(minLength: 0)
            GlassGroup(spacing: 8) {
                HStack(spacing: 8) {
                    effects
                    RoundGlassButton(symbolName: "list.bullet", title: localization[.queue]) { isQueuePresented = true }
                }
            }
            .fixedSize()
        }
    }

    @ViewBuilder private var effects: some View {
        RoundGlassButton(symbolName: "speedometer", title: localization[.speed]) { isSpeedPresented = true }
            .foregroundStyle(audio.speed.rate != 1 ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .accessibilityValue(localization.speed(audio.speed.rate))
        RoundGlassButton(symbolName: "slider.vertical.3", title: localization[.equalizer]) {
            isEqualizerPresented = true
        }
        .foregroundStyle(sound.equalizer.isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
        RoundShareButton(url: page, text: shareText, title: localization[.share])
            .disabled(audio.currentTrack == nil)
    }

    private var radioTitle: String? {
        guard let source = audio.radioSource else { return nil }
        switch source {
        case .track(_, let title, _): return String(format: localization[.trackRadioTitle], title)
        case .artist(let name, _): return String(format: localization[.artistRadioTitle], name)
        }
    }

    private var radioArtist: ArtistLink? {
        guard let source = audio.radioSource else { return nil }
        switch source {
        case .track(_, _, let artist): return artist.flatMap(Credits.primary).map { ArtistLink(name: $0) }
        case .artist(let name, let deezerID): return ArtistLink(name: name, deezerID: deezerID)
        }
    }

    private var shareText: String {
        guard let track = audio.currentTrack else { return "" }
        return "\(localization.title(of: track)) – \(localization.artist(of: track))"
    }

}
