import SwiftUI

/// Floating player above the tab bar, the same one on all tabs. Appears with the first track.
struct MiniPlayer: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Connects it with the full-screen player.
    let namespace: Namespace.ID

    var body: some View {
        ZStack {
            if let track = audio.currentTrack {
                MiniPlayerBar(track: track, namespace: namespace)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far the finger has pulled the title. Springs back by itself, also when the system cancels
    /// the gesture.
    @GestureState private var pull: CGFloat = 0
    /// Where the next title comes from: 1 is the right side, -1 the left one.
    @State private var side: CGFloat = 1
    @State private var swipeCount = 0

    private let track: Track
    private let namespace: Namespace.ID

    private static let swipeDistance: CGFloat = 80

    init(track: Track, namespace: Namespace.ID) {
        self.track = track
        self.namespace = namespace
    }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: open) {
                ZStack {
                    title
                        .id(track.id)
                        .transition(change)
                }
                .offset(x: pull)
                .opacity(1 - Double(min(abs(pull) / 240, 0.5)))
                .animation(pull == 0 ? Motion.smooth : nil, value: pull)
                .animation(Motion.smooth, value: track.id)
                .clipped()
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityHint(localization[.openPlayer])

            PlayPauseButton()
            SkipButton(direction: .forward, iconSize: 17)
        }
        .padding(8)
        .overlay(alignment: .bottom) { progressLine }
        .glassPanel()
        .playerTransitionSource(in: namespace)
        .highPriorityGesture(swipe)
        .sensoryFeedback(.impact(weight: .light), trigger: swipeCount)
        .onChange(of: track.id) { _, _ in side = 1 }
    }

    private var title: some View {
        HStack(spacing: Metrics.gap) {
            CoverView(track: track, cornerRadius: 12)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text(localization.title(of: track))
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
    }

    private var change: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .offset(x: 70 * side).combined(with: .opacity),
            removal: .offset(x: -70 * side).combined(with: .opacity)
        )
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

    private var subtitle: String {
        if case .failed(let error) = audio.state {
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
            .onChanged { value in
                // The title that leaves needs its direction before the track changes.
                let newSide: CGFloat = value.translation.width < 0 ? 1 : -1
                if isSideways(value.translation), side != newSide { side = newSide }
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
