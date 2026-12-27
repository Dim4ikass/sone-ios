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

/// Look up only a public, resolved catalog name. Keep the introduction linked to its source.
struct ArtistBiography: View {
    @EnvironmentObject private var localization: LocalizationManager
    let artist: DeezerArtist
    @State private var biography: Biography?
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let biography, let source = biography.page {
                SectionView(localization[.aboutArtist]) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(biography.text)
                            .font(.subheadline)
                            .lineSpacing(3)
                            .lineLimit(expanded ? nil : 4)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: Metrics.gap) {
                            Button(localization[expanded ? .showLess : .showMore]) { expanded.toggle() }
                                .font(.subheadline.weight(.semibold))
                                .frame(minHeight: Metrics.touchTarget)
                            Spacer(minLength: 0)
                            Link(destination: source) {
                                Text(verbatim: "Wikipedia · CC BY-SA")
                                    .font(.caption)
                                    .frame(minHeight: Metrics.touchTarget)
                            }
                        }
                    }
                }
            }
        }
        .task(id: "\(artist.id)-\(localization.language.rawValue)") {
            biography = nil
            expanded = false
            let answer = try? await Wikipedia.biography(of: artist.name, language: localization.language.rawValue)
            guard !Task.isCancelled, let answer,
                  answer.page?.scheme == "https",
                  answer.page?.host?.hasSuffix(".wikipedia.org") == true else { return }
            biography = answer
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
