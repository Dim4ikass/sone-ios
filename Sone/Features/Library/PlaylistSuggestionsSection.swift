import SwiftUI

/// Block of up to 8 suggested tracks at the bottom of a playlist, with play, add ("+"), dislike ("−"), and refresh.
struct PlaylistSuggestionsSection: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var focus: PlaybackFocus
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var toasts: ToastCenter

    private static let displayLimit = 8

    let playlistID: String
    let playlistTitle: String
    let hasTracks: Bool

    init(playlistID: String, playlistTitle: String, hasTracks: Bool) {
        self.playlistID = playlistID
        self.playlistTitle = playlistTitle
        self.hasTracks = hasTracks
    }

    var body: some View {
        let memberIDs = Set(library.playlist(playlistID)?.entries.map(\.trackID) ?? [])
        let isCurrentPlaylist = recommendations.suggestedPlaylistID == playlistID
        let pool = isCurrentPlaylist ? recommendations.suggestedTracks : []
        let shown = Array(
            pool.filter { !memberIDs.contains($0.id) && !recommendations.isDisliked($0) }
                .prefix(Self.displayLimit)
        )
        let isLoading = isCurrentPlaylist && recommendations.isLoadingSuggestions
        let hasFailed = isCurrentPlaylist && recommendations.suggestionsFailed

        VStack(alignment: .leading, spacing: Metrics.gap) {
            header(isLoading: isLoading)

            if shown.isEmpty {
                if isLoading {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(localization[.playlistSuggestionsLoading])
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .glassPanel()
                } else if hasFailed {
                    EmptyStateView(
                        symbolName: "wifi.slash",
                        title: localization[.playlistSuggestionsError],
                        text: localization[.checkConnection],
                        retry: { refresh() }
                    )
                } else {
                    Text(localization[.playlistSuggestionsEmpty])
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(Metrics.margin)
                        .glassPanel()
                }
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(shown) { track in
                        SuggestedTrackRow(
                            track: track,
                            queue: shown,
                            isCurrent: focus.trackID == track.id,
                            isPlaying: focus.isPlaying,
                            onAdd: { add(track) },
                            onDislike: { dislike(track) }
                        )
                    }
                }
                .listCard()
            }
        }
        .animation(Motion.smooth, value: shown.map(\.id))
        .task(id: playlistID) {
            await recommendations.loadSuggestions(for: playlistID)
        }
    }

    private func header(isLoading: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Metrics.gap) {
                headerTitles
                Spacer(minLength: Metrics.gap)
                refreshButton(isLoading: isLoading).fixedSize()
            }
            VStack(alignment: .leading, spacing: 8) {
                headerTitles
                refreshButton(isLoading: isLoading)
            }
        }
    }

    private var headerTitles: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(localization[.playlistSuggestions])
                .font(.title3.weight(ActiveDesign.tokens.titleWeight))
                .tracking(ActiveDesign.tokens.titleTracking / 2)
                .accessibilityAddTraits(.isHeader)
            Text(localization[hasTracks ? .playlistSuggestionsBased : .playlistSuggestionsGeneral])
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    private func refreshButton(isLoading: Bool) -> some View {
        Button(action: refresh) {
            HStack(spacing: 6) {
                if isLoading {
                    ProgressView()
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                }
                Text(localization[.refreshSuggestions])
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .insetSurface(in: ControlShape())
            .contentShape(ControlShape())
        }
        .buttonStyle(.pressable(haptic: true))
        .disabled(isLoading)
    }

    private func refresh() {
        Task { await recommendations.loadSuggestions(for: playlistID, refresh: true) }
    }

    private func add(_ track: Track) {
        let title = playlistTitle
        Task {
            await library.offer([track.id], toPlaylist: playlistID) {
                toasts.show(String(format: localization[.addedToPlaylist], title))
            }
        }
    }

    private func dislike(_ track: Track) {
        Task {
            await recommendations.hide(
                track, blockArtist: false, from: audio, skips: false, toasts: toasts, localization: localization
            )
        }
    }
}

private struct SuggestedTrackRow: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var localization: LocalizationManager

    let track: Track
    let queue: [Track]
    let isCurrent: Bool
    let isPlaying: Bool
    let onAdd: () -> Void
    let onDislike: () -> Void

    @State private var tapCount = 0

    init(
        track: Track,
        queue: [Track],
        isCurrent: Bool,
        isPlaying: Bool,
        onAdd: @escaping () -> Void,
        onDislike: @escaping () -> Void
    ) {
        self.track = track
        self.queue = queue
        self.isCurrent = isCurrent
        self.isPlaying = isPlaying
        self.onAdd = onAdd
        self.onDislike = onDislike
    }

    var body: some View {
        HStack(spacing: 4) {
            Button {
                tapCount += 1
                if isCurrent {
                    audio?.togglePlayPause()
                } else {
                    audio?.play(track, in: queue)
                }
            } label: {
                HStack(spacing: Metrics.gap) {
                    CoverView(track: track, cornerRadius: Metrics.rowRadius, size: .row)
                        .frame(width: 50, height: 50)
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
                    if isCurrent {
                        Image(systemName: "waveform")
                            .symbolEffect(.variableColor.iterative, isActive: isPlaying)
                            .foregroundStyle(.tint)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .sensoryFeedback(.impact(weight: .light), trigger: tapCount)

            Button(action: onDislike) {
                Image(systemName: "minus.circle")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                    .contentShape(Circle())
            }
            .buttonStyle(.pressable(haptic: true))
            .accessibilityLabel(localization[.dislike])

            Button(action: onAdd) {
                Image(systemName: "plus.circle")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                    .contentShape(Circle())
            }
            .buttonStyle(.pressable(haptic: true))
            .accessibilityLabel(localization[.addToPlaylist])
        }
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .contextMenu { TrackMenu(track: track) }
    }
}
