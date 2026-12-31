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
                    .transition(Self.entrance(reduced: reduceMotion))
            } else if let track = audio.currentTrack {
                MiniPlayerBar(track: track, padding: Self.padding, coverSide: Self.coverSide, isCovered: isCovered)
                    .transition(Self.entrance(reduced: reduceMotion))
            }
        }
        .frame(maxWidth: .infinity)
        .animation(Motion.overlay(reduced: reduceMotion), value: audio.currentTrack == nil)
        .animation(Motion.overlay(reduced: reduceMotion), value: radio.station == nil)
        .animation(Motion.overlay(reduced: reduceMotion), value: sync.resume == nil)
    }

    static func canOffer(audio: PlaybackState, radio: LiveRadioPlayer.State) -> Bool {
        (audio == .idle || audio == .paused) && (radio == .idle || radio == .paused)
    }

    static func entrance(reduced: Bool) -> AnyTransition {
        if reduced { return .opacity }
        return .offset(y: 12).combined(with: .opacity)
    }
}

/// A tap or a swipe up opens the player, a swipe to the side changes the track.
private struct MiniPlayerBar: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var lift: PlayerLift
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.visualsPaused) private var visualsPaused
    @Environment(\.scenePhase) private var scenePhase

    @State private var handover: TrackHandover?

    private let track: Track
    private let padding: CGFloat
    private let coverSide: CGFloat
    private let isCovered: Bool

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
        .modifier(MiniLift())
    }

    private var row: some View {
        HStack(spacing: 0) {
            Button(action: open) {
                StudioSwipe(track: track, compact: true, onHandover: accept) { visible in
                    let shown = visible.id == handover?.track?.id ? handover : nil
                    HStack(spacing: design == .aero ? 6 : 8) {
                        TrackTurn(track: visible, handover: shown, style: .thumbnail) { track in
                            CoverView(track: track, cornerRadius: MiniPlayer.coverRadius, size: .row)
                        }
                        .frame(width: coverSide, height: coverSide)
                        .modifier(ArtworkEndpoint(mini: true))
                        TrackTurn(track: visible, handover: shown, style: .text(duration: Self.titleChange)) {
                            title($0 ?? visible)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .clipped()
                    }
                }
                .overlay(alignment: .leading) { MiniArtworkAnchor() }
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
                        SkipButton(direction: .back, iconSize: 16)
                        PlayPauseButton()
                        SkipButton(direction: .forward, iconSize: 16)
                    }
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.leading, 4)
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
        VStack(alignment: .leading, spacing: 2) {
            MarqueeText(localization.title(of: track), isRunning: isSeen)
                .font(.subheadline.weight(.semibold))
            MarqueeText(subtitle(of: track), isRunning: isSeen)
                .font(.caption.weight(.medium))
                // Maintain contrast over a colorful cover.
                .foregroundStyle(design == .aero ? RGB(0xDBF5FF).color : Color.primary.opacity(0.8))
        }
        .foregroundStyle(design == .aero ? Color.white : Color.primary)
    }

    private var isSeen: Bool { !isCovered && !router.isPlayerPresented && !visualsPaused && scenePhase == .active }

    private var progressLine: some View {
        PlaybackClock(compact: true) { sample in
            let fraction = sample.fraction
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

    /// The swipe already showed the new art. Avoid a second title and cover transition.
    private func accept(_ visible: Track) {
        handover = TrackHandover(number: (handover?.number ?? 0) + 1, track: visible)
    }

    private func open() {
        lift.move(open: true, router: router, reduced: reduced)
    }
}

/// Keep an upward swipe interactive, including cancelled lifts and live radio.
struct MiniLift: ViewModifier {
    @EnvironmentObject private var lift: PlayerLift
    @EnvironmentObject private var router: AppRouter
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced

    func body(content: Content) -> some View {
        content.gesture(DirectionalPan(
            axis: .vertical,
            canBegin: { value, _ in
                phase == .active && value.velocity.y < -abs(value.velocity.x) * 1.2 && lift.beginPull(fromMini: true)
            },
            onChange: { lift.pull($0, fromMini: true) },
            onEnd: { lift.release($0, fromMini: true, router: router, reduced: reduced) }
        ))
        .onChange(of: phase) { _, state in
            if state != .active { lift.release(nil, fromMini: true, router: router, reduced: reduced) }
        }
        .onDisappear {
            // A station can stop or a track can disappear while the gesture is still active.
            if !router.isPlayerPresented { lift.release(nil, fromMini: true, router: router, reduced: reduced) }
        }
    }
}
