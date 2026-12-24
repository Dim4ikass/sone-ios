import SwiftUI
import UniformTypeIdentifiers

/// The menu behind "+": a new playlist, or music from elsewhere.
struct QuickAddSheet: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum FileKind {
        case audio, csv
    }

    /// What came out of an import.
    private struct Outcome: Equatable {
        let text: String
        var playlistID: String? = nil
    }

    @State private var page: QuickAddPage
    @State private var name = ""
    @State private var link = ""
    @State private var fileKind = FileKind.audio
    @State private var isPickerPresented = false
    @State private var outcome: Outcome?
    @State private var hasCreateFailed = false
    @FocusState private var isNameFocused: Bool

    init(page: QuickAddPage) {
        _page = State(initialValue: page)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.margin) {
                header
                ZStack(alignment: .top) {
                    switch page {
                    case .menu: menu.transition(change(from: .leading))
                    case .create: creation.transition(change(from: .trailing))
                    case .load: importing.transition(change(from: .trailing))
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .animation(Motion.smooth, value: page)
        .animation(Motion.smooth, value: outcome)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .glassSheet()
        .fileImporter(
            isPresented: $isPickerPresented,
            allowedContentTypes: fileKind == .audio ? AudioImporter.contentTypes : PlaylistImporter.contentTypes,
            allowsMultipleSelection: fileKind == .audio
        ) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            let kind = fileKind
            Task {
                switch kind {
                case .audio: await importAudio(urls)
                case .csv: await importPlaylist { await library.importPlaylist(csv: urls[0]) }
                }
            }
        }
    }

    private func change(from edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .move(edge: edge).combined(with: .opacity)
    }

    private var title: L10nKey {
        switch page {
        case .menu: return .quickAdd
        case .create: return .createPlaylist
        case .load: return .importMusic
        }
    }

    private var header: some View {
        HStack(spacing: Metrics.gap) {
            if page != .menu {
                Button { show(.menu) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                        .insetSurface(in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(localization[.back])
                .transition(.opacity)
            }
            Text(localization[title])
                .font(.title2.weight(.bold))
                .contentTransition(.opacity)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
        .frame(minHeight: Metrics.touchTarget)
    }

    private func show(_ page: QuickAddPage) {
        outcome = nil
        hasCreateFailed = false
        self.page = page
    }

    // MARK: - Menu

    private var menu: some View {
        VStack(spacing: Metrics.gap) {
            option(.createPlaylist, hint: .createPlaylistHint, symbolName: "music.note.list") { show(.create) }
            option(.importMusic, hint: .importMusicHint, symbolName: "square.and.arrow.down") { show(.load) }
        }
    }

    private func option(
        _ title: L10nKey, hint: L10nKey, symbolName: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: Metrics.margin) {
                Image(systemName: symbolName)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 3) {
                    Text(localization[title]).font(.headline)
                    Text(localization[hint])
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(Metrics.margin)
            .insetSurface(in: Self.cardShape)
            .contentShape(Self.cardShape)
        }
        .buttonStyle(.pressable(haptic: true))
    }

    private static let cardShape = RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)

    // MARK: - New playlist

    private var isNameEmpty: Bool { name.allSatisfy(\.isWhitespace) }

    private var creation: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            TextField(localization[.playlistName], text: $name)
                .focused($isNameFocused)
                .submitLabel(.done)
                .onSubmit(create)
                .padding(.horizontal, Metrics.margin)
                .frame(minHeight: 50)
                .insetSurface(in: Capsule())
            AccentButton(title: localization[.create], symbolName: "plus", action: create)
                .disabled(isNameEmpty || library.isBusy)
            if hasCreateFailed {
                Text(localization[.playlistCreateFailed]).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .onAppear { isNameFocused = true }
    }

    private func create() {
        guard !isNameEmpty, !library.isBusy else { return }
        hasCreateFailed = false
        Task {
            if let id = await library.createPlaylist(name) {
                openPlaylist(id)
            } else {
                hasCreateFailed = true
            }
        }
    }

    private func openPlaylist(_ id: String) {
        if router.tab != .library { router.select(.library) }
        router.open(.playlist(id))
    }

    // MARK: - Import

    private var importing: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            option(.importAudio, hint: .importAudioHint, symbolName: "waveform") { pick(.audio) }
            linkCard
            option(.importCSV, hint: .importCSVHint, symbolName: "tablecells") { pick(.csv) }

            if library.isBusy {
                HStack(spacing: Metrics.gap) {
                    ProgressView()
                    Text(localization[.importing]).font(.footnote).foregroundStyle(.secondary)
                }
            } else if let outcome {
                Text(outcome.text).font(.footnote)
                if let id = outcome.playlistID {
                    AccentButton(title: localization[.openPlaylist], symbolName: "music.note.list") { openPlaylist(id) }
                }
            }
        }
        .disabled(library.isBusy)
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
                    .insetSurface(in: Capsule())
                Button(action: importLink) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                        .insetSurface(in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.pressable(haptic: true))
                .disabled(link.allSatisfy(\.isWhitespace))
                .accessibilityLabel(localization[.importAction])
            }
        }
        .padding(Metrics.margin)
        .insetSurface(in: Self.cardShape)
    }

    private func pick(_ kind: FileKind) {
        outcome = nil
        fileKind = kind
        isPickerPresented = true
    }

    private func importLink() {
        guard !link.allSatisfy(\.isWhitespace), !library.isBusy else { return }
        let address = link
        Task {
            await importPlaylist { await library.importPlaylist(link: address) }
            if outcome?.playlistID != nil { link = "" }
        }
    }

    private func importPlaylist(_ work: () async -> PlaylistImportResult?) async {
        outcome = nil
        if let result = await work() {
            outcome = Outcome(text: localization.summary(of: result), playlistID: result.playlistID)
        } else if let error = library.playlistError {
            outcome = Outcome(text: localization[error])
        }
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
        outcome = Outcome(text: lines.joined(separator: "\n"))
        if let first = imported.first, !audio.isActive { audio.play(first, in: library.tracks) }
    }
}
