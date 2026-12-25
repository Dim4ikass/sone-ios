import SwiftUI

/// Cover, name and number of songs, and the buttons that play, fill and download the playlist.
struct PlaylistHeader: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let list: LibraryPlaylist
    /// As they are sorted on the screen, that is how they play.
    let songs: [String]
    let onAdd: () -> Void

    @State private var isNoteExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            HStack(spacing: Metrics.margin) {
                ArtCover(art: library.art(of: list), size: .covering(96)).frame(width: 96, height: 96)
                // Beside the name if it is short, otherwise below it.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Metrics.gap) {
                        VStack(alignment: .leading, spacing: 4) {
                            title.lineLimit(1)
                            note
                            count
                        }
                        Spacer(minLength: 0)
                        buttons
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        title.lineLimit(2)
                        note
                        count
                        buttons
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            DownloadNote(songs: list.entries.map(\.trackID))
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
            RoundGlassButton(symbolName: "play.fill", title: localization[.play]) {
                let queue = library.queue(songs, playlistID: list.id)
                if let first = queue.first { audio?.play(first, in: queue) }
            }
            .disabled(songs.isEmpty)
            RoundGlassButton(symbolName: "plus", title: localization[.addTracks], action: onAdd)
            DownloadButton(songs: list.entries.map(\.trackID))
        }
    }
}

/// Keeps a whole list on the device. A ring shows how much of it has arrived, a second tap stops it. A check mark
/// stands for a list that is complete.
struct DownloadButton: View {
    @EnvironmentObject private var downloads: OfflineDownloadManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let songs: [String]

    @State private var isDeleteQuestionPresented = false

    var body: some View {
        // Files of the user are on the device already.
        let tracks = library.queue(songs).filter { $0.site != nil }
        let stored = Set(library.data.downloads)
        let missing = tracks.filter { !stored.contains($0.id) }
        let active = missing.filter { downloads.active.contains($0.id) }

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
    var songs: [String]? = nil

    var body: some View {
        let shown = songs.map(Set.init)
        let active = downloads.active.filter { shown?.contains($0) ?? true }
        let failed = downloads.failed.values.filter { shown?.contains($0.id) ?? true }
        VStack(alignment: .leading, spacing: 4) {
            if !active.isEmpty {
                Text(String(format: localization[.downloading], active.count))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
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
}
