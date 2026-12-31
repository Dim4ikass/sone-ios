import SwiftUI

/// What the history and the favorites know about one song of an artist.
struct ArtistPlay {
    let id: String
    /// Nil when the song cannot be played on this device. It still counts in the numbers.
    let track: Track?
    let plays: Int
    let seconds: Double
    let isLiked: Bool
}

/// The listener's own numbers for one artist, all from this device.
struct ArtistListening {
    private static let favoriteLimit = 5

    let plays: Int
    let minutes: Int
    /// Different songs that were heard.
    let songs: Int
    /// Liked songs first, then songs that were played again and again.
    let favorites: [Track]

    var isEmpty: Bool { plays == 0 && favorites.isEmpty }

    init(_ records: [ArtistPlay]) {
        plays = records.reduce(0) { $0 + $1.plays }
        minutes = Int((records.reduce(0) { $0 + $1.seconds } / 60).rounded())
        songs = records.filter { $0.plays > 0 }.count
        // One play alone does not make a favorite.
        favorites = records.filter { $0.track != nil && ($0.isLiked || $0.plays > 1) }
            .sorted { first, second in
                if first.isLiked != second.isLiked { return first.isLiked }
                if first.plays != second.plays { return first.plays > second.plays }
                if first.seconds != second.seconds { return first.seconds > second.seconds }
                return first.id < second.id
            }
            .prefix(Self.favoriteLimit)
            .compactMap(\.track)
    }
}

extension LibraryDatabase {
    /// Joint tracks count for each of their artists, like in `librarySongs`.
    func artistListening(of name: String) throws -> ArtistListening {
        let key = Credits.key(name)
        let credits = try credits()
        let records = try open().rows("""
        SELECT \(Self.trackColumns),h.plays,h.secs,fav.track_id IS NOT NULL AS liked FROM tracks t
        LEFT JOIN (
          SELECT track_id,count(*) AS plays,total(listened_sec) AS secs FROM play_history
          WHERE track_id IS NOT NULL GROUP BY track_id
        ) h ON h.track_id=t.id
        LEFT JOIN favorites fav ON fav.track_id=t.id
        WHERE h.track_id IS NOT NULL OR fav.track_id IS NOT NULL
        """).compactMap { row -> ArtistPlay? in
            guard let id = row["id"],
                  credits.split(row["artist"] ?? "").contains(where: { Credits.key($0) == key }) else { return nil }
            return ArtistPlay(
                id: id, track: Self.track(row), plays: Int(row["plays"] ?? "") ?? 0,
                seconds: Double(row["secs"] ?? "") ?? 0, isLiked: row["liked"] == "1"
            )
        }
        return ArtistListening(records)
    }
}

/// Numbers and favorite songs of the listener. Only for an artist with something to tell, see `isEmpty`.
struct ArtistListeningSection: View {
    @EnvironmentObject private var localization: LocalizationManager

    let listening: ArtistListening
    let studio: Bool

    private struct Figure: Identifiable {
        let id: L10nKey
        let value: String
    }

    init(listening: ArtistListening, studio: Bool = false) {
        self.listening = listening
        self.studio = studio
    }

    var body: some View {
        if listening.plays > 0 {
            SectionView(localization[.artistPhaseStats]) {
                if studio { numbers } else { numbers.padding(Metrics.margin).glassPanel() }
            }
        }
        if !listening.favorites.isEmpty {
            SectionView(localization[.artistPhaseFavorites]) {
                if studio {
                    StudioExploreTracks(tracks: listening.favorites)
                } else {
                    TrackList(tracks: listening.favorites, queue: listening.favorites, linksArtist: false)
                }
            }
        }
    }

    private var numbers: some View {
        let figures = [
            Figure(id: .artistPhasePlays, value: listening.plays.formatted(.number.locale(localization.locale))),
            Figure(id: .artistPhaseTime, value: localization.listeningTime(listening.minutes)),
            Figure(id: .artistPhaseSongs, value: listening.songs.formatted(.number.locale(localization.locale)))
        ]
        // Large type or a long language puts the numbers below each other.
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Metrics.gap) {
                ForEach(figures) { figure in
                    number(figure).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            VStack(alignment: .leading, spacing: Metrics.gap) {
                ForEach(figures) { figure in number(figure) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func number(_ figure: Figure) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(figure.value).font(.title3.weight(.bold)).monospacedDigit()
            Text(localization[figure.id]).font(.caption).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
