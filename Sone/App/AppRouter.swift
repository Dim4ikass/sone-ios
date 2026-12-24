import Combine
import Foundation

enum AppTab: Hashable {
    case home
    case search
    case library
}

/// Leads to the page of an artist. The number is known when the link comes from Deezer.
struct ArtistLink: Identifiable, Hashable {
    let name: String
    var deezerID: Int64? = nil
    var id: String { "\(name)-\(deezerID ?? 0)" }
}

@MainActor
final class AppRouter: ObservableObject {
    @Published var tab: AppTab = .home
    @Published var isPlayerPresented = false
    /// The mini player that the full-screen player grows out of. Every screen has its own.
    @Published private(set) var playerSource: UUID?
    /// Opens over the tabs.
    @Published var artist: ArtistLink?

    func openPlayer(from source: UUID) {
        playerSource = source
        isPlayerPresented = true
    }
}
