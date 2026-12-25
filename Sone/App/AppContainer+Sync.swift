import UIKit

/// The sync and the stores that it reads and fills. The library itself takes part without being asked, see `SyncJournal`.
extension AppContainer {
    func connectSync() {
        sync.read = { [weak self] in self?.syncLocal() ?? SyncLocal() }
        sync.show = { [weak self] outcome, before in self?.show(outcome, before) ?? [:] }
        sync.onChange = { [weak self, library, sound] kinds in
            if !kinds.isDisjoint(with: [.track, .playlist, .playlistTrack, .favorite, .setting]) {
                await library.loadStored()
                library.fillCovers()
            }
            if kinds.contains(.history) { library.history.didChange() }
            if kinds.contains(.setting) {
                await sound.load()
                await self?.applyStoredDesign(force: false)
            }
        }
        sync.onResume = { [weak self] resume in Task { await self?.take(resume) } }
        NetworkStatus.shared.onChange { [sync] in sync.networkDidChange() }

        // Only that something has changed. What it was, the journal finds out by itself.
        let note = { [sync] in sync.changed() }
        let notePlayback = { [sync] in sync.changed(playback: true) }
        library.$data.dropFirst().sink { _ in note() }.store(in: &cancellables)
        stations.$favorites.dropFirst().sink { _ in note() }.store(in: &cancellables)
        startPins.$pins.dropFirst().sink { _ in note() }.store(in: &cancellables)
        sound.$equalizer.dropFirst().sink { _ in note() }.store(in: &cancellables)
        sound.$enhancements.dropFirst().sink { _ in note() }.store(in: &cancellables)
        // The end of a song also ends its entry in the history.
        audio.$currentTrack.removeDuplicates().dropFirst().sink { _ in notePlayback() }.store(in: &cancellables)
        audio.$state.removeDuplicates().sink { state in if state == .paused { notePlayback() } }.store(in: &cancellables)
        radio.$station.removeDuplicates().dropFirst().sink { _ in notePlayback() }.store(in: &cancellables)
        radio.$state.removeDuplicates().sink { state in if state == .paused { notePlayback() } }.store(in: &cancellables)
        router.$tab.removeDuplicates().dropFirst().sink { [sync] tab in
            if tab == .home || tab == .library { sync.pull() }
        }.store(in: &cancellables)
        router.$menuRoot.removeDuplicates().dropFirst().sink { [sync, router] root in
            if root == nil, router.tab == .home || router.tab == .library { sync.pull() }
        }.store(in: &cancellables)
    }

    /// Applies a design imported from cloud sync or a backup (with legacy `neumorphism -> aura` mapping).
    func applyStoredDesign(force: Bool) async {
        guard let style = try? await LibraryDatabase.shared.storedDesign() else { return }
        let key = "sync.appliedDesign"
        guard force || UserDefaults.standard.string(forKey: key) != style.rawValue else { return }
        UserDefaults.standard.set(style.rawValue, forKey: key)
        appearance.choose(style)
    }

    /// iOS lets the app finish what it has begun.
    func syncInBackground() {
        guard sync.account != nil, backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "sync") { [weak self] in self?.endBackgroundTask() }
        Task {
            await sync.finishChanges()
            endBackgroundTask()
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    /// Goes on where another device has stopped.
    private func take(_ resume: SyncResume) async {
        if let station = resume.station {
            // `play` would pause a station that is on already.
            if radio.station?.id == station.id { radio.resume() } else { radio.play(station) }
            return
        }
        let ids = resume.memory.list.map(\.id) + [resume.trackID].compactMap { $0 }
        guard let id = resume.trackID, let found = try? await LibraryDatabase.shared.tracks(ids) else { return }
        let tracks = Dictionary(found.map { ($0.id, $0) }) { first, _ in first }
        var queue = PlaybackQueue(resume.memory, tracks: tracks) ?? PlaybackQueue()
        queue.select(id)
        if queue.current?.id != id, let track = tracks[id] {
            queue = PlaybackQueue()
            queue.start([track], at: 0)
        }
        audio.stop()
        audio.restore(queue, at: resume.position)
        audio.resume()
    }

    // MARK: - Stores

    private func syncLocal() -> SyncLocal {
        rememberPlayback()
        var local = SyncLocal(listeningSince: audio.listening?.startedAt)
        local.stores[.radioStation] = stations.favorites.map(\.syncRecord)
        local.stores[.pinnedItem] = startPins.pins.enumerated().map { $1.syncRecord(at: $0) }
        if isPlaybackRestored, let place = rememberedPlace, let savedAt = PlaybackMemory.savedAt() {
            local.resume = SyncLocal.Resume(place: place, queue: rememberedQueue, savedAt: savedAt)
        }
        return local
    }

    private func show(_ outcome: SyncCycle.Outcome, _ before: SyncLocal) -> [SyncEntity: [SyncLocal.Record]] {
        var shown: [SyncEntity: [SyncLocal.Record]] = [:]
        // Whatever the user has changed during the round comes first. The next one brings both together.
        if let records = outcome.stores[.radioStation], stations.favorites.map(\.syncRecord) == before.stores[.radioStation] {
            let new = records.compactMap { RadioStation($0.value, id: $0.id) }
            if new != stations.favorites { stations.show(new) }
            shown[.radioStation] = new.map(\.syncRecord)
        }
        if let records = outcome.stores[.pinnedItem],
           startPins.pins.enumerated().map({ $1.syncRecord(at: $0) }) == before.stores[.pinnedItem] {
            // Those that find no place stay in the profile.
            let new = Array(records.compactMap(StartPin.init).prefix(StartPinStore.limit))
            let pinned = new.enumerated().map { $1.syncRecord(at: $0) }
            if pinned != before.stores[.pinnedItem] { startPins.show(new) }
            shown[.pinnedItem] = pinned
        }
        return shown
    }
}

private extension RadioStation {
    var syncRecord: SyncLocal.Record { SyncLocal.Record(id: id, value: syncValue(hasID: false)) }
}

private extension StartPin {
    func syncRecord(at position: Int) -> SyncLocal.Record {
        var fields: [String: SyncValue] = ["position": .int(Int64(position))]
        let name: String
        switch target {
        case .favorites:
            fields["target"] = .string("favorites")
            name = "favorites"
        case .playlist(let id):
            fields["target"] = .string("playlist")
            fields["playlist_id"] = .string(id)
            name = "playlist/" + id
        case .station(let station):
            fields["target"] = .string("station")
            fields["station"] = station.syncValue(hasID: true)
            name = "station/" + station.id
        }
        return SyncLocal.Record(id: "home/" + name, value: .object(fields))
    }

    init?(_ record: SyncLocal.Record) {
        switch record.value["target"].string {
        case "favorites": self.init(.favorites)
        case "playlist":
            guard let id = record.value["playlist_id"].string else { return nil }
            self.init(.playlist(id))
        case "station":
            guard record.id.hasPrefix("home/station/"),
                  let station = RadioStation(record.value["station"], id: String(record.id.dropFirst(13))) else { return nil }
            self.init(.station(station))
        default: return nil
        }
    }
}
