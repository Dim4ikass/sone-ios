import SwiftUI

/// Floating player above the tab bar, the same one on all tabs. Appears with the first track or station.
struct MiniPlayer: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var sync: SyncService
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Another layer lies over it, so nothing in it has to move.
    var isCovered = false

    private static let padding: CGFloat = 8
    private static let coverSide: CGFloat = 44
    static var coverRadius: CGFloat {
        ActiveDesign.shared.style == .aero ? 6 : Metrics.innerRadius(of: Metrics.panelRadius, padding: padding)
    }

    var body: some View {
        ZStack {
            if let resume = sync.resume, Self.canOffer(audio: audio.state, radio: radio.state) {
                ResumeOffer(resume: resume, padding: Self.padding, coverSide: Self.coverSide)
                    .transition(.opacity)
            } else if let station = radio.station {
                RadioMiniBar(station: station, padding: Self.padding, coverSide: Self.coverSide, isCovered: isCovered)
                    .transition(entrance)
            } else if let track = audio.currentTrack {
                MiniPlayerBar(track: track, padding: Self.padding, coverSide: Self.coverSide, isCovered: isCovered)
                    .transition(entrance)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(Motion.smooth, value: audio.currentTrack == nil)
        .animation(Motion.smooth, value: radio.station == nil)
        .animation(Motion.smooth, value: sync.resume == nil)
    }

    static func canOffer(audio: PlaybackState, radio: LiveRadioPlayer.State) -> Bool {
        (audio == .idle || audio == .paused) && (radio == .idle || radio == .paused)
    }

    private var entrance: AnyTransition {
        if reduceMotion { return .opacity }
        return .move(edge: .bottom).combined(with: .opacity)
    }
}

/// A tap or a swipe up opens the player, a swipe to the side changes the track.
private struct MiniPlayerBar: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @Environment(\.visualsPaused) private var visualsPaused
    @Environment(\.scenePhase) private var scenePhase

    /// How far the finger has gone to the side. Goes back by itself, also when the system cancels the gesture.
    @State private var pull: CGFloat = 0
    @State private var swipeCount = 0

    private let track: Track
    private let padding: CGFloat
    private let coverSide: CGFloat
    private let isCovered: Bool

    private static let swipeDistance: CGFloat = 80
    /// Three buttons have to leave enough room for the title.
    private static let buttonWidth: CGFloat = 40
    private static let titleChange: TimeInterval = 0.14

    init(track: Track, padding: CGFloat, coverSide: CGFloat, isCovered: Bool) {
        self.track = track
        self.padding = padding
        self.coverSide = coverSide
        self.isCovered = isCovered
    }

    var body: some View {
        Group {
            if design == .aero {
                row.padding(.horizontal, 6)
                    .frame(minHeight: coverSide + 2 * padding)
                    .background { AeroChrome(shape: RoundedRectangle(cornerRadius: 13, style: .continuous)) }
            } else {
                row.padding(padding)
                    .overlay(alignment: .bottom) { progressLine }
                    .bottomBarPanel()
                    .background {
                        if design == .neon || design == .milk {
                            MilkCoverGradient().clipShape(RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous))
                        }
                    }
            }
        }
        .gesture(DirectionalPan(axis: .horizontal, onChange: { pull = resisted($0.translation.x) }, onEnd: swipe))
        .modifier(MiniLift())
        .sensoryFeedback(.impact(weight: .light), trigger: swipeCount)
    }

    private var row: some View {
        HStack(spacing: 0) {
            Button(action: open) {
                HStack(spacing: design == .aero ? 6 : Metrics.gap) {
                    // The slot of the cover never moves and is never empty.
                    TrackTurn(track: track, style: .thumbnail) { track in
                        CoverView(track: track, cornerRadius: MiniPlayer.coverRadius, size: .row)
                    }
                    .frame(width: coverSide, height: coverSide)
                    TrackTurn(track: track, style: .text(duration: Self.titleChange)) { title($0 ?? track) }
                        .animation(pull == 0 ? Motion.snappy : nil) { $0.opacity(titleOpacity) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // The text ends at the buttons.
                        .clipped()
                }
                .padding(design == .aero ? 4 : 0)
                .background {
                    if design == .aero {
                        AeroChrome(shape: RoundedRectangle(cornerRadius: 9, style: .continuous), selected: true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHint(localization[.openPlayer])

            Group {
                if design == .aero {
                    aeroTransport
                } else {
                    HStack(spacing: 0) {
                        SkipButton(direction: .back, iconSize: 16, targetWidth: Self.buttonWidth)
                        PlayPauseButton()
                        SkipButton(direction: .forward, iconSize: 16, targetWidth: Self.buttonWidth)
                    }
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.leading, design == .aero ? 4 : 8)
            .zIndex(1)
        }
    }

    private var aeroTransport: some View {
        HStack(spacing: 0) {
            SkipButton(direction: .back, iconSize: 14)
                .background { AeroChrome(shape: Circle()).frame(width: 30, height: 30) }
            PlayPauseButton(iconSize: 17)
                .background { AeroChrome(shape: Circle()).frame(width: 38, height: 38) }
            SkipButton(direction: .forward, iconSize: 14)
                .background { AeroChrome(shape: Circle()).frame(width: 30, height: 30) }
        }
        .foregroundStyle(RGB(0x143464).color)
        .padding(.top, 9)
        .overlay(alignment: .top) { progressLine }
    }

    private func title(_ track: Track) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            MarqueeText(localization.title(of: track), isRunning: isSeen)
                .font(.subheadline.weight(.semibold))
            MarqueeText(subtitle(of: track), isRunning: isSeen)
                .font(.caption.weight(.medium))
                // Maintain contrast over a colorful cover.
                .foregroundStyle(design == .aero ? RGB(0xDBF5FF).color : Color.primary.opacity(0.72))
        }
        .foregroundStyle(design == .aero ? Color.white : Color.primary)
    }

    /// The title makes room for the next one while the finger goes to the side. It stays in its place.
    private var titleOpacity: Double {
        1 - 0.7 * min(1, Double(abs(pull)) / Double(Self.swipeDistance))
    }

    private var isSeen: Bool { !isCovered && !router.isPlayerPresented && !visualsPaused && scenePhase == .active }

    private var progressLine: some View {
        TimelineView(.animation(minimumInterval: 0.5, paused: !audio.isPlaying || !isSeen)) { _ in
            let fraction = audio.duration > 0 ? min(1, audio.currentTime / audio.duration) : 0
            if design == .aero {
                GeometryReader { proxy in
                    let position = max(0, fraction)
                    Capsule().fill(RGB(0x637FA3).color)
                        .overlay {
                            Capsule().fill(RGB(0x61C336).color).scaleEffect(x: position, anchor: .leading)
                        }
                        .overlay(alignment: .leading) {
                            AeroChrome(shape: Capsule()).frame(width: 14, height: 8)
                                .offset(x: (proxy.size.width - 14) * CGFloat(position))
                        }
                }
                .frame(height: 5)
                .padding(.top, 2)
            } else if design == .blockworld {
                BlockMeter(fraction: fraction, compact: true)
            } else {
                Capsule()
                    .fill(.tint)
                    .frame(height: 2)
                    .scaleEffect(x: fraction, anchor: .leading)
            }
        }
        .padding(.horizontal, design == .aero ? 8 : Metrics.panelRadius)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func subtitle(of track: Track) -> String {
        if track.id == self.track.id, case .failed(let error) = audio.state {
            return localization[error.messageKey]
        }
        return localization.artist(of: track)
    }

    // MARK: - Gestures

    private func swipe(_ value: PanValue?) {
        pull = 0
        guard let value else { return }
        let distance = Motion.projected(value.translation.x, velocity: value.velocity.x)
        if distance < -Self.swipeDistance, audio.canSkipForward {
            swipeCount += 1
            audio.skipForward()
        } else if distance > Self.swipeDistance, audio.canSkipToPrevious {
            swipeCount += 1
            audio.skipToPrevious()
        }
    }

    /// At the end of the queue the title gives way only a little.
    private func resisted(_ width: CGFloat) -> CGFloat {
        let isPossible = width < 0 ? audio.canSkipForward : audio.canSkipToPrevious
        return isPossible ? width : width * 0.2
    }

    private func open() {
        router.isPlayerPresented = true
    }
}

/// Keep an upward swipe interactive, including cancelled lifts and live radio.
struct MiniLift: ViewModifier {
    @EnvironmentObject private var lift: PlayerLift
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduced

    func body(content: Content) -> some View {
        content.gesture(DirectionalPan(
            axis: .vertical,
            canBegin: { value, _ in value.velocity.y < -abs(value.velocity.x) * 1.2 },
            onChange: { lift.pull($0, fromMini: true) },
            onEnd: { lift.release($0, fromMini: true, router: router, reduced: reduced) }
        ))
        .onDisappear {
            // A station can stop or a track can disappear while the gesture is still active.
            if !router.isPlayerPresented { lift.release(nil, fromMini: true, router: router, reduced: reduced) }
        }
    }
}
