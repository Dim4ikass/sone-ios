import SwiftUI

import UniformTypeIdentifiers

/// Prepared once per chosen export. A row tap updates the total without rescanning the file.
struct StudioTransferSelection {
    let source: MusicTransfer
    let files: Int
    let skippedFiles: Int
    private let total: Int
    private(set) var chosen: Set<Int>
    private(set) var count: Int

    init(_ source: MusicTransfer, files: Int = 1, skippedFiles: Int = 0) {
        self.source = source
        self.files = files
        self.skippedFiles = skippedFiles
        chosen = Set(source.lists.indices)
        total = source.lists.reduce(0) { $0 + $1.count }
        count = total
    }

    var all: Bool { chosen.count == source.lists.count }

    static var exports: [UTType] {
        PlaylistImporter.contentTypes + [UTType(filenameExtension: "xml")].compactMap { $0 }
    }

    static func prepare(_ files: [URL]) async throws -> Self {
        let task = Task.detached(priority: .userInitiated) { try read(files) }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    /// Decode one document at a time. Only selected metadata enters the durable queue.
    static func read(_ files: [URL]) throws -> Self {
        var merged = MusicTransfer(name: files.first?.deletingPathExtension().lastPathComponent ?? "")
        var skipped = 0
        var failure: Error = PlaylistImportFailure.noSongs
        for file in files {
            try Task.checkCancellation()
            do {
                let part = try autoreleasepool { try MusicTransfer.load(file) }
                if files.count == 1 { return Self(part) }
                merged.lists.append(contentsOf: part.lists)
                merged.skipped += part.skipped
            } catch {
                failure = error
                skipped += 1
            }
        }
        guard !merged.lists.isEmpty else { throw failure }
        return Self(merged, files: files.count, skippedFiles: skipped)
    }

    mutating func toggle(_ index: Int) {
        guard source.lists.indices.contains(index) else { return }
        if chosen.remove(index) != nil { count -= source.lists[index].count }
        else {
            chosen.insert(index)
            count += source.lists[index].count
        }
    }

    mutating func toggleAll() {
        if all { chosen = []; count = 0 }
        else { chosen = Set(source.lists.indices); count = total }
    }
}

struct StudioTransfer: View {
    private enum FileKind {
        case audio, export, apple

        var types: [UTType] {
            switch self {
            case .audio: return AudioImporter.contentTypes
            case .export, .apple: return StudioTransferSelection.exports
            }
        }
    }

    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.engine) private var audio
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var radio: LiveRadioPlayer
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var selection: StudioTransferSelection?
    @State private var fileKind = FileKind.audio
    @State private var picking = false
    @State private var files = [URL]()
    @State private var guide = false
    @State private var starting = false
    @State private var outcome: ImportOutcome?
    @Binding var link: String
    let onNames: () -> Void

