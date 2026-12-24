import Foundation

/// Asked before a playlist gets a song for the second time.
struct DuplicateQuestion: Equatable {
    let id = UUID()
    /// The screen that shows it, see `duplicateQuestions()`.
    let host: UUID?
    let playlistID: String
    /// Everything that is to be added, also what is new to the playlist.
    let tracks: [String]
    let found: PlaylistDuplicates
    let onDone: @MainActor () -> Void

    static func == (left: DuplicateQuestion, right: DuplicateQuestion) -> Bool { left.id == right.id }
}

extension LibraryStore {
    /// Adds songs to a playlist at once, or asks first if it has some of them already.
    /// - Parameter onDone: Runs when the songs were added, or skipped by the user.
    func offer(_ tracks: [String], toPlaylist id: String, onDone: @escaping @MainActor () -> Void = {}) async {
        // If the check fails, adding will report the same problem.
        let found = (try? await db.duplicates(of: tracks, inPlaylist: id)) ?? PlaylistDuplicates()
        if found.all.isEmpty {
            if await add(tracks, toPlaylist: id) { onDone() }
        } else {
            duplicateQuestion = DuplicateQuestion(
                host: duplicateHosts.last, playlistID: id, tracks: tracks, found: found, onDone: onDone
            )
        }
    }

    /// - Parameter addsAnyway: Otherwise only the songs are added that the playlist does not have.
    func answer(_ question: DuplicateQuestion, addsAnyway: Bool) async {
        let skipped = addsAnyway ? [] : question.found.all
        let tracks = question.tracks.filter { !skipped.contains($0) }
        guard !tracks.isEmpty else { return question.onDone() }
        let isDone = await change {
            try await $0.add(tracks, toPlaylist: question.playlistID, moving: addsAnyway ? question.found.same : [])
        }
        if isDone { question.onDone() }
    }

    /// Returns how many entries have gone, or nil when that failed.
    func removeDuplicates(fromPlaylist id: String) async -> Int? {
        var count = 0
        let isDone = await change { count = try await $0.removeDuplicates(inPlaylist: id) }
        return isDone ? count : nil
    }
}
