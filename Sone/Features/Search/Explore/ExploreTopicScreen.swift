import SwiftUI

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
                    PaperForEach(explore.genres) { genre in
                        NavigationLink(value: AppRoute.genre(genre)) {
                            CompactCard(art: CoverArt(.picture(genre.cover, seed: genre.name)), title: genre.name, isGlass: false)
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
                .contentShape(ControlShape())
                .glassSurface(in: ControlShape(), interactive: true)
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

private struct ArtistGrid: View {
    let artists: [DeezerArtist]

    var body: some View {
        LazyVGrid(columns: CardGrid.columns, spacing: Metrics.margin) {
            PaperForEach(artists) { artist in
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
