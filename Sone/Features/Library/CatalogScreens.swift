import SwiftUI

struct ArtistsScreen: View {
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @State private var artists: [LibraryArtist]?
    @State private var text = ""
    @State private var order = ListOrder.title
    @State private var memo = Memo<ArrangeKey, [LibraryArtist]>()

    var body: some View {
        ScreenScaffold(title: localization[.categoryArtists]) {
            if let artists {
                let shown = memo(ArrangeKey(revision: library.revision, order: order, text: text, ids: artists.map(\.id))) {
                    let ages = library.ages
                    return order.arrange(artists, matching: text, age: { ages.newest(of: $0.trackIDs) }) { ($0.name, "") }
                }
                if artists.isEmpty {
                    EmptyCategory(symbolName: "music.mic", hint: .emptyArtistsHint)
                } else {
                    ListTools(text: $text, order: $order, orders: [.title, .newest, .oldest])
                    if shown.isEmpty { NothingFound() }
                }
                LazyVStack(spacing: 0) {
                    ForEach(shown) { artist in
                        NavigationLink(value: AppRoute.artist(ArtistLink(name: artist.name, deezerID: artist.deezerID))) {
                            CatalogRow(
                                art: CoverArt(library.portrait(of: artist)),
                                title: artist.name,
                                subtitle: localization[.following],
                                isRound: true
                            )
                        }
                        .buttonStyle(.pressable)
                        .contextMenu { PinButton(pin: Pin(artist)) }
                    }
                }
                .listCard(isShown: !shown.isEmpty)
            } else {
                LoadingRows()
            }
        }
        .task(id: Request(revision: library.revision, subscriptions: recommendations.subscriptions)) {
            let result = try? await LibraryDatabase.shared.followedArtists(recommendations.subscriptions)
            guard !Task.isCancelled else { return }
            memo = Memo()
            artists = result ?? []
        }
    }

    private struct Request: Equatable {
        let revision: Int
        let subscriptions: [Subscription]
    }
}

struct AlbumsScreen: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @State private var albums: [LibraryAlbum]?
    @State private var text = ""
    @State private var order = ListOrder.title
    @State private var memo = Memo<ArrangeKey, [LibraryAlbum]>()

    var body: some View {
        ScreenScaffold(title: localization[.categoryAlbums]) {
            if let albums {
                let shown = memo(ArrangeKey(revision: library.revision, order: order, text: text, ids: albums.map(\.id))) {
                    let ages = library.ages
                    return order.arrange(albums, matching: text, age: { ages.newest(of: $0.trackIDs) }) {
                        ($0.title, $0.artist)
                    }
                }
                if albums.isEmpty {
                    EmptyCategory(symbolName: "square.stack", hint: .emptyAlbumsHint)
                } else {
                    ListTools(text: $text, order: $order, orders: [.title, .artist, .newest, .oldest])
                    if shown.isEmpty { NothingFound() }
                }
                LazyVGrid(columns: CardGrid.columns, spacing: Metrics.margin) {
                    PaperForEach(shown) { album in
                        NavigationLink(value: album.route) {
                            CoverCard(
                                track: library.picture(of: album),
                                title: album.title,
                                subtitle: album.artist,
                                width: nil
                            )
                        }
                        .buttonStyle(.pressable)
                        .contextMenu { PinButton(pin: Pin(album)) }
                    }
                }
            } else {
                LoadingRows()
            }
        }
        .task(id: library.revision) {
            let result = try? await LibraryDatabase.shared.likedAlbums(library.data.likedAlbums)
            guard !Task.isCancelled else { return }
            memo = Memo()
            albums = result ?? []
        }
    }
}

/// Playlist or artist in a list.
struct CatalogRow: View {
    let art: CoverArt
    let title: String
    let subtitle: String
    var isRound = false

    var body: some View {
        HStack(spacing: Metrics.gap) {
            ArtCover(art: art, cornerRadius: isRound ? 28 : 10, size: .row)
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                Text(subtitle).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: Metrics.gap)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}

private struct EmptyCategory: View {
    @EnvironmentObject private var localization: LocalizationManager

    let symbolName: String
    let hint: L10nKey

    var body: some View {
        EmptyStateView(symbolName: symbolName, title: localization[.emptyList], text: localization[hint])
    }
}

/// How new the songs of the library are. The newest one has the smallest number.
struct SongAges {
    fileprivate let places: [String: Int64]

    func newest(of ids: [String]) -> Int64 { ids.compactMap { places[$0] }.min() ?? .max }
}

extension LibraryStore {
    var ages: SongAges {
        SongAges(places: Dictionary(tracks.enumerated().map { ($0.element.id, Int64($0.offset)) }) { first, _ in first })
    }
}
