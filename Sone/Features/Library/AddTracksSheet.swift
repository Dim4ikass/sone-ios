import SwiftUI

/// Fills one playlist: finds songs in the library and on the internet, a tap adds them.
struct AddTracksSheet: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss
    /// Its own search, the one of the tab stays as it is.
    @StateObject private var search = SearchStore()

    let playlistID: String

    private static let suggestionLimit = 100

    private var isIdle: Bool { search.query.allSatisfy(\.isWhitespace) }

    var body: some View {
        let known = Set(library.playlist(playlistID)?.entries.map(\.trackID) ?? [])
        VStack(spacing: 0) {
            HStack {
                Text(localization[.addTracks])
                    .font(.title2.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Metrics.gap)
                Button(localization[.done]) { dismiss() }
                    .fontWeight(.semibold)
                    .frame(minHeight: Metrics.touchTarget)
            }
            .padding(.top, 20)
            .padding(.bottom, 8)
            SearchField(text: $search.query).padding(.bottom, Metrics.gap)

            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                    if isIdle {
                        section(.favorites, library.queue(Array(library.data.favorites.prefix(Self.suggestionLimit))), known)
                    } else {
                        section(.inLibrary, search.library, known)
                        section(.searchOnline, search.online.all, known)
                        status
                    }
                }
                .padding(.bottom, 24)
            }
            .sheetScrollEdges()
            .dismissesKeyboard()
        }
        .padding(.horizontal, 20)
        .task(id: search.query) { await search.search() }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .glassSheet()
        .duplicateQuestions()
    }

    @ViewBuilder
    private func section(_ title: L10nKey, _ tracks: [Track], _ known: Set<String>) -> some View {
        if !tracks.isEmpty {
            SectionView(localization[title]) {
                LazyVStack(spacing: 0) {
                    ForEach(tracks) { track in row(track, isKnown: known.contains(track.id)) }
                }
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        if search.library.isEmpty, search.online.all.isEmpty {
            if search.isSearching {
                LoadingRows()
            } else if !search.online.failed.isEmpty {
                EmptyStateView(
                    symbolName: "wifi.slash",
                    title: String(
                        format: localization[.searchPartly], search.online.failed.map(\.title).joined(separator: ", ")
                    ),
                    text: localization[.checkConnection]
                )
            } else {
                NothingFound()
            }
        } else if search.isSearching {
            ProgressView().frame(maxWidth: .infinity)
        }
    }

    private func row(_ track: Track, isKnown: Bool) -> some View {
        Button {
            Task { await library.offer([track.id], toPlaylist: playlistID) }
        } label: {
            HStack(spacing: Metrics.gap) {
                CoverView(track: track, cornerRadius: Metrics.rowRadius, size: .row).frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(localization.title(of: track)).font(.body.weight(.medium))
                    Text(localization.artist(of: track)).font(.subheadline).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: isKnown ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 24))
                    .foregroundStyle(isKnown ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable(haptic: true))
        .accessibilityValue(isKnown ? localization[.added] : "")
    }
}
