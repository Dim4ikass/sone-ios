import SwiftUI

/// Cover, name and number of songs, and the buttons that play, fill and download the playlist.
struct PlaylistHeader: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    let list: LibraryPlaylist
    /// As they are sorted on the screen, that is how they play.
    let songs: [String]
    let onAdd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            HStack(spacing: Metrics.margin) {
                CoverView(track: library.cover(of: list.entries)).frame(width: 96, height: 96)
                // Beside the name if it is short, otherwise below it.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Metrics.gap) {
                        VStack(alignment: .leading, spacing: 4) {
                            title.lineLimit(1)
                            count
                        }
                        Spacer(minLength: 0)
                        buttons
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        title.lineLimit(2)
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

    private var count: some View {
        Text(String(format: localization[.trackCount], list.entries.count))
            .font(.footnote)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            RoundGlassButton(symbolName: "play.fill", title: localization[.play]) {
                let queue = library.queue(songs, playlistID: list.id)
                if let first = queue.first { audio.play(first, in: queue) }
            }
            .disabled(songs.isEmpty)
            RoundGlassButton(symbolName: "plus", title: localization[.addTracks], action: onAdd)
            DownloadButton(songs: list.entries.map(\.trackID))
        }
    }
}

/// Keeps a whole list on the device. Shows how much of it has arrived, a second tap stops it.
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
        let active = missing.filter { downloads.progress[$0.id] != nil }
        let arrived = active.reduce(Double(tracks.count - missing.count)) { $0 + (downloads.progress[$1.id] ?? 0) }
        let share = arrived / Double(max(1, tracks.count - missing.count + active.count))

        RoundGlassButton(symbolName: symbolName(tracks, missing, active), title: localization[title(missing, active)]) {
            if !active.isEmpty {
                downloads.cancel(Set(active.map(\.id)))
            } else if missing.isEmpty {
                isDeleteQuestionPresented = true
            } else {
                downloads.download(missing)
            }
        }
        .overlay {
            if !active.isEmpty {
                Circle()
                    .trim(from: 0, to: max(0.02, share))
                    .stroke(.tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(1.5)
                    .animation(Motion.smooth, value: share)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .disabled(tracks.isEmpty)
        .accessibilityValue(active.isEmpty ? "" : share.formatted(.percent.precision(.fractionLength(0))))
        .alert(localization[.deleteDownloadsQuestion], isPresented: $isDeleteQuestionPresented) {
            Button(localization[.cancel], role: .cancel) {}
            Button(localization[.delete], role: .destructive) { Task { await downloads.delete(tracks) } }
        } message: {
            Text(localization[.deleteDownloadsText])
        }
    }

    private func symbolName(_ tracks: [Track], _ missing: [Track], _ active: [Track]) -> String {
        if !active.isEmpty { return "stop.fill" }
        return missing.isEmpty && !tracks.isEmpty ? "checkmark" : "arrow.down"
    }

    private func title(_ missing: [Track], _ active: [Track]) -> L10nKey {
        if !active.isEmpty { return .cancelDownload }
        return missing.isEmpty ? .deleteDownload : .downloadPlaylist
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
        let active = downloads.progress.keys.filter { shown?.contains($0) ?? true }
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
