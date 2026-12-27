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
    static var coverRadius: CGFloat { Metrics.innerRadius(of: Metrics.panelRadius, padding: padding) }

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
    @Environment(\.scenePhase) private var scenePhase

    /// How far the finger has gone to the side. Goes back by itself, also when the system cancels the gesture.
    @GestureState private var pull: CGFloat = 0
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
        HStack(spacing: 0) {
            Button(action: open) {
                HStack(spacing: Metrics.gap) {
                    // The slot of the cover never moves and is never empty.
                    TrackTurn(track: track, style: .thumbnail) { track in
                        CoverView(track: track, cornerRadius: MiniPlayer.coverRadius, size: .row)
                    }
                    .frame(width: coverSide, height: coverSide)
                    .playerHeroSource(isCovered: isCovered)
                    TrackTurn(track: track, style: .text(duration: Self.titleChange)) { title($0 ?? track) }
                        .animation(pull == 0 ? Motion.snappy : nil) { $0.opacity(titleOpacity) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // The text ends at the buttons.
                        .clipped()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHint(localization[.openPlayer])

            HStack(spacing: 0) {
                SkipButton(direction: .back, iconSize: 16, targetWidth: Self.buttonWidth)
                PlayPauseButton()
                SkipButton(direction: .forward, iconSize: 16, targetWidth: Self.buttonWidth)
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.leading, 8)
            .zIndex(1)
        }
        .padding(padding)
        .overlay(alignment: .bottom) { progressLine }
        .glassPanel(isDense: true)
        .background {
            if design == .neon || design == .milk {
                MilkCoverGradient().clipShape(RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous))
            }
        }
        .highPriorityGesture(swipe)
        .sensoryFeedback(.impact(weight: .light), trigger: swipeCount)
    }

    private func title(_ track: Track) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            MarqueeText(localization.title(of: track), isRunning: isSeen)
                .font(.subheadline.weight(.semibold))
            MarqueeText(subtitle(of: track), isRunning: isSeen)
                .font(.caption.weight(.medium))
                // Lighter grays disappear on glass above a colorful cover.
                .foregroundStyle(Color.primary.opacity(0.72))
        }
    }

    /// The title makes room for the next one while the finger goes to the side. It stays in its place.
    private var titleOpacity: Double {
        1 - 0.7 * min(1, Double(abs(pull)) / Double(Self.swipeDistance))
    }

    private var isSeen: Bool { !isCovered && !router.isPlayerPresented && scenePhase == .active }

    private var progressLine: some View {
        TimelineView(.animation(minimumInterval: 0.5, paused: !audio.isPlaying || !isSeen)) { _ in
            let fraction = audio.duration > 0 ? min(1, audio.currentTime / audio.duration) : 0
            if design == .blockworld {
                BlockMeter(fraction: fraction, compact: true)
            } else {
                Capsule()
                    .fill(.tint)
                    .frame(height: 2)
                    .scaleEffect(x: fraction, anchor: .leading)
            }
        }
        .padding(.horizontal, Metrics.panelRadius)
        .accessibilityHidden(true)
    }

    private func subtitle(of track: Track) -> String {
        if track.id == self.track.id, case .failed(let error) = audio.state {
            return localization[error.messageKey]
        }
        return localization.artist(of: track)
    }

    // MARK: - Gestures

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .updating($pull) { value, state, _ in
                guard isSideways(value.translation) else { return }
                state = resisted(value.translation.width)
            }
            .onEnded { value in
                guard isSideways(value.translation) else {
                    if value.translation.height < 0, value.predictedEndTranslation.height < -40 { open() }
                    return
                }
                // A short flick counts as much as a long pull.
                let distance = value.predictedEndTranslation.width
                if distance < -Self.swipeDistance, audio.canSkipForward {
                    swipeCount += 1
                    audio.skipForward()
                } else if distance > Self.swipeDistance, audio.canSkipToPrevious {
                    swipeCount += 1
                    audio.skipToPrevious()
                }
            }
    }

    private func isSideways(_ translation: CGSize) -> Bool {
        abs(translation.width) > abs(translation.height)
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
