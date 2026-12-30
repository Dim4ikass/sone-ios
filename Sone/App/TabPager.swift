import SwiftUI

/// Moves the pages of the tabs with the finger. Only the few views that move observe it, so that the screens
/// themselves are not built again with every step.
@MainActor
final class TabPager: ObservableObject {
    /// How far the current page has been pulled to the side.
    @Published var shift: CGFloat = 0
    /// The page that looks in from the side, and the side: 1 is the right one.
    @Published private(set) var neighbor: (tab: AppTab, side: CGFloat)?
    @Published var width: CGFloat = 1

    /// Where the current page can be seen, also in the middle of an animation.
    let live = LiveValue()

    /// Tells a finished animation whether another swipe has begun since.
    private var generation = 0
    private var origin: CGFloat = 0

    func begin(_ tab: AppTab, side: CGFloat) {
        generation += 1
        origin = 0
        neighbor = (tab, side)
    }

    /// A tap takes priority over a swipe that is still settling.
    func cancelSwipe() {
        guard neighbor != nil else { return }
        generation += 1
        origin = 0
        neighbor = nil
        shift = 0
    }

    /// Takes hold of pages that are still sliding. False if they stand still.
    func catchPages() -> Bool {
        guard neighbor != nil, abs(live.value) > 1 else { return false }
        generation += 1
        live.grab()
        origin = live.grabbed
        shift = origin
        return true
    }

    /// The finger cannot pull the neighbor away from its side.
    func drag(to translation: CGFloat) {
        guard let neighbor else { return }
        let place = origin + translation
        shift = neighbor.side > 0 ? min(0, max(-width, place)) : max(0, min(width, place))
    }

    /// Slides to the neighbor or back again. `select` makes the neighbor the current tab.
    func end(_ value: PanValue?, reduced: Bool, select: (AppTab) -> Void) {
        guard let neighbor else { return }
        let velocity = value?.velocity.x ?? 0
        let isFar = -neighbor.side * Motion.projected(shift, velocity: velocity) > width / 2
        let isTaken = value != nil && isFar
        let distance = (isTaken ? -neighbor.side * width : 0) - shift
        generation += 1
        let current = generation
        withAnimation(reduced ? nil : Motion.release(velocity: velocity, distance: distance, duration: 0.28)) {
            if isTaken {
                self.neighbor = (previousTab(of: neighbor.tab, side: neighbor.side), -neighbor.side)
                select(neighbor.tab)
            }
            shift = 0
        } completion: { [weak self] in
            if self?.generation == current { self?.neighbor = nil }
        }
    }

    /// How far the page of a tab lies to the side.
    func place(of tab: AppTab, current: AppTab) -> CGFloat {
        if tab == current { return shift }
        guard let neighbor, neighbor.tab == tab else { return 0 }
        return shift + neighbor.side * width
    }

    private func previousTab(of tab: AppTab, side: CGFloat) -> AppTab {
        tab.neighbor(side: -side) ?? tab
    }
}

extension AppTab {
    /// The tab beside this one: 1 is the right side, -1 the left one.
    func neighbor(side: CGFloat) -> AppTab? {
        guard let index = Self.allCases.firstIndex(of: self) else { return nil }
        let place = index + (side > 0 ? 1 : -1)
        return Self.allCases.indices.contains(place) ? Self.allCases[place] : nil
    }
}

/// Puts the page of a tab at its place and shows it only while it is needed.
struct TabPagePlace: ViewModifier {
    @ObservedObject private var pager: TabPager
    private let tab: AppTab
    private let current: AppTab

    init(pager: TabPager, tab: AppTab, current: AppTab) {
        self.pager = pager
        self.tab = tab
        self.current = current
    }

    func body(content: Content) -> some View {
        let isCurrent = tab == current
        let isNeighbor = !isCurrent && pager.neighbor?.tab == tab
        let place = pager.place(of: tab, current: current)
        content
            .environment(\.tabPresence, isCurrent ? .shown : isNeighbor ? .beside : .hidden)
            // The wallpaper of the page stands still, see `StillBackground`, and must not reach the page beside it.
            .clipShape(PageShape())
            .offset(x: place)
            .reports(place, to: isCurrent ? pager.live : nil)
            // The screens fade in by themselves, see `tabEntrance`. The background must not fade.
            .opacity(isCurrent || isNeighbor ? 1 : 0)
            .allowsHitTesting(isCurrent)
            .accessibilityHidden(!isCurrent)
            .zIndex(isCurrent ? 1 : 0)
    }
}

/// As wide as the page, but without an edge above and below, where the content reaches under the bars of the system.
private struct PageShape: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect.insetBy(dx: 0, dy: -400))
        return path
    }
}

/// Keeps the background where it is while the page above it moves.
struct StillBackground: ViewModifier {
    @EnvironmentObject private var pager: TabPager
    @EnvironmentObject private var router: AppRouter

    let tab: AppTab

    func body(content: Content) -> some View {
        content.offset(x: -pager.place(of: tab, current: router.tab))
    }
}
