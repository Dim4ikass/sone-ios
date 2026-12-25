import SwiftUI

/// Where the mini player lies on the screen. The player grows out of there and goes back in.
@MainActor
final class PlayerDock: ObservableObject {
    /// Above the tab bar.
    @Published var tabFrame = CGRect.zero
    /// On the screens that were opened from the menu of the profile.
    @Published var menuFrame = CGRect.zero
    /// Not published here: the frames change with every step of a screen that slides, the flight only at its ends.
    let flight = CoverFlight()
}

/// The one cover that both players share is on its way between them, see `PlayerLayer`.
@MainActor
final class CoverFlight: ObservableObject {
    @Published var isRunning = false
}

/// For the cover in the mini player: its place stays empty while the cover is away, so there are never two of them.
struct FliesToPlayer: ViewModifier {
    @EnvironmentObject private var flight: CoverFlight

    func body(content: Content) -> some View {
        content
            .opacity(flight.isRunning ? 0 : 1)
            // The change happens below the flying cover and must not be seen as a fade.
            .animation(nil, value: flight.isRunning)
    }
}
