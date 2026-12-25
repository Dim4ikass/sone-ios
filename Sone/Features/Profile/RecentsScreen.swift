import SwiftUI

/// Played songs, each one once, the last one first.
struct RecentsScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var stats: ListeningStatsService

    var body: some View {
        ScreenScaffold(title: localization[.recents]) {
            if stats.recent.isEmpty {
                EmptyStateView(symbolName: "clock", title: localization[.emptyList], text: localization[.recentsEmpty])
            } else {
                TrackList(tracks: stats.recent, queue: stats.recent)
            }
        }
        .historyTask(id: 0) { await stats.loadRecent() }
    }
}
