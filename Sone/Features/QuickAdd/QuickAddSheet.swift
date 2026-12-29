import SwiftUI

/// The menu behind "+": a new playlist, or music from elsewhere.
struct QuickAddSheet: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var page: QuickAddPage
    @State private var name = ""
    @State private var hasCreateFailed = false
    /// The sheet is exactly as high as its page, so the keyboard lifts it instead of stretching it.
    @State private var height: CGFloat
    @FocusState private var isNameFocused: Bool

    private static let maximumHeight: CGFloat = 640

    init(page: QuickAddPage) {
        _page = State(initialValue: page)
        let isLong = page == .load || page == .names
        _height = State(initialValue: isLong ? 600 : 290)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.margin) {
                header
                ZStack(alignment: .top) {
                    switch page {
                    case .menu: menu.transition(change(from: .leading))
                    case .create: creation.transition(change(from: .trailing))
                    case .load: QuickAddImport { show(.names) }.transition(change(from: .trailing))
                    case .names: SongListImport().transition(change(from: .trailing))
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 24)
            .onGeometryChange(for: CGFloat.self) { geometry in
                geometry.size.height.rounded()
            } action: { newHeight in
                height = newHeight
            }
        }
        .sheetScrollEdges()
        .scrollBounceBehavior(.basedOnSize)
        .dismissesKeyboard()
        .animation(Motion.smooth, value: page)
        .presentationDetents(page == .load ? [.medium, .large] : [.height(min(height, Self.maximumHeight))])
        .presentationDragIndicator(.visible)
        .glassSheet()
    }

    private func change(from edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .move(edge: edge).combined(with: .opacity)
    }

    private var title: L10nKey {
        switch page {
        case .menu: return .quickAdd
        case .create: return .createPlaylist
        case .load: return .importMusic
        case .names: return .songList
        }
    }

    private var header: some View {
        HStack(spacing: Metrics.gap) {
            if page != .menu {
                Button { show(page == .names ? .load : .menu) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                        .insetSurface(in: ControlShape())
                        .contentShape(Circle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(localization[.back])
                .transition(.opacity)
            }
            Text(localization[title])
                .font(.title2.weight(.bold))
                .contentTransition(.opacity)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
        .frame(minHeight: Metrics.touchTarget)
    }

    private func show(_ page: QuickAddPage) {
        hasCreateFailed = false
        // The keyboard leaves together with the field, not after it.
        isNameFocused = false
        self.page = page
    }

    // MARK: - Menu

    private var menu: some View {
        VStack(spacing: Metrics.gap) {
            QuickAddOption(.createPlaylist, hint: .createPlaylistHint, symbolName: "music.note.list") { show(.create) }
            QuickAddOption(.importMusic, hint: .importMusicHint, symbolName: "square.and.arrow.down") { show(.load) }
        }
    }

    // MARK: - New playlist

    private var isNameEmpty: Bool { name.allSatisfy(\.isWhitespace) }

    private var creation: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            TextField(localization[.playlistName], text: $name)
                .focused($isNameFocused)
                .submitLabel(.done)
                .onSubmit(create)
                .padding(.horizontal, Metrics.margin)
                .frame(minHeight: 50)
                .insetSurface(in: ControlShape())
            AccentButton(title: localization[.create], symbolName: "plus", action: create)
                .disabled(isNameEmpty || library.isBusy)
            if hasCreateFailed {
                Text(localization[.playlistCreateFailed]).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .onAppear { isNameFocused = true }
    }

    private func create() {
        guard !isNameEmpty, !library.isBusy else { return }
        hasCreateFailed = false
        Task {
            if let id = await library.createPlaylist(name) {
                router.openPlaylist(id)
            } else {
                hasCreateFailed = true
            }
        }
    }
}
