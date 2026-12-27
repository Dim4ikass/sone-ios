import SwiftUI

/// The groups of the releases, in the order in which the page shows them.
enum ArtistReleaseKind: CaseIterable {
    case albums, singles, eps, compilations

    /// - Parameter type: The record type of Deezer. An unknown one counts as an album, like in `details(of:)`.
    init(type: String) {
        switch type {
        case "single": self = .singles
        case "ep": self = .eps
        case "compile": self = .compilations
        default: self = .albums
        }
    }

    var title: L10nKey {
        switch self {
        case .albums: return .artistPhaseAlbums
        case .singles: return .artistPhaseSingles
        case .eps: return .artistPhaseEPs
        case .compilations: return .artistPhaseCompilations
        }
    }
}

struct ArtistReleaseGroup: Identifiable {
    let kind: ArtistReleaseKind
    let releases: [DeezerRelease]
    var id: ArtistReleaseKind { kind }

    /// Empty groups are left out. Within a group the releases keep their order.
    static func grouped(_ releases: [DeezerRelease]) -> [ArtistReleaseGroup] {
        let byKind = Dictionary(grouping: releases) { ArtistReleaseKind(type: $0.type) }
        return ArtistReleaseKind.allCases.compactMap { kind in
            byKind[kind].map { ArtistReleaseGroup(kind: kind, releases: $0) }
        }
    }
}

/// One group with the newest three releases, the others on request.
struct ArtistReleaseSection: View {
    @EnvironmentObject private var localization: LocalizationManager
    @State private var expanded = false

    let group: ArtistReleaseGroup
    let artist: String

    init(group: ArtistReleaseGroup, artist: String) {
        self.group = group
        self.artist = artist
    }

    var body: some View {
        SectionView(localization[group.kind.title]) {
            if group.releases.count > 3 {
                ArtistDisclosure(count: group.releases.count, expanded: $expanded)
            }
        } content: {
            LazyVStack(spacing: 0) {
                ForEach(expanded ? group.releases : Array(group.releases.prefix(3)), id: \.id) { release in
                    NavigationLink(value: AppRoute.release(release, artist: artist)) {
                        ReleaseRow(release: release)
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
    }
}

struct ReleaseRow: View {
    @EnvironmentObject private var localization: LocalizationManager
    let release: DeezerRelease

    var body: some View {
        HStack(spacing: Metrics.gap) {
            CoverView(track: .picture(release.cover, seed: release.title), cornerRadius: Metrics.rowRadius, size: .row)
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
        return [self[type], release.date.map { day($0) }].compactMap { $0 }.joined(separator: " · ")
    }

    /// From YYYY-MM-DD.
    func day(_ text: String) -> String {
        day(text, Date.FormatStyle(date: .abbreviated, time: .omitted))
    }

    /// "6 August 2015", or "2015" when only the year is known.
    func releaseDate(_ text: String) -> String {
        text.count == 4 ? text : day(text, Date.FormatStyle(date: .long, time: .omitted))
    }

    /// - Parameter style: What to show of the date. Language and time zone are set here.
    func day(_ text: String, _ style: Date.FormatStyle) -> String {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard parts.count == 3, let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        else { return text }
        var style = style.locale(locale)
        style.calendar = calendar
        style.timeZone = .gmt
        return date.formatted(style)
    }
}
