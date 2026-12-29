import SwiftUI

struct StudioRoot: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.visualsPaused) private var covered
    @Environment(\.accessibilityReduceMotion) private var reduced
    @StateObject private var lift = StudioLift()
    @StateObject private var catalog = StudioCatalog()
    @StateObject private var tints = StudioTints()
    @State private var barHeight: CGFloat = TabBar.height
    @State private var barDrop: CGFloat = 0

    private var obscured: Bool {
        covered || router.menuRoot != nil || router.isDrawerOpen || router.quickAdd != nil
    }

    var body: some View {
        ZStack {
            StudioTabs(barHeight: $barHeight, barDrop: barDrop)
                .onGeometryChange(for: CGFloat.self) { TabBar.drop(for: $0.safeAreaInsets.bottom) } action: { barDrop = $0 }
                .environment(\.visualsPaused, obscured || lift.settled)
                .accessibilityHidden(obscured || lift.mounted)
                .allowsHitTesting(!obscured && !router.isPlayerPresented)
            StudioDrawer()
                .accessibilityHidden(router.menuRoot != nil || lift.mounted)
            if let route = router.menuRoot {
                StudioMenu(route: route)
                    .accessibilityHidden(lift.mounted)
            }
            StudioPlayerLayer(barHeight: barHeight - barDrop)
                .environment(\.visualsPaused, covered || router.quickAdd != nil)
        }
        .studioTrackMenus()
        .environmentObject(lift)
        .environmentObject(catalog)
        .environmentObject(tints)
        .foregroundStyle(Color.white)
        .tint(Studio.green)
        .background { Studio.background.ignoresSafeArea() }
        .animation(reduced ? nil : .easeInOut(duration: router.isDrawerOpen ? 0.21 : 0.25), value: router.isDrawerOpen)
    }
}

/// Keep each visited navigation stack alive. The controls stay outside their transitions.
private struct StudioTabs: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @EnvironmentObject private var lift: StudioLift
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.visualsPaused) private var covered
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
        .environment(\.barHeight, barHeight)
        .overlay {
            VStack(spacing: TabBar.spacing) {
                StudioMini()
                    .opacity(lift.mounted ? 0 : 1)
                HStack(spacing: 0) {
                    ForEach(AppTab.allCases, id: \.self) { tab in
                        item(tab)
                    }
                    item(nil)
                }
                .accessibilityAddTraits(.isTabBar)
                .background(Studio.background.opacity(reduceTransparency ? 1 : 0.94), in: Capsule())
                .opacity(lift.mounted ? 0 : 1)
                .animation(reduced ? nil : .easeOut(duration: 0.1), value: lift.mounted)
            }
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
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: AppRoute.self) { route in StudioCollectionRoute(route: route) }
        }
        .environment(\.tabPresence, active ? .shown : .hidden)
        .environment(\.visualsPaused, covered || !active)
        .opacity(active ? 1 : 0)
        .allowsHitTesting(active)
        .accessibilityHidden(!active)
    }

    private func item(_ tab: AppTab?) -> some View {
        let selected = router.tab == tab
        let title = localization[tab?.titleKey ?? .create]
        return Button {
            UIApplication.shared.endEditing()
            guard let tab else { router.quickAdd = .menu; return }
            if selected && router.isAtFirstScreen { jumps[tab, default: 0] += 1 }
            router.select(tab)
        } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol(tab, selected))
                    .font(.system(size: 21, weight: selected ? .bold : .regular))
                    .frame(width: 24, height: 24)
                Text(title).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(selected ? Color.white : Studio.secondary)
            .frame(maxWidth: .infinity, minHeight: TabBar.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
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
