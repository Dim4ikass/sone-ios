import SwiftUI

struct TrackRow: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    let track: Track
    /// The list the track is played from, "next" continues in it.
    let queue: [Track]
    /// Names the site next to the artist.
    var showsSite = false
    /// False where the row is on the page of the artist already.
    var linksArtist = true
    var onDelete: ((Track) -> Void)? = nil

    @State private var tapCount = 0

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
                CoverView(track: track, cornerRadius: 10)
                    .frame(width: 50, height: 50)

                VStack(alignment: .leading, spacing: 2) {
                    Text(localization.title(of: track))
                        .font(.body.weight(.medium))
                        .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)

                Spacer(minLength: Metrics.gap)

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
                }
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .contextMenu { TrackMenu(track: track, linksArtist: linksArtist, onDelete: onDelete) }
    }

    private var subtitle: String {
        let artist = localization.artist(of: track)
        guard showsSite, let site = track.site else { return artist }
        return "\(artist) · \(site.title)"
    }
}
