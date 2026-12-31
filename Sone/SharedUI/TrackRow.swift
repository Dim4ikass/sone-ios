import SwiftUI

struct PlayingMark: ViewModifier {
    @EnvironmentObject private var focus: PlaybackFocus
    @EnvironmentObject private var localization: LocalizationManager
    let track: Track

    func body(content: Content) -> some View {
        let current = focus.trackID == track.id
        content.overlay(alignment: .topLeading) {
            if current {
                Image(systemName: focus.isPlaying ? "waveform" : "pause.fill")
                    .font(.caption.weight(.bold)).foregroundStyle(Color.white)
                    .frame(width: 26, height: 26).background(Color.black.opacity(0.7), in: Circle())
                    .padding(4).accessibilityLabel(localization[.nowPlaying])
            }
        }
        .accessibilityAddTraits(current ? .isSelected : [])
    }
}

struct TrackRow: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var focus: PlaybackFocus
    @EnvironmentObject private var localization: LocalizationManager

    let track: Track
    /// The list the track is played from, "next" continues in it.
    let queue: [Track]
    /// False where the row is on the page of the artist already.
    var linksArtist = true
    var isMix = false
    var isDownloaded = false
    var isLiked = false
    var extras = TrackMenuExtras()
    var onPlay: ((Track) -> Void)? = nil
    var radioSource: RadioSource? = nil

    @State private var tapCount = 0

    /// Room for "88:88". All rows end at the same line, whatever their length is.
    @ScaledMetric(relativeTo: .footnote) private var timeWidth: CGFloat = 44

    private var isCurrent: Bool { focus.trackID == track.id }

    var body: some View {
        Button {
            tapCount += 1
            onPlay?(track)
            if isCurrent && (radioSource == nil || radioSource == audio?.radioSource) {
                audio?.togglePlayPause()
            } else {
                StudioCollectionPlayback.play(track, in: queue, using: audio, source: radioSource, isMix: isMix)
            }
        } label: {
            HStack(spacing: Metrics.gap) {
                CoverView(track: track, cornerRadius: Metrics.rowRadius, size: .row)
                    .frame(width: 50, height: 50)
                    .overlay(alignment: .bottomTrailing) {
                        if isDownloaded {
                            OfflineBadge()
                                .offset(x: 5, y: 4)
                                .transition(.scale(scale: 0.4, anchor: .center).combined(with: .opacity))
                        }
                    }
                    .animation(Motion.bouncy, value: isDownloaded)

                VStack(alignment: .leading, spacing: 2) {
                    Text(localization.title(of: track))
                        .font(.body.weight(.medium))
                        .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    Text(localization.artist(of: track))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)

                Spacer(minLength: 0)

                if isLiked {
                    Image(systemName: "heart.fill").font(.caption).foregroundStyle(.tint)
                        .accessibilityLabel(localization[.liked])
                }
                Group {
                    if isCurrent {
                        Image(systemName: "waveform")
                            .symbolEffect(.variableColor.iterative, isActive: focus.isPlaying)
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

/// Sits at the corner of a cover: this song plays without the internet.
private struct OfflineBadge: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Image(systemName: "arrow.down")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(theme.onAccent(for: colorScheme))
            .frame(width: 19, height: 19)
            .background(theme.accent(for: colorScheme), in: Circle())
            .overlay { Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5) }
            .accessibilityLabel(localization[.categoryDownloaded])
    }
}
