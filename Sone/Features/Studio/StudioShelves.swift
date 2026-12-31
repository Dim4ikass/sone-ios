import SwiftUI

struct StudioShelf<Content: View>: View {
    @EnvironmentObject private var localization: LocalizationManager
    let title: L10nKey
    var route: AppRoute? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(localization[title]).font(.headline.weight(.bold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let route {
                    NavigationLink(value: route) {
                        Text(localization[.showAll]).font(.caption.weight(.semibold))
                            .foregroundStyle(Studio.secondary).frame(minHeight: 44)
                    }
                    .buttonStyle(.pressable)
                }
            }
            .padding(.horizontal, Studio.margin)
            .frame(minHeight: 44)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Studio.margin) { content() }
                    .padding(.horizontal, Studio.margin)
            }
        }
    }
}

struct StudioCard<Art: View>: View {
    let title: String
    let detail: String
    var small = false
    @ViewBuilder let art: () -> Art

    nonisolated static func side(in width: CGFloat, small: Bool) -> CGFloat {
        small ? min(112, max(84, width * 0.234)) : min(180, max(132, width * 0.37))
    }

    var body: some View {
        let lines = small ? 1 : 2
        VStack(alignment: .leading, spacing: 10) {
            // Only the shelf width sizes the square. A collage, placeholder or long title
            // cannot ask for space from another card's artwork.
            Color.clear.aspectRatio(1, contentMode: .fit)
                .overlay { art() }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title).font(.footnote.weight(.semibold))
                    .lineLimit(lines, reservesSpace: true)
                Text(verbatim: detail).font(.caption)
                    .foregroundStyle(Studio.secondary)
                    .lineLimit(lines, reservesSpace: true)
            }
            .multilineTextAlignment(.leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .containerRelativeFrame(.horizontal, alignment: .topLeading) { width, _ in
            Self.side(in: width, small: small)
        }
        .contentShape(Rectangle())
    }
}

struct StudioTrackShelf: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.engine) private var audio
    let title: L10nKey
    let route: AppRoute
    let tracks: [Track]
    var small = false

    var body: some View {
        StudioShelf(title: title, route: route) {
            ForEach(Array(tracks.prefix(16))) { track in
                Button { audio?.play(track, in: tracks) } label: {
                    StudioCard(title: track.title, detail: localization.artist(of: track), small: small) {
                        StudioCover(track: track, size: small ? .row : .card)
                            .modifier(PlayingMark(track: track))
                    }
                }
                .buttonStyle(.pressable)
                .studioHold(track: track)
            }
        }
    }
}

struct StudioPlaylistShelf: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    let all: Bool
    var items: [LibraryPlaylist]? = nil

    var body: some View {
        let lists = items ?? library.data.playlists
        if all {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 135, maximum: 224), spacing: 16)], spacing: 18) {
                ForEach(lists) { list in
                    NavigationLink(value: AppRoute.playlist(list.id)) {
                        StudioRow(title: list.title, subtitle: count(list), grid: true) {
                            StudioPlaylistArt(list: list, radius: 4, size: .card)
                        }
                    }
                    .buttonStyle(.pressable)
                    .studioHold(list: list)
                }
            }
            .padding(.horizontal, Studio.margin)
        } else {
            StudioShelf(title: .playlists, route: .category(.playlists)) {
                ForEach(Array(lists.prefix(16))) { list in
                    NavigationLink(value: AppRoute.playlist(list.id)) {
                        StudioCard(title: list.title, detail: count(list)) {
                            StudioPlaylistArt(list: list, radius: 4, size: .card)
                        }
                    }
                    .buttonStyle(.pressable)
                    .studioHold(list: list)
                }
            }
        }
    }

    private func count(_ list: LibraryPlaylist) -> String {
        String(format: localization[.trackCount], list.entries.count)
    }

}

struct StudioFollowingShelves: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore

    @ViewBuilder var body: some View {
        let artists = recommendations.subscriptions
        if !artists.isEmpty {
            StudioShelf(title: .followedArtists) {
                ForEach(artists) { artist in
                    NavigationLink(value: AppRoute.artist(ArtistLink(name: artist.name, deezerID: artist.deezerID))) {
                        StudioCard(title: artist.name, detail: localization[.studioArtist]) {
                            StudioCover(track: .picture(artist.cover, seed: artist.name), size: .card)
                                .clipShape(Circle())
                        }
                    }
                    .buttonStyle(.pressable)
                }
            }
            let keys = Set(artists.map(\.key)), ids = Set(artists.compactMap(\.deezerID))
            let releases = recommendations.releases.lazy.filter {
                keys.contains(Credits.key($0.artist)) || $0.artistID.map(ids.contains) == true
            }.prefix(16)
            if !releases.isEmpty {
                StudioShelf(title: .newReleases, route: .releases) {
                    ForEach(Array(releases)) { item in
                        FollowedReleaseLink(item: item) {
                            StudioCard(title: item.release.title, detail: item.artist) {
                                StudioCover(track: .picture(item.release.cover, seed: item.release.title), size: .card)
                            }
                        }
                    }
                }
            }
        }
    }
}
