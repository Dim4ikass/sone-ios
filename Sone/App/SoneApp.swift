import SwiftUI

@main
struct SoneApp: App {
    @StateObject private var container = AppContainer()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(container.localization)
                .environmentObject(container.theme)
                .environmentObject(container.appearance)
                .environmentObject(container.audio)
                .environmentObject(container.playback)
                .environmentObject(container.car)
                .environmentObject(container.radio)
                .environmentObject(container.stations)
                .environmentObject(container.sound)
                .environmentObject(container.sleepTimer)
                .environmentObject(container.library)
                .environmentObject(container.recommendations)
                .environmentObject(container.search)
                .environmentObject(container.router)
                .environmentObject(container.explore)
                .environmentObject(container.stats)
                .environmentObject(container.updates)
                .environmentObject(container.profile)
                .environmentObject(container.layout)
                .environmentObject(container.pins)
                .environmentObject(container.startPins)
                .environmentObject(container.downloads)
                .environmentObject(container.toasts)
                .environmentObject(container.reset)
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active { container.rememberPlayback() }
                }
        }
    }
}
