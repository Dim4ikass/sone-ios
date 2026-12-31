import SwiftUI

/// Cover, name and number of songs, and the buttons that play, fill and download the playlist.
struct PlaylistHeader: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let list: LibraryPlaylist
    let ids: [String]
    /// As they are sorted on the screen, that is how they play.
    let queue: [Track]
    let onAdd: () -> Void

    @State private var isNoteExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            HStack(spacing: Metrics.margin) {
                ArtCover(art: library.art(of: list), size: .covering(96)).frame(width: 96, height: 96)
                    .modifier(PreviewArtwork(art: library.art(of: list), title: list.title))
                VStack(alignment: .leading, spacing: 6) {
                    title.lineLimit(2)
                    note
                    count
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            buttons
            DownloadNote(songs: ids)
        }
    }

    private var title: some View { Text(list.title).font(.title3.weight(.bold)) }

    /// A tap shows the rest of a long description.
    @ViewBuilder
    private var note: some View {
        if !list.note.isEmpty {
            Text(list.note)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(isNoteExpanded ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(Motion.smooth) { isNoteExpanded.toggle() } }
        }
    }

    private var count: some View {
        Text(String(format: localization[.trackCount], list.entries.count))
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            ListPlaybackActions(compact: true) { queue }
                .disabled(queue.isEmpty)
            RoundGlassButton(symbolName: "plus", title: localization[.addTracks], action: onAdd)
            DownloadButton(songs: ids)
        }
    }
}

/// A shared transport for collections. Only resolve a library queue when the user taps.
struct ListPlaybackActions: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    let compact: Bool
    let isMix: Bool
    let tracks: () -> [Track]

    init(compact: Bool = false, isMix: Bool = false, tracks: @escaping () -> [Track]) {
        self.isMix = isMix
        self.compact = compact
        self.tracks = tracks
    }

    var body: some View {
        HStack(spacing: 8) {
            Button { start(shuffled: false) } label: {
                Label(localization[.play], systemImage: "play.fill")
                    .foregroundStyle(theme.onAccent(for: colorScheme))
                    .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget)
                    .background(theme.accent(for: colorScheme), in: ControlShape())
            }
            .buttonStyle(.pressable(haptic: true))
            if compact {
                RoundGlassButton(symbolName: "shuffle", title: localization[.shuffle]) { start(shuffled: true) }
            } else {
                Button { start(shuffled: true) } label: {
                    Label(localization[.shuffle], systemImage: "shuffle")
                        .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget)
                        .glassSurface(in: ControlShape(), interactive: true)
                }
                .buttonStyle(.pressable(haptic: true))
            }
        }
        .font(.subheadline.weight(.semibold))
        .lineLimit(1).minimumScaleFactor(0.7)
    }

    private func start(shuffled: Bool) {
        let queue = tracks()
        guard let audio, let first = shuffled ? queue.randomElement() : queue.first else { return }
        audio.play(first, in: queue, isMix: isMix)
        if shuffled && audio.queue.shuffle == .off { audio.setShuffle(.normal) }
    }
}

/// Keeps a whole list on the device. A ring shows how much of it has arrived, a second tap stops it. A check mark
/// stands for a list that is complete.
struct DownloadButton: View {
    @EnvironmentObject private var downloads: OfflineDownloadManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let songs: [String]

    private struct Key: Equatable {
        let revision: Int
        let ids: [String]
        let active: Set<String>
    }

    @State private var summary = Memo<Key, ([Track], [Track], [Track])>()
    @State private var isDeleteQuestionPresented = false

    init(songs: [String]) { self.songs = songs }

