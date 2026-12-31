import SwiftUI

/// The screens that are opened from the menu of the profile. They have a navigation of their own and cover the tabs
/// together with their bar, so nothing below has to be drawn again while they slide in.
struct MenuLayer: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far the finger has pulled the first screen to the right.
    @State private var pull: CGFloat = 0
    @State private var live = LiveValue()
    @State private var width: CGFloat = 1
    @State private var barHeight: CGFloat = 0

    private static let barMargin: CGFloat = 4

    var body: some View {
        ZStack {
            if let root = router.menuRoot {
                // It would lie over the switches and the backup at the end of the settings.
                let hasPlayer = !root.isSettings
                NavigationStack(path: $router.menuPath) {
                    RouteView(route: root)
                        .toolbar { ToolbarItem(placement: .topBarLeading) { backButton } }
                        .navigationDestination(for: AppRoute.self) { route in RouteView(route: route) }
                }
                .environment(\.barHeight, hasPlayer ? barHeight : 0)
                .overlay {
                    if hasPlayer {
                        miniPlayer
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                            .ignoresSafeArea(.keyboard, edges: .bottom)
                    }
                }
                .offset(x: reduceMotion ? 0 : pull)
                .opacity(reduceMotion ? max(0, 1 - pull / width) : 1)
                .reports(pull, to: live)
                .transition(reduceMotion ? .opacity : .move(edge: .trailing))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Screens further inside have the swipe of the system.
        .gesture(DirectionalPan(
            axis: .horizontal,
            canBegin: { value, view in
                let isMeant = live.value > 1 || (value.velocity.x > 0 && view?.usesSidewaysTouches != true)
                guard router.menuRoot != nil, router.menuPath.isEmpty, isMeant else { return false }
                live.grab()
                return true
            },
            onChange: { pull = max(0, live.grabbed + $0.translation.x) },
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
        Button { withAnimation(Motion.overlay(reduced: reduceMotion)) { router.closeMenuScreen() } } label: {
            Image(systemName: "chevron.left").fontWeight(.semibold)
        }
        .accessibilityLabel(localization[.back])
    }

    private var miniPlayer: some View {
        MiniPlayer()
            .modifier(PlayerDock())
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
        let distance = isClosed ? width - pull : -pull
        withAnimation(Motion.overlayRelease(velocity: velocity, distance: distance, reduced: reduceMotion)) {
            if isClosed { router.closeMenuScreen() }
            pull = 0
        }
    }
}
