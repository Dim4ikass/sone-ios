import SwiftUI

/// Start with a cross-section of the listener's mixes. Track radio then replenishes
/// the queue using the currently playing song and the usual dislike filters.
struct HomeFlow: View {
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var toasts: ToastCenter

    private static let flowID = "sone:my-flow"

    private var isCurrent: Bool {
        guard case let .track(id, _, _)? = audio.radioSource else { return false }
        return id == Self.flowID
    }

    var body: some View {
        let playing = isCurrent && audio.isActive
        if isCurrent || recommendations.mixes.contains(where: { !$0.tracks.isEmpty }) {
            Button(action: play) {
                MixCard(mix: nil, number: nil, playing: playing)
                    .overlay(alignment: .topTrailing) {
                        if playing { FlowBars(playing: audio.isPlaying).padding(8) }
                    }
            }
            .buttonStyle(.pressable(haptic: true))
            .accessibilityLabel(localization[.myFlow] + ", " + localization[playing ? .pause : .play])
        }
    }

    private func play() {
        if isCurrent {
            audio.togglePlayPause()
            return
        }
        let mixes = recommendations.mixes
        let personal = mixes.filter { MixKind.personal.contains($0.kind) && !$0.tracks.isEmpty }
        let pools = (personal.isEmpty ? mixes : personal).map { $0.tracks.shuffled() }
        var seen = Set<MixText.SongKey>()
        var ids = Set<Track.ID>()
        var queue: [Track] = []
        fill: for index in 0..<(pools.map(\.count).max() ?? 0) {
            for pool in pools where index < pool.count {
                let track = pool[index]
                guard !recommendations.isDisliked(track),
                      ids.insert(track.id).inserted,
                      seen.insert(MixText.key(track.artist ?? "", track.title)).inserted else { continue }
                queue.append(track)
                if queue.count == 18 { break fill }
            }
        }
        guard !queue.isEmpty else {
            toasts.show(localization[.emptyList], symbolName: "music.note.list")
            return
        }
        audio.playRadio(queue, source: .track(id: Self.flowID, title: localization[.myFlow], artist: nil))
    }
}

struct FlowRibbon: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width, h = rect.height
        for i in 0..<18 {
            let t = CGFloat(i) / 18
            path.move(to: CGPoint(x: 0, y: h * (0.8 + t * 0.4)))
            path.addCurve(to: CGPoint(x: w, y: h * (t - 0.45)),
                          control1: CGPoint(x: w * 0.38, y: h * (1.4 - t)),
                          control2: CGPoint(x: w * 0.67, y: h * (t - 0.23)))
        }
        return path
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
