import SwiftUI

/// Adds songs to a playlist that is chosen here, or to a new one.
struct PlaylistPickerSheet: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss

    let tracks: [String]
    /// The playlist the songs come from, nil if they come from another list.
    var excluded: String? = nil
    let onDone: () -> Void

    @State private var isNaming = false
    @State private var name = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.margin) {
                Text(localization[excluded == nil ? .addToPlaylist : .addToOtherPlaylist])
                    .font(.title2.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                AccentButton(title: localization[.createPlaylist], symbolName: "plus") { isNaming = true }
                LazyVStack(spacing: 0) {
                    ForEach(library.data.playlists.filter { $0.id != excluded }) { list in
                        Button { add(to: list) } label: {
                            CatalogRow(
                                art: library.art(of: list),
                                title: list.title,
                                subtitle: String(format: localization[.trackCount], list.entries.count)
                            )
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 24)
        }
        .sheetScrollEdges()
        .disabled(library.isBusy)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .glassSheet()
        .duplicateQuestions()
        .alert(localization[.createPlaylist], isPresented: $isNaming) {
            TextField(localization[.playlistName], text: $name)
            Button(localization[.cancel], role: .cancel) {}
            Button(localization[.create]) {
                let name = name
                Task { if await library.createPlaylist(name, with: tracks) != nil { finish() } }
            }
        }
    }

    private func add(to list: LibraryPlaylist) {
        Task { await library.offer(tracks, toPlaylist: list.id, onDone: finish) }
    }

    private func finish() {
        onDone()
        dismiss()
    }
}
