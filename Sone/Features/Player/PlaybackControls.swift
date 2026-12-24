import SwiftUI

struct PlayPauseButton: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    @State private var tapCount = 0

    private let iconSize: CGFloat
    private let targetSize: CGFloat

    init(iconSize: CGFloat = 22, targetSize: CGFloat = Metrics.touchTarget) {
        self.iconSize = iconSize
        self.targetSize = targetSize
    }

    var body: some View {
        Button {
            tapCount += 1
            audio.togglePlayPause()
        } label: {
            Image(systemName: audio.isActive ? "pause.fill" : "play.fill")
                .font(.system(size: iconSize, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                // Most of a triangle lies on its left side, so the exact middle looks too far left.
                .offset(x: audio.isActive ? 0 : Metrics.playShift(iconSize))
                .frame(width: targetSize, height: targetSize)
                .contentShape(Circle())
        }
        .buttonStyle(.pressable)
        .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
        .accessibilityLabel(localization[audio.isActive ? .pause : .play])
    }
}

struct SkipButton: View {
    enum Direction {
        case back
        case forward
    }

    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    let direction: Direction
    var iconSize: CGFloat = 20
    var targetSize: CGFloat = Metrics.touchTarget
    /// Narrower than high where space is short.
    var targetWidth: CGFloat? = nil

    @State private var tapCount = 0

    var body: some View {
        Button {
            tapCount += 1
            switch direction {
            case .back: audio.skipBack()
            case .forward: audio.skipForward()
            }
        } label: {
            Image(systemName: direction == .back ? "backward.fill" : "forward.fill")
                .font(.system(size: iconSize, weight: .semibold))
                .offset(x: iconSize * (direction == .back ? -0.03 : 0.03))
                .frame(width: targetWidth ?? targetSize, height: targetSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .disabled(!isEnabled)
        .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
        .accessibilityLabel(localization[direction == .back ? .previousTrack : .nextTrack])
    }

    private var isEnabled: Bool {
        switch direction {
        case .back: return audio.currentTrack != nil
        case .forward: return audio.canSkipForward
        }
    }
}

/// Heart that adds a track to the favorites and takes it out again.
struct LikeButton: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let trackID: Track.ID
    let isLiked: Bool
    var iconSize: CGFloat = 18

    @State private var tapCount = 0

    var body: some View {
        Button {
            tapCount += 1
            Task { await library.toggle(trackID) }
        } label: {
            Image(systemName: isLiked ? "heart.fill" : "heart")
                .font(.system(size: iconSize, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isLiked ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.pressable)
        // Saving takes a moment. Dimming the heart for that long would look like a flicker.
        .allowsHitTesting(!library.isBusy)
        .sensoryFeedback(.impact(weight: .medium), trigger: tapCount)
        .accessibilityLabel(localization[isLiked ? .unlike : .like])
    }
}

/// Off, random order, smart order.
struct ShuffleButton: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    var body: some View {
        let mode = audio.queue.shuffle

        Button {
            audio.setShuffle(mode.next)
        } label: {
            ModeIcon(symbolName: "shuffle", isOn: mode != .off, isSmart: mode == .smart)
        }
        .buttonStyle(.pressable)
        .sensoryFeedback(.selection, trigger: mode)
        .accessibilityLabel(localization[Self.titleKey(of: mode)])
    }

    private static func titleKey(of mode: ShuffleMode) -> L10nKey {
        switch mode {
        case .off: return .shuffleOff
        case .normal: return .shuffleOn
        case .smart: return .shuffleSmart
        }
    }
}

/// Off, whole queue, one track.
struct RepeatButton: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    var body: some View {
        let mode = audio.queue.repeatMode

        Button {
            audio.setRepeat(mode.next)
        } label: {
            ModeIcon(symbolName: mode == .one ? "repeat.1" : "repeat", isOn: mode != .off)
        }
        .buttonStyle(.pressable)
        .sensoryFeedback(.selection, trigger: mode)
        .accessibilityLabel(localization[Self.titleKey(of: mode)])
    }

    private static func titleKey(of mode: RepeatMode) -> L10nKey {
        switch mode {
        case .off: return .repeatOff
        case .all: return .repeatAll
        case .one: return .repeatOne
        }
    }
}

/// The dot shows the state without relying on color alone.
struct ModeIcon: View {
    let symbolName: String
    let isOn: Bool
    var isSmart = false

    var body: some View {
        Image(systemName: symbolName)
            .font(.system(size: 18, weight: .semibold))
            .contentTransition(.symbolEffect(.replace))
            .overlay(alignment: .topTrailing) {
                if isSmart {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .bold))
                        .offset(x: 9, y: -7)
                }
            }
            .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
            .overlay(alignment: .bottom) {
                Circle()
                    .frame(width: 4, height: 4)
                    .padding(.bottom, 4)
                    .opacity(isOn ? 1 : 0)
            }
            .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .contentShape(Circle())
    }
}
