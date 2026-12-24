import SwiftUI

/// Glass bar at the bottom while songs are being chosen.
struct SelectionBar: View {
    @EnvironmentObject private var localization: LocalizationManager

    let count: Int
    let isAll: Bool
    let onAll: () -> Void
    let onCopy: () -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onAll) {
                HStack(spacing: 8) {
                    Image(systemName: isAll ? "checkmark.circle.fill" : "circle")
                        .contentTransition(.symbolEffect(.replace))
                    Text(String(format: localization[.selectedCount], count))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 8)
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityHint(localization[.selectAll])

            Spacer(minLength: 0)

            icon("text.badge.plus", .addToOtherPlaylist, action: onCopy)
            icon("trash", .removeFromPlaylist, color: .red, action: onRemove)
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 56)
        .glassPanel()
    }

    private func icon(
        _ symbolName: String, _ title: L10nKey, color: Color = .primary, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbolName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 52, height: Metrics.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable(haptic: true))
        .disabled(count == 0)
        .accessibilityLabel(localization[title])
    }
}

/// Adds songs to a playlist that is chosen here, or to a new one.
struct PlaylistPickerSheet: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss

    let tracks: [String]
    /// The playlist the songs come from.
    let excluded: String
    let onDone: () -> Void

    @State private var isNaming = false
    @State private var name = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.margin) {
                Text(localization[.addToOtherPlaylist])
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
