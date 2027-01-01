import Foundation

/// Shared by the profile drawers and both navigation stacks.
enum SettingsPage: String, Hashable, CaseIterable, Identifiable {
    case appearance, language, playback, library, sync, news

    var id: String { rawValue }

    var title: L10nKey {
        switch self {
        case .appearance: return .appearanceSection
        case .language: return .language
        case .playback: return .soundSection
        case .library: return .backupSection
        case .sync: return .syncSection
        case .news: return .whatsNew
        }
    }

    var symbol: String {
        switch self {
        case .appearance: return "paintpalette"
        case .language: return "globe"
        case .playback: return "speaker.wave.2"
        case .library: return "externaldrive"
        case .sync: return "arrow.triangle.2.circlepath.icloud"
        case .news: return "sparkles"
        }
    }

    private var keywords: [L10nKey] {
        switch self {
        case .appearance: return [.design, .shellStudio, .theme, .wallpaper, .wallpaperSharpness, .wallpaperAdaptive]
        case .language: return []
        case .playback: return [.equalizer, .gapless, .normalization, .crossfade, .autoplay, .qualityWiFi,
                                .qualityCellular, .cellularPrefetch, .speed, .carMode, .sleepTimer, .downloadsOnlyWiFi]
        case .library: return [.storage, .storageDownloads, .storageAudio, .storageCovers, .autoCache, .importMusic,
                               .audioCacheLimit, .importBackup, .exportBackup, .resetAll, .dislikes, .diagnostics]
        case .sync: return [.syncHint, .remoteTitle]
        case .news: return [.version]
        }
    }

    func matches(_ query: String, language: AppLanguage) -> Bool {
        let terms = SongText.fold(query).split(separator: " ")
        if terms.isEmpty { return true }
        let strings = language.strings
        let text = SongText.fold(([title] + keywords).compactMap { strings[$0] }.joined(separator: " "))
        return terms.allSatisfy(text.contains)
    }
}
