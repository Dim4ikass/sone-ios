import SwiftUI

/// The screens that are opened from the menu of the profile. They have a navigation of their own and cover the tabs
/// together with their bar, so nothing below has to be drawn again while they slide in.
struct MenuLayer: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let dock: PlayerDock

    /// How far the finger has pulled the first screen to the right.
    @State private var pull: CGFloat = 0
    @State private var width: CGFloat = 1
    @State private var barHeight: CGFloat = 0

    private static let barMargin: CGFloat = 4

    var body: some View {
        ZStack {
            if let root = router.menuRoot {
                NavigationStack(path: $router.menuPath) {
                    RouteView(route: root)
                        .toolbar { ToolbarItem(placement: .topBarLeading) { backButton } }
                        .navigationDestination(for: AppRoute.self) { route in RouteView(route: route) }
                }
                .environment(\.barHeight, barHeight)
                .overlay {
                    miniPlayer
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .ignoresSafeArea(.keyboard, edges: .bottom)
                }
                .offset(x: pull)
                .transition(reduceMotion ? .opacity : .move(edge: .trailing))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Screens further inside have the swipe of the system.
        .gesture(DirectionalPan(
            axis: .horizontal,
            canBegin: { value, view in
                router.menuPath.isEmpty && value.velocity.x > 0 && view?.usesSidewaysTouches != true
            },
            onChange: { pull = max(0, $0.translation.x) },
            onEnd: release
        ))
        .allowsHitTesting(router.menuRoot != nil)
        .onGeometryChange(for: CGFloat.self) { geometry in
            geometry.size.width
        } action: { newWidth in
            width = max(1, newWidth)
        }
    }

    private var backButton: some View {
        Button { withAnimation(Motion.smooth) { router.closeMenuScreen() } } label: {
            Image(systemName: "chevron.left").fontWeight(.semibold)
        }
        .accessibilityLabel(localization[.back])
    }

    private var miniPlayer: some View {
        MiniPlayer { dock.menuFrame = $0 }
            .padding(.horizontal, TabBar.margin)
            .padding(.bottom, Self.barMargin)
            .frame(maxWidth: TabBar.maxWidth)
            .onGeometryChange(for: CGFloat.self) { geometry in
                geometry.size.height
            } action: { height in
                barHeight = height
            }
    }

    private func release(_ value: PanValue?) {
        let velocity = value?.velocity.x ?? 0
        let isClosed = value != nil && Motion.projected(pull, velocity: velocity) > width / 2
        withAnimation(Motion.release(velocity: velocity, distance: isClosed ? width - pull : -pull)) {
            if isClosed { router.closeMenuScreen() }
            pull = 0
        }
    }
}
