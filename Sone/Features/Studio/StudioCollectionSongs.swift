import SwiftUI

struct StudioCollectionRows: View {
    let songs: StudioCollectionSongs
    @Binding var chosen: Set<String>?
    var remove: ((Set<String>) -> Void)?
    var allowsSelection = true
    var radioSource: RadioSource? = nil
    var isMix = false
    var onPlay: ((Track) -> Void)? = nil

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(songs.rows) { row in
                let id = row.id.trackID
                StudioCollectionRow(
                    row: row, queue: songs.queue, liked: songs.liked.contains(id),
                    downloaded: songs.downloaded.contains(id), selected: chosen?.contains(id),
                    select: allowsSelection ? { toggle(id) } : nil,
                    remove: remove.map { callback in { callback([id]) } }, radioSource: radioSource, isMix: isMix, onPlay: onPlay
                )
                .id(row.indexID)
            }
        }
    }

    private func toggle(_ id: String) {
        var ids = chosen ?? []
        if ids.remove(id) == nil { ids.insert(id) }
        chosen = ids
    }
}

private struct StudioCollectionRow: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var focus: PlaybackFocus
    @EnvironmentObject private var localization: LocalizationManager
    let row: StudioCollectionSong
    let queue: [Track]
    let liked: Bool
    let downloaded: Bool
    let selected: Bool?
    let select: (() -> Void)?
    let remove: (() -> Void)?
    let radioSource: RadioSource?
    let isMix: Bool
    let onPlay: ((Track) -> Void)?

    var body: some View {
        if selected == nil, let track = row.track {
            line.studioHold(track: track, extras: extras)
                .modifier(TrackSwipes(track: track, isLiked: liked, onRemove: remove))
        } else {
            line
        }
    }

    private var line: some View {
        let current = focus.trackID == row.id.trackID
        return HStack(spacing: 4) {
            Button {
                if selected != nil { select?() }
                else if let track = row.track {
                    onPlay?(track)
                    StudioCollectionPlayback.play(track, in: queue, using: audio, source: radioSource, isMix: isMix)
                }
            } label: {
                HStack(spacing: 12) {
                    if let selected {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected ? Studio.green : Studio.secondary)
                    }
                    if let track = row.track {
                        StudioCover(track: track).frame(width: 48, height: 48)
                    } else {
                        Image(systemName: "music.note").frame(width: 48, height: 48).background { Studio.surface }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.track.map { localization.title(of: $0) } ?? row.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(current ? Studio.green : Color.white)
                        HStack(spacing: 4) {
                            if downloaded { Image(systemName: "arrow.down.circle.fill").foregroundStyle(Studio.green) }
                            Text(row.track.map { localization.artist(of: $0) } ?? localization[.unavailable])
                        }
                        .font(.caption).foregroundStyle(Studio.secondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    if liked { Image(systemName: "checkmark.circle.fill").foregroundStyle(Studio.green) }
                }
                .frame(minHeight: 64)
                .contentShape(Rectangle())
            }
            .disabled(row.track == nil && selected == nil)
            .accessibilityAddTraits((selected ?? current) ? .isSelected : [])
            .buttonStyle(.pressable)
            if selected == nil, let track = row.track {
                StudioTrackMenuButton(track: track, extras: extras)
            } else if selected == nil && (select != nil || remove != nil) {
                Menu { options } label: {
                    StudioIcon(symbol: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(localization[.more])
            }
        }
    }

    private var extras: TrackMenuExtras { TrackMenuExtras(onRemove: remove, onSelect: select) }

    @ViewBuilder private var options: some View {
        if let select { Button(localization[.select], action: select) }
        if let remove { Button(localization[.removeFromPlaylist], role: .destructive, action: remove) }
    }
}

struct StudioCollectionSave: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var toasts: ToastCenter
    let playlist: DeezerPlaylist

    var body: some View {
        StudioButton(symbol: "plus.circle", title: .saveToLibrary) {
            Task {
                let result = await library.importPlaylist(link: playlist.link)
                if let result { toasts.show(localization.summary(of: result)) }
                else if let error = library.playlistError {
                    toasts.show(localization[error], symbolName: "exclamationmark.circle.fill")
                }
            }
        }
        .disabled(library.isBusy || library.isImporting)
    }
}