    var body: some View {
        // Byte progress and search keystrokes leave the download candidates unchanged.
        let key = Key(revision: library.collectionRevision, ids: songs, active: downloads.active)
        let (tracks, missing, active) = summary(key) {
            let tracks = library.queue(songs).filter { $0.site != nil }
            let stored = Set(library.data.downloads)
            let missing = tracks.filter { !stored.contains($0.id) }
            return (tracks, missing, missing.filter { key.active.contains($0.id) })
        }

        let isComplete = missing.isEmpty && !tracks.isEmpty
        RoundGlassButton(
            symbolName: active.isEmpty ? (isComplete ? "checkmark.circle.fill" : "tray.and.arrow.down") : "stop.fill",
            title: localization[title(missing, active)],
            iconSize: active.isEmpty ? (isComplete ? 22 : 17) : 12
        ) {
            if !active.isEmpty {
                downloads.cancel(Set(active.map(\.id)))
            } else if missing.isEmpty {
                isDeleteQuestionPresented = true
            } else {
                downloads.download(missing)
            }
        }
        .foregroundStyle(isComplete || !active.isEmpty ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
        .overlay {
            if !active.isEmpty {
                DownloadRing(meter: downloads.meter, active: active.map(\.id), stored: tracks.count - missing.count)
                    .transition(.opacity)
            }
        }
        .animation(Motion.snappy, value: active.isEmpty)
        .disabled(tracks.isEmpty)
        .alert(localization[.deleteDownloadsQuestion], isPresented: $isDeleteQuestionPresented) {
            Button(localization[.cancel], role: .cancel) {}
            Button(localization[.delete], role: .destructive) { Task { await downloads.delete(tracks) } }
        } message: {
            Text(localization[.deleteDownloadsText])
        }
    }

    private func title(_ missing: [Track], _ active: [Track]) -> L10nKey {
        if !active.isEmpty { return .cancelDownload }
        return missing.isEmpty ? .deleteDownload : .downloadPlaylist
    }
}

/// The share of a list that has arrived. The only part of the button that follows every step of the downloads.
private struct DownloadRing: View {
    @ObservedObject private var meter: DownloadMeter
    private let active: [Track.ID]
    private let stored: Int

    init(meter: DownloadMeter, active: [Track.ID], stored: Int) {
        self.meter = meter
        self.active = active
        self.stored = stored
    }

    var body: some View {
        let arrived = active.reduce(Double(stored)) { $0 + (meter.shares[$1] ?? 0) }
        let share = arrived / Double(max(1, stored + active.count))
        ZStack {
            Circle().stroke(Color.primary.opacity(0.14), style: StrokeStyle(lineWidth: 3))
            Circle()
                .trim(from: 0, to: max(0.02, share))
                .stroke(.tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(4)
        .animation(Motion.smooth, value: share)
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityValue(share.formatted(.percent.precision(.fractionLength(0))))
    }
}

/// How many songs are on their way, and how many did not make it.
struct DownloadNote: View {
    @EnvironmentObject private var downloads: OfflineDownloadManager
    @EnvironmentObject private var localization: LocalizationManager

    /// Nil stands for all songs.
    let songs: [String]?
    @State private var membership = Memo<[String], Set<String>>()

    init(songs: [String]? = nil) { self.songs = songs }

    var body: some View {
        let shown = downloads.active.isEmpty && downloads.failed.isEmpty ? nil : songs.map { ids in
            membership(ids) { Set(ids) }
        }
        let active = downloads.active.filter { shown?.contains($0) ?? true }
        let failed = downloads.failed.values.filter { shown?.contains($0.id) ?? true }
        VStack(alignment: .leading, spacing: 4) {
            if !active.isEmpty {
                Text(String(format: localization[.downloading], active.count))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                if active.count == downloads.active.count, downloads.downloadBytesTotal > 0 {
                    Text(transferSummary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            if !failed.isEmpty {
                HStack(spacing: Metrics.gap) {
                    Text(String(format: localization[.downloadsFailed], failed.count))
                        .foregroundStyle(.secondary)
                    Button(localization[.tryAgain]) { downloads.download(failed) }
                        .fontWeight(.semibold)
                        .frame(minHeight: 32)
                }
                .font(.footnote)
            }
        }
        .animation(Motion.smooth, value: active.count)
    }

    private var transferSummary: String {
        func size(_ bytes: Int64) -> String {
            ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        }
        let received = downloads.downloadBytesReceived
        let total = downloads.downloadBytesTotal
        let rate = downloads.downloadBytesPerSecond
        let percent = (Double(received) / Double(max(1, total))).formatted(.percent.precision(.fractionLength(0)))
        let detail = "\(percent) · \(size(received)) / \(size(total))"
        return rate > 0 ? detail + " · " + String(format: localization[.transferRate], size(rate)) : detail
    }
}
