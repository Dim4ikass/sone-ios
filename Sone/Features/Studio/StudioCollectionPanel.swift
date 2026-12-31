import SwiftUI

struct StudioCollectionPanel: View {
    @EnvironmentObject private var localization: LocalizationManager
    let model: StudioCollectionData
    @Binding var order: ListOrder
    let searching: Bool
    let choose: (Action) -> Void

    enum Action { case select, add, edit, reorder, duplicates, delete }

    var body: some View {
        StudioScroll {
            StudioActionHeader(title: model.title, subtitle: model.description) {
                if let list = model.list {
                    StudioPlaylistArt(list: list, radius: 4)
                } else if let cover = model.picture {
                    StudioCover(track: cover)
                } else {
                    Image(systemName: model.favorites ? "heart.fill" : "music.note.list").font(.title2)
                        .frame(width: 56, height: 56).background(Studio.badge, in: RoundedRectangle(cornerRadius: 4))
                }
            }
        } content: {
            VStack(spacing: 0) {
                if model.count > 0 {
                    Menu {
                        Picker(localization[.sortOrder], selection: $order) {
                            ForEach(model.orders) { sort in Text(localization[sort.titleKey]).tag(sort) }
                        }
                    } label: {
                        HStack(spacing: 0) {
                            StudioActionLabel(symbol: "arrow.up.arrow.down", title: localization[.sortOrder])
                            Text(localization[order.titleKey]).font(.subheadline)
                                .foregroundStyle(Studio.secondary).padding(.trailing, 20)
                        }
                    }
                    .buttonStyle(.pressable)
                    StudioActionRow(symbol: "checkmark.circle", title: .selectTracks) { choose(.select) }
                }
                if let pin = model.pin { StudioLibraryPin(pin: pin) }
                if model.favorites { StudioStartPin(target: .favorites) }
                if let list = model.list {
                    StudioStartPin(target: .playlist(list.id))
                    StudioActionRow(symbol: "plus.circle", title: .addTracks) { choose(.add) }
                    StudioActionRow(symbol: "pencil", title: .editPlaylist) { choose(.edit) }
                    if list.entries.count > 1 {
                        if !searching {
                            StudioActionRow(symbol: "line.3.horizontal", title: .reorderTracks) { choose(.reorder) }
                        }
                        StudioActionRow(symbol: "square.on.square", title: .reviewMatches) { choose(.duplicates) }
                    }
                    StudioActionRow(symbol: "trash", title: .deletePlaylist, destructive: true) { choose(.delete) }
                }
            }
            .padding(.bottom, 16)
        }
        .studioPanel()
    }
}

struct StudioLibraryPin: View {
    @State private var sorting = false
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var recommendations: RecommendationStore
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var pins: PinStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var toasts: ToastCenter
    let pin: Pin

    var body: some View {
        let saved = pins.contains(pin)
        if saved || pin.belongs(to: library.data, subscriptions: recommendations.subscriptions) {
            StudioActionRow(symbol: saved ? "pin.slash" : "pin", title: saved ? .unpin : .pin) {
                dismiss()
                switch pins.toggle(pin, data: library.data, subscriptions: recommendations.subscriptions) {
                case .pinned: toasts.show(localization[.pinned], symbolName: "pin.fill")
                case .unpinned: toasts.show(localization[.unpinned], symbolName: "pin.slash.fill")
                case .full:
                    toasts.show(String(format: localization[.pinLimit], PinStore.limit), symbolName: "exclamationmark.circle.fill")
                }
            }
            if saved && pins.pins.count > 1 {
                StudioActionRow(symbol: "line.3.horizontal", title: .sortPins) { sorting = true }
                    .accessibilityHint(localization[.library])
                    .sheet(isPresented: $sorting) { PinOrder(home: false) }
            }
        }
    }
}
