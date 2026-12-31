import SwiftUI

/// How the swipes over a song look, also in the queue, which is a `List` of the system.
extension RowAction {
    @MainActor
    static func playNext(_ localization: LocalizationManager, perform: @escaping () -> Void) -> RowAction {
        RowAction(
            title: localization[.playNext], symbolName: "text.line.first.and.arrowtriangle.forward", color: .blue,
            perform: perform
        )
    }

    @MainActor
    static func like(isLiked: Bool, _ localization: LocalizationManager, perform: @escaping () -> Void) -> RowAction {
        RowAction(
            title: localization[isLiked ? .unlike : .like], symbolName: isLiked ? "heart.slash" : "heart", color: .pink,
            isFavoriteAction: true,
            perform: perform
        )
    }
}

/// The swipes that all lists of songs share. To the right the song plays next, further on it goes to the end of the queue.
/// To the left it leaves the playlist, or changes its place among the favorites.
struct TrackSwipes: ViewModifier {
    @Environment(\.engine) private var audio
    @Environment(\.libraryActions) private var library
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var toasts: ToastCenter

    /// Nil for a song without a file on this device.
    let track: Track?
    let isLiked: Bool
    /// The row has a heart, which shows by itself what the swipe did.
    var hasHeart = false
    /// Only in a playlist of the user.
    var onRemove: (() -> Void)? = nil

    func body(content: Content) -> some View {
        content.rowSwipe(right: track.map(playNext), farRight: track.map(enqueue), left: removal ?? track.map(like))
    }

    private func playNext(_ track: Track) -> RowAction {
        .playNext(localization) {
            queue(track, .playsNext, symbolName: "text.line.first.and.arrowtriangle.forward") { audio?.playNext(track) }
        }
    }

    private func enqueue(_ track: Track) -> RowAction {
        RowAction(title: localization[.addToQueue], symbolName: "text.line.last.and.arrowtriangle.forward", color: .orange) {
            queue(track, .playsLast, symbolName: "text.line.last.and.arrowtriangle.forward") { audio?.enqueue(track) }
        }
    }

    /// Into silence the song starts at once, and the one that plays stays where it is. Both can be seen without a message.
    private func queue(_ track: Track, _ message: L10nKey, symbolName: String, _ change: () -> Void) {
        let current = audio?.currentTrack?.id
        change()
        if let current, current != track.id { toasts.show(localization[message], symbolName: symbolName) }
    }

    private func like(_ track: Track) -> RowAction {
        .like(isLiked: isLiked, localization) {
            guard let library else { return }
            Task {
                await library.toggle(track.id)
                let isNowLiked = library.data.favorites.contains(track.id)
                // Removing a favorite has its own undo action, shared by every surface.
                if !hasHeart, isNowLiked, !isLiked {
                    toasts.show(localization[.liked], symbolName: "heart.fill", feedback: false)
                }
            }
        }
    }

    private var removal: RowAction? {
        onRemove.map {
            RowAction(
                title: localization[.removeFromPlaylist], symbolName: "trash", color: .red, isDestructive: true, perform: $0
            )
        }
    }
}
