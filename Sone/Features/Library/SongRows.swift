import SwiftUI

/// The swipes that all lists of songs share.
@MainActor
extension RowAction {
    static func playNext(_ track: Track, _ audio: AudioEngineManager, _ localization: LocalizationManager) -> RowAction {
        RowAction(title: localization[.playNext], symbolName: "text.line.first.and.arrowtriangle.forward", color: .blue) {
            audio.playNext(track)
        }
    }

    static func enqueue(_ track: Track, _ audio: AudioEngineManager, _ localization: LocalizationManager) -> RowAction {
        RowAction(title: localization[.addToQueue], symbolName: "text.line.last.and.arrowtriangle.forward", color: .orange) {
            audio.enqueue(track)
        }
    }

    static func like(_ track: Track, _ library: LibraryStore, _ localization: LocalizationManager) -> RowAction {
        let isLiked = library.data.favorites.contains(track.id)
        return RowAction(
            title: localization[isLiked ? .unlike : .like], symbolName: isLiked ? "heart.slash" : "heart", color: .pink
        ) {
            Task { await library.toggle(track.id) }
        }
    }
}

/// Songs of the library with a heart. Those that exist only on the computer of a backup are shown without a function.
struct SongRows: View {
    @EnvironmentObject private var library: LibraryStore

    let ids: [String]
    var playlistID: String? = nil
    var allowsSwipes = false
    /// Nil unless songs are being chosen.
    var selection: Set<String>? = nil
    var onSelect: ((String) -> Void)? = nil
    var onRemove: ((String) -> Void)? = nil
    var onDelete: ((Track) -> Void)? = nil

    var body: some View {
        let queue = library.queue(ids, playlistID: playlistID)
        let playable = Dictionary(queue.map { ($0.id, $0) }) { first, _ in first }
        let liked = Set(library.data.favorites)
        let downloaded = Set(library.data.downloads)
        LazyVStack(spacing: 0) {
            ForEach(ids.compactMap { library.data.items[$0] }) { item in
                SongRow(
                    item: item,
                    track: playable[item.id],
                    queue: queue,
                    isLiked: liked.contains(item.id),
                    isDownloaded: downloaded.contains(item.id),
                    isSelected: selection.map { $0.contains(item.id) },
                    allowsSwipes: allowsSwipes,
                    onSelect: onSelect.map { select in { select(item.id) } },
                    onRemove: onRemove.map { remove in { remove(item.id) } },
                    onDelete: onDelete
                )
            }
        }
        .listCard(isShown: !ids.isEmpty)
    }
}

private struct SongRow: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let item: LibraryItem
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
                LikeButton(trackID: item.id, isLiked: isLiked)
            }
            .rowSwipe(
                right: track.map { .playNext($0, audio, localization) },
                farRight: track.map { .enqueue($0, audio, localization) },
                left: leftSwipe
            )
        } else {
            HStack(spacing: Metrics.gap) {
                content
                LikeButton(trackID: item.id, isLiked: isLiked)
            }
        }
    }

    private var leftSwipe: RowAction? {
        if let onRemove {
            return RowAction(
                title: localization[.removeFromPlaylist], symbolName: "trash", color: .red, isDestructive: true,
                perform: onRemove
            )
        }
        return track.map { .like($0, library, localization) }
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

/// A list of songs with its search, its order and a button that plays it.
struct SongList: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    private let ids: [String]
    private let symbolName: String
    private let orders: [ListOrder]
    private let emptyText: L10nKey
    private let allowsSwipes: Bool
    private let allowsShuffle: Bool
    private let onDelete: ((Track) -> Void)?

    @State private var text = ""
    @State private var order: ListOrder

    /// - Parameters:
    ///   - ids: From new to old, unless `orders` begins with the original order.
    ///   - orders: The first one is chosen at the beginning.
    init(
        ids: [String], symbolName: String, orders: [ListOrder] = [.newest, .oldest, .title, .artist],
        emptyText: L10nKey = .categoryEmpty, allowsSwipes: Bool = false, allowsShuffle: Bool = false,
        onDelete: ((Track) -> Void)? = nil
    ) {
        self.ids = ids
        self.symbolName = symbolName
        self.orders = orders
        self.emptyText = emptyText
        self.allowsSwipes = allowsSwipes
        self.allowsShuffle = allowsShuffle
        self.onDelete = onDelete
        _order = State(initialValue: orders[0])
    }

    var body: some View {
        if ids.isEmpty {
            EmptyStateView(symbolName: symbolName, title: localization[.emptyList], text: localization[emptyText])
        } else {
            let shown = library.arrange(ids, by: order, matching: text)
            VStack(alignment: .leading, spacing: Metrics.margin) {
                ListTools(text: $text, order: $order, orders: orders, onPlay: {
                    let queue = library.queue(shown)
                    if let first = queue.first { audio.play(first, in: queue) }
                }, onShuffle: allowsShuffle ? { shuffle(shown) } : nil)
                if shown.isEmpty {
                    NothingFound()
                } else {
                    SongRows(ids: shown, allowsSwipes: allowsSwipes, onDelete: onDelete)
                }
            }
        }
    }

    /// Begins with any song. Smart shuffle stays on if it was.
    private func shuffle(_ ids: [String]) {
        let queue = library.queue(ids)
        guard let first = queue.randomElement() else { return }
        audio.play(first, in: queue)
        if audio.queue.shuffle == .off { audio.setShuffle(.normal) }
    }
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
