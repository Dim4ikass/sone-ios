import SwiftUI

/// The full-screen player above everything else. It is one sheet that moves with the finger and can be caught at any
/// moment. Nothing in it is measured or laid out again on the way.
struct PlayerLayer: View {
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var sheet: PlayerSheet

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
                    PlayerSurface(station: radio.station, insets: insets)
                        .environmentObject(sheet)
                        .transition(.identity)
                }
            }
            .frame(width: geometry.size.width + insets.leading + insets.trailing, height: height)
            .coordinateSpace(.named("Sone.PlayerSurface"))
            .onChange(of: height, initial: true) { _, height in PlayerHero.shared.setHeight(height) }
            .modifier(SheetPlace(closure: sheet.closure, height: height, fades: reduceMotion))
            .reports(sheet.closure, to: sheet.live)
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
        .overlay { PlayerHeroFlight(sheet: sheet) }
        .onChange(of: radio.station == nil && !reduceMotion, initial: true) { _, isAllowed in
            PlayerHero.shared.setAllowed(isAllowed)
        }
        .allowsHitTesting(isMounted)
        .accessibilityHidden(!router.isPlayerPresented)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { router.isPlayerPresented = false }
        .onChange(of: router.isPlayerPresented) { _, isPresented in
            if isPresented != isOpen { settle(isOpen: isPresented, Motion.sheet) }
        }
    }

    // MARK: - Movement

    private func drag(_ value: PanValue, height: CGFloat) {
        if !isGrabbed {
            isGrabbed = true
            // The end of a running animation must not take the player away.
            generation += 1
            sheet.live.grab()
            // From here on both covers follow the sheet.
            PlayerHero.shared.setArriving(false)
        }
        // The upper edge of the player stays at the finger.
        sheet.closure = min(1, max(0, sheet.live.grabbed + value.translation.y / height))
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
        self.isOpen = isOpen
        // A player that is built now cannot animate its own cover yet, see `PlayerHeroArtwork`.
        PlayerHero.shared.setArriving(isOpen && !isMounted)
        isMounted = true
        PlayerHero.shared.setMounted(true)
        if isOpen { UIApplication.shared.endEditing() }
        withAnimation(animation) {
            sheet.closure = isOpen ? 0 : 1
        } completion: {
            guard generation == current else { return }
            if isOpen {
                withAnimation(Motion.reveal) { PlayerHero.shared.setArriving(false) }
            } else {
                isMounted = false
                PlayerHero.shared.setMounted(false)
            }
        }
        if router.isPlayerPresented != isOpen { router.isPlayerPresented = isOpen }
    }
}

/// Everything on the sheet. Does not change while the sheet moves.
private struct PlayerSurface: View {
    let station: RadioStation?
    let insets: EdgeInsets

    var body: some View {
        ZStack {
            PlayerBackdrop()
            if let station {
                RadioPlayerScreen(station: station, insets: insets)
            } else {
                PlayerScreen(insets: insets)
            }
        }
    }
}
