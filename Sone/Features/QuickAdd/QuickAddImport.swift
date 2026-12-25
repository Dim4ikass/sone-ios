import SwiftUI
import UniformTypeIdentifiers

/// The page of the "+" menu that brings music from elsewhere: files, a link, Exportify, or a list of names.
struct QuickAddImport: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    private enum FileKind {
        case audio, exportify
    }

    @State private var link = ""
    @State private var fileKind = FileKind.audio
    @State private var isPickerPresented = false
    @State private var outcome: ImportOutcome?

    private let onNames: () -> Void

    init(onNames: @escaping () -> Void) {
        self.onNames = onNames
    }

    private var isBusy: Bool { library.isBusy || library.isImporting }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            ImportStatus(outcome: outcome, onNames: onNames)
            VStack(alignment: .leading, spacing: Metrics.gap) {
                QuickAddOption(.importAudio, hint: .importAudioHint, symbolName: "waveform") { pick(.audio) }
                linkCard
                QuickAddOption(.importCSV, hint: .importCSVHint, symbolName: "doc.zipper") { pick(.exportify) }
                QuickAddOption(.songList, hint: .songListHint, symbolName: "text.badge.plus", action: onNames)
            }
            .disabled(isBusy)
        }
        .animation(Motion.smooth, value: outcome)
        .animation(Motion.smooth, value: isBusy)
        .fileImporter(
            isPresented: $isPickerPresented,
            allowedContentTypes: fileKind == .audio ? AudioImporter.contentTypes : PlaylistImporter.contentTypes,
            allowsMultipleSelection: fileKind == .audio
        ) { result in
            guard case .success(let urls) = result, let first = urls.first else { return }
            let kind = fileKind
            Task {
                switch kind {
                case .audio: await importAudio(urls)
                case .exportify: await importExportify(first)
                }
            }
        }
    }

    private var linkCard: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            HStack(spacing: Metrics.margin) {
                Image(systemName: "link")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 3) {
                    Text(localization[.importPlaylist]).font(.headline)
                    Text(localization[.importPlaylistHint])
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 8) {
                TextField(localization[.playlistLink], text: $link)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit(importLink)
                    .padding(.horizontal, Metrics.margin)
                    .frame(minHeight: Metrics.touchTarget)
                    .insetSurface(in: ControlShape())
                Button(action: importLink) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                        .insetSurface(in: ControlShape())
                        .contentShape(Circle())
                }
                .buttonStyle(.pressable(haptic: true))
                .disabled(link.allSatisfy(\.isWhitespace))
                .accessibilityLabel(localization[.importAction])
            }
        }
        .padding(Metrics.margin)
        .insetSurface(in: QuickAddOption.cardShape)
    }

    private func pick(_ kind: FileKind) {
        outcome = nil
        fileKind = kind
        isPickerPresented = true
    }

    private func importLink() {
        guard !link.allSatisfy(\.isWhitespace), !isBusy else { return }
        let address = link
        outcome = nil
        Task {
            let result = await library.importPlaylist(link: address)
            outcome = library.outcome(of: result.map(ImportReport.playlist), localization)
            if result != nil { link = "" }
        }
    }

    private func importExportify(_ file: URL) async {
        outcome = nil
        let report = PlaylistImporter.isZip(file)
            ? await library.importProfile(zip: file)
            : await library.importPlaylist(csv: file).map(ImportReport.playlist)
        outcome = library.outcome(of: report, localization)
    }

    /// Starts the first new song, unless something is already playing.
    private func importAudio(_ urls: [URL]) async {
        outcome = nil
        let imported = await library.importFiles(urls)
        var lines: [String] = []
        if !imported.isEmpty { lines.append(String(format: localization[.eventFiles], imported.count)) }
        if !library.failedImports.isEmpty {
            lines.append(localization[.importFailedText])
            lines += library.failedImports
        }
        if let problem = library.problem { lines.append(localization[problem]) }
        if !lines.isEmpty { outcome = ImportOutcome(text: lines.joined(separator: "\n")) }
        if let first = imported.first, !audio.isActive { audio.play(first, in: library.tracks) }
    }
}
