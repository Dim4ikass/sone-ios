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

        fileprivate var moves: Bool {
            if case .page = self { return false }
            return true
        }

        fileprivate var duration: TimeInterval {
            switch self {
            case .text(let duration): return min(0.16, duration)
            case .thumbnail: return 0.12
            case .page: return 0.16
            }
        }
    }

    @Environment(\.engine) private var audio
    @Environment(\.accessibilityReduceMotion) private var reduced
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
        let entering = !reduced && !landed && track?.id != displayed && style.moves
        let direction: CGFloat = audio?.queue.isSteppingBack == true ? -1 : 1
        content(track)
            .id(track?.id)
            .transition(.identity)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(entering ? 0.84 : 1)
            .offset(x: entering ? direction * 5 : 0)
            .onChange(of: track?.id) { _, newID in
                if let handover { taken = handover.number }
                withAnimation(entering ? .easeOut(duration: style.duration) : nil) { displayed = newID }
            }
    }
}
