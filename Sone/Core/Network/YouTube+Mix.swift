import Foundation

/// The endless list that YouTube makes out of one video.
extension YouTube {
    /// Videos that are too short or too long for a song. A mix also contains whole concerts.
    private static let lengths: ClosedRange<TimeInterval> = 60...900

    /// Without the video itself.
    func mix(of id: String) async throws -> [OnlineTrack] {
        guard Self.isID(id) else { throw OnlineFailure.unavailable }
        let answer = try await post("next", ["videoId": id, "playlistId": "RD" + id], as: Self.web)
        let playlist = answer["contents"]["twoColumnWatchNextResults"]["playlist"]["playlist"]
        return playlist["contents"].list.compactMap { row in
            let video = row["playlistPanelVideoRenderer"]
            guard let found = video["videoId"].string, Self.isID(found), found != id, let title = video["title"]["simpleText"].string,
                  let length = video["lengthText"]["simpleText"].string.flatMap(Self.seconds), Self.lengths.contains(length)
            else { return nil }
            return OnlineTrack(
                youtube: found, title: title, channel: video["shortBylineText"]["runs"].list.first?["text"].string ?? "",
                duration: length
            )
        }
    }
}
