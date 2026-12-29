import SwiftUI

/// All songs of a playlist with handles. The new order is saved with "Done". A `List` scrolls by itself while a row
/// is held at the edge, which matters for long playlists.
struct ReorderSheet: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss

    let playlistID: String
    let onSave: () -> Void

    @State private var songs: [String] = []

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(localization[.cancel]) { dismiss() }
                Spacer(minLength: Metrics.gap)
                Button(localization[.done], action: save).fontWeight(.semibold)
            }
            .frame(minHeight: Metrics.touchTarget)
            .padding(.horizontal, 20)
            .padding(.top, 16)

            List {
                ForEach(songs, id: \.self) { id in
                    row(id).listRowBackground(Color.clear)
                }
                .onMove { source, destination in
                    songs.move(fromOffsets: source, toOffset: destination)
                }
            }
            .listStyle(.plain)
            .sheetScrollEdges()
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(.active))
        }
        .onAppear {
            if songs.isEmpty { songs = library.playlist(playlistID)?.entries.map(\.trackID) ?? [] }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .glassSheet()
    }

    private func row(_ id: String) -> some View {
        let item = library.data.items[id]
        return HStack(spacing: Metrics.gap) {
            CoverView(track: item?.playable, cornerRadius: max(0, Metrics.rowRadius - 2), size: .row).frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(item?.title ?? "").font(.body.weight(.medium))
                Text(item?.artist ?? "").font(.footnote).foregroundStyle(.secondary)
            }
            .lineLimit(1)
        }
    }

    private func save() {
        let songs = songs
        onSave()
        dismiss()
        Task { await library.reorder(songs, inPlaylist: playlistID) }
    }
}
