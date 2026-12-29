import SwiftUI

/// A local settings index. Results route to the same controls as the three shortcuts.
enum StudioPreference: String, Hashable, CaseIterable, Identifiable {
    case profile, appearance, playback, language, imports, storage, backup, sync, hidden, diagnostic, news

    var id: String { rawValue }

    var labels: (String, L10nKey, [L10nKey]) {
        switch self {
        case .profile: return ("person.crop.circle", .myProfile, [.studioProfileHint])
        case .appearance: return ("paintpalette", .studioLook, [.design, .shellStudio, .surfaceChoice])
        case .playback: return ("speaker.wave.2", .studioPlayback, [.equalizer, .gapless, .speed, .autoplay])
        case .language: return ("globe", .language, [])
        case .imports: return ("square.and.arrow.down", .importMusic, [.importAudio, .songList, .playlistLink])
        case .storage: return ("internaldrive", .storage, [.storageDownloads, .storageAudio, .storageCovers, .autoCache])
        case .backup: return ("externaldrive", .studioData, [.importBackup, .exportBackup, .resetAll])
        case .sync: return ("arrow.triangle.2.circlepath.icloud", .syncSection, [.syncHint])
        case .hidden: return ("minus.circle", .dislikes, [.dislikesHint])
        case .diagnostic: return ("waveform.path.ecg", .diagnostics, [.diagnosticsHint])
        case .news: return ("sparkles", .whatsNew, [.version])
        }
    }

    // Keep all searchable terms in labels, even when the row only previews a few.
    var caption: [L10nKey] {
        switch self {
        case .appearance: return [.designHint]
        case .playback: return [.equalizer, .speed, .autoplay]
        case .storage: return [.storageDownloads, .storageAudio]
        case .imports: return [.studioTransferHint]
        default: return labels.2
        }
    }

    func matches(_ query: String, language: AppLanguage) -> Bool {
        let terms = SongText.fold(query).split(separator: " ")
        if terms.isEmpty { return true }
        let (_, title, keys) = labels
        let strings = language.strings
        let text = SongText.fold(([title] + keys).compactMap { strings[$0] }.joined(separator: " "))
        return terms.allSatisfy(text.contains)
    }
}

struct StudioPreferences: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var updates: UpdatesService
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var searching = false
    @State private var query = ""
    @State private var editing = false
    @FocusState private var focus: Bool

    var body: some View {
        StudioProfilePage(title: .settings) {
            StudioButton(symbol: searching ? "xmark" : "magnifyingglass",
                         title: searching ? .cancel : .studioSearchSettings) {
                focus = false
                query = ""
                withAnimation(reduced ? nil : .easeInOut(duration: 0.16)) { searching.toggle() }
            }
            .background(Studio.surface, in: Circle())
        } content: {
            if searching {
                StudioField(text: $query, prompt: .studioSearchSettings) { focus = false }
                    .focused($focus)
                    .onAppear { focus = true }
                    .padding(.horizontal, 12).padding(.bottom, 10)
            } else {
                HStack(spacing: 8) {
                    tile(.appearance)
                    tile(.playback)
                    tile(.storage)
                }
                .padding(.horizontal, 12).padding(.bottom, 8)
            }
            let options = StudioPreference.allCases.filter { $0.matches(query, language: localization.language) }
            if options.isEmpty {
                Button(localization[.studioResetFilters]) { query = "" }
                    .frame(maxWidth: .infinity, minHeight: 60)
            }
            ForEach(options) { row($0) }
        }
        .sheet(isPresented: $editing) { StudioProfileEditor() }
    }

    private func open(_ item: StudioPreference) {
        focus = false
        switch item {
        case .profile: editing = true
        case .imports: router.quickAdd = .load
        case .news: updates.isWhatsNewPresented = true
        case .hidden: router.open(.dislikes)
        default: router.open(.studioPreference(item))
        }
    }

    private func tile(_ item: StudioPreference) -> some View {
        let (symbol, title, _) = item.labels
        return Button { open(item) } label: {
            VStack(spacing: 6) {
                StudioIcon(symbol: symbol)
                Text(localization[title]).font(.caption.weight(.medium))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 82)
            .background(Studio.panel, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }

    private func row(_ item: StudioPreference) -> some View {
        let (symbol, title, _) = item.labels
        let details = item == .language ? localization.language.nativeName :
            (item == .news ? AppVersion.installed?.version ?? "Sone" : item.caption.map { localization[$0] }.joined(separator: ", "))
        return Button { open(item) } label: {
            HStack(spacing: 12) {
                StudioIcon(symbol: symbol)
                VStack(alignment: .leading, spacing: 5) {
                    Text(localization[title]).font(.subheadline)
                    Text(details).font(.caption).foregroundStyle(Studio.secondary).lineLimit(1)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Studio.secondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }
}

struct StudioPreferenceScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    let item: StudioPreference

    var body: some View {
        StudioProfilePage(title: item.labels.1) { EmptyView() } content: {
            VStack(alignment: .leading, spacing: 16) {
                switch item {
                case .appearance: AppearanceSection()
                case .playback: SoundSection()
                case .language: languages
                case .storage: StorageSection()
                case .backup: StudioData()
                case .sync: SyncSection()
                case .diagnostic: DiagnosticsSection()
                default: EmptyView()
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var languages: some View {
        ForEach(AppLanguage.allCases) { language in
            let active = localization.language == language
            Button { localization.language = language } label: {
                HStack {
                    Text(language.nativeName)
                    Spacer()
                    if active { Image(systemName: "checkmark").foregroundStyle(Studio.green) }
                }
                .frame(minHeight: 52).contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityAddTraits(active ? .isSelected : [])
        }
    }
}
