import SwiftUI

struct StudioCreate: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dismiss) private var dismiss
    @FocusState private var naming: Bool
    @State private var page: QuickAddPage
    @State private var name = ""
    @State private var link = ""
    @State private var viaImport = false
    @State private var failed = false
    @State private var creating = false
    @State private var active = true

    init(page: QuickAddPage) { _page = State(initialValue: page) }

    var body: some View {
        StudioScroll {
            HStack(spacing: 4) {
                if page == .menu {
                    Color.clear.frame(width: 44, height: 44)
                } else {
                    StudioButton(symbol: "chevron.left", title: .back) { show(page == .names && viaImport ? .load : .menu) }
                        .disabled(creating)
                }
                Text(localization[title]).font(.headline.weight(.bold))
                    .frame(maxWidth: .infinity).multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                StudioButton(symbol: "chevron.down", title: .done) { dismiss() }
            }
            .padding(.horizontal, 10).padding(.top, 16).padding(.bottom, 8)
        } content: {
            Group {
                switch page {
                case .menu: menu
                case .create: creation
                case .load: StudioTransfer(link: $link) { show(.names) }.padding(.horizontal, 16)
                case .names: SongListImport().padding(.horizontal, 16)
                }
            }
            .id(page)
            .transition(reduced ? .opacity : .move(edge: page == .menu ? .leading : .trailing).combined(with: .opacity))
            .padding(.bottom, 24)
        }
        .dismissesKeyboard()
        .studioPanel(large: page == .load || page == .names)
        .onDisappear { active = false }
        .onAppear { active = true }
    }

    private var title: L10nKey {
        switch page {
        case .menu: return .quickAdd
        case .create: return .createPlaylist
        case .load: return .importMusic
        case .names: return .songList
        }
    }

    private var menu: some View {
        VStack(spacing: 0) {
            option(.createPlaylist, .createPlaylistHint, "music.note.list", .create)
            option(.importMusic, .studioTransferHint, "square.and.arrow.down", .load)
            option(.songList, .songListHint, "text.badge.plus", .names)
        }
    }

    private func option(_ title: L10nKey, _ hint: L10nKey, _ symbol: String, _ page: QuickAddPage) -> some View {
        Button { show(page) } label: {
            HStack(spacing: 14) {
                StudioIcon(symbol: symbol).frame(width: 48, height: 48)
                    .background(Color.white.opacity(0.10), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(localization[title]).font(.body.weight(.semibold))
                    Group {
                        if page == .load && library.isImporting {
                            ImportText(meter: library.meter, placeholder: localization[.importPreparing])
                        } else { Text(localization[hint]) }
                    }
                    .font(.footnote).foregroundStyle(Studio.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Studio.secondary).font(.caption)
            }
            .padding(.horizontal, 18).padding(.vertical, 12).contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }

    private var creation: some View {
        VStack(spacing: 20) {
            TextField(localization[.playlistName], text: $name)
                .font(.title2.weight(.bold)).multilineTextAlignment(.center)
                .focused($naming).submitLabel(.done).onSubmit(create)
                .frame(minHeight: 56).padding(.horizontal, 12)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                .accessibilityLabel(localization[.playlistName])
                .onAppear { naming = true }
                .disabled(creating)
            if failed { Text(localization[.playlistCreateFailed]).font(.footnote) }
            Button(action: create) {
                Text(localization[creating ? .loading : .create]).font(.body.weight(.bold))
                    .foregroundStyle(Color.black).padding(.horizontal, 32)
                    .frame(minHeight: 48).background(Studio.green, in: Capsule())
            }
            .buttonStyle(.pressable)
            .disabled(!canCreate)
            .opacity(canCreate ? 1 : 0.55)
        }
        .padding(24)
    }

    private var canCreate: Bool { !name.allSatisfy(\.isWhitespace) && !library.isBusy && !creating }

    private func create() {
        guard canCreate else { return }
        naming = false
        failed = false
        creating = true
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let id = await library.createPlaylist(title)
            creating = false
            guard active else { return }
            if let id { router.openPlaylist(id) }
            else { failed = true }
        }
    }

    private func show(_ next: QuickAddPage) {
        if next == .names { viaImport = page == .load }
        naming = false
        UIApplication.shared.endEditing()
        failed = false
        withAnimation(reduced ? nil : Motion.smooth) { page = next }
    }
}
