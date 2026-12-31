import SwiftUI

/// Read the originating mix only when its menu opens. A song can appear in more than one mix.
struct MixTrackActions: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var search: SearchStore
    @EnvironmentObject private var toasts: ToastCenter
    let track: Track
    var leavePanel: (() -> Void)?

    private var source: Mix? {
        let route = router.menuPath.last ?? router.menuRoot ?? router[path: router.tab].last
        guard case .mix(let kind) = route else { return nil }
        return recommendations.mixes.first { $0.kind == kind && $0.tracks.contains { $0.id == track.id } }
    }

    var body: some View {
        if let source {
            if let leavePanel {
                StudioActionRow(symbol: "info.circle", title: .mixWhyTitle) {
                    leavePanel()
                    explain(source)
                }
                StudioActionRow(symbol: "magnifyingglass", title: .mixVersions) {
                    leavePanel()
                    findVersions()
                }
            } else {
                Button { explain(source) } label: { Label(localization[.mixWhyTitle], systemImage: "info.circle") }
                Button(action: findVersions) { Label(localization[.mixVersions], systemImage: "magnifyingglass") }
            }
        }
    }

    private func explain(_ mix: Mix) {
        let message: String
        if let artist = track.artist.flatMap(Credits.primary),
           TasteFeedback.weight(artist: artist, title: track.title) > 0 {
            message = String(format: localization[.mixPositive], artist)
        } else if library.data.favorites.contains(track.id) && !mix.kind.discovery {
            message = localization[.mixLikedTitle]
        } else {
            message = mix.explanation(localization)
        }
        toasts.show(message, symbolName: "info.circle")
    }

    private func findVersions() {
        search.filter = .all
        search.query = SongText.query(track.artist.flatMap(Credits.primary) ?? "", MixIdentity.originalTitle(track.title))
        router.isPlayerPresented = false
        router[path: .search] = []
        router.select(.search)
    }
}
