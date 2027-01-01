import SwiftUI

struct StudioCollectionView<Extra: View>: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.engine) private var audio
    @Environment(\.dismiss) private var dismiss
    @Environment(\.barHeight) private var barHeight
    @Environment(\.isActiveTab) private var active
    @Environment(\.visualsPaused) private var paused
    @Environment(\.scenePhase) private var phase
    @FocusState private var focused: Bool
    @State private var motion = StudioCollectionMotion()
    @EnvironmentObject private var orders: PlaylistOrders
    @State private var temporaryOrder = ListOrder.original
    @State private var text = ""
    @State private var searching = false
    @State private var showAllArtist = false
    @State private var jump = 0
    @StateObject private var results = SongCollectionResults()
    private var songs: StudioCollectionSongs { results.songs }
    @State private var dialogs = PlaylistDialogs()
    @State private var sheet: Sheet?
    @State private var menuOpen = false
    @State private var pending: StudioCollectionPanel.Action?
    @State private var chosen: Set<String>?

    private enum Sheet: Identifiable {
        case add, edit, reorder, duplicates
        case copy([String])
        var id: Int {
            switch self {
            case .add: return 0
            case .edit: return 1
            case .reorder: return 2
            case .duplicates: return 3
            case .copy: return 4
            }
        }
    }

    let model: StudioCollectionData
    let loading: Bool
    let portraitHeight: CGFloat
    let extra: Extra

    init(_ model: StudioCollectionData, loading: Bool = false, portraitHeight: CGFloat = 0, @ViewBuilder extra: () -> Extra) {
        self.model = model
        self.loading = loading
        self.portraitHeight = portraitHeight
        self.extra = extra()
    }

    private var query: StudioCollectionQuery {
        .collection(library, ids: model.ids, tracks: model.tracks, playlistID: model.list?.id,
                    text: text, order: order.wrappedValue)
    }

    private var order: Binding<ListOrder> {
        if let list = model.list { return $orders[playlist: list.id] }
        return $temporaryOrder
    }

    var body: some View {
        let request = query
        let ready = !loading && request.canUseResults(from: results.answered)
        let changingArtistRows = model.artistPage && results.answered?.tracks != request.tracks
        let canFold = model.artistPage && !searching && chosen == nil && temporaryOrder == .original && songs.rows.count > 5
        let visible = active && !paused && phase == .active
        StudioScroll(jump: jump, placement: .navigation, onOffset: { motion.offset($0) }) {
            header(ready: ready)
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                if !searching {
                    StudioCollectionHero(motion: motion, model: model, total: ready ? songs.total : nil,
                                         loading: loading, portraitHeight: portraitHeight)
                    controls(ready: ready)
                    if active, let page = model.profile, page.artist != nil || page.complete {
                        ArtistBiography(artist: page.artist, name: model.title)
                    }
                    if songs.canDownload, let ids = model.ids { DownloadNote(songs: ids) }
                    if model.artistPage && (loading || !model.tracks.isEmpty) {
                        StudioArtistHeading(local: model.localArtist, count: canFold && !changingArtistRows ? songs.rows.count : nil,
                                            expanded: $showAllArtist)
                    }
                }
                if loading || changingArtistRows || results.answered == nil || (!ready && songs.rows.isEmpty) {
                    LoadingRows(count: 5)
                } else if songs.rows.isEmpty {
                    Text(localization[text.isEmpty ? .emptyList : .searchEmptyTitle])
                        .foregroundStyle(Studio.secondary).padding(.vertical, 16)
                    if !text.isEmpty {
                        Button(localization[.clearSearch]) { text = "" }
                            .frame(minHeight: 44).foregroundStyle(Studio.green)
                    } else if model.list != nil {
                        Button(localization[.addTracks]) { sheet = .add }
                            .frame(minHeight: 44).foregroundStyle(Studio.green)
                    }
                } else {
                    StudioCollectionRows(songs: canFold && !showAllArtist ? songs.artistPreview() : songs,
                                         chosen: $chosen, remove: model.list == nil ? nil : remove,
                                         radioSource: model.radioSource, isMix: model.isMix)
                        .disabled(!ready)
                        .padding(.trailing, songs.letters.isEmpty ? 0 : 12)
                }
                if !searching && chosen == nil { extra }
            }
            .padding(.horizontal, Studio.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 20)
            .background(alignment: .top) {
                if !model.artistPage {
                    StudioCollectionWash(track: model.picture, custom: model.list?.customCover)
                }
            }
        }
        .modifier(LibraryIndex(display: results.display))
        .environment(\.barHeight, barHeight + (chosen == nil ? 0 : 72))
        .background { Studio.background.ignoresSafeArea() }
        .scrollDismissesKeyboard(.immediately)
        .onScrollPhaseChange { _, phase in
            if phase == .interacting {
                if active && !searching { motion.beginPull() }
            } else if motion.finishPull() && active && !searching && model.count > 0 {
                showSearch()
            }
        }
        .onChange(of: active) { _, visible in if !visible { _ = motion.finishPull() } }
        .overlay(alignment: .bottom) {
            if let chosen { selection(chosen).disabled(!ready).padding(.bottom, barHeight + 8) }
        }
        .playlistDialogs($dialogs) { dismiss() }
        .sheet(isPresented: $menuOpen, onDismiss: runPending) {
            StudioCollectionPanel(model: model, order: order, searching: searching) { action in
                pending = action
                menuOpen = false
            }
        }
        .sheet(item: $sheet) { page($0) }
        .task(id: visible && !loading ? request : nil) {
            guard visible, !loading else { return }
            guard await results.load(request, list: model.list, snapshot: library.data) else { return }
            if let ids = request.ids, chosen != nil { chosen?.formIntersection(ids) }
            if model.artistPage, chosen != nil { chosen?.formIntersection(request.tracks.map(\.id)) }
        }
    }

    private func header(ready: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                StudioButton(symbol: "chevron.left", title: .back) {
                    if searching { text = ""; searching = false; jump += 1 }
                    else if chosen != nil { chosen = nil }
                    else { dismiss() }
                }
                .background(Studio.surface, in: Circle())
                StudioCollectionTitle(motion: motion, title: model.title, queue: songs.queue, searching: searching,
                                      radioSource: model.radioSource, isMix: model.isMix)
                    .disabled(!ready)
                if chosen != nil {
                    Button(localization[.done]) { chosen = nil }.frame(minHeight: 44)
                } else {
                    if model.count > 0 && !searching {
                        StudioButton(symbol: "magnifyingglass", title: .search, action: showSearch)
                            .background(Studio.surface, in: Circle())
                    }
                    if model.count > 0 || model.list != nil || model.pin != nil || model.favorites {
                        StudioButton(symbol: "ellipsis", title: .more) {
                            focused = false
                            menuOpen = true
                        }
                        .background(Studio.surface, in: Circle())
                    }
                }
            }
            .padding(.horizontal, 10)
            if searching {
                StudioField(text: $text, prompt: .filterPrompt)
                    .focused($focused)
                    .onAppear { focused = true }
                    .padding(.horizontal, Studio.margin)
                    .padding(.bottom, 8)
            }
        }
    }

    private func showSearch() {
        searching = true
        jump += 1
    }

    private func controls(ready: Bool) -> some View {
        HStack(spacing: 4) {
            if let artist = model.artist, model.artistPage {
                StudioArtistActions(link: artist, cover: model.picture?.coverURL)
            } else if let album = model.album {
                AlbumHeart(album: album)
            } else if let remote = model.remote {
                StudioCollectionSave(playlist: remote)
            } else if model.list != nil {
                StudioButton(symbol: "plus.circle", title: .addTracks) { sheet = .add }
            }
            if songs.canDownload && model.ids != nil { DownloadButton(songs: songs.visible).disabled(!ready) }
            Spacer(minLength: 0)
            if songs.queue.count > 1 {
                StudioButton(symbol: "shuffle", title: .shuffle) {
                    guard let first = songs.queue.randomElement(), let audio else { return }
                    StudioCollectionPlayback.play(first, in: songs.queue, using: audio, source: model.radioSource, isMix: model.isMix)
                    if audio.queue.shuffle == .off { audio.setShuffle(.normal) }
                }
                .disabled(!ready)
            }
            StudioCollectionPlaySlot(motion: motion, queue: songs.queue, radioSource: model.radioSource, isMix: model.isMix)
                .disabled(!ready)
        }
    }

    private func runPending() {
        guard let action = pending else { return }
        pending = nil
        switch action {
        case .select: chosen = []
        case .add: sheet = .add
        case .edit: sheet = .edit
        case .reorder: if !searching { sheet = .reorder }
        case .duplicates: sheet = .duplicates
        case .delete: if let list = model.list { dialogs.delete(list) }
        }
    }

    private func selection(_ ids: Set<String>) -> some View {
        let visible = songs.visible
        let ordered = songs.ordered.filter { ids.contains($0.id.trackID) }
        return SongSelectionBar(
            count: ids.count, isAll: SongChoice.isAll(ids, shown: visible), isFiltered: visible.count < model.count,
            canChooseAll: !visible.isEmpty, hiddenCount: SongChoice.hidden(ids, shown: visible),
            canPlay: ordered.contains { $0.track != nil },
            addTitle: .addToOtherPlaylist,
            onAll: { chosen = SongChoice.toggledAll(ids, shown: visible) },
            onPlay: {
                let queue = ordered.compactMap(\.track)
                if let first = queue.first {
                    StudioCollectionPlayback.play(first, in: queue, using: audio, source: model.radioSource, isMix: model.isMix)
                    chosen = nil
                }
            },
            onAdd: { sheet = .copy(ordered.map(\.id.trackID)) },
            onRemove: model.list == nil ? nil : { remove(ids) }
        )
        .padding(.horizontal, Studio.margin)
    }

    private func remove(_ ids: Set<String>) {
        guard let list = model.list, !ids.isEmpty else { return }
        Task { if await library.remove(ids, fromPlaylist: list.id) { chosen = nil } }
    }

    @ViewBuilder private func page(_ sheet: Sheet) -> some View {
        switch sheet {
        case .copy(let ids):
            StudioPlaylistPicker(ids: ids, excluded: model.list?.id) { chosen = nil }
        case .add:
            if let list = model.list { AddTracksSheet(playlistID: list.id) }
        case .edit:
            if let list = model.list { PlaylistEditSheet(list: list) }
        case .reorder:
            if let list = model.list { ReorderSheet(playlistID: list.id) { orders[playlist: list.id] = .original } }
        case .duplicates:
            if let list = model.list { DuplicateReview(playlistID: list.id) }
        }
    }
}

extension StudioCollectionView where Extra == EmptyView {
    init(_ model: StudioCollectionData, loading: Bool = false) { self.init(model, loading: loading) { EmptyView() } }
}
