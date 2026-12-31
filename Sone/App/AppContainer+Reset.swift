import Foundation

extension AppContainer {
    /// Back to the state after installing. Only the language and the audio files of the user stay.
    ///
    /// First everything that writes is stopped, then the files go, and at last every store reads its new, empty state.
    func resetEverything() async {
        // An empty library must not empty the profile.
        headphones.forget()
        await sync.disconnect()
        // The last session of listening must not end up in the new library.
        let onListen = audio.onListen
        audio.onListen = nil
        sleepTimer.set(.off)
        radio.stop()
        audio.stop()
        audio.setShuffle(.off)
        audio.setRepeat(.off)
        audio.onListen = onListen
        search.reset()
        sound.stopSaving()
        sound.resetDevices()
        playback.reset()
        car.reset()
        stations.reset()
        await recommendations.reset()
        TasteFeedback.reset()
        await downloads.reset()
        autoCache.reset()
        await AudioStreamCache.shared.clear()

        // The covers of the audio files are made again while the library reads these files.
        await Task.detached(priority: .userInitiated) {
            CoverImageCache.clear()
            CoverCache.clear()
            PlaylistCoverStore.clear()
            BackupExporter.clear()
        }.value
        await library.reset()
        HomeResumeStore.shared.clear()

        await sound.load()
        profile.reset()
        await appearance.resetAll()
        theme.appearance = .standard
        layout.reset()
        playlistOrders.reset()
        pins.reset()
        startPins.reset()
        updates.reset()
        explore.reset()
        stats.reset()
        router.reset()
        rememberPlayback()
        DiagnosticLog.shared.clear()
        await recommendations.refresh()
    }
}
