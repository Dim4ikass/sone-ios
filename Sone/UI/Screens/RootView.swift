import SwiftUI

/// Tabs, the full-screen player and everything that applies to the whole app.
struct RootView: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var appearance: AppearanceStore
    @EnvironmentObject private var updates: UpdatesService
    @EnvironmentObject private var profile: UserProfileStore
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var playerNamespace
    @State private var openedBackup: URL?
    @State private var isBackupQuestionPresented = false
    @State private var openedMessage = ""
    @State private var isMessagePresented = false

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
            Task {
                await recommendations.refresh()
                await updates.checkVersion()
            }
        }
        .onChange(of: colorScheme, initial: true) { _, scheme in appearance.show(scheme) }
        .task { await appearance.loadPhoto() }
        .task { await profile.loadAvatar() }
        .task {
            await library.reload()
            await recommendations.refresh()
            await updates.checkVersion()
        }
        .onOpenURL(perform: open)
        .confirmationDialog(
            localization[.openBackupQuestion],
            isPresented: $isBackupQuestionPresented,
            titleVisibility: .visible,
            presenting: openedBackup
        ) { url in
            Button(localization[.importBackup]) { restore(url) }
            Button(localization[.cancel], role: .cancel) {}
        } message: { _ in
            Text(localization[.backupHint])
        }
        .alert(openedMessage, isPresented: $isMessagePresented) {
            Button(localization[.ok], role: .cancel) {}
        }
    }

    /// A backup or a CSV that was tapped in the Files app.
    private func open(_ url: URL) {
        if BackupImporter.isBackup(url) {
            openedBackup = url
            isBackupQuestionPresented = true
        } else if PlaylistImporter.isCSV(url) {
            Task {
                let result = await library.importPlaylist(csv: url)
                show(result.map { localization.summary(of: $0) } ?? library.playlistError.map { localization[$0] })
            }
        }
    }

    private func restore(_ url: URL) {
        Task {
            await library.restore(.success(url))
            show(library.backupError.map { localization[$0] } ?? library.summary.map { localization.summary(of: $0) })
        }
    }

    private func show(_ message: String?) {
        guard let message else { return }
        openedMessage = message
        isMessagePresented = true
    }
}
