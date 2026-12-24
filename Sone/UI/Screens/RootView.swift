import SwiftUI

/// Tabs, the full-screen player and everything that applies to the whole app.
struct RootView: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var playerNamespace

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
                .playerTransition(from: router.playerSource, in: playerNamespace)
        }
        .sheet(item: $router.artist) { link in
            NavigationStack { ArtistScreen(link: link, isSheet: true) }
                .tint(theme.accent(for: colorScheme))
        }
        .tint(theme.accent(for: colorScheme))
        .environment(\.locale, localization.locale)
        .environment(\.playerNamespace, playerNamespace)
        .onAppear { theme.applyAppearance() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            theme.applyAppearance()
            Task { await recommendations.refresh() }
        }
        .task { await theme.loadPhoto() }
        .task {
            await library.reload()
            await recommendations.refresh()
        }
    }
}
