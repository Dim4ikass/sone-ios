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

    var body: some View {
        Button {
            switch direction {
            case .back: audio.skipBack()
            case .forward: audio.skipForward()
            }
        } label: {
            Image(systemName: direction == .back ? "backward.fill" : "forward.fill")
                .font(.system(size: iconSize, weight: .semibold))
                .frame(width: targetSize, height: targetSize)
                .contentShape(Circle())
        }
        .buttonStyle(.pressable)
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
