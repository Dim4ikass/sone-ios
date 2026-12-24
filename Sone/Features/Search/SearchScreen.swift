import SwiftUI

/// Searches the library, YouTube and SoundCloud at the same time. Without a query it shows what is popular.
struct SearchScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var search: SearchStore

    @State private var attempt = 0
    /// The query whose songs of the library are all shown.
    @State private var expandedQuery: String?

    private struct Request: Equatable {
        let query: String
        let attempt: Int
    }

    /// More library songs than this would push the online ones out of sight.
    private static let libraryPreview = 5

    private var isIdle: Bool { search.query.allSatisfy(\.isWhitespace) }

    var body: some View {
        TabScaffold(.search, title: localization[.search]) {
            ProfileButton()
        } content: {
            SearchField(text: $search.query)
            if isIdle {
                ExploreOverview().transition(.opacity)
            } else {
                results.transition(.opacity)
            }
        }
        .animation(Motion.reveal, value: isIdle)
        .task(id: Request(query: search.query, attempt: attempt)) { await search.search() }
    }

    @ViewBuilder
    private var results: some View {
        if !search.library.isEmpty {
            let isExpanded = expandedQuery == search.query
            SectionView(localization[.inLibrary]) {
                TrackList(
                    tracks: isExpanded ? search.library : Array(search.library.prefix(Self.libraryPreview)),
                    queue: search.library
                )
                if !isExpanded, search.library.count > Self.libraryPreview {
                    Button(localization[.showAll]) {
                        withAnimation(Motion.smooth) { expandedQuery = search.query }
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: Metrics.touchTarget)
                }
            }
        }
        if !search.online.all.isEmpty {
            SectionView(localization[.searchOnline]) {
                TrackList(tracks: search.online.all, queue: search.online.all)
            }
        }
        status(isEmpty: search.library.isEmpty && search.online.all.isEmpty)
    }

    @ViewBuilder
    private func status(isEmpty: Bool) -> some View {
        let failed = search.online.failed.map(\.title).joined(separator: ", ")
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
                title: String(format: localization[.searchPartly], failed),
                text: localization[.checkConnection],
                retry: { attempt += 1 }
            )
        } else if !failed.isEmpty {
            Text(String(format: localization[.searchPartly], failed))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        } else if isEmpty {
            EmptyStateView(
                symbolName: "questionmark.circle",
                title: localization[.searchEmptyTitle],
                text: localization[.searchEmptyText]
            )
        }
    }
}

/// Rows of tracks that play as one queue.
struct TrackList: View {
    let tracks: [Track]
    let queue: [Track]
    var linksArtist = true

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(tracks) { track in
                TrackRow(track: track, queue: queue, linksArtist: linksArtist)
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
