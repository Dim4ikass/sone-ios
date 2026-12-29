import SwiftUI

/// The full-screen player above everything else. It is one sheet that moves with the finger and can be caught at any
/// moment. Nothing in it is measured or laid out again on the way.
struct PlayerLayer: View {
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualsPaused) private var covered
    @State private var settled = false
    private let sheet: PlayerSheet

    /// Where the running animation ends.
    @State private var isOpen = false
    @State private var isMounted = false
    @State private var generation = 0
    @State private var isGrabbed = false

    init(sheet: PlayerSheet) {
        self.sheet = sheet
    }

    var body: some View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            let height = max(1, geometry.size.height + insets.top + insets.bottom)
            ZStack {
                // It moves by itself, which would cost power behind a closed player.
                if isMounted {
                    PlayerSurface(station: radio.station, insets: insets, pauseControls: covered || !settled)
                        .environment(\.closePlayer, close)
                        .transition(.identity)
                }
            }
            .frame(width: geometry.size.width + insets.leading + insets.trailing, height: height)
            .modifier(MovingPlayer(sheet: sheet, height: height, fades: reduceMotion))
            .ignoresSafeArea()
            .gesture(DirectionalPan(
                axis: .vertical,
                isExclusive: true,
                canBegin: { value, view in
                    isMounted && value.velocity.y > 0 && view?.isScrolledToTop != false
                },
                onChange: { drag($0, height: height) },
                onEnd: { release($0, height: height) }
            ))
        }
        .allowsHitTesting(isMounted)
        .accessibilityHidden(!router.isPlayerPresented)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close() }
        .onChange(of: router.isPlayerPresented) { _, isPresented in
            if isPresented != isOpen { settle(isOpen: isPresented, Motion.sheet) }
        }
    }

    // MARK: - Movement

    private func close() {
        guard isOpen, !isGrabbed else { return }
        settle(isOpen: false, Motion.sheet)
    }

    private func drag(_ value: PanValue, height: CGFloat) {
        if !isGrabbed {
            isGrabbed = true
            settled = false
            // The end of a running animation must not take the player away.
            generation += 1
            sheet.live.grab()
        }
        // The upper edge of the player stays at the finger.
        let next = min(1, max(0, sheet.live.grabbed + value.translation.y / height))
        if sheet.closure != next { sheet.closure = next }
    }

    private func release(_ value: PanValue?, height: CGFloat) {
        guard isGrabbed else { return }
        isGrabbed = false
        let velocity = value?.velocity.y ?? 0
        let offset = sheet.closure * height
        let isClosed = value != nil && SheetMotion.closes(offset: offset, velocity: velocity)
        settle(isOpen: !isClosed, Motion.sheetRelease(velocity: velocity, distance: isClosed ? height - offset : -offset))
    }

    private func settle(isOpen: Bool, _ animation: Animation) {
        generation += 1
        let current = generation
        settled = false
        self.isOpen = isOpen
        isMounted = true
        if isOpen { UIApplication.shared.endEditing() }
        withAnimation(animation, completionCriteria: .removed) {
            sheet.closure = isOpen ? 0 : 1
        } completion: {
            guard generation == current else { return }
            if router.playerHasEntered != isOpen { router.playerHasEntered = isOpen }
            if isOpen { settled = true; return }
            isMounted = false
            // Resume the tabs, wallpaper and mini-player only once this sheet is out of sight.
            if router.isPlayerPresented { router.isPlayerPresented = false }
        }
        if isOpen && !router.isPlayerPresented { router.isPlayerPresented = true }
    }
}

/// Everything on the sheet. Does not change while the sheet moves.
private struct PlayerSurface: View {
    let station: RadioStation?
    let insets: EdgeInsets
    let pauseControls: Bool

    var body: some View {
        ZStack {
            PlayerBackdrop()
            Group {
                if let station {
                    RadioPlayerScreen(station: station, insets: insets)
                } else {
                    PlayerScreen(insets: insets)
                }
            }
            .environment(\.visualsPaused, pauseControls)
        }
    }
}
