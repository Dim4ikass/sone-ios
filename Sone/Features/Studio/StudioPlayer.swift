import SwiftUI

struct StudioLayout {
    let landscape: Bool
    let cover: CGFloat
    let coverViewport: CGFloat
    var focusedSide: CGFloat { min(cover, coverViewport * 0.76) }
    let above: CGFloat
    let below: CGFloat
    // Reserve room for output, tools, share and queue, including both horizontal margins.
    static let controlsWidth = CGFloat(StudioSheet.tools(live: false).count + 3) * Metrics.touchTarget + 22

    init(width: CGFloat, height: CGFloat, top: CGFloat, bottom: CGFloat) {
        let available = max(0, height - top - bottom)
        let split = Studio.margin + 12 + Self.controlsWidth
        landscape = width > height && width >= split + 144
        if landscape {
            cover = min(width * 0.42, width - split, max(144, available - 64))
            above = 6
            below = 6
        } else {
            // Header, title, seek bar, transport, services and the first 52 pt of lyrics.
            let controls: CGFloat = 376
            cover = max(1, min(width - 48, 512, max(144, available - controls)))
            let slack = min(32, max(0, available - cover - controls))
            above = slack * 0.25
            below = slack - above
        }
        coverViewport = landscape ? cover : min(width, cover * 1.5)
    }
}

enum StudioSheet: Identifiable {
    case menu, queue, speed, equalizer, timer, lyrics
    var id: Self { self }
}

