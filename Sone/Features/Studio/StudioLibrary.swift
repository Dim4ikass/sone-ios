import SwiftUI

struct StudioLibrary: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var pins: PinStore
    @EnvironmentObject private var catalog: StudioCatalog
    @EnvironmentObject private var recommendations: RecommendationStore
    @Environment(\.visualsPaused) private var paused
    @Environment(\.scenePhase) private var phase
    @State private var filter: LibraryCategory?
    @State private var searching = false
    @State private var query = ""
    @StateObject private var display = LibraryDisplay()
    private var grid: Bool { display.grid }
    @State private var reversed = false
    @State private var page = StudioLibraryEntry.Page()
    @State private var answered: StudioLibraryEntry.Request?
    @State private var change = 0
    @FocusState private var focused: Bool
    let jump: Int

    private var request: StudioLibraryEntry.Request? {
        guard !paused && phase == .active && router.isAtFirstScreen else { return nil }
        return .init(revision: library.revision, catalog: catalog.snapshot?.revision, filter: filter,
                     query: query, reversed: reversed, pins: pins.pins, subscriptions: recommendations.subscriptions, language: localization.language)
    }

    var body: some View {
        let request = request
        StudioScroll(jump: jump + change, placement: .tab) {
            VStack(spacing: 0) {
                HStack(spacing: 2) {
                    if searching {
                        StudioButton(symbol: "chevron.left", title: .back) {
                            focused = false
                            query = ""
                            searching = false
                        }
                        StudioField(text: $query, prompt: .studioSearchLibrary).focused($focused)
                            .onAppear { focused = true }
                            .padding(.trailing, 6)
                    } else {
                        StudioAvatar()
                        Text(localization[.studioLibraryLabel]).font(.title2.weight(.bold)).lineLimit(1)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        StudioButton(symbol: "magnifyingglass", title: .studioSearchLibrary) { searching = true }
                        StudioButton(symbol: "plus", title: .quickAdd) { router.quickAdd = .menu }
                    }
                }
                .padding(.horizontal, 10)
                filters
            }
        } content: {
            LazyVStack(alignment: .leading, spacing: 0) {
                order
                if filter == nil && query.isEmpty && library.data.playlists.isEmpty && library.data.items.isEmpty
                    && recommendations.subscriptions.isEmpty && library.data.likedAlbums.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(localization[.studioLibraryFirst]).font(.headline.weight(.bold)).accessibilityAddTraits(.isHeader)
                        HStack(spacing: 8) {
                            StudioPill(title: .createPlaylist, selected: true) { router.quickAdd = .create }
                            StudioPill(title: .importMusic, selected: false) { router.quickAdd = .load }
                        }
                    }
                    .padding(.vertical, 16)
                }
                if catalog.failed {
                    Button(localization[.tryAgain]) {
                        Task { await catalog.load(library.revision, likes: library.data.likedAlbums) }
                    }
                    .frame(minHeight: 44)
                }
                if page.entries.isEmpty {
                    if answered != request || (catalog.snapshot == nil && !catalog.failed) {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 80)
                    } else {
                        Text(localization[emptyHint])
                            .font(.subheadline).foregroundStyle(Studio.secondary)
                        if filter != nil || !query.isEmpty {
                            Button(localization[.studioResetFilters]) {
                                focused = false
                                filter = nil
                                query = ""
                                searching = false
                            }
                            .frame(minHeight: 44).foregroundStyle(Studio.green)
                        }
                    }
                }
                if grid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 135, maximum: 224), spacing: 16)], spacing: 18) {
                        ForEach(page.entries) { row($0) }
                    }
                    .padding(.top, 8)
                } else {
                    ForEach(page.entries) { row($0) }
                }
            }
            .padding(.horizontal, Studio.margin)
            .padding(.trailing, page.letters.isEmpty ? 0 : 10)
            .padding(.bottom, 20)
        }
        .modifier(LibraryIndex(display: display))
        .loadsSmartPlaylists()
        .scrollDismissesKeyboard(.immediately)
        .task(id: request) {
            guard let request, request != answered else { return }
            if !request.query.isEmpty { try? await Task.sleep(for: .milliseconds(90)) }
            guard !Task.isCancelled else { return }
            let result = await StudioLibraryEntry.load(request, data: library.data, catalog: catalog.snapshot)
            guard !Task.isCancelled else { return }
            if let old = answered, old.filter != request.filter || old.query != request.query || old.reversed != request.reversed {
                change += 1
            }
            page = result
            display.letters = result.letters
            answered = request
        }
    }

    private var emptyHint: L10nKey {
        if !query.isEmpty { return .searchEmptyTitle }
        if filter == .artists { return .emptyArtistsHint }
        if filter == .albums { return .emptyAlbumsHint }
        return .categoryEmpty
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if filter != nil {
                    StudioButton(symbol: "xmark.circle", title: .filterAll) { filter = nil }
                }
                ForEach([LibraryCategory.playlists, .artists, .albums, .downloaded]) { choice in
                    StudioPill(title: choice.titleKey, selected: filter == choice) {
                        filter = choice == filter ? nil : choice
                    }
                }
            }
            .padding(.horizontal, Studio.margin)
        }
    }

    private var order: some View {
        HStack(spacing: 0) {
            Menu {
                ForEach([false, true], id: \.self) { descending in
                    Button { reversed = descending } label: {
                        Label(localization[descending ? .studioOrderZA : .studioOrderAZ],
                              systemImage: descending == reversed ? "checkmark" : "arrow.up.arrow.down")
                    }
                }
            } label: {
                Label(localization[reversed ? .studioOrderZA : .studioOrderAZ], systemImage: "arrow.up.arrow.down")
                    .font(.caption.weight(.medium)).frame(minHeight: 44)
            }
            Spacer(minLength: 0)
            LibraryDisplayButton(display: display)
        }
        .padding(.top, 3)
    }

    private func row(_ entry: StudioLibraryEntry) -> some View {
        StudioLibraryRow(entry: entry, queue: page.queue, grid: grid, pinned: entry.pin.map(pins.contains) ?? false)
            .modifier(LibraryAnchor(display: display, id: entry.id))
    }
}

