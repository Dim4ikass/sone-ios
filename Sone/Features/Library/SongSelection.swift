import SwiftUI

/// The chosen songs of a list, and what "all or none" means while its search hides a part of it: only what can be seen
/// is chosen or let go, the other chosen songs stay as they are.
struct SongChoice {
    /// False for a search without a result.
    static func isAll(_ chosen: Set<String>, shown: [String]) -> Bool {
        !shown.isEmpty && shown.allSatisfy(chosen.contains)
    }

    static func toggledAll(_ chosen: Set<String>, shown: [String]) -> Set<String> {
        isAll(chosen, shown: shown) ? chosen.subtracting(shown) : chosen.union(shown)
    }

    /// How many of the chosen songs the search hides.
    static func hidden(_ chosen: Set<String>, shown: [String]) -> Int {
        chosen.subtracting(shown).count
    }
}

/// Floating bar at the bottom while songs are being chosen: all or none, play, add to a playlist and, inside of a
/// playlist, remove.
struct SongSelectionBar: View {
    @EnvironmentObject private var localization: LocalizationManager

    let count: Int
    /// Every song that the list shows at the moment is chosen.
    let isAll: Bool
    /// The search shows only a part of the list, "all" means this part.
    var isFiltered = false
    /// False for a search without a result.
    var canChooseAll = true
    /// How many of the chosen songs the search hides.
    var hiddenCount = 0
    /// False if none of the chosen songs has a file or a stream on this device.
    let canPlay: Bool
    let addTitle: L10nKey
    let onAll: () -> Void
    let onPlay: () -> Void
    let onAdd: () -> Void
    /// Takes the chosen songs out of the playlist. The bar asks first.
    var onRemove: (() -> Void)? = nil

    @State private var isAskingRemoval = false

    private var allTitle: L10nKey {
        if isFiltered { return isAll ? .multiMoreDeselectFound : .multiMoreSelectFound }
        return isAll ? .multiClearSelection : .selectAll
    }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onAll) {
                HStack(spacing: 8) {
                    Image(systemName: isAll ? "checkmark.circle.fill" : "circle")
                        .contentTransition(.symbolEffect(.replace))
                    Text(String(format: localization[.selectedCount], count))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 8)
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .disabled(!canChooseAll)
            .accessibilityLabel(localization[allTitle])
            .accessibilityValue(String(format: localization[.selectedCount], count))

            Spacer(minLength: 0)

            icon("play.fill", .multiPlaySelected, isEnabled: canPlay, action: onPlay)
            icon("text.badge.plus", addTitle, isEnabled: count > 0, action: onAdd)
            if let onRemove {
                icon("trash", .removeFromPlaylist, color: .red, isEnabled: count > 0) { isAskingRemoval = true }
                    .alert(
                        String(format: localization[.multiMoreRemoveQuestion], count),
                        isPresented: $isAskingRemoval
                    ) {
                        Button(localization[.removeFromPlaylist], role: .destructive, action: onRemove)
                        Button(localization[.cancel], role: .cancel) {}
                    } message: {
                        if hiddenCount > 0 {
                            Text(String(format: localization[.multiMoreHiddenCount], hiddenCount))
                        }
                    }
            }
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 56)
        .bottomBarPanel()
    }

    private func icon(
        _ symbolName: String, _ title: L10nKey, color: Color = .primary, isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbolName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 52, height: Metrics.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable(haptic: true))
        .disabled(!isEnabled)
        .accessibilityLabel(localization[title])
    }
}
