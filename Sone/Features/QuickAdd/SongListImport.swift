import SwiftUI
import UniformTypeIdentifiers

/// The page of the "+" menu for songs that are only known by name: a pasted text, or a TXT or M3U file. They go to a new
/// playlist or to the favorites.
struct SongListImport: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    private enum Target: Hashable {
        case playlist, favorites
    }

    private struct ListFile: Equatable {
        let name: String
        let text: String
    }

    @State private var text = ""
    /// Takes the place of the pasted text. A long file would make the field slow.
    @State private var file: ListFile?
    @State private var count = 0
    @State private var target = Target.playlist
    @State private var name = ""
    @State private var isPickerPresented = false
    @State private var outcome: ImportOutcome?

    /// The page has nothing that comes from outside.
    init() {}

    private var isBusy: Bool { library.isBusy || library.isImporting }
    private var content: String { file?.text ?? text }
    private var isReady: Bool {
        count > 0 && !isBusy && (target == .favorites || !name.allSatisfy(\.isWhitespace))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            if !library.isImporting {
                Text(localization[.songListFormat])
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: Metrics.margin) {
                    if let file { chosen(file) } else { editor }
                    sourceRow
                    LensPicker(title: localization[.importTarget], selection: $target, items: [.playlist, .favorites]) { item in
                        localization[item == .playlist ? .newPlaylist : .favorites]
                    }
                    if target == .playlist {
                        TextField(localization[.playlistName], text: $name)
                            .submitLabel(.done)
                            .padding(.horizontal, Metrics.margin)
                            .frame(minHeight: 50)
                            .insetSurface(in: ControlShape())
                            .transition(.opacity)
                    }
                    AccentButton(title: localization[.importAction], symbolName: "square.and.arrow.down", action: start)
                        .disabled(!isReady)
                        .opacity(isReady ? 1 : 0.5)
                }
                .disabled(isBusy)
            }
            ImportStatus(outcome: outcome)
        }
        .animation(Motion.smooth, value: target)
        .animation(Motion.smooth, value: file)
        .animation(Motion.smooth, value: outcome)
        .animation(Motion.smooth, value: isBusy)
        .task(id: content) { await recount() }
        .fileImporter(isPresented: $isPickerPresented, allowedContentTypes: PlaylistImporter.textTypes,
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { Task { await open(urls) } }
        }
    }

    private var editor: some View {
        TextEditor(text: $text)
            .font(.body)
            .scrollContentBackground(.hidden)
            .autocorrectionDisabled()
            .frame(height: 150)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(localization[.songListExample])
                        .foregroundStyle(.secondary)
                        .opacity(0.7)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 14)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .insetSurface(in: QuickAddOption.cardShape)
            .accessibilityLabel(localization[.songList])
    }

    private func chosen(_ file: ListFile) -> some View {
        HStack(spacing: Metrics.gap) {
            Image(systemName: "doc.text").foregroundStyle(.tint)
            Text(file.name).font(.subheadline.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 0)
            Button { self.file = nil } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(localization[.delete])
        }
        .padding(.leading, Metrics.margin)
        .frame(minHeight: 50)
        .insetSurface(in: ControlShape())
    }

    private var sourceRow: some View {
        HStack(spacing: Metrics.gap) {
            Button { isPickerPresented = true } label: {
                Label(localization[.chooseListFile], systemImage: "folder")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, Metrics.margin)
                    .frame(minHeight: Metrics.touchTarget)
                    .insetSurface(in: ControlShape())
                    .contentShape(ControlShape())
            }
            .buttonStyle(.pressable(haptic: true))
            Spacer(minLength: 0)
            if !content.isEmpty {
                Text(String(format: localization[.trackCount], count))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
        }
    }

    /// Shows at once whether the lines are understood.
    private func recount() async {
        let content = content
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        let found = await Task.detached(priority: .userInitiated) { VKAndTextImporter.songs(in: content).count }.value
        if !Task.isCancelled { count = found }
    }

    private func open(_ urls: [URL]) async {
        guard let first = urls.first else { return }
        outcome = nil
        let (read, skipped) = await Task.detached(priority: .userInitiated) {
            var combined = ""
            var skipped = 0
            for url in urls {
                guard let part = try? PlaylistImporter.load(text: url) else { skipped += 1; continue }
                if !combined.isEmpty { combined.append("\n") }
                combined.append(part)
            }
            return (combined, skipped)
        }.value
        guard !read.isEmpty else {
            outcome = ImportOutcome(text: localization[.songListEmpty])
            return
        }
        if skipped > 0 { outcome = ImportOutcome(text: String(format: localization[.importUnreadable], skipped)) }
        let title = urls.count == 1 ? first.lastPathComponent : String(format: localization[.importFileCount], urls.count)
        file = ListFile(name: title, text: read)
        if name.allSatisfy(\.isWhitespace) { name = first.deletingPathExtension().lastPathComponent }
    }

    private func start() {
        guard isReady else { return }
        let destination = target == .favorites
            ? ImportTarget.favorites : .playlist(name.trimmingCharacters(in: .whitespacesAndNewlines))
        let songs = content
        outcome = nil
        Task { outcome = library.outcome(of: await library.importSongs(songs, to: destination), localization) }
    }
}
