import SwiftUI

/// Tabs, the full-screen player and everything that applies to the whole app.
struct RootView: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $router.tab) {
            Tab(localization[.home], systemImage: "house.fill", value: AppTab.home) {
                NavigationStack { HomeScreen() }
            }
            Tab(localization[.search], systemImage: "magnifyingglass", value: AppTab.search) {
                NavigationStack { SearchScreen() }
            }
            Tab(localization[.library], systemImage: "square.stack.fill", value: AppTab.library) {
                NavigationStack { LibraryScreen() }
            }
        }
        .sheet(isPresented: $router.isPlayerPresented) {
            PlayerScreen()
        }
        .tint(theme.accent(for: colorScheme))
        .environment(\.locale, localization.locale)
        .onAppear { theme.applyAppearance() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { theme.applyAppearance() }
        }
        .task { await theme.loadPhoto() }
        .task { await library.reload() }
    }
}
