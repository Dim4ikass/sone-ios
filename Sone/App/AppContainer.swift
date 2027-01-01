import Combine
import Foundation
import UIKit

/// Creates the services and connects them. The services do not know each other, only this
/// type and the screens bring them together.
@MainActor
final class AppContainer: ObservableObject {
    let localization = LocalizationManager()
    let theme = ThemeManager()
    let appearance = AppearanceStore()
    let audio = AudioEngineManager()
    let radio = LiveRadioPlayer()
    let stations = RadioStore()
    let playback = PlaybackPreferences()
    let car = CarModeController()
    let headphones = HeadphoneTransfer()
    let library = LibraryStore()
    let playlistOrders = PlaylistOrders()
    lazy var imports = ImportExecution(library: library, strings: localization)
    let recommendations: RecommendationStore = {
        TasteFeedback.select(SyncAccount.load(from: .standard))
        return RecommendationStore()
    }()
    let search = SearchStore()
    let sound = SoundStore()
    let sleepTimer = SleepTimer()
    let explore = ExploreService()
    let stats = ListeningStatsService()
    let updates = UpdatesService()
    let profile = UserProfileStore()
    let layout = LibraryLayoutStore()
    let pins = PinStore()
    let startPins = StartPinStore()
    let downloads = OfflineDownloadManager()
    let autoCache = AutoCacheService()
    let toasts = ToastCenter()
    let sync = SyncService()
    let reset = DataResetService()
    let router = AppRouter(defaults: .standard)

    /// What rows and buttons see of the player.
    let focus: PlaybackFocus

    /// See `launch`.
    var isLaunched = false
    var isAwake = false
    /// See `showRadio`.
    var isRadioShown = false
    /// See `connectRepairs`.
    var isRepairAnnounced = false

    /// See `rememberPlayback`.
    var isPlaybackRestored = false
    var queueSnapshot = PlaybackMemory.Snapshot()
    var rememberedQueue: PlaybackMemory.Queue? { queueSnapshot.queue }
    var rememberedPlace: PlaybackMemory.Place?
    var memoryTask: Task<Void, Never>?
    var queueTask: Task<Void, Never>?

    /// See `syncInBackground`.
    var backgroundTask = UIBackgroundTaskIdentifier.invalid

    var cancellables = Set<AnyCancellable>()
    var feedbackInProgress = false
    private var coverTask: Task<Void, Never>?
    private var neighborTask: Task<Void, Never>?

    init() {
        focus = PlaybackFocus(audio)
        let localization = self.localization
        audio.presentation = { [cover = audio.playingArtwork] track in
            let key = track.coverKey
            if let key, let image = track.cachedArtwork(.full) { cover.upgrade(image, for: key) }
            return TrackPresentation(
                title: localization.title(of: track),
                artist: localization.artist(of: track),
                artwork: cover.image(for: key) ?? PlaceholderArtwork.image(for: track)
            )
        }

        audio.onListen = { [library, recommendations] session in
            library.record(session)
            if session.seconds > 0 { recommendations.noteKnown(session.track) }
        }

        sound.onChange = { [audio] equalizer, enhancements in audio.apply(equalizer, enhancements) }
        Task { [sound] in await sound.load() }

        sleepTimer.onEnd = { [audio, radio] in
            audio.pause()
            radio.pause()
        }
        sleepTimer.onEndOfTrack = { [audio] isOn in audio.stopsAfterTrack = isOn }
        audio.onStopAfterTrack = { [sleepTimer] in sleepTimer.trackDidEnd() }

        // A backup brings its own equalizer and its own taste.
        library.$summary
            .compactMap { $0 }
            .sink { [weak self, sound, recommendations, updates, downloads] summary in
                updates.add(.backupImported(playlists: summary.playlists, favorites: summary.favorites))
                Task {
                    await downloads.synchronize()
                    await sound.load()
                    await self?.applyStoredDesign(force: true)
                    await recommendations.refresh()
                }
            }
            .store(in: &cancellables)

        // For tracks without a cover, the wallpaper lends its color to the theme.
        appearance.$accent
            .sink { [theme] accent in theme.wallpaperAccent = accent }
            .store(in: &cancellables)
        // And a cover lends its colors to the wallpaper.
        theme.$cover
            .sink { [appearance] cover in appearance.show(cover?.tones) }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)
            .receive(on: DispatchQueue.main)
            .sink { _ in
                ImageMemory.clear()
                PlaceholderArtwork.clear()
                WallpaperThumbnails.clear()
            }
            .store(in: &cancellables)

        connectUpdates()
        connectPlayback()
        connectFeedback()
        connectRepairs()
        connectAutoCache()
        connectRadio()
        connectCar()
        connectHeadphones()

        // The first value is the empty library before it was read.
        library.$data.dropFirst()
            .sink { [pins, startPins, recommendations] data in
                recommendations.libraryChanged(data)
                let playlists = Set(data.playlists.map(\.id))
                pins.keep(playlists: playlists)
                startPins.keep(playlists: playlists)
            }
            .store(in: &cancellables)
        library.onCovers = { [audio] covers in audio.show(covers: covers) }
        library.onRemoval = { [weak library, toasts, localization] removed in
            let undo = ToastCenter.Action(title: localization[.undo]) { [weak library] in
                Task { await library?.change { try await $0.restoreRemoval(removed) } }
            }
            let liked = removed.playlist == nil
            toasts.show(localization[liked ? .unliked : .removedSongs],
                        symbolName: liked ? "heart.slash.fill" : "text.badge.minus", action: undo, feedback: !liked)
        }
        downloads.onChange = { [library] in await library.reloadDownloads() }
        downloads.onLimit = { [toasts, localization] in toasts.show(localization[.quotaReached]) }
        downloads.onFinish = { [toasts, localization] count in
            toasts.show(count == 1 ? localization[.downloadedOne] : String(format: localization[.downloadedMany], count))
        }
        reset.work = { [weak self] in await self?.resetEverything() }

