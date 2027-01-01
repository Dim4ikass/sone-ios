import SwiftUI

/// PlayerLayer moves the controls, lyrics and track details as one sheet.
struct PlayerScreen: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var lift: PlayerLift
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var sound: SoundStore
    @Environment(\.colorScheme) private var colorScheme

    let insets: EdgeInsets

    @State private var panel: PlayerPanel?
    @State private var nextPanel: PlayerPanel?
    @State private var addToPlaylist: Track?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.visualsPaused) private var paused
    @Environment(\.playbackCovered) private var covered
    @State private var coverFocus = false
    @State private var compact = false
    @State private var page: (id: Track.ID, url: URL)?
    @StateObject private var lyrics = LyricsModel()

    static let pausedScale: CGFloat = 0.9

    var body: some View {
        let ready = lift.entered
        PlayerFrame(insets: insets, coverFocus: coverFocus) {
            playerHeader
        } content: { floats, usesScrollHeader in
            GeometryReader { geometry in
                if design == .silk && !coverFocus && geometry.size.width > geometry.size.height + 80 {
                    SilkLandscape(model: lyrics, size: geometry.size, insets: insets,
                                  queue: { panel = .queue }, add: { addToPlaylist = $0; panel = .playlist })
                } else if geometry.size.width > geometry.size.height + 80 || coverFocus {
                    PlayerFocus(model: lyrics, size: geometry.size, bottom: insets.bottom, coverOnly: coverFocus,
                                artwork: { cover(side: $0) }, services: { services })
                } else {
                    let spacing: CGFloat = 16
                    let header = usesScrollHeader ? insets.top + PlayerHeader.barHeight : 0
                    let top = floats ? 0 : header + (design == .silk ? 0 : 8)
                    let first = PlayerSpacing.firstSection(geometry.size.height - top, bottom: insets.bottom, after: spacing)
                    ScrollView {
                        VStack(spacing: spacing) {
                            let side = PlayerSpacing.coverSide(width: geometry.size.width, height: geometry.size.height - header - insets.bottom, design: design)
                            let crop = floats ? PlayerSpacing.neonCrop(width: side, height: geometry.size.height) : nil
                            let artRoom = max(0, first - PlayerSpacing.controlHeight - spacing)
                            VStack(spacing: 0) {
                                if design == .scrapbook {
                                    ScrapbookPlayer(width: min(560, geometry.size.width), height: geometry.size.height - header - insets.bottom, artRoom: artRoom)
                                } else if design == .silk {
                                    SilkPlayer(size: geometry.size, available: geometry.size.height - header - insets.bottom)
                                        .frame(minHeight: artRoom, alignment: .top)
                                    PlayerCredits().frame(minHeight: 52).padding(.top, spacing)
                                    LiveEnvelope().frame(height: 32).padding(.top, 36)
                                } else {
                                    cover(side: side, crop: crop)
                                        .frame(minHeight: artRoom, alignment: .top)
                                    PlayerCredits().frame(minHeight: 52).padding(.top, spacing)
                                    SeekBar().padding(.top, 20)
                                }
                                Spacer(minLength: design == .scrapbook ? 0 : spacing)
                                transport.frame(minHeight: 64)
                                services.frame(minHeight: 48).padding(.top, spacing)
                            }
                            .frame(minHeight: first)
                            LazyVStack(spacing: spacing) {
                                if audio.currentTrack != nil {
                                    LyricsCard(content: lyrics.content(for: audio.currentTrack?.id), textID: lyrics.textID, shareTitle: shareText) { panel = .lyrics }
                                }
                                if ready {
                                    EngineStatusView().padding(Metrics.margin).glassPanel()
                                    if let name = audio.currentTrack?.artist.flatMap(Credits.primary) { AboutArtistCard(name: name) }
                                }
                            }
                            .modifier(DetailPosition(compact: $compact, top: insets.top))
                        }
                        .frame(width: design.isStudio ? max(0, min(560, geometry.size.width) - 2 * PlayerSpacing.sideMargin) : nil)
                        .padding(.horizontal, PlayerSpacing.sideMargin)
                        .padding(.top, top)
                        .padding(.bottom, 24 + insets.bottom)
                        .frame(maxWidth: 560)
                        .frame(maxWidth: .infinity)
                        .background { FeedMomentum() }
                    }
                    .scrollIndicators(.hidden)
                    .modifier(PlayerScrollEdge(enabled: usesScrollHeader, compact: compact, top: insets.top, header: playerHeader))
                    .coordinateSpace(.named(DetailPosition.space))
                }
            }
        }
        .tint(theme.accent(for: colorScheme))
        .environment(\.visualsPaused, paused || panel == .lyrics || panel == .equalizer)
        .environment(\.playbackCovered, covered || panel == .lyrics || panel == .equalizer)
        .onChange(of: router.isPlayerPresented) { _, isPresented in
            guard !isPresented else { return }
            panel = nil
            nextPanel = nil
        }
        .onChange(of: audio.currentTrack == nil) { _, empty in
            guard empty else { return }
            if nextPanel?.requiresTrack == true { nextPanel = nil }
            if panel?.requiresTrack == true { panel = nil }
        }
        .task(id: ready ? LyricsModel.Request(track: audio.currentTrack?.id, attempt: lyrics.attempt) : nil) {
            guard ready else { return }
            lyrics.clear()
            await audio.waitForSkips()
            if !Task.isCancelled { await lyrics.load(for: audio.currentTrack) }
        }
        .task(id: ready ? audio.currentTrack?.id : nil) {
            guard ready else { return }
            page = nil
            await audio.waitForSkips()
            guard !Task.isCancelled, let track = audio.currentTrack else { return }
            let found = try? await LibraryDatabase.shared.page(of: track.id)
            if !Task.isCancelled, track.id == audio.currentTrack?.id, let found { page = (track.id, found) }
        }
        .onChange(of: panel != nil || nextPanel != nil, initial: true) { _, shown in
            router.playerPanelPresented = shown
        }
        .onDisappear { router.playerPanelPresented = false }
        .modifier(PlayerArtworkPreview())
        .sheet(item: $panel, onDismiss: resumeMenu) { target in
            Group {
                switch target {
                case .more:
                    PlayerActions(url: page?.id == audio.currentTrack?.id ? page?.url : nil, shareText: shareText) { selected in
                        guard selected?.requiresTrack != true || audio.currentTrack != nil else { return }
                        if selected == .playlist { addToPlaylist = audio.currentTrack }
                        nextPanel = selected
                        panel = nil
                    }
                case .queue: QueueSheet()
                case .equalizer: NavigationStack { EqualizerScreen(isSheet: true) }
                case .speed: SpeedSheet()
                case .lyrics: LyricsScreen(model: lyrics)
                case .timer: SleepTimerSheet()
                case .playlist:
                    if let track = addToPlaylist { PlaylistPickerSheet(tracks: [track.id]) {} }
                }
            }
            .tint(theme.accent(for: colorScheme))
        }
    }

    private func resumeMenu() {
        if nextPanel?.requiresTrack == true && audio.currentTrack == nil { nextPanel = nil }
        if router.isPlayerPresented { panel = nextPanel }
        if nextPanel != .playlist { addToPlaylist = nil }
        nextPanel = nil
    }

    @ViewBuilder private var playerHeader: some View {
        if compact && !coverFocus { ReadingHeader(showQueue: { panel = .queue }) } else { normalHeader }
    }

    private var normalHeader: some View {
        PlayerHeader(
            title: localization[audio.currentTrack == nil ? .nothingPlaying : .nowPlaying],
            radioTitle: radioTitle, paper: design == .scrapbook, more: { panel = .more },
            onRadioTap: PlayerHeader.radioArtist(audio.radioSource).map { link in { router.open(.artist(link)) } }
        )
        .overlay(alignment: .leading) {
            RoundGlassButton(symbolName: coverFocus ? "arrow.down.right.and.arrow.up.left" : "rectangle.stack",
                             title: localization[coverFocus ? .done : .coverFocus]) {
                withAnimation(reduced ? nil : Motion.snappy) { coverFocus.toggle() }
            }
            .padding(.leading, Metrics.margin)
        }
    }

    private func cover(side: CGFloat, crop: CGFloat? = nil) -> some View {
        let inset = PlayerSpacing.artInset(side: side, design: design)
        return InteractiveCover(side: side, height: crop, peeks: coverFocus, spacing: crop == nil ? 24 : 0) { track in
            if design.isStudio {
                PlayerArtwork(track: track, design: design, side: side, crop: crop)
            } else if design == .blockworld {
                CoverView(track: track, cornerRadius: 0, showsProgress: true)
                    .modifier(BlockJukebox(side: side))
            } else {
                CoverView(track: track, cornerRadius: Metrics.panelRadius, showsProgress: true)
                    .overlay { if design == .liquidGlass { ArtworkLight(design: design) } }
            }
        }
        .frame(width: side, height: crop ?? side)
        .modifier(ArtworkEndpoint(inset: inset, cropHeight: crop))
        .shadow(color: Self.coverShadow(isDark: colorScheme == .dark), radius: design == .neon ? 0 : 18, y: design == .neon ? 0 : 10)
        .scaleEffect(audio.isActive || design.isStudio ? 1 : Self.pausedScale)
        .animation(reduced ? nil : Motion.smooth, value: audio.isActive)
    }

    /// The dark theme separates by lighter edges, a heavy shadow would only make the colors around the cover dirty.
    static func coverShadow(isDark: Bool) -> Color {
        .black.opacity(isDark ? 0.2 : 0.18)
    }

    @ViewBuilder
    private var transport: some View {
        if design == .blockworld {
            HStack(spacing: 0) {
                ShuffleButton(iconSize: 22).frame(width: 48, height: 48)
                    .modifier(PlayerIconContrast())
                Spacer(minLength: 0)
                SkipButton(direction: .back, iconSize: 29, targetSize: 48)
                    .modifier(PlayerIconContrast())
                Spacer(minLength: 0)
                PlayPauseButton(iconSize: 34, targetSize: 64)
                    .foregroundStyle(theme.onAccent(for: colorScheme))
                    .background { BlockSlot(selected: true) }
                Spacer(minLength: 0)
                SkipButton(direction: .forward, iconSize: 29, targetSize: 48)
                    .modifier(PlayerIconContrast())
                Spacer(minLength: 0)
                RepeatButton(iconSize: 22).frame(width: 48, height: 48)
                    .modifier(PlayerIconContrast())
            }
        } else if design == .scrapbook {
            PlayerTransport().modifier(LiftControls())
        } else {
            PlayerTransport()
        }
    }

    private var services: some View {
        HStack(spacing: 6) {
            OutputPill(borderless: true)
            Spacer(minLength: 0)
            GlassGroup(spacing: 8) {
                HStack(spacing: 8) {
                    effects
                    RoundGlassButton(symbolName: "list.bullet", title: localization[.queue]) { panel = .queue }
                }
            }
            .fixedSize()
        }
    }

    @ViewBuilder private var effects: some View {
        RoundGlassButton(symbolName: "speedometer", title: localization[.speed]) { panel = .speed }
            .foregroundStyle(audio.speed.rate != 1 ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .accessibilityValue(localization.speed(audio.speed.rate))
        RoundGlassButton(symbolName: "slider.vertical.3", title: localization[.equalizer]) {
            panel = .equalizer
        }
        .foregroundStyle(sound.equalizer.isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
        RoundShareButton(url: page?.id == audio.currentTrack?.id ? page?.url : nil, text: shareText, title: localization[.share])
            .disabled(audio.currentTrack == nil)
    }

    private var radioTitle: String? {
        guard let source = audio.radioSource else { return nil }
        switch source {
        case .track(_, let title, _): return String(format: localization[.trackRadioTitle], title)
        case .artist(let name, _): return String(format: localization[.artistRadioTitle], name)
        }
    }

    private var shareText: String {
        guard let track = audio.currentTrack else { return "" }
        return "\(localization.title(of: track)) – \(localization.artist(of: track))"
    }
}
