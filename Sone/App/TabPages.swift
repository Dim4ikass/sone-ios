import SwiftUI

/// All three tabs lie on top of each other and only one is visible, so that each keeps its place. The bars float above.
/// A swipe to the side leads to the next tab, a swipe from the left edge of the first one opens the menu.
struct TabPages: View {
    @EnvironmentObject private var router: AppRouter

    let pager: TabPager
    let drawer: DrawerPull

    private enum Drag {
        case pages, menu
    }

    /// A tab is built when it is needed for the first time.
    @State private var visited: Set<AppTab> = []
    @State private var barHeight: CGFloat = 0
    @State private var barDrop: CGFloat = 0
    @State private var drag: Drag?

    /// Belongs to the menu, whatever lies there.
    private static let edge: CGFloat = 30

    var body: some View {
        ZStack {
            ForEach(AppTab.allCases, id: \.self) { tab in
                if tab == router.tab || visited.contains(tab) { page(tab) }
            }
        }
        .environment(\.barHeight, barHeight)
        .onGeometryChange(for: CGFloat.self) { geometry in
            // Leave room for the home indicator and keep the original position on flat screens.
            min(15, max(0, geometry.safeAreaInsets.bottom - 19))
        } action: { drop in
            barDrop = drop
        }
        .gesture(DirectionalPan(axis: .horizontal, canBegin: begin, onChange: move, onEnd: end))
        .onGeometryChange(for: CGFloat.self) { geometry in
            geometry.size.width
        } action: { width in
            pager.width = max(1, width)
        }
        .overlay {
            // The end of a list must not mix with the title of the track and the names of the tabs.
            BarFade(barHeight: barHeight)
        }
        .overlay {
            bars
                .padding(.bottom, -barDrop)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                // The keyboard may cover them. Above it they would take the space of the results.
                .ignoresSafeArea(.keyboard, edges: .bottom)
        }
        .onChange(of: router.tab, initial: true) { _, tab in visited.insert(tab) }
        .task {
            // A page that is built in the middle of the first swipe would make it stumble.
            for tab in AppTab.allCases where !visited.contains(tab) {
                // One after the other, so that no frame has to build two of them.
                guard (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
                visited.insert(tab)
            }
        }
    }

    private func page(_ tab: AppTab) -> some View {
        NavigationStack(path: $router[path: tab]) {
            firstScreen(of: tab)
                .navigationDestination(for: AppRoute.self) { route in RouteView(route: route) }
        }
        .modifier(TabPagePlace(pager: pager, tab: tab, current: router.tab))
    }

    @ViewBuilder
    private func firstScreen(of tab: AppTab) -> some View {
        switch tab {
        case .home: HomeScreen()
        case .search: SearchScreen()
        case .library: LibraryScreen()
        }
    }

    private var bars: some View {
        VStack(spacing: 8) {
            MiniPlayer(isCovered: router.menuRoot != nil)
            TabBar(pager: pager)
        }
        .padding(.horizontal, TabBar.margin)
        .frame(maxWidth: TabBar.maxWidth)
        .onGeometryChange(for: CGFloat.self) { geometry in
            geometry.size.height
        } action: { height in
            barHeight = height
        }
    }

    // MARK: - Swipes

    private func begin(_ value: PanValue, on view: UIView?) -> Bool {
        guard router.isAtFirstScreen, !router.isDrawerOpen else { return false }
        // Whatever is still moving can be taken again at any place.
        if drawer.isMoving {
            drag = .menu
            drawer.begin()
            return true
        }
        if pager.catchPages() {
            drag = .pages
            return true
        }
        let side: CGFloat = value.velocity.x < 0 ? 1 : -1
        if router.tab == .home, side < 0, value.start.x < Self.edge {
            drag = .menu
            drawer.begin()
        } else if view?.usesSidewaysTouches != true, let neighbor = router.tab.neighbor(side: side) {
            drag = .pages
            visited.insert(neighbor)
            pager.begin(neighbor, side: side)
        } else {
            return false
        }
        UIApplication.shared.endEditing()
        return true
    }

    private func move(_ value: PanValue) {
        switch drag {
        case .pages?: pager.drag(to: value.translation.x)
        case .menu?: drawer.move(by: value.translation.x)
        case nil: break
        }
    }

    private func end(_ value: PanValue?) {
        switch drag {
        case .pages?: pager.end(value) { router.select($0) }
        case .menu?: drawer.release(value, router: router)
        case nil: break
        }
        drag = nil
    }
}
