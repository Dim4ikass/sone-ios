import AppIntents
import Foundation

private struct UnavailableSong: LocalizedError {
    var errorDescription: String? { String(localized: "Can't update this song in Sone right now.") }
}

// Both targets describe the same actions. AudioPlaybackIntent routes execution
// to the app that owns the queue, without copying song data to a shared store.
struct SoneFavoriteIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Favorite song"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !SONE_CONTROLS_EXTENSION
        guard await AppContainer.playingApp?.applyFeedback(.favorite) == true else { throw UnavailableSong() }
        #endif
        return .result()
    }
}

struct SoneHideIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Don't suggest song"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !SONE_CONTROLS_EXTENSION
        guard await AppContainer.playingApp?.applyFeedback(.hide) == true else { throw UnavailableSong() }
        #endif
        return .result()
    }
}
