import SwiftUI

/// The cache that fills itself over Wi-Fi: on or off, with which songs, and how far it is.
struct AutoCacheSettings: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var autoCache: AutoCacheService

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            HintedToggle(title: localization[.saveFavoritesOffline], hint: localization[.saveFavoritesOfflineHint],
                         isOn: $autoCache.saveFavorites)
            DownloadNote()
            HintedToggle(title: localization[.autoCache], hint: localization[.autoCacheHint], isOn: $autoCache.isOn)
            if autoCache.isOn {
                VStack(alignment: .leading, spacing: Metrics.gap) {
                    LensPicker(
                        title: localization[.autoCache], selection: $autoCache.source, items: AutoCacheService.Source.allCases
                    ) { localization[title(of: $0)] }
                    if let status {
                        Text(localization[status])
                            .font(.footnote)
                            .foregroundStyle(Color.primary.opacity(0.82))
                            .contentTransition(.opacity)
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(Motion.smooth, value: autoCache.isOn)
        .animation(Motion.smooth, value: autoCache.status)
    }

    private func title(of source: AutoCacheService.Source) -> L10nKey {
        switch source {
        case .favorites: return .favorites
        case .recent: return .autoCacheRecent
        case .both: return .autoCacheBoth
        }
    }

    private var status: L10nKey? {
        switch autoCache.status {
        case .idle: return nil
        case .loading: return .autoCacheLoading
        case .waitsForWiFi: return .autoCacheWaiting
        case .full: return .autoCacheFull
        case .done: return .autoCacheDone
        case .stopped: return .autoCacheStopped
        }
    }
}
