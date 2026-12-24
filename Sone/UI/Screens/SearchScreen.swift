import SwiftUI

/// Searches the library, YouTube and SoundCloud at the same time.
struct SearchScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var search: SearchStore

    @State private var attempt = 0

    private struct Request: Equatable {
        let query: String
        let attempt: Int
    }

    /// More library songs than this would push the online ones out of sight.
    private let libraryPreview = 5

    var body: some View {
        ScreenScaffold(title: localization[.search]) {
            SearchField(text: $search.query)

            if search.query.trimmingCharacters(in: .whitespaces).isEmpty {
                EmptyStateView(
                    symbolName: "magnifyingglass",
                    title: localization[.searchIdleTitle],
                    text: localization[.searchIdleText]
                )
            } else {
                Picker(localization[.searchScope], selection: $search.scope) {
                    Text(localization[.searchAll]).tag(SearchScope.all)
                    Text(localization[.library]).tag(SearchScope.library)
                    Text(OnlineSite.youtube.title).tag(SearchScope.youtube)
                    Text(OnlineSite.soundcloud.title).tag(SearchScope.soundcloud)
                }
                .pickerStyle(.segmented)
                results
            }
        }
        .task(id: Request(query: search.query, attempt: attempt)) { await search.search() }
    }

    @ViewBuilder
    private var results: some View {
        switch search.scope {
        case .all:
            if !search.library.isEmpty {
                SectionView(localization[.library]) {
                    TrackList(tracks: Array(search.library.prefix(libraryPreview)), queue: search.library)
                    if search.library.count > libraryPreview {
                        Button(localization[.showAll]) { search.scope = .library }
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: Metrics.touchTarget)
                    }
                }
            }
            if !search.online.all.isEmpty {
                SectionView(localization[.searchOnline]) {
                    TrackList(tracks: search.online.all, queue: search.online.all, showsSite: true)
                }
            }
            status(isEmpty: search.library.isEmpty && search.online.all.isEmpty)
        case .library:
            TrackList(tracks: search.library, queue: search.library)
            if search.library.isEmpty { noResults }
        case .youtube, .soundcloud:
            let tracks = search.scope.site.flatMap { search.online.bySite[$0] } ?? []
            TrackList(tracks: tracks, queue: tracks)
            status(isEmpty: tracks.isEmpty)
        }
    }

    @ViewBuilder
    private func status(isEmpty: Bool) -> some View {
        let failed = search.online.failed.filter { search.scope.site == nil || search.scope.site == $0 }
        if search.isSearching, isEmpty {
            LoadingRows()
        } else if search.isSearching {
            HStack(spacing: Metrics.gap) {
                ProgressView()
                Text(localization[.searchRunning]).font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        } else if !failed.isEmpty, isEmpty {
            EmptyStateView(
                symbolName: "wifi.slash",
                title: String(format: localization[.searchPartly], failed.map(\.title).joined(separator: ", ")),
                text: localization[.checkConnection],
                retry: { attempt += 1 }
            )
        } else if !failed.isEmpty {
            Text(String(format: localization[.searchPartly], failed.map(\.title).joined(separator: ", ")))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        } else if isEmpty {
            noResults
        }
    }

    private var noResults: some View {
        EmptyStateView(
            symbolName: "questionmark.circle",
            title: localization[.searchEmptyTitle],
            text: localization[.searchEmptyText]
        )
    }
}

/// Rows of tracks that play as one queue.
struct TrackList: View {
    let tracks: [Track]
    let queue: [Track]
    var showsSite = false
    var linksArtist = true

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(tracks) { track in
                TrackRow(track: track, queue: queue, showsSite: showsSite, linksArtist: linksArtist)
            }
        }
    }
}

/// Own field instead of `.searchable`: the system cancel button would ignore the in-app language.
private struct SearchField: View {
    @EnvironmentObject private var localization: LocalizationManager
    @FocusState private var isFocused: Bool

    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(localization[.searchPrompt], text: $text)
                .focused($isFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(localization[.clearSearch])
            }
        }
        .padding(.leading, Metrics.margin)
        .padding(.trailing, text.isEmpty ? Metrics.margin : 0)
        .frame(minHeight: 48)
        .contentShape(Capsule())
        .onTapGesture { isFocused = true }
        .glassSurface(in: Capsule())
    }
}
