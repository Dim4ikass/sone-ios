import SwiftUI

/// The menu of the profile while the finger moves it. The swipe that opens it belongs to the tabs.
@MainActor
final class DrawerPull: ObservableObject {
    /// 0 is closed, 1 is open. Nil while no finger moves the menu.
    @Published private(set) var progress: CGFloat?

    static let width: CGFloat = 312
    /// Reaches a little further, so that the shadow is gone as well.
    static let distance = width + 24
    /// Studio uses a wider panel. Both designs project the actual distance on screen.
    var travel = DrawerPull.distance

    /// What can be seen, also in the middle of an animation.
    let live = LiveValue()

    /// Neither open nor closed at the moment.
    var isMoving: Bool { live.value > 0.02 && live.value < 0.98 }

    /// The menu goes on from where it is, even if it was just sliding away.
    func begin() { live.grab() }

    func move(by translation: CGFloat) {
        progress = min(1, max(0, live.grabbed + translation / travel))
    }

    /// Goes to the end where the movement leads. Without a value it goes back to where it came from.
    func release(_ value: PanValue?, router: AppRouter, reduced: Bool) {
        let current = progress ?? 0
        let velocity = value?.velocity.x ?? 0
        let isOpen = value == nil
            ? router.isDrawerOpen
            : Motion.projected(current * travel, velocity: velocity) > travel / 2
        let distance = ((isOpen ? 1 : 0) - current) * travel
        let animation = Motion.overlayRelease(velocity: velocity, distance: distance, reduced: reduced)
        withAnimation(animation) {
            progress = nil
            router.isDrawerOpen = isOpen
        }
    }
}

/// Slides the menu of the profile over the app, which stays where it is and only gets darker.
struct DrawerLayer: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var pull: DrawerPull
    @State private var width = DrawerPull.width
    private let studio: Bool

    init(pull: DrawerPull, studio: Bool = false) {
        self.pull = pull
        self.studio = studio
    }

    private var progress: CGFloat { pull.progress ?? (router.isDrawerOpen ? 1 : 0) }

    var body: some View {
        ZStack(alignment: .leading) {
            Color.black
                .opacity((studio ? 0.55 : 0.45) * progress)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
                .accessibilityElement()
                .accessibilityLabel(localization[.closeMenu])
                .accessibilityAddTraits(.isButton)

            panel
                .frame(width: width)
                .offset(x: reduceMotion ? 0 : -pull.travel * (1 - progress))
                .opacity(reduceMotion ? progress : 1)
                .accessibilityAction(.escape, close)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available in
            guard studio, available > 0 else { return }
            width = min(420, available * 0.9)
            pull.travel = width
        }
        .reports(progress, to: pull.live)
        .gesture(DirectionalPan(
            axis: .horizontal,
            canBegin: { value, _ in
                guard router.isDrawerOpen, value.velocity.x < 0 || pull.isMoving else { return false }
                pull.begin()
                return true
            },
            onChange: { pull.move(by: $0.translation.x) },
            onEnd: { pull.release($0, router: router, reduced: reduceMotion) }
        ))
        .allowsHitTesting(router.isDrawerOpen)
        .accessibilityHidden(!router.isDrawerOpen)
    }

    @ViewBuilder private var panel: some View {
        if studio {
            StudioDrawer()
        } else {
            ProfileDrawerView()
                .overlay(alignment: .trailing) {
                    Rectangle()
                        .fill(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.5))
                        .frame(width: 0.5)
                        .ignoresSafeArea()
                }
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.12 : 0.22), radius: 12)
        }
    }

    private func close() {
        withAnimation(Motion.overlay(reduced: reduceMotion)) { router.isDrawerOpen = false }
    }
}
