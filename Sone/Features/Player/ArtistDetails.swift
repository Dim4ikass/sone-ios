import SwiftUI

struct ArtistDisclosure: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduced
    let count: Int
    @Binding var expanded: Bool

    var body: some View {
        Button {
            withAnimation(reduced ? nil : Motion.snappy) { expanded.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(String(count))
                Image(systemName: expanded ? "chevron.up" : "chevron.down")
            }
            .font(.subheadline.weight(.semibold))
            .frame(minWidth: Metrics.touchTarget, minHeight: Metrics.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable(haptic: true))
        .accessibilityLabel(localization[expanded ? .showLess : .showAll])
        .accessibilityValue(String(count))
    }
}

/// Match the collapsed text and its controls at the current Dynamic Type size.
struct ArtistBioPlaceholder: View {
    @ScaledMetric(relativeTo: .body) private var textHeight: CGFloat = 84

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<4, id: \.self) { line in
                Capsule()
                    .fill(Color.primary.opacity(0.10))
                    .frame(maxWidth: line == 3 ? 136 : .infinity)
                    .frame(height: textHeight * 0.12)
                    .frame(height: textHeight / 4)
            }
        }
        .padding(.bottom, Metrics.touchTarget + 4)
        .accessibilityHidden(true)
    }
}

/// Preserve the source and the expand action at large text sizes, including long translations.
struct ArtistBioActions: View {
    @EnvironmentObject private var localization: LocalizationManager
    let source: URL?
    let expanded: Bool
    let showsToggle: Bool
    let toggle: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Metrics.gap) {
                disclosure.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                reference.fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: 0) {
                disclosure
                reference
            }
        }
    }

    @ViewBuilder private var disclosure: some View {
        if showsToggle {
            Button(localization[expanded ? .showLess : .showMore], action: toggle)
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: Metrics.touchTarget)
                .buttonStyle(.pressable)
        }
    }

    @ViewBuilder private var reference: some View {
        if let source {
            Link(destination: source) {
                Text(verbatim: "Wikipedia · CC BY-SA")
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: Metrics.touchTarget)
            }
        }
    }
}

/// Only resolved catalog names start a request. Unresolved names can reuse an offline article.
struct ArtistBiography: View {
    @EnvironmentObject private var localization: LocalizationManager
    let artist: DeezerArtist?
    let name: String
    @State private var answer: (key: String, biography: Biography?)?
    @State private var expanded = false

    private var key: String { "\(artist?.id ?? 0)-\(name)-\(localization.language.rawValue)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if answer?.key != key, artist != nil {
                SectionView(localization[.aboutArtist]) { ArtistBioPlaceholder() }
            } else if answer?.key == key, let biography = answer?.biography, let source = biography.page {
                SectionView(localization[.aboutArtist]) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(biography.text)
                            .font(.subheadline)
                            .lineSpacing(3)
                            .lineLimit(expanded ? nil : 4)
                            .fixedSize(horizontal: false, vertical: true)
                        ArtistBioActions(source: source, expanded: expanded, showsToggle: true) { expanded.toggle() }
                    }
                }
            }
        }
        .task(id: key) {
            let request = key
            guard answer?.key != request || answer?.biography == nil else { return }
            expanded = false
            let result = await ArtistProfiles.shared.biography(of: name, language: localization.language.rawValue,
                                                                cachedOnly: artist == nil)
            guard !Task.isCancelled else { return }
            if case .biography(let bio) = result, bio.page?.scheme == "https",
               bio.page?.host?.hasSuffix(".wikipedia.org") == true {
                answer = (request, bio)
            } else {
                answer = (request, nil)
            }
        }
    }
}

/// Matches local track IDs, never a substring of the artist's name.
struct ArtistPlaylists: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    let tracks: [Track]
    @State private var matches: [LibraryPlaylist] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !matches.isEmpty {
                SectionView(localization[.playlists]) {
                    LazyVStack(spacing: 0) {
                        ForEach(matches) { list in
                            NavigationLink(value: AppRoute.playlist(list.id)) {
                                CatalogRow(art: library.art(of: list), title: list.title,
                                           subtitle: String(format: localization[.trackCount], list.entries.count))
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                }
            }
        }
        .task(id: library.revision) {
            let result = await CatalogLoader.playlists(in: library.data.playlists, containing: tracks)
            if !Task.isCancelled { matches = result }
        }
    }
}