struct StudioPlayer: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var lift: PlayerLift
    @EnvironmentObject private var car: CarModeController
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.visualsPaused) private var paused
    @State private var sheet: StudioSheet?
    @State private var next: StudioSheet?
    @StateObject private var lyrics = LyricsModel()
    @State private var compact = false
    @State private var coverFocus = false
    let insets: EdgeInsets

    var body: some View {
        GeometryReader { proxy in
            let layout = StudioLayout(width: proxy.size.width - insets.leading - insets.trailing,
                                      height: proxy.size.height, top: insets.top, bottom: insets.bottom)
            StudioScroll(placement: .player, compactPlayer: compact) {
                header.modifier(LiftControls()).padding(.top, insets.top)
            } content: {
                VStack(spacing: 0) {
                    if layout.landscape {
                        HStack(spacing: 12) {
                            cover(layout)
                            controls(landscape: true)
                        }
                        .padding(.leading, Studio.margin)
                        .padding(.top, layout.above)
                        .padding(.bottom, layout.below)
                    } else {
                        let height = proxy.size.height - insets.top - PlayerHeader.barHeight - layout.cover - layout.above
                        let first = radio.station == nil ? PlayerSpacing.firstSection(height, bottom: insets.bottom, after: 16) : 0
                        let below = max(layout.below, first - PlayerSpacing.controlHeight)
                        cover(layout)
                            .padding(.top, layout.above)
                            .padding(.bottom, below)
                        controls(landscape: false)
                            .frame(minHeight: max(0, first - below))
                    }
                    if radio.station == nil, let track = audio.currentTrack {
                        StudioDetails(track: track, sheet: $sheet, lyrics: lyrics, ready: lift.entered)
                            .modifier(DetailPosition(compact: $compact, top: insets.top))
                            .padding(.horizontal, 16)
                            .padding(.top, layout.landscape ? 4 : 16)
                    }
                }
                .padding(.top, insets.top + PlayerHeader.barHeight)
                .padding(.bottom, insets.bottom + 16)
            }
            .padding(.leading, insets.leading)
            .padding(.trailing, insets.trailing)
            .coordinateSpace(.named(DetailPosition.space))
            .environment(\.visualsPaused, paused || sheet != nil)
            .environment(\.playbackCovered, car.isPresented || router.quickAdd != nil || sheet != nil)
        }
        .task(id: lyricRequest) {
            guard let request = lyricRequest, let track = audio.currentTrack, request.track == track.id else { return }
            lyrics.clear()
            await audio.waitForSkips()
            guard !Task.isCancelled, request == lyricRequest else { return }
            await lyrics.load(for: track)
        }
        .onChange(of: sheet != nil || next != nil, initial: true) { _, shown in
            router.playerPanelPresented = shown
        }
        .onDisappear { router.playerPanelPresented = false }
        .modifier(PlayerArtworkPreview())
        .sheet(item: $sheet, onDismiss: resumeMenu) { destination in
            Group {
                switch destination {
                case .menu: menu
                case .queue: StudioQueue()
                case .speed: StudioPlaybackPanel(speed: true)
                case .timer: StudioPlaybackPanel(speed: false)
                case .equalizer: NavigationStack { EqualizerScreen(isSheet: true) }
                case .lyrics: LyricsScreen(model: lyrics)
                }
            }
            .tint(Studio.green)
        }
        .onChange(of: router.isPlayerPresented) { _, open in if !open { resetPresentation() } }
        .onChange(of: radio.station?.id) { _, _ in resetPresentation() }
        .onChange(of: audio.currentTrack == nil && radio.station == nil) { _, empty in
            if empty { resetPresentation() }
        }
    }

    private func resetPresentation() {
        next = nil
        sheet = nil
        coverFocus = false
    }

    private func close() { lift.move(open: false, router: router, reduced: reduced) }

    /// The one request serves portrait, landscape and the expanded reader across rotations.
    private var lyricRequest: LyricsModel.Request? {
        guard lift.entered, radio.station == nil, let track = audio.currentTrack else { return nil }
        return LyricsModel.Request(track: track.id, attempt: lyrics.attempt)
    }

    private var header: some View {
        HStack(spacing: 6) {
            StudioButton(symbol: "chevron.down", title: .closePlayer, action: close)
                .background(Studio.surface, in: Circle())
            if compact && radio.station == nil {
                ReadingControls().frame(maxWidth: .infinity)
            } else if radio.station == nil, let link = PlayerHeader.radioArtist(audio.radioSource) {
                Button { router.open(.artist(link)) } label: {
                    contextLabel.frame(minHeight: Metrics.touchTarget).contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityHint(localization[.goToArtist])
                .scrollingTitle()
            } else {
                contextLabel.scrollingTitle()
            }
            StudioButton(symbol: "ellipsis", title: .more) { sheet = .menu }
                .background(Studio.surface, in: Circle())
        }
        .frame(minHeight: PlayerHeader.barHeight)
        .padding(.horizontal, 14)
    }

    private var contextLabel: some View {
        Text(context)
            .font(.caption.weight(.bold)).lineLimit(1)
            .modifier(PlayerTitle())
            .frame(maxWidth: .infinity)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var menu: some View {
        if let station = radio.station {
            StudioStationPanel(station: station, playerActions: present, drive: drive)
        } else if let track = audio.currentTrack {
            StudioTrackPanel(track: track, playerActions: present, drive: drive, coverFocus: $coverFocus)
        }
    }

    private func drive() {
        sheet = nil
        close()
        car.open()
    }

    private func present(_ item: StudioSheet) {
        next = item
        sheet = nil
    }

    private func resumeMenu() {
        if router.isPlayerPresented, let next, next != .lyrics || audio.currentTrack != nil { sheet = next }
        next = nil
    }

    private var context: String {
        if radio.station != nil { return localization[.radio] }
        if let source = audio.radioSource {
            switch source {
            case .track(_, let title, _): return String(format: localization[.trackRadioTitle], title)
            case .artist(let name, _): return String(format: localization[.artistRadioTitle], name)
            }
        }
        if let id = audio.currentTrack?.playlistID, let list = library.playlist(id) { return list.title }
        return localization[.nowPlaying]
    }

    @ViewBuilder private func cover(_ layout: StudioLayout) -> some View {
        let side = layout.cover
        if let station = radio.station {
            StationLogo(station: station, cornerRadius: 4, size: .full).frame(width: side, height: side)
        } else if coverFocus {
            StudioFocusedArtwork(layout: layout)
        } else if let track = audio.currentTrack {
            StudioSwipe(track: track) { visible in
                StudioCover(track: visible, size: .full)
                    .frame(width: side, height: side)
            }
            .frame(width: side, height: side)
            .modifier(ArtworkEndpoint())
            .modifier(CoverAdjustment())
            .modifier(OpenArtwork())
        }
    }

    private func controls(landscape: Bool) -> some View {
        VStack(spacing: 0) {
            StudioTrackTitle()
                .padding(.leading, landscape ? Studio.margin : 24)
                .padding(.trailing, 16)
            if radio.station == nil {
                if landscape, let track = audio.currentTrack {
                    StudioLyricLine(lyrics.content(for: track.id)) { sheet = .lyrics }
                        .id(lyrics.textID)
                        .environment(\.visualsPaused, paused || compact || sheet != nil)
                        .padding(.horizontal, Studio.margin)
                }
                StudioProgress(compact: false).padding(.horizontal, landscape ? 20 : 25)
                    .padding(.top, landscape ? 0 : 26)
                if !landscape { Spacer(minLength: 0) }
            }
            HStack(spacing: 0) {
                if radio.station == nil {
                    ShuffleButton(iconSize: 20)
                    Spacer(minLength: 0)
                    SkipButton(direction: .back, iconSize: 29)
                    Spacer(minLength: 0)
                }
                StudioPlay(large: true)
                if radio.station == nil {
                    Spacer(minLength: 0)
                    SkipButton(direction: .forward, iconSize: 29)
                    Spacer(minLength: 0)
                    RepeatButton(iconSize: 20)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, landscape ? 4 : 16)
            HStack(spacing: 0) {
                StudioOutput(ready: lift.entered)
                Spacer(minLength: 0)
                StudioPlayerTools(live: radio.station != nil) { sheet = $0 }
                Spacer(minLength: 0)
                if radio.station == nil, let track = audio.currentTrack {
                    StudioShare(track: track, ready: lift.entered)
                    StudioButton(symbol: "list.bullet", title: .queue) { sheet = .queue }
                } else if radio.station != nil {
                    StudioButton(symbol: "list.bullet", title: .radioStations) { router.open(.category(.radio)) }
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 10)
            .frame(minHeight: landscape ? 44 : 48)
            .padding(.top, landscape ? 4 : 16)
        }
        .modifier(LiftControls())
    }
}
