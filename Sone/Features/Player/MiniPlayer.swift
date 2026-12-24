import SwiftUI

/// Floating player above the tab bar, the same one on all tabs. Appears with the first track.
struct MiniPlayer: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Gets its frame on the screen, from which the full-screen player grows.
    let onPlace: (CGRect) -> Void

    private static let padding: CGFloat = 8
    private static let coverSide: CGFloat = 44

    /// Where the cover lies in the bar with this frame.
    static func coverFrame(in frame: CGRect) -> CGRect {
        CGRect(x: frame.minX + padding, y: frame.minY + padding, width: coverSide, height: coverSide)
    }

    var body: some View {
        ZStack {
            if let track = audio.currentTrack {
                MiniPlayerBar(track: track, padding: Self.padding, coverSide: Self.coverSide)
                    .onGeometryChange(for: CGRect.self) { geometry in
                        geometry.frame(in: .global)
                    } action: { frame in
                        onPlace(frame)
                    }
                    .transition(entrance)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(Motion.smooth, value: audio.currentTrack == nil)
    }

    private var entrance: AnyTransition {
        if reduceMotion { return .opacity }
        return .move(edge: .bottom).combined(with: .opacity)
    }
}

/// A tap or a swipe up opens the player, a swipe to the side changes the track.
private struct MiniPlayerBar: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter

    /// How far the finger has pulled the title. Springs back by itself, also when the system cancels
    /// the gesture.
    @GestureState private var pull: CGFloat = 0
    @State private var swipeCount = 0

    private let track: Track
    private let padding: CGFloat
    private let coverSide: CGFloat

    private static let swipeDistance: CGFloat = 80

    init(track: Track, padding: CGFloat, coverSide: CGFloat) {
        self.track = track
        self.padding = padding
        self.coverSide = coverSide
    }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: open) {
                TrackSlide(track: track) { title($0 ?? track) }
                    .offset(x: pull)
                    .animation(pull == 0 ? Motion.smooth : nil, value: pull)
                    .clipped()
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityHint(localization[.openPlayer])

            PlayPauseButton()
            SkipButton(direction: .forward, iconSize: 17)
        }
        .padding(padding)
        .overlay(alignment: .bottom) { progressLine }
        .glassPanel()
        .highPriorityGesture(swipe)
        .sensoryFeedback(.impact(weight: .light), trigger: swipeCount)
    }

    private func title(_ track: Track) -> some View {
        HStack(spacing: Metrics.gap) {
            CoverView(track: track, cornerRadius: 12)
                .frame(width: coverSide, height: coverSide)
            VStack(alignment: .leading, spacing: 1) {
                Text(localization.title(of: track))
                    .font(.subheadline.weight(.semibold))
                Text(subtitle(of: track))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
    }


    private var progressLine: some View {
        TimelineView(.animation(minimumInterval: 0.5, paused: !audio.isPlaying)) { _ in
            let fraction = audio.duration > 0 ? min(1, audio.currentTime / audio.duration) : 0
            Capsule()
                .fill(.tint)
                .frame(height: 2)
                .scaleEffect(x: fraction, anchor: .leading)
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

    /// At the end of the queue the title follows the finger only a little.
    private func resisted(_ width: CGFloat) -> CGFloat {
        let isPossible = width < 0 ? audio.canSkipForward : audio.canSkipToPrevious
        return isPossible ? width : width * 0.2
    }

    private func open() {
        router.isPlayerPresented = true
    }
}
