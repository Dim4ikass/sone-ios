import SwiftUI
import UIKit

/// Keep the policy mounted even when the player sheet is dismissed during a rotation.
struct PlayerRotationPolicy: ViewModifier {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var car: CarModeController
    @EnvironmentObject private var radio: LiveRadioPlayer
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        let enabled = router.isPlayerPresented && router.playerHasEntered && !router.playerPanelPresented
            && !router.playerArtworkPresented && !router.isDrawerOpen && router.quickAdd == nil && !car.isPresented && radio.station == nil
        content
            .onChange(of: enabled, initial: true) { _, value in
                #if os(iOS)
                PlayerOrientation.update(allowLandscape: value)
                #endif
            }
            .onChange(of: phase) { _, state in
                #if os(iOS)
                if state == .active { PlayerOrientation.update(allowLandscape: enabled) }
                #endif
            }
    }
}

#if os(iOS)
@MainActor
final class PlayerOrientation: NSObject, UIApplicationDelegate {
    private static var allowed: UIInterfaceOrientationMask = .portrait
    weak var container: AppContainer?

    func applicationWillTerminate(_ application: UIApplication) {
        container?.endPlaybackForTermination()
    }

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Self.allowed
    }

    static func update(allowLandscape: Bool) {
        allowed = allowLandscape ? .allButUpsideDown : .portrait
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            guard scene.activationState == .foregroundActive else { continue }
            for window in scene.windows where window.isKeyWindow {
                var controller = window.rootViewController
                while let current = controller {
                    current.setNeedsUpdateOfSupportedInterfaceOrientations()
                    controller = current.presentedViewController
                }
            }
            if !allowLandscape && scene.interfaceOrientation.isLandscape {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
            }
        }
    }
}
#endif
