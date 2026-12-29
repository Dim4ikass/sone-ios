import SwiftUI

struct StudioSearch: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var search: SearchStore
    @Environment(\.visualsPaused) private var paused
    @Environment(\.scenePhase) private var phase
    @Environment(\.barHeight) private var barHeight
    @FocusState private var focused: Bool
    @State private var history = false
    @State private var retry = 0
    @State private var change = 0
    let jump: Int

    private struct Request: Equatable {
        let query: String
        let retry: Int
    }

    var body: some View {
        let idle = search.query.allSatisfy(\.isWhitespace)
        let active = !paused && phase == .active && router.isAtFirstScreen
        StudioScroll(jump: jump + change, collapse: 56) {
            VStack(spacing: 12) {
                HStack(spacing: 2) {
                    StudioAvatar()
                    Text(localization[.search]).font(.title2.weight(.bold)).lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if history && idle {
                        Button(localization[.cancel]) {
                            focused = false
                            history = false
                        }
                        .frame(minHeight: 44)
                    }
                }
                .frame(height: 44)
                .padding(.horizontal, 10)
                StudioField(text: $search.query, prompt: .studioPrompt) { search.remember() }
                    .focused($focused)
                    .padding(.horizontal, Studio.margin)
            }
        } content: {
            VStack(alignment: .leading, spacing: 16) {
                if idle {
                    if history && !search.history.queries.isEmpty {
                        StudioHistory().padding(.horizontal, Studio.margin)
                    } else {
                        StudioBrowse(active: active)
                    }
                } else if search.hasPlaylistLink {
                    LinkImportCard(link: search.query).padding(.horizontal, Studio.margin)
                } else {
                    StudioResults(active: active) { retry += 1 }
                }
            }
            .padding(.top, 24)
            .padding(.bottom, barHeight + 20)
        }
        .scrollDismissesKeyboard(.immediately)
        .task(id: active ? Request(query: search.query, retry: retry) : nil) {
            if active { await search.search() }
        }
        .onChange(of: search.query) { _, _ in
            if idle { search.filter = .all }
            change += 1
        }
        .onChange(of: search.filter) { _, _ in change += 1 }
        .onChange(of: focused) { _, value in
            if value && idle { history = true; change += 1 }
        }
    }
}

private struct StudioHistory: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var search: SearchStore

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(localization[.searchHistory]).font(.headline.weight(.bold))
                Spacer(minLength: 0)
                Button(localization[.clear]) { search.clearHistory() }.frame(minHeight: 44)
            }
            ForEach(search.history.queries, id: \.self) { query in
                HStack {
                    Button { search.repeatQuery(query) } label: {
                        Label(query, systemImage: "clock.arrow.circlepath").font(.subheadline)
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressable)
                    StudioButton(symbol: "xmark", title: .clearSearch) { search.forget(query) }
                }
            }
        }
    }
}

