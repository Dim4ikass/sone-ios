import SwiftUI

struct StudioLayout {
    let landscape: Bool
    let cover: CGFloat
    let above: CGFloat
    let below: CGFloat

    init(width: CGFloat, height: CGFloat, top: CGFloat, bottom: CGFloat) {
        let available = max(0, height - top - bottom)
        landscape = width > height
        if landscape {
            cover = min(width * 0.42, max(144, available - 64))
            above = 6
            below = 8
        } else {
            cover = max(1, min(width - 48, max(144, available - 302)))
            let slack = min(122, max(0, available - cover - 302))
            above = slack * 0.43
            below = slack - above
        }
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
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.visualsPaused) private var paused
    @State private var sheet: StudioSheet?
    @State private var next: StudioSheet?
    @StateObject private var lyrics = LyricsModel()
    @State private var compact = false
    let insets: EdgeInsets

    var body: some View {
        GeometryReader { proxy in
            let layout = StudioLayout(width: proxy.size.width - insets.leading - insets.trailing,
                                      height: proxy.size.height, top: insets.top, bottom: insets.bottom)
            StudioScroll(placement: .player) {
                header.modifier(LiftControls()).padding(.top, insets.top)
            } content: {
                VStack(spacing: 0) {
                    if layout.landscape {
                        HStack(spacing: 8) {
                            cover(layout.cover)
                            controls
                        }
                        .padding(.leading, 16)
                        .padding(.vertical, 8)
                    } else {
                        cover(layout.cover)
                            .padding(.top, layout.above)
                            .padding(.bottom, layout.below)
                        controls
                    }
                    if radio.station == nil, let track = audio.currentTrack {
                        StudioDetails(track: track, sheet: $sheet, lyrics: lyrics, ready: lift.entered)
                            .modifier(DetailPosition(compact: $compact, top: insets.top))
                            .padding(.horizontal, 16)
                            .padding(.top, 4)
                    }
                }
                .padding(.bottom, insets.bottom + 16)
            }
            .padding(.leading, insets.leading)
            .padding(.trailing, insets.trailing)
            .coordinateSpace(.named(DetailPosition.space))
            .environment(\.visualsPaused, paused || sheet != nil)
            .environment(\.playbackCovered, car.isPresented || router.quickAdd != nil || sheet != nil)
        }
        .background {
            let tones = theme.coverTones
            LinearGradient(colors: [StudioPalette.color(tones, at: 0.40), StudioPalette.color(tones, at: 0.34),
                                    StudioPalette.color(tones, at: 0.27)], startPoint: .top, endPoint: .bottom)
        }
        .onChange(of: sheet != nil || next != nil, initial: true) { _, shown in
            router.playerPanelPresented = shown
        }
        .onDisappear { router.playerPanelPresented = false }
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
        .onChange(of: router.isPlayerPresented) { _, open in if !open { next = nil; sheet = nil } }
        .onChange(of: radio.station?.id) { _, _ in next = nil; sheet = nil }
        .onChange(of: radio.station == nil && audio.currentTrack == nil, initial: true) { _, empty in
            if empty {
                sheet = nil
                lift.dismissIfEmpty(track: audio.currentTrack, live: radio.station != nil, router: router)
            }
        }
    }

    private func close() { lift.move(open: false, router: router, reduced: reduced) }

    private var header: some View {
        HStack(spacing: 6) {
            StudioButton(symbol: "chevron.down", title: .closePlayer, action: close)
                .background(Studio.surface, in: Circle())
            if compact && radio.station == nil {
                ReadingControls().frame(maxWidth: .infinity)
            } else {
                Text(context)
                    .font(.caption.weight(.bold)).lineLimit(1)
                    .modifier(PlayerTitle())
                    .scrollingTitle()
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
            }
            StudioButton(symbol: "ellipsis", title: .more) { sheet = .menu }
                .background(Studio.surface, in: Circle())
        }
        .frame(minHeight: 52)
        .padding(.horizontal, 14)
    }

    @ViewBuilder private var menu: some View {
        if let station = radio.station {
            StudioStationPanel(station: station, playerActions: present, drive: drive)
        } else if let track = audio.currentTrack {
            StudioTrackPanel(track: track, playerActions: present, drive: drive)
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
        if router.isPlayerPresented, let next { sheet = next }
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

    @ViewBuilder private func cover(_ side: CGFloat) -> some View {
        if let station = radio.station {
            StationLogo(station: station, cornerRadius: 4, size: .full).frame(width: side, height: side)
        } else if let track = audio.currentTrack {
            StudioSwipe(track: track) { visible in
                StudioCover(track: visible, size: .full)
                    .id(visible.id)
                    .frame(width: side, height: side)
            }
            .modifier(ArtworkEndpoint())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(localization[.swipeArtCover])
            .accessibilityValue(localization.title(of: track))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: audio.skipForward()
                case .decrement: audio.skipToPrevious()
                @unknown default: break
                }
            }
            .modifier(OpenArtwork())
        }
    }

    private var controls: some View {
        VStack(spacing: 0) {
            StudioTrackTitle()
                .padding(.leading, 24)
                .padding(.trailing, 16)
            if radio.station == nil {
                StudioProgress(compact: false).padding(.horizontal, 25).padding(.top, 4)
            }
            HStack(spacing: 0) {
                if radio.station == nil {
                    ShuffleButton(iconSize: 20)
                    Spacer(minLength: 0)
                    StudioButton(symbol: "backward.end.fill", title: .previousTrack) { audio.skipBack() }
                    Spacer(minLength: 0)
                }
                StudioPlay(large: true)
                if radio.station == nil {
                    Spacer(minLength: 0)
                    StudioButton(symbol: "forward.end.fill", title: .nextTrack) { audio.skipForward() }
                        .disabled(!audio.canSkipForward)
                    Spacer(minLength: 0)
                    RepeatButton(iconSize: 20)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 16)
            HStack(spacing: 0) {
                StudioOutput(ready: lift.entered)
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
            .padding(.top, 8)
        }
    }
}