struct StudioLibraryRow: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var localization: LocalizationManager
    @State private var preview = false
    let entry: StudioLibraryEntry
    let queue: [Track]
    let grid: Bool
    let pinned: Bool

    @ViewBuilder var body: some View {
        switch entry.target {
        case .track(let track): cell.studioHold(track: track)
        case .playlist(let list): cell.studioHold(list: list)
        case .album(let album): cell.studioHold(album: album)
        case .artist(let artist):
            cell.contextMenu {
                Button(localization[.coverPreview]) { preview = true }
                if let pin = entry.pin { PinButton(pin: pin) }
            }
            .fullScreenCover(isPresented: $preview) {
                ArtworkPreview(art: CoverArt(library.portrait(of: artist)), title: artist.name)
            }
        case .category(.favorites): cell.contextMenu { StartPinButton(.favorites) }
        default:
            if let pin = entry.pin { cell.contextMenu { PinButton(pin: pin) } }
            else { cell }
        }
    }

    private var cell: some View {
        Button(action: open) {
            StudioRow(title: entry.title, subtitle: entry.detail, pinned: pinned, grid: grid) { art }
        }
        .buttonStyle(.pressable)
    }

    private func open() {
        UIApplication.shared.endEditing()
        switch entry.target {
        case .category(let category): router.open(.category(category))
        case .smart(let smart): router.open(.smartPlaylist(smart))
        case .folder(let folder): router.open(.folder(folder.id))
        case .artist(let artist): router.open(.artist(ArtistLink(name: artist.name, deezerID: artist.deezerID)))
        case .album(let album): router.open(album.route)
        case .playlist(let list): router.open(.playlist(list.id))
        case .track(let track): audio?.play(track, in: queue)
        }
    }

    @ViewBuilder private var art: some View {
        let size: CoverImageCache.Size = grid ? .card : .row
        switch entry.target {
        case .category(.favorites): StudioFavoriteArt()
        case .category(let category): icon(category.symbolName)
        case .smart(let item): SmartArtwork(list: item)
        case .folder: icon("folder.fill")
        case .artist(let artist):
            ArtCover(art: CoverArt(library.portrait(of: artist)), cornerRadius: 0, size: size)
                .clipShape(Circle())
        case .album(let album):
            ArtCover(art: CoverArt(library.picture(of: album)), cornerRadius: 4, size: size)
        case .playlist(let list): StudioPlaylistArt(list: list, radius: 4, size: size)
        case .track(let track): StudioCover(track: track, size: size).modifier(PlayingMark(track: track))
        }
    }

    private func icon(_ symbol: String) -> some View {
        ZStack {
            Studio.surface
            StudioIcon(symbol: symbol)
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}
