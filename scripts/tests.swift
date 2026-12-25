// Runs on Windows with `powershell -File scripts/typecheck.ps1 -Tests`: the real code of the app, linked with the stubs of
// the Apple frameworks. No pictures, no sound, no interface. Lies outside of Sone/, so it is never part of the app.
import Foundation

private var failures = 0

private func check(_ isTrue: Bool, _ name: String) {
    if !isTrue { failures += 1 }
    print(isTrue ? "ok   " : "FAIL ", name)
}

// MARK: - Collage of the mixes by genre

private func song(_ number: Int, cover: String?, file: String? = nil) -> Track {
    Track(id: "\(number)", source: .online(OnlineReference(site: .deezer, id: "\(number)")), title: "Song \(number)",
          artist: "Artist \(number)", duration: 200, coverName: file, coverURL: cover)
}

private func cover(_ number: Int) -> String { "https://cdn-images.dzcdn.net/images/cover/\(number)/1000x1000-000000-80-0-0.jpg" }

/// What `ArtCover` relies on: four different covers, or at most one song.
private func isSound(_ art: CoverArt) -> Bool {
    guard let covers = art.collage else { return art.tracks.count <= 1 }
    return covers.count == 4 && Set(covers.map { $0.coverName ?? $0.coverURL ?? "" }).count == 4
        && covers.allSatisfy { $0.coverName?.isEmpty == false || $0.coverURL.map(RemoteCovers.isAllowed) == true }
}

private func testCollages() {
    let broken: [String?] = [nil, "", " ", "https://", "http://cdn-images.dzcdn.net/a.jpg", "https://example.com/a.jpg", "::%%"]
    check(MixKind.genres.count == 6, "six mixes by genre")
    check(Set(MixKind.allCases.map(\.id)).count == MixKind.allCases.count, "every mix has an id of its own")
    for kind in MixKind.genres {
        var isGood = true
        for count in 0...GenreMixes.length {
            let distinct = Mix(kind: kind, tracks: (0..<count).map { song($0, cover: cover($0)) })
            let same = Mix(kind: kind, tracks: (0..<count).map { song($0, cover: cover(0)) })
            let mixed = Mix(kind: kind, tracks: (0..<count).map { song($0, cover: $0 % 3 == 0 ? cover($0) : broken[$0 % broken.count]) })
            let bad = Mix(kind: kind, tracks: (0..<count).map { song($0, cover: broken[$0 % broken.count]) })
            let arts = [distinct, same, mixed, bad].map { CoverArt(collageOf: $0.tracks) }
            isGood = isGood && arts.allSatisfy(isSound)
                && (arts[0].collage != nil) == (count >= 4)
                && arts[0].collage?.map(\.id) ?? ["0", "1", "2", "3"] == ["0", "1", "2", "3"]
                && arts[1].collage == nil && arts[3].collage == nil
                && arts.allSatisfy { $0.tracks.isEmpty == (count == 0) }
        }
        check(isGood, "\(kind.rawValue): collage of 0...\(GenreMixes.length) songs with good, equal, broken and empty covers")
    }
    check(CoverArt(collageOf: [song(0, cover: nil), song(1, cover: "::%%"), song(2, cover: cover(2))]).tracks.map(\.id) == ["2"],
          "one good cover stands alone instead of the drawn one")
    check(CoverArt(collageOf: (0..<5).map { song($0, cover: nil, file: "\($0).jpg") }).collage?.count == 4, "covers of files")
    check((0...6).allSatisfy { count in
        (CoverArt(tracks: (0..<count).map { song($0, cover: nil) }).collage?.count ?? 4) == 4
    }, "a collage never has fewer than four quarters")
    check(broken.compactMap { $0 }.allSatisfy { address in
        !RemoteCovers.isAllowed(address)
            && CoverImageCache.Size.allCases.allSatisfy { !CoverAddress.candidates(address, for: $0).isEmpty }
    }, "broken addresses are refused")
}

// MARK: - Liked songs of Exportify

private let csv = """
Track URI,Track Name,Album Name,Artist Name(s),Duration (ms)
spotify:track:0000000000000000000001,One,Album,Artist,200000
"""

/// An archive whose files are only stored, not packed.
private func zip(_ names: [String]) -> Data {
    func bytes(_ value: Int, _ count: Int) -> [UInt8] { (0..<count).map { UInt8(value >> ($0 * 8) & 0xFF) } }
    let content = [UInt8](csv.utf8)
    let checksum = Int(~content.reduce(~UInt32(0)) { crc, byte in
        (0..<8).reduce(crc ^ UInt32(byte)) { value, _ in value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1 }
    })
    var files: [UInt8] = []
    var table: [UInt8] = []
    for name in names {
        let path = [UInt8](name.utf8)
        let common = bytes(0x800, 2) + bytes(0, 2) + bytes(0, 4) + bytes(checksum, 4) + bytes(content.count, 4)
            + bytes(content.count, 4) + bytes(path.count, 2) + bytes(0, 2)
        table += bytes(0x0201_4B50, 4) + bytes(20, 2) + bytes(20, 2) + common + bytes(0, 10) + bytes(files.count, 4) + path
        files += bytes(0x0403_4B50, 4) + bytes(20, 2) + common + path + content
    }
    return Data(files + table + bytes(0x0605_4B50, 4) + bytes(0, 4) + bytes(names.count, 2) + bytes(names.count, 2)
        + bytes(table.count, 4) + bytes(files.count, 4) + bytes(0, 2))
}

private func testLikedSongs() throws {
    let liked = [
        "liked_songs.csv", "Liked_Songs.csv", "Liked Songs.csv", "LIKED-SONGS.CSV", "  Liked__Songs .csv", "Lieblingssongs.csv",
        "export/Lieblingssongs.csv", "a/b/LIEBLINGSSONGS.csv", "export\\Lieblingssongs.csv", "Любимые_треки.csv", "любимые-треки.csv",
        "export/Любимые.csv", "Saved_Tracks.csv", "favorites.csv", "Favoriten.csv", "My_Music.csv", "Liked_Songs (1).csv", "Lieblingssongs"
    ]
    for name in liked { check(LikedSongs.isName(name), "liked: \(name)") }
    let others = [
        "", ".csv", "liked.csv", "Liked_Songs_2020.csv", "My_Liked_Songs.csv", "Lieblingssongs/Rock.csv", "Любимые_песни_лета.csv",
        "Favorites 2.csv", "(1).csv"
    ]
    for name in others { check(!LikedSongs.isName(name), "playlist: \(name)") }

    // The way of a whole archive. The names in it stay apart from their folders.
    for name in ["liked_songs.csv", "Lieblingssongs.csv", "export/Lieblingssongs.csv", "Любимые_треки.csv"] {
        let profile = try PlaylistImporter.profile(zip: zip([name, "export/Road_Trip.csv"]), name: "spotify")
        check(profile.liked.map(\.title) == ["One"] && profile.playlists.map(\.title) == ["Road Trip"], "ZIP with \(name)")
    }
    let plain = try PlaylistImporter.profile(zip: zip(["Lieblingssongs/Rock.csv"]), name: "spotify")
    check(plain.liked.isEmpty && plain.playlists.map(\.title) == ["Rock"], "ZIP: a folder says nothing about its files")
}

@main
enum Tests {
    static func main() throws {
        testCollages()
        try testLikedSongs()
        print(failures == 0 ? "all tests passed" : "\(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }
}
