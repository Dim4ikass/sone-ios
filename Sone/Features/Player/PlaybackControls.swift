import SwiftUI

struct PlayPauseButton: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    private let iconSize: CGFloat
    private let targetSize: CGFloat

    init(iconSize: CGFloat = 22, targetSize: CGFloat = Metrics.touchTarget) {
        self.iconSize = iconSize
        self.targetSize = targetSize
    }

    var body: some View {
        PlaybackButton {
            audio.togglePlayPause()
        } label: {
            PlaybackGlyph(active: audio.isActive, side: iconSize)
                .frame(width: targetSize, height: targetSize)
                .contentShape(Circle())
        }
        .accessibilityLabel(localization[audio.isActive ? .pause : .play])
    }
}

/// Two touching trapezoids form a play triangle. Opening the seam yields two pause bars.
struct PlaybackGlyph: View {
    @Environment(\.appDesign) private var design
    @Environment(\.accessibilityReduceMotion) private var reduced
    let active: Bool
    let side: CGFloat
    var studio = false

    var body: some View {
        Group {
            if design == .blockworld && !studio {
                let play = [0x40, 0x70, 0x7c, 0x7f, 0x7c, 0x70, 0x40]
                BlockSprite(rows: active ? Array(repeating: 0x66, count: 7) : play, columns: 7)
            } else {
                Glyph(part: active ? 1 : 0)
                    .animation(reduced ? nil : .easeInOut(duration: 0.15), value: active)
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }

    private struct Glyph: Shape {
        var part: CGFloat
        nonisolated var animatableData: CGFloat {
            get { part }
            set { part = newValue }
        }

        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            func point(_ x: CGFloat, _ y: CGFloat, to target: CGFloat, _ end: CGFloat) -> CGPoint {
                CGPoint(x: rect.minX + rect.width * (x + (target - x) * part),
                        y: rect.minY + rect.height * (y + (end - y) * part))
            }
            path.move(to: point(0.13, 0, to: 0.09, 0))
            path.addLine(to: point(0.57, 0.25, to: 0.39, 0))
            path.addLine(to: point(0.57, 0.75, to: 0.39, 1))
            path.addLine(to: point(0.13, 1, to: 0.09, 1))
            path.closeSubpath()
            path.move(to: point(0.55, 0.24, to: 0.61, 0))
            path.addLine(to: point(1, 0.5, to: 0.91, 0))
            path.addLine(to: point(1, 0.5, to: 0.91, 1))
            path.addLine(to: point(0.55, 0.76, to: 0.61, 1))
            path.closeSubpath()
            return path
        }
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

    var body: some View {
        PlaybackButton {
            switch direction {
            case .back: audio.skipBack()
            case .forward: audio.skipForward()
            }
        } label: {
            Image(systemName: direction == .back ? "backward.end.fill" : "forward.end.fill")
                .font(.system(size: iconSize, weight: .semibold))
                .frame(width: targetWidth ?? targetSize, height: targetSize)
                .contentShape(Rectangle())
        }
        .disabled(!isEnabled)
        .accessibilityLabel(localization[direction == .back ? .previousTrack : .nextTrack])
    }

    private var isEnabled: Bool {
        switch direction {
        case .back: return audio.currentTrack != nil
        case .forward: return audio.canSkipForward
        }
    }
}

/// Heart that adds a track to the favorites and takes it out again. It beats once when the track was added, also by a swipe.
struct LikeButton: View {
    @Environment(\.appDesign) private var design
    @Environment(\.libraryActions) private var library
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let trackID: Track.ID
    let isLiked: Bool
    var iconSize: CGFloat = 18

    @State private var tapCount = 0
    @State private var beatCount = 0

    private struct Mark: Equatable {
        let trackID: Track.ID
        let isLiked: Bool
    }

    var body: some View {
        Button {
            // Another change is being saved.
            guard let library, !library.isBusy else { return }
            tapCount += 1
            Task { await library.toggle(trackID) }
        } label: {
            Group {
                if design == .blockworld {
                    BlockHeart(liked: isLiked, size: iconSize)
                } else {
                    Image(systemName: isLiked ? "heart.fill" : "heart")
                        .font(.system(size: iconSize, weight: .medium))
                        .contentTransition(.opacity)
                        .foregroundStyle(isLiked ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                }
            }
                .phaseAnimator([false, true], trigger: beatCount) { heart, isBeating in
                    heart
                        .scaleEffect(isBeating && !reduceMotion ? 1.10 : 1)
                        .background {
                            Circle()
                                .fill(.tint)
                                .padding(-iconSize * 0.4)
                                .scaleEffect(isBeating && !reduceMotion ? 1 : 0.5)
                                .opacity(isBeating && !reduceMotion ? 0.18 : 0)
                        }
                } animation: { isBeating in
                    isBeating ? .spring(response: 0.14, dampingFraction: 1) : Motion.press
                }
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.pressable)
        .playbackFeedback(trigger: tapCount)
        .onChange(of: Mark(trackID: trackID, isLiked: isLiked)) { old, new in
            // In the player the next track may bring its own heart, which was not given just now.
            if new.isLiked, !old.isLiked, new.trackID == old.trackID,
               !reduceMotion, !ProcessInfo.processInfo.isLowPowerModeEnabled { beatCount += 1 }
        }
        .accessibilityLabel(localization[isLiked ? .unlike : .like])
    }
}

/// Off, random order, smart order.
struct ShuffleButton: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    var iconSize: CGFloat = 18

    var body: some View {
        let mode = audio.queue.shuffle

        Button {
            audio.setShuffle(mode.next)
        } label: {
            ModeIcon(symbolName: "shuffle", isOn: mode != .off, isSmart: mode == .smart, iconSize: iconSize)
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

    var iconSize: CGFloat = 18

    var body: some View {
        let mode = audio.queue.repeatMode

        Button {
            audio.setRepeat(mode.next)
        } label: {
            ModeIcon(symbolName: mode == .one ? "repeat.1" : "repeat", isOn: mode != .off, iconSize: iconSize)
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
    var iconSize: CGFloat = 18

    var body: some View {
        Image(systemName: symbolName)
            .font(.system(size: iconSize, weight: .semibold))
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
            .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .contentShape(Circle())
    }
}