private struct StudioBrowse: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var explore: ExploreService
    @EnvironmentObject private var stations: RadioStore
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var router: AppRouter
    @State private var retry = 0
    let active: Bool

    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: 16), GridItem(.flexible())]
    }

    var body: some View {
        let music = DeezerGenre(id: DeezerGenre.all, name: localization[.studioMusic], cover: nil)
        let playlist = explore.trends.playlists.first
        let artist = explore.trends.artists.first
        let genre = explore.genres.first
        let first = library.tracks.first
        LazyVStack(alignment: .leading, spacing: 0) {
            LazyVGrid(columns: columns, spacing: 16) {
                tile(.studioMusic, 0xDC148C, .genre(music), "music.note", explore.trends.songs.first ?? first)
                tile(.charts, 0x27856A, .explore(.charts), "chart.bar.fill", explore.chart.first)
                tile(.genres, 0x1E3264, .explore(.genres), "square.stack", genre.map { .picture($0.cover, seed: $0.name) })
                tile(.popularArtists, 0x8400E7, .explore(.artists), "music.mic", artist.map { .picture($0.cover, seed: $0.name) })
                tile(.studioLive, 0x0D73EC, .category(.radio), "antenna.radiowaves.left.and.right",
                     stations.favorites.first.map { .picture($0.logo, seed: $0.name) })
                tile(.playlists, 0x777777, .category(.playlists), "music.note.list",
                     library.data.playlists.first.flatMap { library.cover(of: $0.entries) })
            }
            .padding(.horizontal, Studio.margin)
            if !explore.trends.playlists.isEmpty {
                StudioShelf(title: .popularPlaylists) {
                    ForEach(Array(explore.trends.playlists.prefix(16))) { item in
                        NavigationLink(value: AppRoute.onlinePlaylist(item)) {
                            let picture = Track.picture(item.cover, seed: item.title)
                            Color.clear.frame(width: 136, height: 204)
                                .overlay { CoverView(track: picture, cornerRadius: 0, size: .card).frame(width: 204, height: 204) }
                                .overlay(alignment: .bottomLeading) {
                                    Text(item.title).font(.footnote.weight(.bold)).lineLimit(3)
                                        .multilineTextAlignment(.leading).padding(10)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background {
                                            LinearGradient(colors: [.clear, .black.opacity(0.94)],
                                                           startPoint: .top, endPoint: .bottom)
                                        }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
            Text(localization[.studioDiscover]).font(.headline.weight(.bold))
                .frame(minHeight: 48).padding(.horizontal, Studio.margin)
            LazyVGrid(columns: columns, spacing: 16) {
                tile(.trends, 0xB44C17, .explore(.trends), "chart.line.uptrend.xyaxis",
                     playlist.map { .picture($0.cover, seed: $0.title) }, large: true)
                ForEach(explore.genres.filter { $0.id != DeezerGenre.all }) { item in
                    let colors: [UInt32] = [0x47651F, 0x5036AD, 0x007A76, 0x9D2756, 0x334E84, 0x8B3D25]
                    tile(item.name, colors[Int(item.id.magnitude % UInt64(colors.count))],
                         .genre(item), "music.note", .picture(item.cover, seed: item.name), large: true)
                }
            }
            .padding(.horizontal, Studio.margin)
            if let error = explore.problem {
                Text(localization[error]).font(.footnote).foregroundStyle(Studio.secondary).padding(Studio.margin)
                Button(localization[.tryAgain]) { retry += 1 }.frame(minHeight: 44).padding(.horizontal, Studio.margin)
            } else if explore.isLoading && explore.genres.isEmpty {
                ProgressView().frame(maxWidth: .infinity, minHeight: 80)
            }
        }
        .task(id: active ? localization.language.rawValue + String(retry) : nil) {
            if active { await explore.loadStudioOverview(locale: localization.locale, force: retry > 0 && explore.problem != nil) }
        }
    }

    private func tile(_ title: L10nKey, _ color: UInt32, _ target: AppRoute,
                      _ symbol: String, _ cover: Track?, large: Bool = false) -> some View {
        tile(localization[title], color, target, symbol, cover, large: large)
    }

    private func tile(_ title: String, _ color: UInt32, _ target: AppRoute,
                      _ symbol: String, _ cover: Track?, large: Bool = false) -> some View {
        let side: CGFloat = large ? 86 : 56
        return Button {
            UIApplication.shared.endEditing()
            router.open(target)
        } label: {
            RGB(color).color
                .frame(height: large ? 108 : 66)
                .overlay(alignment: .bottomTrailing) {
                    Group {
                        if let cover { StudioCover(track: cover, size: large ? .card : .row) }
                        else { Image(systemName: symbol).font(.title.weight(.bold)).foregroundStyle(.white.opacity(0.72)) }
                    }
                    .frame(width: side, height: side)
                    .rotationEffect(.degrees(22)).offset(x: 8, y: 4)
                }
                .overlay(alignment: .topLeading) {
                    Text(verbatim: title).font(.footnote.weight(.bold)).multilineTextAlignment(.leading)
                        .lineLimit(large ? 3 : 2).padding(8).padding(.trailing, 40)
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.pressable)
    }
}
