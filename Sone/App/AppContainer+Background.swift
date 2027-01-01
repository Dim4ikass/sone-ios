import Combine
import Foundation

/// The helpers that work without being asked: repairs of broken songs and the cache for Wi-Fi.
extension AppContainer {
    func warmNeighborCovers(after current: Task<Void, Never>?) async {
        let revision = audio.queue.revision
        // Smart shuffle can change the neighbors without moving the playhead.
        let layout = audio.queue.layoutID
        let mode = audio.queue.repeatMode
        var seen = Set<String>()
        if let key = audio.currentTrack?.coverKey { seen.insert(key) }
        let neighbors = audio.queue.neighbors.filter { track in
            guard let key = track.coverKey else { return false }
            return seen.insert(key).inserted
        }
        func canWarm() -> Bool {
            !Task.isCancelled && !isRadioShown && audio.queue.revision == revision &&
                audio.queue.layoutID == layout && audio.queue.repeatMode == mode &&
                !ProcessInfo.processInfo.isLowPowerModeEnabled && !library.importConstrained
        }
        // Show local previews first, even when the next full cover is slow.
        for neighbor in neighbors where neighbor.cachedArtwork(.row) == nil {
            guard canWarm() else { return }
            _ = await neighbor.localArtwork(.row)
        }
        // Give the current image the first transfer. A restored song without artwork stays local.
        guard let current, canWarm() else { return }
        await current.value
        for (index, neighbor) in neighbors.enumerated() {
            guard canWarm(), !library.isImporting, NetworkStatus.shared.isUnmeteredWiFi else { return }
            let size: CoverImageCache.Size = index < 2 ? .full : .row
            if !neighbor.hasCachedArtwork(size) { _ = await neighbor.loadArtwork(size) }
        }
    }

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
        NetworkStatus.shared.onChange { [weak self] in
            self?.autoCache.networkDidChange()
            self?.refreshOfflineFavorites()
            if NetworkStatus.shared.isOnline { self?.library.fillCovers() }
        }
        autoCache.$saveFavorites.dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshOfflineFavorites() }
            .store(in: &cancellables)
        library.$data.compactMap { $0.favorites }.removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshOfflineFavorites() }
            .store(in: &cancellables)
        library.history.$revision.sink { [autoCache] _ in autoCache.refreshSoon() }.store(in: &cancellables)
        library.$data.sink { [autoCache] _ in autoCache.refreshSoon() }.store(in: &cancellables)
    }

    func refreshOfflineFavorites() {
        guard isAwake else { return }
        guard autoCache.saveFavorites, NetworkStatus.shared.isUnmeteredWiFi else {
            downloads.cancelAutomatic()
            return
        }
        let data = library.data
        let stored = Set(data.downloads)
        let tracks = data.favorites.compactMap { id -> Track? in
            guard !stored.contains(id), let song = data.items[id]?.playable, song.site != nil else { return nil }
            return song
        }
        downloads.cancelAutomatic(except: Set(data.favorites))
        downloads.download(tracks, background: true)
    }
}
