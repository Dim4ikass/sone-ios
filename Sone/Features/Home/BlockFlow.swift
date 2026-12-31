import SwiftUI

/// Start with the ranked Flow selection. Track radio then replenishes
/// the queue using the currently playing song and the usual dislike filters.
struct HomeFlow: View {
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var toasts: ToastCenter
    @EnvironmentObject private var router: AppRouter

    private var flow: [Track] { recommendations.mixes.first { $0.kind == .flow }?.tracks ?? [] }

    private static let flowID = "sone:my-flow"

    private var isCurrent: Bool {
        guard case let .track(id, _, _)? = audio.radioSource else { return false }
        return id == Self.flowID
    }

    var body: some View {
        let playing = isCurrent && audio.isActive
        if isCurrent || !flow.isEmpty {
            Button(action: play) {
                MixCard(mix: nil, number: nil, playing: playing,
                        flowTracks: isCurrent ? audio.queue.playingOrder : flow)
                    .overlay(alignment: .topTrailing) {
                        if playing { FlowBars(playing: audio.isPlaying).padding(8) }
                    }
            }
            .buttonStyle(.pressable(haptic: true))
            .contextMenu {
                Button { router.open(.mix(.flow)) } label: {
                    Label(localization[.mixWhy], systemImage: "info.circle")
                }
            }
            .accessibilityHint(localization[.mixWhyFlow])
            .accessibilityLabel(localization[.myFlow] + ", " + localization[playing ? .pause : .play])
        }
    }

    private func play() {
        if isCurrent {
            audio.togglePlayPause()
            return
        }
        let queue = flow.filter { !recommendations.isDisliked($0) }
        guard !queue.isEmpty else {
            toasts.show(localization[.emptyList], symbolName: "music.note.list")
            return
        }
        audio.playRadio(queue, source: .track(id: Self.flowID, title: localization[.myFlow], artist: nil))
    }
}

/// Only the small symbol needs a clock. Keep it still when the tab is covered or power is limited.
private struct FlowBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isActiveTab) private var active
    @EnvironmentObject private var router: AppRouter
    let playing: Bool

    var body: some View {
        let animate = playing && active && !router.isPlayerPresented && scenePhase == .active
            && !router.isDrawerOpen && router.menuRoot == nil
            && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
        TimelineView(.animation(minimumInterval: 0.125, paused: !animate)) { tick in
            let phase = animate ? tick.date.timeIntervalSinceReferenceDate * 5 : 0
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<9, id: \.self) { i in
                    let level = abs(sin(phase + Double(i) * 1.8))
                    Rectangle().fill(.tint).frame(width: 4, height: 6 + CGFloat(Int(level * 6)) * 4)
                }
            }
        }
        .frame(width: 60, height: 32, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
