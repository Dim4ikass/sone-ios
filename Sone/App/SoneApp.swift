import SwiftUI

@main
struct SoneApp: App {
    #if os(iOS)
    @UIApplicationDelegateAdaptor(PlayerOrientation.self) private var orientation
    #endif
    @StateObject private var container: AppContainer
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let services = AppContainer()
        _container = StateObject(wrappedValue: services)
        services.imports.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView(container: container)
                .modifier(PlayerRotationPolicy())
                .environment(\.engine, container.audio)
                .environment(\.libraryActions, container.library)
                .environmentObject(container.focus)
                .environmentObject(container.library.history)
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
                .environmentObject(container.playlistOrders)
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
                .environmentObject(container.autoCache)
                .environmentObject(container.toasts)
                .environmentObject(container.reset)
                .environmentObject(container.sync)
                .environmentObject(container.headphones)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    #if os(iOS)
                    orientation.container = container
                    #endif
                    container.headphones.setActive(phase == .active)
                    if phase != .inactive { container.imports.setForeground(phase == .active) }
                }
                .onChange(of: scenePhase) { _, phase in
                    container.sync.setActive(phase == .active)
                    guard phase != .active else { return }
                    container.rememberPlayback()
                    DiagnosticLog.shared.flush()
                    if phase == .background { container.syncInBackground() }
                }
        }
    }
}
