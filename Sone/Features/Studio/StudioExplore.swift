import SwiftUI
import Combine

extension ExploreService {
    /// The previous screen can cancel its load just as a new one appears. Wait for the
    /// publisher's idle event before asking the service to reuse its cache or finish the work.
    func loadStudioOverview(locale: Locale, force: Bool = false) async {
        repeat {
            if isLoading {
                let (events, updates) = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))
                let listener = $isLoading.sink { updates.yield($0) }
                defer { listener.cancel(); updates.finish() }
                for await busy in events { if !busy { break } }
            }
            guard !Task.isCancelled else { return }
            await load(locale: locale, force: force)
            // load() first awaits local history. A concurrent caller can take ownership there.
        } while isLoading && !Task.isCancelled
    }
}

struct StudioExplore: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var explore: ExploreService
    @Environment(\.isActiveTab) private var active
    let topic: ExploreTopic

    var body: some View {
        StudioExplorePage(title: localization[topic.titleKey]) {
            switch topic {
            case .charts:
                ChartCountryMenu()
                ChartFilters()
                StudioExploreTracks(tracks: Array(explore.chart.prefix(100)))
                status(explore.chart.isEmpty)
            case .trends:
                StudioExploreTrends(trends: explore.trends)
                status(explore.trends.songs.isEmpty && explore.trends.playlists.isEmpty && explore.trends.artists.isEmpty)
            case .artists:
                StudioExploreArtists(artists: explore.trends.artists, grid: true)
                status(explore.trends.artists.isEmpty)
            case .genres:
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 142), spacing: 16)], spacing: 16) {
                    ForEach(explore.genres) { genre in
                        NavigationLink(value: AppRoute.genre(genre)) {
                            let name = genre.id == DeezerGenre.all ? localization[.studioMusic] : genre.name
                            VStack(alignment: .leading, spacing: 8) {
                                StudioCover(track: .picture(genre.cover, seed: name), size: .card)
                                    .aspectRatio(1, contentMode: .fit)
                                Text(name).font(.headline.weight(.bold)).lineLimit(2)
                            }
                        }
                        .buttonStyle(.pressable)
                    }
                }
                status(explore.genres.isEmpty)
            }
        }
        .task(id: active ? localization.locale.identifier : "") {
            if active { await explore.loadStudioOverview(locale: localization.locale) }
        }
    }

    @ViewBuilder private func status(_ empty: Bool) -> some View {
        if empty {
            if explore.isLoading { ProgressView() }
            else {
                Text(localization[explore.problem ?? .emptyList]).foregroundStyle(Studio.secondary)
                Button(localization[.tryAgain]) {
                    Task { await explore.load(locale: localization.locale, force: true) }
                }
                .frame(minHeight: 44)
            }
        }
    }
}

struct StudioExploreGenre: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var explore: ExploreService
    @Environment(\.isActiveTab) private var active
    @State private var trends: GenreTrends?
    @State private var problem: L10nKey?
    @State private var attempt = 0
    let genre: DeezerGenre

    var body: some View {
        let all = genre.id == DeezerGenre.all
        let name = all ? localization[.studioMusic] : genre.name
        return Group {
            if let trends {
                StudioExplorePage(title: name) {
                    if genre.cover != nil {
                        StudioCover(track: .picture(genre.cover, seed: name), size: .full)
                            .aspectRatio(1, contentMode: .fit).frame(maxWidth: 250)
                            .frame(maxWidth: .infinity)
                    }
                    StudioExploreTrends(trends: trends)
                    if trends.playlists.isEmpty && trends.artists.isEmpty && trends.songs.isEmpty {
                        Text(localization[.emptyList]).foregroundStyle(Studio.secondary)
                    }
                }
            } else {
                StudioExploreStatus(title: name, problem: problem) { attempt += 1 }
            }
        }
        .task(id: active ? attempt : -1) {
            guard active, trends == nil else { return }
            problem = nil
            if all {
                // All genres already feed the overview. Reuse its cache and in-flight request.
                await explore.loadStudioOverview(locale: localization.locale, force: attempt > 0)
                guard !Task.isCancelled else { return }
                if let failure = explore.problem { problem = failure }
                else { trends = explore.trends }
            } else {
                do {
                    let result = try await explore.trends(of: genre.id)
                    if !Task.isCancelled { trends = result }
                } catch {
                    if !Task.isCancelled { problem = ExploreService.message(for: error) }
                }
            }
        }
    }
}

private struct StudioExploreTrends: View {
    @EnvironmentObject private var localization: LocalizationManager
    let trends: GenreTrends

    var body: some View {
        if !trends.playlists.isEmpty {
            Text(localization[.popularPlaylists]).font(.headline.weight(.bold)).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(trends.playlists) { playlist in
                        NavigationLink(value: AppRoute.onlinePlaylist(playlist)) {
                            VStack(alignment: .leading, spacing: 10) {
                                StudioCover(track: .picture(playlist.cover, seed: playlist.title), size: .card)
                                    .frame(width: 149, height: 149)
                                Text(playlist.title).font(.subheadline.weight(.semibold))
                                    .multilineTextAlignment(.leading).lineLimit(2)
                            }
                            .frame(width: 149, alignment: .leading)
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
        }
        if !trends.artists.isEmpty {
            Text(localization[.popularArtists]).font(.headline.weight(.bold)).accessibilityAddTraits(.isHeader)
            StudioExploreArtists(artists: trends.artists)
        }
        if !trends.songs.isEmpty {
            Text(localization[.trends]).font(.headline.weight(.bold)).accessibilityAddTraits(.isHeader)
            StudioExploreTracks(tracks: trends.songs)
        }
    }
}

struct StudioExploreArtists: View {
    let artists: [DeezerArtist]
    var grid = false

    var body: some View {
        if grid {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 16)], spacing: 20) { links }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) { links }
            }
        }
    }

    private var links: some View {
        ForEach(artists) { artist in
            NavigationLink(value: AppRoute.artist(ArtistLink(name: artist.name, deezerID: artist.id))) {
                VStack(spacing: 10) {
                    StudioCover(track: .picture(artist.cover, seed: artist.name), size: .card)
                        .aspectRatio(1, contentMode: .fit).clipShape(Circle())
                    Text(artist.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                }
                .frame(width: grid ? nil : 132)
            }
            .buttonStyle(.pressable)
        }
    }
}

struct StudioExploreTracks: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.engine) private var audio
    let tracks: [Track]

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(tracks) { track in
                HStack(spacing: 8) {
                    Button { audio?.play(track, in: tracks) } label: {
                        HStack(spacing: 12) {
                            StudioCover(track: track).frame(width: 48, height: 48)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(localization.title(of: track)).font(.subheadline.weight(.medium))
                                Text(localization.artist(of: track)).font(.caption).foregroundStyle(Studio.secondary)
                            }
                            .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 64)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressable)
                    .studioHold(track: track)
                    StudioTrackMenuButton(track: track)
                }
            }
        }
    }
}
