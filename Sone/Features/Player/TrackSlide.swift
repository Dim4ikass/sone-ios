import SwiftUI

/// Cover or title of the current track. The next track pushes it out to the left, the previous one to the right.
///
/// All of them lie side by side on a strip, and only the strip moves. So several quick steps run into each other
/// without a jump, and every track leaves in the direction in which the strip goes.
struct TrackSlide<Content: View>: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Tracks that may still be on their way out. More of them would only cost memory.
    private static var pageLimit: Int { 4 }

    private struct Page: Identifiable {
        let id: Int
        /// Place on the strip, in widths.
        let place: Int
        let track: Track?
    }

    private let track: Track?
    private let gap: CGFloat
    private let content: (Track?) -> Content

    @State private var pages: [Page]
    @State private var place: CGFloat = 0
    @State private var width: CGFloat = 0

    /// - Parameter gap: Way beyond the own width, to the edge behind which nothing can be seen anymore.
    init(track: Track?, gap: CGFloat = 0, @ViewBuilder content: @escaping (Track?) -> Content) {
        self.track = track
        self.gap = gap
        self.content = content
        _pages = State(initialValue: [Page(id: 0, place: 0, track: track)])
    }

    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(pages) { page in
                // The current track may get a better title or cover while it is shown.
                content(page.track?.id == track?.id ? track : page.track)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .offset(x: CGFloat(page.place) * step)
                    .transition(reduceMotion ? .opacity : .identity)
                    .accessibilityHidden(page.id != pages.last?.id)
            }
        }
        .offset(x: -place * step)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { geometry in
            geometry.size.width
        } action: { newWidth in
            width = newWidth
        }
        .onChange(of: track?.id) { _, _ in turn() }
    }

    private var step: CGFloat { width + gap }

    private func turn() {
        guard let last = pages.last else { return }
        if reduceMotion {
            withAnimation(Motion.reveal) { pages = [Page(id: last.id + 1, place: last.place, track: track)] }
            return
        }
        let next = Page(id: last.id + 1, place: last.place + (audio.queue.isSteppingBack ? -1 : 1), track: track)
        pages = pages.filter { $0.place != next.place }.suffix(Self.pageLimit - 1) + [next]
        withAnimation(Motion.smooth) {
            place = CGFloat(next.place)
        } completion: {
            guard pages.last?.id == next.id else { return }
            withAnimation(Motion.snappy) { pages = [next] }
        }
    }
}
