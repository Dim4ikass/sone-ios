enum Strings {}

extension Strings {
    static let en: [L10nKey: String] = [
        // Navigation
        .home: "Home",
        .search: "Search",
        .library: "Library",
        .settings: "Settings",
        .cancel: "Cancel",
        .ok: "OK",

        // Tracks
        .testToneTitle: "Test sound",
        .testToneArtist: "Soft chords",
        .unknownArtist: "Unknown artist",

        // Home
        .soundCheck: "Sound check",
        .soundCheckHint: "Start the chords, lock the screen and check that the sound keeps playing.",
        .recentlyAdded: "Recently added",
        .openLibrary: "Open library",

        // Library
        .libraryTracks: "Tracks",
        .favorites: "Favorites",
        .playlists: "Playlists",
        .scanFiles: "Scan Files folder",
        .emptyList: "This list is empty",
        .sortOrder: "Track order",
        .originalOrder: "Original",
        .newest: "Newest",
        .oldest: "Oldest",
        .like: "Add to favorites",
        .unlike: "Remove from favorites",
        .unavailable: "Not on this device",
        .libraryFailure: "Could not update the library. Scan again.",
        .backupSection: "Data and backup",
        .importBackup: "Import .sonebackup",
        .backupHint: "Matching playlists and EQ settings will be updated. Audio files from the PC are not copied.",
        .backupFailed: "Import failed. Check the backup file and access permissions.",
        .backupNewer: "This backup requires a newer version of Sone.",
        .backupSummary: "Playlists: %ld · Favorites: %ld · Subscriptions: %ld · New history entries: %ld · EQ settings: %ld",
        .libraryEmptyTitle: "No music yet",
        .libraryEmptyText: "Add MP3, M4A, WAV or FLAC files. They are stored inside the app.",
        .importFiles: "Add files",
        .importing: "Reading files",
        .importFailedTitle: "Could not add",
        .importFailedText: "These files are damaged or use an unsupported format:",
        .delete: "Delete",
        .deleteQuestion: "Delete this track from the app?",

        // Search
        .searchPrompt: "Track or artist",
        .clearSearch: "Clear search",
        .searchIdleTitle: "Search your library",
        .searchIdleText: "Type a track title or an artist.",
        .searchEmptyTitle: "No results",
        .searchEmptyText: "Check the spelling or add the file to your library.",

        // Player
        .nowPlaying: "Now playing",
        .nothingPlaying: "Nothing playing",
        .openPlayer: "Open player",
        .closePlayer: "Close player",
        .play: "Play",
        .pause: "Pause",
        .nextTrack: "Next track",
        .previousTrack: "Previous track",
        .playbackPosition: "Playback position",

        // Audio engine
        .audioEngine: "Audio engine",
        .source: "Source",
        .output: "Output",
        .synthesizer: "Synthesizer",
        .stateIdle: "Idle",
        .statePreparing: "Preparing",
        .statePlaying: "Running",
        .statePaused: "Paused",
        .stateInterrupted: "Interrupted by another app",
        .errorSession: "Audio output is not available",
        .errorEngine: "Engine could not start",
        .errorSource: "Could not open the file",
        .kilohertz: "kHz",
        .mono: "mono",
        .stereo: "stereo",
        .channelsShort: "ch",

        // Settings
        .theme: "Theme",
        .themeDark: "Dark",
        .themeLight: "Light",
        .themeSystem: "System",
        .language: "Language",
        .wallpaper: "Wallpaper",
        .wallpaperGraphite: "Graphite",
        .wallpaperSilk: "Silk",
        .wallpaperDunes: "Dunes",
        .wallpaperMoss: "Moss",
        .wallpaperPhoto: "Your photo",
        .choosePhoto: "Choose photo",
        .photoFailedTitle: "Could not open the photo",
        .photoFailedText: "Please try another picture.",
        .version: "Version"
    ]
}
