import SwiftUI

/// The layers of the app from the bottom to the top: the tabs with their bars, the menu of the profile, the screens
/// opened from it, the player, the driving mode and short messages. Also everything that applies to the whole app.
struct RootView: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var appearance: AppearanceStore
    @EnvironmentObject private var updates: UpdatesService
    @EnvironmentObject private var profile: UserProfileStore
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: OfflineDownloadManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    /// Kept, but not observed here: they change with every step of the finger.
    @State private var pager = TabPager()
    @State private var drawer = DrawerPull()
    @State private var dock = PlayerDock()
    @State private var openedBackup: URL?
    @State private var isBackupQuestionPresented = false
    @State private var openedMessage = ""
    @State private var isMessagePresented = false

    var body: some View {
        ZStack {
            TabPages(pager: pager, drawer: drawer, dock: dock)
                .accessibilityHidden(router.isDrawerOpen || router.menuRoot != nil || router.isPlayerPresented)
            DrawerLayer(pull: drawer)
                .accessibilityHidden(router.menuRoot != nil)
            MenuLayer(dock: dock)
                .accessibilityHidden(router.isPlayerPresented)
            PlayerLayer(dock: dock)
            CarModeLayer()
            ToastLayer()
        }
        .environmentObject(pager)
        .duplicateQuestions()
        .sheet(item: $router.quickAdd) { page in
            QuickAddSheet(page: page)
                .tint(theme.accent(for: colorScheme))
        }
        .modifier(WhatsNewPresentation(isBlocked: $isBackupQuestionPresented))
        .tint(theme.accent(for: colorScheme))
        .modifier(DesignRoot())
        .environment(\.locale, localization.locale)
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
            await downloads.synchronize()
            await recommendations.refresh()
            await updates.checkVersion()
        }
        .task(priority: .background) {
            await Task.detached(priority: .background) { CoverImageCache.trim() }.value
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

    /// A backup, or a CSV or ZIP from Exportify, that was tapped in the Files app.
    private func open(_ url: URL) {
        if BackupImporter.isBackup(url) {
            openedBackup = url
            isBackupQuestionPresented = true
        } else if PlaylistImporter.isCSV(url) {
            Task {
                let report = await library.importList(csv: url)
                // The favorites show themselves, see `LibraryStore.onImport`.
                if case .favorites = report { return }
                show(report.map { localization.summary(of: $0) } ?? library.playlistError.map { localization[$0] })
            }
        } else if PlaylistImporter.isZip(url) {
            Task {
                // A success shows itself, see `LibraryStore.onImport`.
                if await library.importProfile(zip: url) == nil { show(library.playlistError.map { localization[$0] }) }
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
