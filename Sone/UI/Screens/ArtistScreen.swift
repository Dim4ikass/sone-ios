import SwiftUI

/// Popular songs, releases from new to old and similar artists. The songs of the library are shown
/// without the network too.
struct ArtistScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore
    @Environment(\.dismiss) private var dismiss

    let link: ArtistLink
    /// Opened over another screen, so it needs a button to close it.
    var isSheet = false

    @State private var page: ArtistPage?
    @State private var hasFailed = false
    @State private var attempt = 0

    private struct Request: Equatable {
        let link: ArtistLink
        let attempt: Int
    }

    private var name: String { page?.artist?.name ?? Credits.primary(link.name) ?? link.name }
    private var deezerID: Int64? { page?.artist?.id ?? link.deezerID }

    var body: some View {
        ScreenScaffold(title: name, showsMiniPlayer: !isSheet) {
            header
            if let page {
                content(page)
            } else if hasFailed {
                EmptyStateView(
                    symbolName: "exclamationmark.triangle",
                    title: localization[.artistFailed],
                    text: localization[.checkConnection],
                    retry: { attempt += 1 }
                )
            } else {
                LoadingRows()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isSheet {
                ToolbarItem(placement: .confirmationAction) {
                    Button(localization[.done]) { dismiss() }
                }
            }
        }
        .task(id: Request(link: link, attempt: attempt)) {
            guard page == nil else { return }
            hasFailed = false
            do { page = try await CatalogLoader.artist(link) } catch { hasFailed = !Task.isCancelled }
        }
    }

    private var header: some View {
        let isFollowed = recommendations.isFollowed(name, id: deezerID)
        return HStack(spacing: Metrics.margin) {
            CoverView(track: .picture(page?.artist?.cover, seed: name), cornerRadius: 48)
                .frame(width: 96, height: 96)
            VStack(alignment: .leading, spacing: 10) {
                Text(name).font(.title2.weight(.bold)).lineLimit(2)
                AccentButton(
                    title: localization[isFollowed ? .following : .follow],
                    symbolName: isFollowed ? "checkmark" : "plus"
                ) {
                    Task {
                        await recommendations.toggleSubscription(name, id: deezerID, cover: page?.artist?.cover)
                    }
                }
                .accessibilityHint(localization[isFollowed ? .unfollowHint : .followHint])
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func content(_ page: ArtistPage) -> some View {
        if page.isOffline {
            Text(localization[.artistOffline]).font(.footnote).foregroundStyle(.secondary)
        }
        if !page.popular.isEmpty {
            SectionView(localization[.popular]) {
                TrackList(tracks: Array(page.popular.prefix(8)), queue: page.popular, linksArtist: false)
            }
        }
        if !page.releases.isEmpty {
            SectionView(localization[.releases]) {
                LazyVStack(spacing: 0) {
                    ForEach(page.releases, id: \.id) { release in
                        NavigationLink {
                            ReleaseScreen(release: release, artist: name, isSheet: isSheet)
                        } label: {
                            ReleaseRow(release: release)
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
        }
        if !page.library.isEmpty {
            SectionView(localization[.library]) {
                TrackList(tracks: page.library, queue: page.library, linksArtist: false)
            }
        }
        if !page.related.isEmpty {
            SectionView(localization[.relatedArtists]) {
                CoverShelf(items: page.related.map { ArtistCard(name: $0.name, deezerID: $0.id, cover: $0.cover) }) {
                    ArtistCardLink(artist: $0, isSheet: isSheet)
                }
            }
        }
        if page.artist == nil, !page.isOffline, page.library.isEmpty {
            EmptyStateView(symbolName: "music.mic", title: localization[.artistUnknown], text: localization[.artistUnknownText])
        }
    }
}

/// Artist in a shelf.
struct ArtistCard: Identifiable {
    let name: String
    let deezerID: Int64?
    let cover: String?
    var id: String { "\(name)-\(deezerID ?? 0)" }
}

struct ArtistCardLink: View {
    let artist: ArtistCard
    var isSheet = false

    var body: some View {
        NavigationLink {
            ArtistScreen(link: ArtistLink(name: artist.name, deezerID: artist.deezerID), isSheet: isSheet)
        } label: {
            CoverCard(track: .picture(artist.cover, seed: artist.name), title: artist.name, subtitle: "", isRound: true)
        }
        .buttonStyle(.pressable)
    }
}

struct ReleaseRow: View {
    @EnvironmentObject private var localization: LocalizationManager
    let release: DeezerRelease

    var body: some View {
        HStack(spacing: Metrics.gap) {
            CoverView(track: .picture(release.cover, seed: release.title), cornerRadius: 10)
                .frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 2) {
                Text(release.title).font(.body.weight(.medium))
                Text(localization.details(of: release)).font(.subheadline).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: Metrics.gap)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}

extension LocalizationManager {
    /// "Single · 4 Dec 2026".
    func details(of release: DeezerRelease) -> String {
        let type: L10nKey
        switch release.type {
        case "single": type = .typeSingle
        case "ep": type = .typeEP
        case "compile": type = .typeCompilation
        default: type = .typeAlbum
        }
        return [self[type], release.date.map(day)].compactMap { $0 }.joined(separator: " · ")
    }

    /// From YYYY-MM-DD.
    private func day(_ text: String) -> String {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard parts.count == 3, let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        else { return text }
        var style = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, calendar: calendar)
        style.timeZone = .gmt
        return date.formatted(style)
    }
}
