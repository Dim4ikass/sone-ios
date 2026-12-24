import SwiftUI

/// The search page before anything was typed: four tiles, playlists from the internet and the ones that are played
/// most often here.
struct ExploreOverview: View {
    @EnvironmentObject private var explore: ExploreService
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.isActiveTab) private var isActiveTab

    private struct Request: Equatable {
        let isActive: Bool
        let language: AppLanguage
        let revision: Int
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
            LazyVGrid(columns: CardGrid.columns, spacing: Metrics.gap) {
                ForEach(ExploreTopic.allCases) { topic in
                    NavigationLink(value: AppRoute.explore(topic)) {
                        TopicTile(
                            title: localization[topic.titleKey],
                            subtitle: subtitle(of: topic),
                            cover: cover(of: topic)
                        )
                    }
                    .buttonStyle(.pressable(haptic: true))
                }
            }

            onlinePlaylists

            SectionView(localization[.mostPlayedPlaylists]) {
                if explore.mostPlayed.isEmpty {
                    Text(localization[.mostPlayedEmpty]).font(.subheadline).foregroundStyle(.secondary)
                } else {
                    CoverShelf(items: explore.mostPlayed) { item in
                        NavigationLink(value: AppRoute.playlist(item.id)) {
                            CoverCard(
                                track: cover(of: item),
                                title: item.title,
                                subtitle: String(format: localization[.trackCount], item.trackCount)
                            )
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
        }
        .task(id: Request(isActive: isActiveTab, language: localization.language, revision: library.historyRevision)) {
            guard isActiveTab else { return }
            // On its own, so that a quick change of the tab does not break off a request that is half done.
            Task { await explore.load(locale: localization.locale) }
        }
    }

    private var onlinePlaylists: some View {
        SectionView(localization[.popularPlaylists]) {
            if !explore.trends.playlists.isEmpty {
                PlaylistShelf(playlists: explore.trends.playlists)
            } else if explore.isLoading {
                ProgressView().frame(maxWidth: .infinity, minHeight: 140)
            } else if let problem = explore.problem {
                ExploreProblem(problem: problem)
            }
        }
    }

    // MARK: - Tiles

    /// What is behind the tile right now.
    private func subtitle(of topic: ExploreTopic) -> String {
        switch topic {
        case .charts: return explore.country.flatMap { $0.name(in: localization.locale) } ?? ""
        case .trends: return explore.trends.songs.first.map { localization.title(of: $0) } ?? ""
        case .genres: return explore.genres.prefix(3).map(\.name).joined(separator: ", ")
        case .artists: return explore.trends.artists.prefix(3).map(\.name).joined(separator: ", ")
        }
    }

    private func cover(of topic: ExploreTopic) -> Track? {
        switch topic {
        case .charts: return explore.chart.first
        case .trends: return explore.trends.songs.first
        case .genres: return explore.genres.first { $0.cover != nil }.map { .picture($0.cover, seed: $0.name) }
        case .artists: return explore.trends.artists.first.map { .picture($0.cover, seed: $0.name) }
        }
    }

    private func cover(of item: PlayedPlaylist) -> Track? {
        library.data.playlists.first { $0.id == item.id }.flatMap { library.cover(of: $0.entries) }
    }
}

/// Glass tile with a cover that leans out of its corner.
private struct TopicTile: View {
    let title: String
    let subtitle: String
    let cover: Track?

    private static let coverSize: CGFloat = 74

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.headline)
                .minimumScaleFactor(0.8)
            Text(subtitle.isEmpty ? " " : subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .contentTransition(.opacity)
        }
        .lineLimit(1)
        .padding(Metrics.gap)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .background(alignment: .bottomTrailing) {
            if let cover {
                CoverView(track: cover, cornerRadius: 10)
                    .frame(width: Self.coverSize, height: Self.coverSize)
                    .rotationEffect(.degrees(18))
                    .offset(x: 14, y: 18)
                    .transition(.opacity)
            }
        }
        .animation(Motion.reveal, value: cover?.id)
        .clipShape(shape)
        .contentShape(shape)
        .glassSurface(in: shape)
        .accessibilityElement(children: .combine)
    }
}

private struct PlaylistShelf: View {
    @EnvironmentObject private var localization: LocalizationManager

