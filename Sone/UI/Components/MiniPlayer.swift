import SwiftUI

/// Floating player above the tab bar. Appears with the first track.
struct MiniPlayer: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let track = audio.currentTrack {
                bar(for: track)
                    .transition(entrance)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(Motion.standard, value: audio.currentTrack == nil)
    }

    private var entrance: AnyTransition {
        if reduceMotion { return .opacity }
        return .move(edge: .bottom).combined(with: .opacity)
    }

    private func bar(for track: Track) -> some View {
        HStack(spacing: 4) {
            Button {
                router.isPlayerPresented = true
            } label: {
                HStack(spacing: Metrics.gap) {
                    CoverView(track: track, cornerRadius: 12)
                        .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(localization.title(of: track))
                            .font(.subheadline.weight(.semibold))
                        Text(subtitle(for: track))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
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
        .padding(.horizontal, Metrics.gap)
        .padding(.bottom, 8)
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

    private func subtitle(for track: Track) -> String {
        if case .failed(let error) = audio.state {
            return localization[error.messageKey]
        }
        return localization.artist(of: track)
    }
}