        audio.$currentTrack
            .removeDuplicates()
            .sink { [weak self] track in self?.show(track) }
            .store(in: &cancellables)

        // `@Published` fires before the value changes, the main queue delivers it right after.
        localization.$language
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.audio.updateNowPlaying()
                self?.showRadio()
            }
            .store(in: &cancellables)

        connectMemory()
        connectSync()
    }

    /// The settings that only this app has.
    private func connectPlayback() {
        audio.findSimilar = { track, queue in await AutoplayService.similar(to: track, queue: queue) }
        audio.findRadioMore = { source, current, queue in
            let exclude = Array(queue.suffix(40).map(\.id))
            switch source {
            case .track:
                return (try? await RadioService.trackRadio(track: current, exclude: exclude, limit: 15)) ?? []
            case .artist(let name, let deezerID):
                return (try? await RadioService.artistRadio(name: name, deezerID: deezerID, exclude: exclude, limit: 15)) ?? []
            }
        }
        playback.$autoplays.removeDuplicates().sink { [audio] isOn in audio.setAutoplay(isOn) }.store(in: &cancellables)
        playback.$speed.removeDuplicates().sink { [audio] speed in audio.apply(speed) }.store(in: &cancellables)
        audio.$outputInfo.removeDuplicates().sink { [sound] output in sound.show(output) }.store(in: &cancellables)

        let network = NetworkStatus.shared
        playback.$wifiQuality
            .sink { [playback] in network.setQualities(wifi: $0, cellular: playback.cellularQuality) }
            .store(in: &cancellables)
        playback.$cellularQuality
            .sink { [playback] in network.setQualities(wifi: playback.wifiQuality, cellular: $0) }
            .store(in: &cancellables)
        downloads.mayLoad = { [playback] in !playback.downloadsOnlyOnWiFi || !network.isCellular }
        downloads.onWait = { [toasts, localization] in
            toasts.show(localization[.downloadsWaitForWiFi], symbolName: "wifi")
        }
        network.onChange { [downloads] in downloads.networkDidChange() }
        // The value itself changes right after this call.
        playback.$downloadsOnlyOnWiFi
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [downloads] _ in downloads.networkDidChange() }
            .store(in: &cancellables)
    }

    private func connectUpdates() {
        recommendations.$releases
            .sink { [updates] releases in updates.show(releases) }
            .store(in: &cancellables)
        updates.onReadReleases = { [recommendations] in await recommendations.markAllRead() }
        library.$importedPlaylist
            .compactMap { $0 }
            .sink { [updates] result in updates.add(.playlistImported(title: result.title, added: result.added)) }
            .store(in: &cancellables)
        library.onImport = { [updates, toasts, localization] report in
            // The sheet may be closed by now, then this is the only answer.
            toasts.show(localization.summary(of: report))
            switch report {
            case .playlist: break
            case .favorites(let added, _, _):
                updates.add(.playlistImported(title: localization[.favorites], added: added))
            case .profile(let result):
                updates.add(.playlistImported(title: result.name, added: result.songs + result.favorites))
            }
        }
        library.onImportFailure = { [toasts, localization] problem in
            toasts.show(localization[problem], symbolName: "exclamationmark.circle.fill")
        }
        library.onFilesImported = { [updates] count in updates.add(.filesImported(count: count)) }
    }

    /// Colors and lock screen follow the cover, which may still have to be loaded.
    func show(_ track: Track?) {
        coverTask?.cancel()
        neighborTask?.cancel()
        if audio.playingArtwork.image(for: track?.coverKey) == nil { audio.playingArtwork.release() }
        // The colors belong to the station then.
        guard !isRadioShown else { return }
        guard let track else {
            theme.clearCover()
            return
        }
        // A missing or slow current cover must not block local previews of the queue.
        defer {
            neighborTask = Task(priority: .utility) { [weak self, audio] in
                await audio.waitForSkips()
                guard !Task.isCancelled, let self, audio.currentTrack?.id == track.id else { return }
                await warmNeighborCovers(after: track.coverKey == nil ? nil : coverTask)
            }
        }
        guard let source = track.coverName ?? track.coverURL else {
            theme.clearCover()
            return
        }
        let key = ThemeManager.trackSampleKey(id: track.id, source: source)
        theme.awaitCover(key: key)
        coverTask = Task(priority: .userInitiated) { [weak self, audio] in
            guard !Task.isCancelled else { return }
            let image = await track.loadArtwork(.full)
            guard !Task.isCancelled, let self, !isRadioShown,
                  audio.currentTrack?.id == track.id, audio.currentTrack?.coverKey == track.coverKey else { return }
            if let image = image ?? track.cachedArtwork(.full) {
                theme.updateCover(image, key: key)
                audio.acceptArtwork(image, for: track)
            } else {
                theme.finishCover(nil, key: key)
            }
        }
    }
}