    let playlists: [DeezerPlaylist]

    var body: some View {
        CoverShelf(items: playlists) { playlist in
            NavigationLink(value: AppRoute.onlinePlaylist(playlist)) {
                CoverCard(
                    track: .picture(playlist.cover, seed: playlist.title),
                    title: playlist.title,
                    subtitle: String(format: localization[.trackCount], playlist.trackCount)
                )
            }
            .buttonStyle(.pressable)
        }
    }
}

private struct ExploreProblem: View {
    @EnvironmentObject private var explore: ExploreService
    @EnvironmentObject private var localization: LocalizationManager

    let problem: L10nKey

    var body: some View {
        EmptyStateView(
            symbolName: "wifi.slash",
            title: localization[problem],
            text: localization[.checkConnection],
            retry: { Task { await explore.load(locale: localization.locale, force: true) } }
        )
    }
}

// MARK: - Topics

/// What is behind one of the tiles.
struct ExploreTopicScreen: View {
    @EnvironmentObject private var explore: ExploreService
    @EnvironmentObject private var localization: LocalizationManager

    let topic: ExploreTopic

    var body: some View {
        ScreenScaffold(title: localization[topic.titleKey]) {
            switch topic {
            case .charts:
                countryMenu
                songs(explore.chart)
            case .trends:
                if !explore.trends.playlists.isEmpty { PlaylistShelf(playlists: explore.trends.playlists) }
                songs(explore.trends.songs)
            case .genres:
                LazyVGrid(columns: CardGrid.columns, spacing: Metrics.gap) {
                    ForEach(explore.genres) { genre in
                        NavigationLink(value: AppRoute.genre(genre)) {
                            CompactCard(track: .picture(genre.cover, seed: genre.name), title: genre.name, isGlass: false)
                        }
                        .buttonStyle(.pressable)
                    }
                }
                status(isEmpty: explore.genres.isEmpty)
            case .artists:
                ArtistGrid(artists: explore.trends.artists)
                status(isEmpty: explore.trends.artists.isEmpty)
            }
        }
        .task { Task { await explore.load(locale: localization.locale) } }
    }

    @ViewBuilder
    private var countryMenu: some View {
        if let country = explore.country {
            Menu {
                Picker(localization[.chartCountry], selection: selection(country)) {
                    ForEach(explore.countries) { country in
                        Text(name(of: country)).tag(country.code)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "globe")
                    Text(name(of: country)).lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold))
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .padding(.horizontal, 18)
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(Capsule())
                .glassSurface(in: Capsule(), interactive: true)
            }
            .accessibilityLabel(localization[.chartCountry])
            .accessibilityValue(name(of: country))
        }
    }

    private func selection(_ country: ChartCountry) -> Binding<String> {
        Binding { country.code } set: { code in Task { await choose(code) } }
    }

    private func choose(_ code: String) async {
        guard let country = explore.countries.first(where: { $0.code == code }) else { return }
        await explore.choose(country)
    }

    private func name(of country: ChartCountry) -> String {
        country.name(in: localization.locale) ?? country.code
    }

    @ViewBuilder
    private func songs(_ tracks: [Track]) -> some View {
        if !tracks.isEmpty { PlayableList(tracks: tracks) }
        status(isEmpty: tracks.isEmpty)
    }

    @ViewBuilder
    private func status(isEmpty: Bool) -> some View {
        if isEmpty {
            if let problem = explore.problem {
                ExploreProblem(problem: problem)
            } else {
                LoadingRows()
            }
        }
    }
}

/// Songs that play as one list, with a button to start it.
private struct PlayableList: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    let tracks: [Track]

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            AccentButton(title: localization[.play], symbolName: "play.fill") {
                if let first = tracks.first { audio.play(first, in: tracks) }
            }
            TrackList(tracks: tracks, queue: tracks)
        }
    }
}

private struct ArtistGrid: View {
    let artists: [DeezerArtist]

    var body: some View {
        LazyVGrid(columns: CardGrid.columns, spacing: Metrics.margin) {
            ForEach(artists) { artist in
                NavigationLink(value: AppRoute.artist(ArtistLink(name: artist.name, deezerID: artist.id))) {
                    CoverCard(
                        track: .picture(artist.cover, seed: artist.name),
                        title: artist.name,
                        subtitle: "",
                        isRound: true,
                        width: nil
                    )
                }
                .buttonStyle(.pressable)
            }
        }
    }
}

