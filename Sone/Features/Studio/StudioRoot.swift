import SwiftUI

struct StudioRoot: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.visualsPaused) private var covered
    @Environment(\.accessibilityReduceMotion) private var reduced
    @StateObject private var lift = PlayerLift(studio: true)
    @StateObject private var catalog = StudioCatalog()
    @StateObject private var tints = StudioTints()
    @State private var pager = TabPager()
    @State private var drawer = DrawerPull()
    @State private var barHeight: CGFloat = TabBar.studioHeight
    @State private var barDrop: CGFloat = 0

    private var obscured: Bool {
        covered || router.menuRoot != nil || router.isDrawerOpen || router.quickAdd != nil
    }

    var body: some View {
        ZStack {
            StudioTabs(pager: pager, drawer: drawer, barHeight: $barHeight, barDrop: barDrop)
                .onGeometryChange(for: CGFloat.self) { TabBar.drop(for: $0.safeAreaInsets.bottom, studio: true) } action: { barDrop = $0 }
                .environment(\.visualsPaused, obscured || lift.settled)
                .environment(\.playbackCovered, obscured)
                .accessibilityHidden(obscured || lift.mounted)
                .allowsHitTesting(!obscured && !router.isPlayerPresented)
            DrawerLayer(pull: drawer, studio: true)
                .accessibilityHidden(router.menuRoot != nil || lift.mounted)
                .animation(Motion.overlay(reduced: reduced), value: router.isDrawerOpen)
            if let route = router.menuRoot {
                StudioMenu(route: route)
                    .accessibilityHidden(lift.mounted)
            }
            StudioPlayerLayer(barHeight: barHeight - barDrop)
                .environment(\.visualsPaused, covered || router.quickAdd != nil)
        }
        .studioTrackMenus()
        .environmentObject(pager)
        .environmentObject(lift)
        .environmentObject(catalog)
        .environmentObject(tints)
        .foregroundStyle(Color.white)
        .tint(Studio.green)
        .background { Studio.background.ignoresSafeArea() }
    }
}

/// Keep each visited navigation stack alive. The controls stay outside their transitions.
private struct StudioTabs: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.visualsPaused) private var covered
    let pager: TabPager
    let drawer: DrawerPull
    @Binding var barHeight: CGFloat
    let barDrop: CGFloat
    @State private var visited: Set<AppTab> = []
    @State private var jumps: [AppTab: Int] = [:]

    var body: some View {
        ZStack {
            ForEach(AppTab.allCases, id: \.self) { tab in
                if router.tab == tab || visited.contains(tab) { page(tab) }
            }
        }
        .background { StudioCatalogLoader() }
        .environment(\.barHeight, barHeight - barDrop)
        .modifier(RootTabSwipes(pager: pager, drawer: drawer, visited: $visited))
        .overlay {
            VStack(spacing: TabBar.spacing) {
                StudioMini()
                HStack(spacing: 0) {
                    ForEach(AppTab.allCases, id: \.self) { tab in
                        item(tab)
                    }
                    item(nil)
                }
                .accessibilityAddTraits(.isTabBar)
                .sensoryFeedback(.selection, trigger: router.tab)
                .background(Studio.background.opacity(reduceTransparency ? 1 : 0.94), in: Capsule())
            }
            .modifier(PlayerDock())
            .padding(.horizontal, TabBar.margin)
            .frame(maxWidth: TabBar.maxWidth)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
            .padding(.bottom, -barDrop)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .opacity(router.menuRoot != nil ? 0 : 1)
            .ignoresSafeArea(.keyboard, edges: .bottom)
        }
        .onChange(of: router.tab, initial: true) { _, value in visited.insert(value) }
    }

    private func page(_ tab: AppTab) -> some View {
        let active = tab == router.tab
        return NavigationStack(path: $router[path: tab]) {
            StudioContent(tab: tab, jump: jumps[tab, default: 0])
                .tabEntrance()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: AppRoute.self) { route in StudioCollectionRoute(route: route) }
        }
        .environment(\.visualsPaused, covered || !active)
        .modifier(TabPagePlace(pager: pager, tab: tab, current: router.tab))
    }

    private func item(_ tab: AppTab?) -> some View {
        let selected = router.tab == tab
        let title = localization[tab?.titleKey ?? .create]
        return Button {
            pager.cancelSwipe()
            defer { UIApplication.shared.endEditing() }
            guard let tab else { router.quickAdd = .menu; return }
            if selected && router.isAtFirstScreen { jumps[tab, default: 0] += 1 }
            router.select(tab)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol(tab, selected))
                    .font(.system(size: 21, weight: selected ? .bold : .regular))
                    .frame(width: 24, height: 24)
                Text(title).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(selected ? Color.white : Studio.secondary)
            .frame(maxWidth: .infinity, minHeight: TabBar.studioHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle(spring: Motion.tabPress))
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func symbol(_ tab: AppTab?, _ selected: Bool) -> String {
        switch tab {
        case .home: return selected ? "house.fill" : "house"
        case .search: return "magnifyingglass"
        case .library: return selected ? "books.vertical.fill" : "books.vertical"
        case nil: return "plus"
        }
    }
}
