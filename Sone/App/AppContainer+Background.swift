import Combine
import Foundation

/// The helpers that work without being asked: repairs of broken songs and the cache for Wi-Fi.
extension AppContainer {
    func connectRepairs() {
        audio.repair = { [weak self] track, error in
            guard await LinkRepairer.shared.repair(track, after: error) else { return false }
            self?.announceRepair()
            return true
        }
        audio.onSkipBroken = { [toasts, localization] track in
            toasts.show(String(format: localization[.trackSkipped], track.title), symbolName: "exclamationmark.circle.fill")
        }
    }

    /// Once is enough to explain why a song sounds a little different.
    private func announceRepair() {
        guard !isRepairAnnounced else { return }
        isRepairAnnounced = true
        toasts.show(localization[.linkRepaired], symbolName: "wrench.and.screwdriver.fill")
    }

    func connectAutoCache() {
        NetworkStatus.shared.onChange { [autoCache] in autoCache.networkDidChange() }
        library.history.$revision.sink { [autoCache] _ in autoCache.refreshSoon() }.store(in: &cancellables)
        library.$data.sink { [autoCache] _ in autoCache.refreshSoon() }.store(in: &cancellables)
    }
}
