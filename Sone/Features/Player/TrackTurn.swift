import SwiftUI

/// A change that has been shown already, by a cover that came in below the finger.
struct TrackHandover {
    /// Grows with every change, so that each one is taken over only once.
    let number: Int
    let track: Track?
}

/// Render only the committed identity. An outgoing page must not linger underneath a new
/// title, even when the new artwork is still loading or rapid skips interrupt a transition.
struct TrackTurn<Content: View>: View {
    enum Style {
        case text(duration: TimeInterval)
        case thumbnail
        case page

        fileprivate var isPage: Bool {
            if case .page = self { return true }
            return false
        }

        fileprivate var duration: TimeInterval {
            switch self {
            case .text(let duration): return min(0.16, duration)
            case .thumbnail: return 0.14
            case .page: return 0.22
            }
        }
    }

    @Environment(\.engine) private var audio
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.visualsPaused) private var paused
    @State private var displayed: Track.ID?
    @State private var taken = 0

    let track: Track?
    let handover: TrackHandover?
    let style: Style
    let content: (Track?) -> Content

    init(track: Track?, handover: TrackHandover? = nil, style: Style, @ViewBuilder content: @escaping (Track?) -> Content) {
        self.track = track
        self.handover = handover
        self.style = style
        self.content = content
        _displayed = State(initialValue: track?.id)
    }

    var body: some View {
        let landed = handover?.number != taken && handover?.track?.id == track?.id
        let entering = !reduced && !paused && !landed && track?.id != displayed
        let direction: CGFloat = audio?.queue.isSteppingBack == true ? -1 : 1
        let shift = entering && !style.isPage
        content(track)
            .id(track?.id)
            .transition(.identity)
            .environment(\.coverEntrance, CoverEntrance(entering: entering && style.isPage, back: direction < 0))
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(shift ? 0.84 : 1)
            .offset(x: shift ? direction * 5 : 0)
            .onChange(of: track?.id) { _, newID in
                if let handover { taken = handover.number }
                withAnimation(entering ? .easeOut(duration: style.duration) : nil) { displayed = newID }
            }
    }
}
