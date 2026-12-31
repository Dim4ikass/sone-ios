import SwiftUI

/// The layers of the app from the bottom to the top: the tabs with their bars, the menu of the profile, the screens
/// opened from it, the player, the driving mode and short messages. Also everything that applies to the whole app.
struct RootView: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var car: CarModeController
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var choice = InterfaceChoice()

    /// Kept, but not observed here: they change with every step of the finger.
    @State private var pager = TabPager()
    @State private var drawer = DrawerPull()
    @State private var lift = PlayerLift()
    @State private var openedBackup: URL?
    @State private var isBackupQuestionPresented = false
    @State private var openedServer: SyncServer?
    @State private var isSyncQuestionPresented = false
    @State private var openedMessage = ""
    @State private var isMessagePresented = false

    /// Only gives orders. If this view observed the stores, all layers would be compared again with each of their changes.
    private let container: AppContainer

    init(container: AppContainer) {
        self.container = container
    }

    private var library: LibraryStore { container.library }

    private var classic: some View {
        ZStack {
            ZStack {
                TabPages(pager: pager, drawer: drawer)
                    .environment(\.visualsPaused, car.isPresented || router.menuRoot != nil || router.playerHasEntered)
                    .environment(\.playbackCovered, car.isPresented || router.menuRoot != nil || router.quickAdd != nil)
                    .accessibilityHidden(router.isDrawerOpen || router.menuRoot != nil || router.isPlayerPresented)
                DrawerLayer(pull: drawer)
                    .environment(\.visualsPaused, car.isPresented || router.menuRoot != nil || router.playerHasEntered)
                    .accessibilityHidden(router.menuRoot != nil)
                MenuLayer()
                    .environment(\.visualsPaused, car.isPresented || router.playerHasEntered)
                    .accessibilityHidden(router.isPlayerPresented)
            }
            .modifier(BehindPlayer(sheet: lift.sheet))
            PlayerLayer()
                .environment(\.visualsPaused, car.isPresented)
                .environment(\.playbackCovered, car.isPresented || router.quickAdd != nil)
                .accessibilityHidden(car.isPresented)
            CarModeLayer()
            ToastLayer()
        }
        .environmentObject(pager)
        .environmentObject(lift)
        .duplicateQuestions()
        .sheet(item: $router.quickAdd) { page in
            QuickAddSheet(page: page)
                .tint(theme.accent(for: colorScheme))
        }
        .modifier(WhatsNewPresentation(isBlocked: $isBackupQuestionPresented, isLinkOpen: $isSyncQuestionPresented))
        .modifier(DesignRoot())
        .modifier(PlayerStatusContrast(lift: lift))
    }

    @ViewBuilder private var surface: some View {

        if choice.mode == .studio {
            ZStack {
                StudioRoot()
                    .environment(\.visualsPaused, car.isPresented)
                    .accessibilityHidden(car.isPresented)
                CarModeLayer()
                ToastLayer()
            }
            .duplicateQuestions()
            .sheet(item: $router.quickAdd) { page in
                StudioCreate(page: page).tint(Studio.green)
            }
            .modifier(WhatsNewPresentation(isBlocked: $isBackupQuestionPresented, isLinkOpen: $isSyncQuestionPresented))
            .environmentObject(choice)
            .environment(\.colorScheme, .dark)
        } else {
            classic.environmentObject(choice)
        }

    }

    var body: some View {
        // `DesignSwitch` covers the change. Two shells that fade through each other would show both layouts.
        ZStack { surface }
        .onChange(of: choice.mode) { _, mode in
            if mode == .studio {
                // Drop any half-finished gestures without changing the route or transport.
                pager = TabPager()
                drawer = DrawerPull()
                lift = PlayerLift()
            }
            applyAppearance()
        }
        .alert(localization[.shellSaveFailed], isPresented: $choice.saveFailed) {
            Button(localization[.ok], role: .cancel) {}
        }

        .environment(\.locale, localization.locale)
        .onAppear { applyAppearance() }
        .onChange(of: scenePhase, initial: true) { _, phase in
            // Opening Control Center should keep the display awake in driving mode.
            if phase != .inactive { car.setActive(phase == .active) }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            applyAppearance()
            Task { await container.didBecomeActive() }
        }
        .onAppear { container.launch() }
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
        .modifier(SyncLinkQuestion(isPresented: $isSyncQuestionPresented, server: openedServer, connect: connect))
        .alert(openedMessage, isPresented: $isMessagePresented) {
            Button(localization[.ok], role: .cancel) {}
        }
    }

    private func applyAppearance() {

        if choice.mode == .studio {
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                for window in scene.windows { window.overrideUserInterfaceStyle = .dark }
            }
            return
        }

        theme.applyAppearance()
    }

    /// A link for the sync, or a file that was tapped in the Files app: a backup, or a CSV or ZIP from Exportify.
    private func open(_ url: URL) {
        if url.scheme?.lowercased() == SyncServer.scheme, url.host?.lowercased() == "import" {
            container.router.quickAdd = .load
        } else if url.scheme?.lowercased() == SyncServer.scheme {
            openedServer = SyncServer(link: url.absoluteString)
            isSyncQuestionPresented = openedServer != nil
            if openedServer == nil { show(localization[.syncInputInvalid]) }
        } else if BackupImporter.isBackup(url) {
            openedBackup = url
            isBackupQuestionPresented = true
        } else if PlaylistImporter.isCSV(url) {
            // Both show their result themselves, see `LibraryStore.onImport`.
            Task { _ = await library.importList(csv: url) }
        } else if PlaylistImporter.isZip(url) {
            Task { _ = await library.importProfile(zip: url) }
        }
    }

    private func restore(_ url: URL) {
        Task {
            await library.restore(.success(url))
            show(library.backupError.map { localization[$0] } ?? library.summary.map { localization.summary(of: $0) })
        }
    }

    private func connect(to server: SyncServer) {
        Task { show(localization[await container.sync.connect(to: server) ?? .syncConnected]) }
    }

    private func show(_ message: String?) {
        guard let message else { return }
        openedMessage = message
        isMessagePresented = true
    }
}
