import SwiftUI

/// The mini player while a station is on. There is nothing to skip and no position, only the way to the player.
struct RadioMiniBar: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var router: AppRouter

    let station: RadioStation
    let padding: CGFloat
    let coverSide: CGFloat
    let isCovered: Bool

    var body: some View {
        HStack(spacing: 0) {
            Button { router.isPlayerPresented = true } label: {
                HStack(spacing: Metrics.gap) {
                    StationLogo(station: station, cornerRadius: MiniPlayer.coverRadius)
                        .frame(width: coverSide, height: coverSide)
                        .modifier(FliesToPlayer())
                    VStack(alignment: .leading, spacing: 3) {
                        MarqueeText(station.name, isRunning: !isCovered && !router.isPlayerPresented)
                            .font(.subheadline.weight(.semibold))
                        HStack(spacing: 6) {
                            LiveBadge()
                            if let key = radio.state.messageKey {
                                Text(localization[key])
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(Color.primary.opacity(0.72))
                                    .lineLimit(1)
                                    .transition(.opacity)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityHint(localization[.openPlayer])

            HStack(spacing: 0) {
                RadioPlayButton()
                Button { withAnimation(Motion.smooth) { radio.stop() } } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 40, height: Metrics.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(localization[.radioTurnOff])
            }
            .padding(.leading, 6)
        }
        .padding(padding)
        .animation(Motion.snappy, value: radio.state)
        .glassPanel(isDense: true)
        .highPriorityGesture(
            DragGesture(minimumDistance: 12).onEnded { value in
                if value.translation.height < -abs(value.translation.width), value.predictedEndTranslation.height < -40 {
                    router.isPlayerPresented = true
                }
            }
        )
    }
}
