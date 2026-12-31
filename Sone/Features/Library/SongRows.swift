import SwiftUI

/// Songs of the library with a heart. Those that exist only on the computer of a backup are shown without a function.
struct SongRows: View {
    let songs: StudioCollectionSongs
    var allowsSwipes = false
    /// Nil unless songs are being chosen.
    var selection: Set<String>? = nil
    var onSelect: ((String) -> Void)? = nil
    var onRemove: ((String) -> Void)? = nil
    var onDelete: ((Track) -> Void)? = nil

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(songs.rows) { item in
                let id = item.id.trackID
                SongRow(
                    item: item,
                    track: item.track,
                    queue: songs.queue,
                    isLiked: songs.liked.contains(id),
                    isDownloaded: songs.downloaded.contains(id),
                    isSelected: selection.map { $0.contains(id) },
                    allowsSwipes: allowsSwipes,
                    onSelect: onSelect.map { select in { select(id) } },
                    onRemove: onRemove.map { remove in { remove(id) } },
                    onDelete: onDelete
                )
                .id(item.indexID)
            }
        }
        .listCard(isShown: !songs.rows.isEmpty)
    }
}

private struct SongRow: View {
    @EnvironmentObject private var localization: LocalizationManager

    let item: StudioCollectionSong
    /// Nil for a song without a file on this device.
    let track: Track?
    let queue: [Track]
    let isLiked: Bool
    let isDownloaded: Bool
    /// Nil unless songs are being chosen.
    let isSelected: Bool?
    let allowsSwipes: Bool
    let onSelect: (() -> Void)?
    let onRemove: (() -> Void)?
    let onDelete: ((Track) -> Void)?

    var body: some View {
        if let isSelected {
            HStack(spacing: Metrics.gap) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .contentTransition(.symbolEffect(.replace))
                // Its buttons sleep, the whole row chooses.
                content.allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .onTapGesture { onSelect?() }
            .sensoryFeedback(.selection, trigger: isSelected)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityAction { onSelect?() }
        } else if allowsSwipes {
            // The number at the end of the row must not touch the heart.
            HStack(spacing: Metrics.gap) {
                content
                LikeButton(trackID: item.id.trackID, isLiked: isLiked)
            }
            .modifier(TrackSwipes(track: track, isLiked: isLiked, hasHeart: true, onRemove: onRemove))
        } else {
            HStack(spacing: Metrics.gap) {
                content
                LikeButton(trackID: item.id.trackID, isLiked: isLiked)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let track {
            TrackRow(
                track: track, queue: queue, isDownloaded: isDownloaded,
                extras: TrackMenuExtras(
                    onRemove: onRemove, onSelect: onSelect, onDelete: onDelete.map { delete in { delete(track) } }
                )
            )
        } else {
            VStack(alignment: .leading) {
                Text(item.title).lineLimit(1)
                Text([item.artist, localization[.unavailable]].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .contentShape(Rectangle())
            .contextMenu {
                if let onRemove {
                    Button(role: .destructive, action: onRemove) {
                        Label(localization[.removeFromPlaylist], systemImage: "text.badge.minus")
                    }
                }
                if let onSelect {
                    Button(action: onSelect) { Label(localization[.select], systemImage: "checkmark.circle") }
                }
            }
        }
    }
}

/// What the order of a list depends on. Comparing it costs next to nothing, sorting a long list by name takes longer than
/// a frame.
struct ArrangeKey: Equatable {
    let revision: Int
    let order: ListOrder
    let text: String
    /// Empty where the list is a part of the library itself.
    var ids: [String] = []
}

/// The search inside of a list has no result.
struct NothingFound: View {
    @EnvironmentObject private var localization: LocalizationManager

    var body: some View {
        EmptyStateView(
            symbolName: "questionmark.circle",
            title: localization[.searchEmptyTitle],
            text: localization[.searchEmptyText]
        )
    }
}
