import SwiftUI

/// A match is a suggestion. The user must select individual entries and confirm.
struct DuplicateReview: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss
    let playlistID: String
    @State private var matches: [PlaylistMatch] = []
    @State private var selected: Set<PlaylistMatch> = []
    @State private var busy = true
    @State private var problem: L10nKey?
    @State private var confirm = false

    var body: some View {
        VStack(spacing: Metrics.gap) {
            HStack {
                Button(localization[.cancel]) { dismiss() }
                Spacer()
                Text(String(format: localization[.selectedCount], selected.count)).font(.subheadline)
            }
            .frame(minHeight: 44)
            Text(localization[.reviewMatches]).font(.title2.weight(.bold))
            if let problem { Text(localization[problem]).font(.subheadline) }
            if busy {
                ProgressView()
            } else if matches.isEmpty && problem == nil {
                Text(localization[.duplicatesNone]).foregroundStyle(.secondary)
            }
            ScrollView {
                LazyVStack(spacing: Metrics.gap) {
                    ForEach(matches) { match in
                        VStack(alignment: .leading, spacing: 8) {
                            entry(match.kept, label: .reviewKeep, symbol: "lock")
                            Divider()
                            Button {
                                if !selected.insert(match).inserted { selected.remove(match) }
                            } label: {
                                entry(match.id, label: .removeFromPlaylist,
                                      symbol: selected.contains(match) ? "checkmark.circle.fill" : "circle")
                            }
                            .buttonStyle(.pressable)
                            .accessibilityAddTraits(selected.contains(match) ? .isSelected : [])
                        }
                        .padding(Metrics.gap)
                        .glassPanel()
                    }
                }
            }
            .sheetScrollEdges()
            if !matches.isEmpty {
                Button(localization[.removeFromPlaylist]) { confirm = true }
                    .frame(minHeight: 44)
                    .disabled(busy || selected.isEmpty)
            }
        }
        .padding(Metrics.margin)
        .glassSheet()
        .task { await load() }
        .alert(localization[.removeFromPlaylist], isPresented: $confirm) {
            Button(localization[.cancel], role: .cancel) {}
            Button(localization[.removeFromPlaylist], role: .destructive) {
                busy = true
                Task {
                    if await library.removeReviewed(selected, fromPlaylist: playlistID) { dismiss() }
                    else { problem = library.problem ?? .reviewChanged; await load() }
                }
            }
        } message: { Text(String(format: localization[.reviewConfirm], selected.count)) }
    }

    private func entry(_ id: String, label: L10nKey, symbol: String) -> some View {
        HStack(spacing: Metrics.gap) {
            if let item = library.data.items[id] {
                CoverView(track: item.playable, cornerRadius: 8, size: .row).frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(localization[label]).font(.caption).foregroundStyle(.secondary)
                    Text(item.title).font(.subheadline.weight(.semibold))
                    Text([item.artist, item.album, item.playable?.site?.rawValue ?? ""]
                        .filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: symbol)
        }
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }

    private func load() async {
        defer { busy = false }
        selected = []
        do { matches = try await library.db.playlistMatches(playlistID) }
        catch { matches = []; problem = .libraryFailure }
    }
}
