import SwiftUI
import UniformTypeIdentifiers

/// The page of the "+" menu that brings music from elsewhere: files, a link, Exportify, or a list of names.
struct QuickAddImport: View {
    @Environment(\.engine) private var audio
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    private enum FileKind {
        case audio, exportify, apple
    }

    @State private var preview: StudioTransferSelection?
    @State private var reading = false
    @State private var spotifyExpanded = false
    @State private var link = ""
    @State private var fileKind = FileKind.audio
    @State private var isPickerPresented = false
    @State private var outcome: ImportOutcome?

    private let onNames: () -> Void

    init(onNames: @escaping () -> Void) {
        self.onNames = onNames
    }

    private var isBusy: Bool { reading || library.isBusy || library.isImporting }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            ImportStatus(outcome: outcome, onNames: onNames)
            if reading {
                ProgressView()
                Text(localization[.loading]).font(.footnote)
            } else if let preview {
                selection(preview).disabled(isBusy)
            } else if !library.isImporting {
                menu.disabled(isBusy)
            }
        }
        .animation(Motion.smooth, value: outcome)
        .animation(Motion.smooth, value: isBusy)
        .fileImporter(
            isPresented: $isPickerPresented,
            allowedContentTypes: types,
            allowsMultipleSelection: true
        ) { result in
            guard case .success(let urls) = result, !urls.isEmpty, !isBusy else { return }
            let kind = fileKind
            Task {
                switch kind {
                case .audio: await importAudio(urls)
                case .exportify, .apple: await prepare(urls)
                }
            }
        }
    }

    private var menu: some View {
        VStack(alignment: .leading, spacing: 10) {
            linkCard
            VStack(spacing: 0) {
                row(.importCSV, "music.note.list", detail: .importCSVHint, expanded: spotifyExpanded) {
                    spotifyExpanded.toggle()
                }
                if spotifyExpanded { spotifyOptions }
                Divider()
                row(.importApple, "music.note", detail: .importAppleHint) { pick(.apple) }
                Divider()
                row(.songList, "text.badge.plus", detail: .songListHint, action: onNames)
                Divider()
                row(.importAudio, "waveform", detail: .importAudioHint) { pick(.audio) }
            }
            .padding(.horizontal, Metrics.margin)
            .insetSurface(in: QuickAddOption.cardShape)
        }
        .onChange(of: link) { _, value in
            if PlaylistLink.isSpotifyProfile(value) { spotifyExpanded = true }
        }
        .animation(Motion.smooth, value: spotifyExpanded)
    }

    private func row(_ key: L10nKey, _ icon: String, detail: L10nKey, expanded: Bool = false,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(.tint).frame(width: 24)
                Text(localization[key]).font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                Text(localization[detail]).font(.caption).foregroundStyle(.secondary)
                Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }

    private var spotifyOptions: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(localization[.spotifyGuide]).font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let url = URL(string: "https://exportify.app/") {
                Link(destination: url) {
                    Label(localization[.openExportify], systemImage: "arrow.up.right.square")
                        .frame(minHeight: Metrics.touchTarget)
                }
            }
            AccentButton(title: localization[.chooseExport], symbolName: "doc.zipper") { pick(.exportify) }
        }
        .padding(.bottom, Metrics.gap)
    }

    private var linkCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                TextField(localization[.importPlaylist], text: $link)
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
            if case .spotify(.playlist, _) = PlaylistLink(link) {
                Text(localization[.importPlaylistHint]).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func pick(_ kind: FileKind) {
        outcome = nil
        fileKind = kind
        isPickerPresented = true
    }

    private func importLink() {
        guard !link.allSatisfy(\.isWhitespace), !isBusy else { return }
        if PlaylistLink.isSpotifyProfile(link) {
            spotifyExpanded = true
            UIApplication.shared.endEditing()
            return
        }
        let address = link
        outcome = nil
        Task {
            let result = await library.importPlaylist(link: address)
            outcome = library.outcome(of: result.map(ImportReport.playlist), localization)
            if let result, result.stop == nil { link = "" }
        }
    }

    private var types: [UTType] {
        switch fileKind {
        case .audio: return AudioImporter.contentTypes
        case .exportify, .apple: return StudioTransferSelection.exports
        }
    }

    private func prepare(_ files: [URL]) async {
        reading = true
        defer { reading = false }
        do {
            let input = try await StudioTransferSelection.prepare(files)
            if input.count > 0 { preview = input }
            else { outcome = ImportOutcome(text: localization[.fileWithoutTracks]) }
        } catch {
            let empty = (error as? PlaylistImportFailure) == .noSongs
            outcome = ImportOutcome(text: localization[empty ? .fileWithoutTracks : .playlistFileInvalid])
        }
    }

    private func selection(_ snapshot: StudioTransferSelection) -> some View {
        let input = snapshot.source
        let count = snapshot.count
        return VStack(spacing: Metrics.gap) {
            ImportFilesLabel(preview: snapshot)
            HStack {
                Button(localization[.cancel]) { preview = nil }
                Spacer()
                Button(localization[snapshot.all ? .unpickLists : .selectAll]) { preview?.toggleAll() }
            }
            AccentButton(title: localization[.importAction] + " · " + String(format: localization[.trackCount], count), symbolName: "square.and.arrow.down") {
                preview = nil
                Task {
                    let chosen = await Task.detached(priority: .userInitiated) { input.selecting(snapshot.chosen) }.value
                    let report = await library.importSelection(chosen)
                    outcome = library.outcome(of: report, localization)
                }
            }
            .disabled(count == 0)
            LazyVStack(spacing: 0) {
                ForEach(Array(input.lists.indices), id: \.self) { index in
                    let list = input.lists[index]
                    let checked = snapshot.chosen.contains(index)
                    Button { preview?.toggle(index) } label: {
                        HStack(spacing: Metrics.gap) {
                            Image(systemName: checked ? "checkmark.circle.fill" : "circle").foregroundStyle(.tint)
                            Text(list.key == nil ? localization[.favorites] : list.title).lineLimit(2)
                            Spacer(minLength: 0)
                            Text(String(list.count)).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, Metrics.margin)
                        .frame(minHeight: Metrics.touchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressable)
                    .accessibilityAddTraits(checked ? .isSelected : [])
                    if index + 1 < input.lists.count { Divider() }
                }
            }
            .insetSurface(in: QuickAddOption.cardShape)
            if input.skipped > 0 {
                Text(String(format: localization[.importSkipped], input.skipped)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// Starts the first new song, unless something is already playing.
    private func importAudio(_ urls: [URL]) async {
        outcome = nil
        let session = AudioFileImport()
        let imported = await session.copy(urls, into: library, strings: localization)
        var lines: [String] = []
        if !imported.isEmpty { lines.append(String(format: localization[.eventFiles], imported.count)) }
        if !library.failedImports.isEmpty {
            lines.append(localization[.importFailedText])
            lines += library.failedImports
        }
        if let problem = library.problem { lines.append(localization[problem]) }
        if !lines.isEmpty { outcome = ImportOutcome(text: lines.joined(separator: "\n")) }
        if let first = imported.first, phase == .active, !radio.isActive, audio?.isActive != true {
            audio?.play(first, in: library.tracks)
        }
    }
}

struct ImportFilesLabel: View {
    @EnvironmentObject private var strings: LocalizationManager
    let preview: StudioTransferSelection

    var body: some View {
        if preview.files > 1 {
            Text(String(format: strings[.importFileCount], preview.files)).font(.subheadline)
            if preview.skippedFiles > 0 {
                Text(String(format: strings[.importUnreadable], preview.skippedFiles))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