    private var busy: Bool { starting || library.isImporting || library.isBusy || !files.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ImportStatus(outcome: outcome, onNames: onNames)
            if let selection {
                review(selection).disabled(busy)
            } else if !files.isEmpty {
                Text(localization[.loading]).font(.subheadline).foregroundStyle(Studio.secondary)
            } else if !library.isImporting {
                sources.disabled(busy)
            }
        }
        .onChange(of: link) { _, value in
            if PlaylistLink.isSpotifyProfile(value) { guide = true }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: fileKind.types,
                      allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result, !urls.isEmpty, !busy else { return }
            if fileKind == .audio {
                starting = true
                Task { await loadAudio(urls); starting = false }
            } else { files = urls }
        }
        .task(id: files) {
            guard !files.isEmpty else { return }
            do {
                let ready = try await StudioTransferSelection.prepare(files)
                guard !Task.isCancelled else { return }
                if ready.count > 0 { selection = ready }
                else { outcome = ImportOutcome(text: localization[.fileWithoutTracks]) }
            } catch {
                guard !Task.isCancelled else { return }
                let empty = (error as? PlaylistImportFailure) == .noSongs
                outcome = ImportOutcome(text: localization[empty ? .fileWithoutTracks : .playlistFileInvalid])
            }
            files = []
        }
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "link").foregroundStyle(Studio.secondary)
                TextField(localization[.importPlaylist], text: $link)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.go).onSubmit(startLink)
                    .accessibilityLabel(localization[.importPlaylist])
                StudioButton(symbol: "arrow.right.circle.fill", title: .importAction, action: startLink)
                    .foregroundStyle(Studio.green)
                    .disabled(link.allSatisfy(\.isWhitespace))
                    .opacity(link.allSatisfy(\.isWhitespace) ? 0.4 : 1)
            }
            .padding(.leading, 14).padding(.trailing, 4)
            .frame(minHeight: 52)
            .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 6))
            if case .spotify(.playlist, _) = PlaylistLink(link) {
                Text(localization[.importPlaylistHint]).font(.footnote).foregroundStyle(Studio.secondary)
            }
            row("doc.zipper", .studioExportFile, .studioExportHint, expanded: guide) {
                withAnimation(reduced ? nil : Motion.snappy) { guide.toggle() }
            }
            if guide {
                Text(localization[.spotifyGuide]).font(.footnote).foregroundStyle(Studio.secondary)
                if let exportify = URL(string: "https://exportify.app/") {
                    Link(destination: exportify) {
                        Label(localization[.openExportify], systemImage: "arrow.up.right.square")
                            .font(.subheadline).frame(minHeight: 44)
                    }
                }
                StudioActionRow(symbol: "folder", title: .chooseExport) { pick(.export) }
                    .background(Studio.panel, in: RoundedRectangle(cornerRadius: 8))
            }
            row("music.note", .importApple, .importAppleHint) { pick(.apple) }
            row("text.badge.plus", .songList, .songListHint, action: onNames)
            row("waveform", .importAudio, .importAudioHint) { pick(.audio) }
        }
    }

    private func row(_ symbol: String, _ key: L10nKey, _ hint: L10nKey, expanded: Bool = false,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                StudioIcon(symbol: symbol)
                VStack(alignment: .leading, spacing: 5) {
                    Text(localization[key]).font(.subheadline.weight(.semibold))
                    Text(localization[hint]).font(.caption).foregroundStyle(Studio.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.caption).foregroundStyle(Studio.secondary)
            }
            .padding(.vertical, 9).frame(minHeight: 56).contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }

    private func review(_ preview: StudioTransferSelection) -> some View {
        VStack(spacing: 12) {
            ImportFilesLabel(preview: preview)
            HStack {
                Button(localization[.cancel]) { selection = nil }
                Spacer()
                Button(localization[preview.all ? .unpickLists : .selectAll]) { selection?.toggleAll() }
            }
            .frame(minHeight: 44)
            Button { start(preview) } label: {
                Text(localization[.importAction] + " · " + String(format: localization[.trackCount], preview.count))
                    .font(.subheadline.weight(.bold)).foregroundStyle(Color.black)
                    .padding(.horizontal, 22).frame(minHeight: 48).background(Studio.green, in: Capsule())
            }
            .buttonStyle(.pressable).disabled(preview.count == 0).opacity(preview.count == 0 ? 0.5 : 1)
            if preview.source.skipped > 0 {
                Text(String(format: localization[.importSkipped], preview.source.skipped))
                    .font(.footnote).foregroundStyle(Studio.secondary)
            }
            LazyVStack(spacing: 0) {
                ForEach(preview.source.lists.indices, id: \.self) { i in
                    let list = preview.source.lists[i]
                    let picked = preview.chosen.contains(i)
                    Button { selection?.toggle(i) } label: {
                        HStack(spacing: 14) {
                            Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(picked ? Studio.green : Studio.secondary)
                            Text(list.key == nil ? localization[.favorites] : list.title).lineLimit(2)
                            Spacer(minLength: 0)
                            Text(String(list.count)).foregroundStyle(Studio.secondary).monospacedDigit()
                        }
                        .frame(minHeight: 52).contentShape(Rectangle())
                    }
                    .buttonStyle(.pressable).accessibilityAddTraits(picked ? .isSelected : [])
                }
            }
        }
    }

    private func pick(_ kind: FileKind) {
        UIApplication.shared.endEditing()
        fileKind = kind
        outcome = nil
        picking = true
    }

    private func startLink() {
        guard !busy, !link.allSatisfy(\.isWhitespace) else { return }
        UIApplication.shared.endEditing()
        if PlaylistLink.isSpotifyProfile(link) { guide = true; return }
        let address = link
        outcome = nil
        starting = true
        Task {
            let result = await library.importPlaylist(link: address)
            outcome = library.outcome(of: result.map(ImportReport.playlist), localization)
            if let result, result.stop == nil, link == address { link = "" }
            starting = false
        }
    }

    private func start(_ snapshot: StudioTransferSelection) {
        guard !busy, snapshot.count > 0 else { return }
        selection = nil
        starting = true
        Task {
            let chosen = await Task.detached(priority: .userInitiated) { snapshot.source.selecting(snapshot.chosen) }.value
            let report = await library.importSelection(chosen)
            outcome = library.outcome(of: report, localization)
            starting = false
        }
    }

    private func loadAudio(_ urls: [URL]) async {
        let session = AudioFileImport()
        let added = await session.copy(urls, into: library, strings: localization)
        var lines: [String] = []
        if !added.isEmpty { lines.append(String(format: localization[.eventFiles], added.count)) }
        if !library.failedImports.isEmpty { lines += [localization[.importFailedText]] + library.failedImports }
        if let error = library.problem { lines.append(localization[error]) }
        if !lines.isEmpty { outcome = ImportOutcome(text: lines.joined(separator: "\n")) }
        if let first = added.first, phase == .active, !radio.isActive, audio?.isActive != true {
            audio?.play(first, in: library.tracks)
        }
    }
}
