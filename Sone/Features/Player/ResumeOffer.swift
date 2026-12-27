import SwiftUI

/// Another device was the last one to play something. One tap goes on with it here, nothing starts by itself.
struct ResumeOffer: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var sync: SyncService

    let resume: SyncResume
    let padding: CGFloat
    let coverSide: CGFloat

    private var title: String {
        resume.station?.name ?? resume.track.map { localization.title(of: $0) } ?? ""
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: sync.takeResume) {
                HStack(spacing: Metrics.gap) {
                    Group {
                        if let station = resume.station {
                            StationLogo(station: station, cornerRadius: MiniPlayer.coverRadius, size: .row)
                        } else {
                            CoverView(track: resume.track, cornerRadius: MiniPlayer.coverRadius, size: .row)
                        }
                    }
                    .frame(width: coverSide, height: coverSide)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(localization[.resumeOffer]).font(.caption).foregroundStyle(.secondary)
                            .lineLimit(2).minimumScaleFactor(0.9)
                        Text(verbatim: title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "play.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable(haptic: true))
            .accessibilityHint(localization[.play])
            Button(action: sync.dismissResume) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(localization[.resumeHide])
        }
        .padding(padding)
        .glassPanel(isDense: true)
    }
}
