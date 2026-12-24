import SwiftUI

/// The tabs with their bars, the menu of the profile, the full-screen player and everything that applies to the
/// whole app.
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
        DrawerContainer {
            TabPages(playerNamespace: playerNamespace)
        }
        .sheet(isPresented: $router.isPlayerPresented) {
            PlayerScreen()
                .playerTransition(in: playerNamespace)
        }
        .sheet(item: $router.quickAdd) { page in
            QuickAddSheet(page: page)
                .tint(theme.accent(for: colorScheme))
        }
        .tint(theme.accent(for: colorScheme))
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

// MARK: - Tabs

/// All three tabs lie on top of each other and only one is visible, so that each keeps its place. The bars float above.
private struct TabPages: View {
    @EnvironmentObject private var router: AppRouter

    let playerNamespace: Namespace.ID

    /// A tab is built when it is opened for the first time.
    @State private var visited: Set<AppTab> = []
    @State private var barHeight: CGFloat = 0

    private static let barMargin: CGFloat = 4

    var body: some View {
        ZStack {
            ForEach(AppTab.allCases, id: \.self) { tab in
                if tab == router.tab || visited.contains(tab) { page(tab) }
            }
        }
        .environment(\.barHeight, barHeight)
        .overlay {
            bars
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                // The keyboard may cover them. Above it they would take the space of the results.
                .ignoresSafeArea(.keyboard, edges: .bottom)
        }
        .onChange(of: router.tab, initial: true) { _, tab in visited.insert(tab) }
    }

    private func page(_ tab: AppTab) -> some View {
        let isActive = tab == router.tab
        return NavigationStack(path: $router[path: tab]) {
            firstScreen(of: tab)
                .navigationDestination(for: AppRoute.self) { route in RouteView(route: route) }
        }
        .environment(\.isActiveTab, isActive)
        // The screens fade in by themselves, see `tabEntrance`. The background must not fade.
        .opacity(isActive ? 1 : 0)
        .allowsHitTesting(isActive)
        .accessibilityHidden(!isActive)
        .zIndex(isActive ? 1 : 0)
    }

    @ViewBuilder
    private func firstScreen(of tab: AppTab) -> some View {
        switch tab {
        case .home: HomeScreen()
        case .search: SearchScreen()
        case .library: LibraryScreen()
        }
    }

    private var bars: some View {
        VStack(spacing: 8) {
            MiniPlayer(namespace: playerNamespace)
            TabBar()
        }
        .padding(.horizontal, TabBar.margin)
        .padding(.bottom, Self.barMargin)
        .frame(maxWidth: TabBar.maxWidth)
        .onGeometryChange(for: CGFloat.self) { geometry in
            geometry.size.height
        } action: { height in
            barHeight = height
        }
    }
}

/// The screen of a route.
struct RouteView: View {
    let route: AppRoute

    var body: some View {
        switch route {
        case .stats: StatsScreen()
        case .recents: RecentsScreen()
        case .updates: UpdatesScreen()
        case .settings: SettingsScreen()
        case .equalizer: EqualizerScreen()
        case .dislikes: DislikesScreen()
        case .releases: ReleaseFeedScreen()
        case .mix(let kind): MixScreen(kind: kind)
        case .playlist(let id): PlaylistScreen(id: id)
        case .category(let category): CategoryScreen(category: category)
        case .album(let album): AlbumScreen(album: album)
        case .artist(let link): ArtistScreen(link: link)
        case .release(let release, let artist): ReleaseScreen(release: release, artist: artist)
        case .explore(let topic): ExploreTopicScreen(topic: topic)
        case .genre(let genre): GenreScreen(genre: genre)
        case .onlinePlaylist(let playlist): OnlinePlaylistScreen(playlist: playlist)
        }
    }
}

// MARK: - Menu

/// Slides the menu of the profile in from the left and pushes the app aside. The finger can take it back at any moment.
private struct DrawerContainer<Content: View>: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder let content: () -> Content

    /// How far the finger has pushed the open menu back, never above 0.
    @GestureState(resetTransaction: Transaction(animation: Motion.smooth)) private var pull: CGFloat = 0

    private static var width: CGFloat { 312 }
    private static var cornerRadius: CGFloat { 44 }

    /// 0 is closed, 1 is open.
    private var progress: CGFloat {
        router.isDrawerOpen ? min(1, max(0, 1 + pull / Self.width)) : 0
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Color.black.ignoresSafeArea()

            content()
                .accessibilityHidden(router.isDrawerOpen)
                .overlay { shade }
                .overlay {
                    // Covers the corners instead of clipping the app, which would draw everything twice.
                    CornerCover(radius: Self.cornerRadius * progress)
                        .fill(.black, style: FillStyle(eoFill: true))
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .scaleEffect(reduceMotion ? 1 : 1 - 0.07 * progress, anchor: .leading)
                .offset(x: reduceMotion ? 0 : Self.width * progress)

            ProfileDrawerView()
                .frame(width: Self.width)
                .environment(\.isActiveTab, router.isDrawerOpen)
                .offset(x: reduceMotion ? 0 : -Self.width * (1 - progress))
                .opacity(reduceMotion ? progress : 1)
                .allowsHitTesting(router.isDrawerOpen)
                .accessibilityHidden(!router.isDrawerOpen)
                .accessibilityAction(.escape) { router.isDrawerOpen = false }
                .simultaneousGesture(closing)
        }
        .animation(Motion.smooth, value: router.isDrawerOpen)
    }

    private var shade: some View {
        Color.black
            .opacity(0.5 * progress)
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { router.isDrawerOpen = false }
            .gesture(closing)
            .allowsHitTesting(router.isDrawerOpen)
            .accessibilityElement()
            .accessibilityLabel(localization[.closeMenu])
            .accessibilityAddTraits(.isButton)
            .accessibilityHidden(!router.isDrawerOpen)
    }

    private var closing: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($pull) { value, state, _ in
                guard router.isDrawerOpen, abs(value.translation.width) > abs(value.translation.height) || state < 0
                else { return }
                state = min(0, value.translation.width)
            }
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                // A short flick counts as much as a long pull.
                if value.predictedEndTranslation.width < -Self.width / 2 { router.isDrawerOpen = false }
            }
    }
}

/// Everything outside of a rounded rectangle. A little larger than its frame, so that no line stays at the edge.
private struct CornerCover: Shape {
    var radius: CGFloat

    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard radius > 0 else { return path }
        path.addRect(rect.insetBy(dx: -1, dy: -1))
        path.addRoundedRect(in: rect, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
        return path
    }
}
