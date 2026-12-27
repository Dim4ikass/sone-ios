import SwiftUI

/// Start with a cross-section of the listener's mixes. Track radio then replenishes
/// the queue using the currently playing song and the usual dislike filters.
struct BlockFlow: View {
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var toasts: ToastCenter

    private var source: RadioSource {
        .track(id: "sone:my-flow", title: localization[.myFlow], artist: nil)
    }

    var body: some View {
        let isCurrent = audio.radioSource == source
        let playing = isCurrent && audio.isActive
        if isCurrent || recommendations.mixes.contains(where: { !$0.tracks.isEmpty }) {
            Button(action: play) {
                HStack(spacing: 10) {
                    BlockTitle(text: localization[.myFlow], size: 20)
                    Spacer(minLength: 0)
                    FlowBars(playing: isCurrent && audio.isPlaying)
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 44, height: 44)
                        .background { Rectangle().fill(.tint) }
                        .overlay { Rectangle().strokeBorder(.black, lineWidth: 2) }
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 92)
                .background {
                    Image("blockFlow").resizable().scaledToFill()
                        .overlay {
                            LinearGradient(colors: [.black.opacity(0.7), .black.opacity(0.15)],
                                           startPoint: .leading, endPoint: .trailing)
                        }
                        .accessibilityHidden(true)
                }
                .clipped()
                .overlay { Rectangle().strokeBorder(.white.opacity(0.32), lineWidth: 4).padding(2) }
                .overlay { Rectangle().strokeBorder(.black, lineWidth: 2) }
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable(haptic: true))
            .accessibilityLabel(localization[.myFlow] + ", " + localization[playing ? .pause : .play])
        }
    }

    private func play() {
        if audio.radioSource == source {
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
        audio.playRadio(queue, source: source)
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