// MARK: - One genre

struct GenreScreen: View {
    @EnvironmentObject private var explore: ExploreService
    @EnvironmentObject private var localization: LocalizationManager

    let genre: DeezerGenre

    @State private var trends: GenreTrends?
    @State private var problem: L10nKey?
    @State private var attempt = 0

    var body: some View {
        ScreenScaffold(title: genre.name) {
            if let trends {
                if !trends.playlists.isEmpty {
                    SectionView(localization[.popularPlaylists]) { PlaylistShelf(playlists: trends.playlists) }
                }
                if !trends.artists.isEmpty {
                    SectionView(localization[.popularArtists]) {
                        CoverShelf(items: trends.artists.map {
                            ArtistCard(name: $0.name, deezerID: $0.id, cover: $0.cover)
                        }) { ArtistCardLink(artist: $0) }
                    }
                }
                if !trends.songs.isEmpty {
                    SectionView(localization[.trends]) { PlayableList(tracks: trends.songs) }
                }
                if trends.playlists.isEmpty, trends.artists.isEmpty, trends.songs.isEmpty {
                    EmptyStateView(
                        symbolName: "music.note.list",
                        title: localization[.emptyList],
                        text: localization[.exploreFailed]
                    )
                }
            } else if let problem {
                EmptyStateView(
                    symbolName: "wifi.slash",
                    title: localization[problem],
                    text: localization[.checkConnection],
                    retry: { attempt += 1 }
                )
            } else {
                LoadingRows()
            }
        }
        .task(id: attempt) {
            guard trends == nil else { return }
            problem = nil
            do {
                trends = try await explore.trends(of: genre.id)
            } catch {
                if !Task.isCancelled { problem = ExploreService.message(for: error) }
            }
        }
    }
}

// MARK: - One playlist

/// A playlist of Deezer. It can be played as it is or saved to the library.
struct OnlinePlaylistScreen: View {
    @EnvironmentObject private var explore: ExploreService
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let playlist: DeezerPlaylist

    @State private var tracks: [Track]?
    @State private var problem: L10nKey?
    @State private var attempt = 0
    @State private var savedMessage: String?

    var body: some View {
        ScreenScaffold(title: playlist.title) {
            HStack(spacing: Metrics.margin) {
                CoverView(track: .picture(playlist.cover, seed: playlist.title), showsProgress: true)
                    .frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 6) {
                    Text(playlist.title).font(.title3.weight(.bold)).lineLimit(3)
                    if let author = playlist.author {
                        Text(author).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Text(String(format: localization[.trackCount], playlist.trackCount))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            saveButton

            if let tracks {
                if tracks.isEmpty {
                    EmptyStateView(
                        symbolName: "music.note.list",
                        title: localization[.emptyList],
                        text: localization[.playlistEmpty]
                    )
                } else {
                    PlayableList(tracks: tracks)
                }
            } else if let problem {
                EmptyStateView(
                    symbolName: "wifi.slash",
                    title: localization[problem],
                    text: localization[.checkConnection],
                    retry: { attempt += 1 }
                )
            } else {
                LoadingRows()
            }
        }
        .task(id: attempt) {
            guard tracks == nil else { return }
            problem = nil
            do {
                tracks = try await explore.tracks(of: playlist)
            } catch {
                if !Task.isCancelled { problem = ExploreService.message(for: error) }
            }
        }
    }

    private var saveButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                Task { await save() }
            } label: {
                HStack(spacing: 8) {
                    if library.isBusy {
                        ProgressView()
                    } else {
                        Image(systemName: "plus")
                    }
                    Text(localization[.saveToLibrary])
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 18)
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(Capsule())
            }
            .buttonStyle(.pressable(haptic: true))
            .glassSurface(in: Capsule(), interactive: true)
            .disabled(library.isBusy)
            if let savedMessage {
                Text(savedMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
        }
        .animation(Motion.smooth, value: savedMessage)
    }

    private func save() async {
        savedMessage = nil
        let result = await library.importPlaylist(link: playlist.link)
        savedMessage = result.map { localization.summary(of: $0) } ?? library.playlistError.map { localization[$0] }
    }
}
