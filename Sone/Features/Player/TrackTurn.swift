import SwiftUI

/// Changes what is shown of the current track in its place: the old one goes while the new one comes.
///
/// There are never more than these two. A tap in the middle of a change drops the older one at once and begins again
/// with the newer one, so quick steps never pile up.
struct TrackTurn<Content: View>: View {
    enum Style {
        /// Two texts would mix, so both fade.
        case text(duration: TimeInterval)
        /// The new cover fades in above the old one, and the place is never empty.
        case thumbnail
        /// The page of the large cover: a short way to the side together with the fade.
        case page

        fileprivate var animation: Animation {
            switch self {
            case .text(let duration): return .easeOut(duration: duration)
            case .thumbnail: return .easeOut(duration: 0.14)
            case .page: return .easeOut(duration: 0.22)
            }
        }
    }

    @Environment(\.engine) private var audio
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Page: Identifiable {
        let id: Int
        let track: Track?
    }

    private let track: Track?
    private let style: Style
    private let content: (Track?) -> Content

    /// The current page is the last one. Behind it there is at most one that is on its way out.
    @State private var pages: [Page]
    /// Follows the number of the current page with an animation. The way between two numbers is the change.
    @State private var place: CGFloat = 0
    @State private var side: CGFloat = 1

    init(track: Track?, style: Style, @ViewBuilder content: @escaping (Track?) -> Content) {
        self.track = track
        self.style = style
        self.content = content
        _pages = State(initialValue: [Page(id: 0, track: track)])
    }

    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(pages) { page in
                // The current track may get a better title or cover while it is shown.
                content(page.track?.id == track?.id ? track : page.track)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .modifier(PageTurn(place: place, page: page.id, last: pages.last?.id ?? 0, side: side, look: look))
                    .transition(.identity)
                    .accessibilityHidden(page.id != pages.last?.id)
                    .allowsHitTesting(page.id == pages.last?.id)
            }
        }
        .onChange(of: track?.id) { _, _ in turn() }
    }

    private var look: PageTurn.Look {
        switch style {
        case .text: return .fade
        case .thumbnail: return .cover
        case .page: return reduceMotion ? .cover : .page
        }
    }

    private func turn() {
        guard let last = pages.last else { return }
        let next = Page(id: last.id + 1, track: track)
        pages = [last, next]
        side = audio?.queue.isSteppingBack == true ? -1 : 1
        withAnimation(style.animation) {
            place = CGFloat(next.id)
        } completion: {
            if pages.last?.id == next.id { pages = [next] }
        }
    }
}

/// How one of both pages looks in the middle of the change. Only opacity and transform, the layout stays as it is.
private struct PageTurn: ViewModifier, Animatable {
    enum Look {
        case fade, cover, page
    }

    private var place: CGFloat
    private let page: Int
    private let last: Int
    private let side: CGFloat
    private let look: Look

    private static var distance: CGFloat { 28 }

    init(place: CGFloat, page: Int, last: Int, side: CGFloat, look: Look) {
        self.place = place
        self.page = page
        self.last = last
        self.side = side
        self.look = look
    }

    var animatableData: CGFloat {
        get { place }
        set { place = newValue }
    }

    func body(content: Content) -> some View {
        // After a quick tap the place still lags behind the last page but one. That counts as the very beginning.
        let part = min(1, max(0, place - CGFloat(last - 1)))
        let isNew = page == last
        let hidden = isNew ? 1 - part : part
        content
            .scaleEffect(look == .page ? 1 - 0.05 * hidden : 1)
            .offset(x: look == .page ? Self.distance * side * (isNew ? hidden : -hidden) : 0)
            .opacity(isNew || look != .cover ? 1 - hidden : 1)
    }
}
