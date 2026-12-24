import SwiftUI

struct TrackRow: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    let track: Track
    /// The list the track is played from, "next" continues in it.
    let queue: [Track]
    /// False where the row is on the page of the artist already.
    var linksArtist = true
    var isDownloaded = false
    var extras = TrackMenuExtras()

    @State private var tapCount = 0

    /// Room for "88:88". All rows end at the same line, whatever their length is.
    @ScaledMetric(relativeTo: .footnote) private var timeWidth: CGFloat = 44

    private var isCurrent: Bool { audio.currentTrack?.id == track.id }

    var body: some View {
        Button {
            tapCount += 1
            if isCurrent {
                audio.togglePlayPause()
            } else {
                audio.play(track, in: queue)
            }
        } label: {
            HStack(spacing: Metrics.gap) {
                CoverView(track: track, cornerRadius: 10, size: .row)
                    .frame(width: 50, height: 50)

                VStack(alignment: .leading, spacing: 2) {
                    Text(localization.title(of: track))
                        .font(.body.weight(.medium))
                        .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    HStack(spacing: 4) {
                        if isDownloaded {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.tint)
                                .accessibilityLabel(localization[.categoryDownloaded])
                        }
                        Text(localization.artist(of: track))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)

                Spacer(minLength: 0)

                Group {
                    if isCurrent {
                        Image(systemName: "waveform")
                            .symbolEffect(.variableColor.iterative, isActive: audio.isPlaying)
                            .foregroundStyle(.tint)
                            .accessibilityHidden(true)
                    } else {
                        Text(track.duration > 0 ? track.duration.playbackText : "–")
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .frame(width: timeWidth, alignment: .trailing)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .contextMenu { TrackMenu(track: track, linksArtist: linksArtist, extras: extras) }
    }
}
