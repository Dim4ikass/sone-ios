/// Every text of the interface. Each language needs an entry for every key.
enum L10nKey: String, CaseIterable {
    // Navigation
    case home
    case search
    case library
    case settings
    case cancel
    case ok

    // Tracks
    case testToneTitle
    case testToneArtist
    case unknownArtist

    // Home
    case soundCheck
    case soundCheckHint
    case recentlyAdded
    case openLibrary

    // Library
    case libraryTracks
    case favorites
    case playlists
    case scanFiles
    case emptyList
    case sortOrder
    case originalOrder
    case newest
    case oldest
    case like
    case unlike
    case unavailable
    case libraryFailure
    case backupSection
    case importBackup
    case backupHint
    case backupFailed
    case backupNewer
    case backupSummary
    case libraryEmptyTitle
    case libraryEmptyText
    case importFiles
    case importing
    case importFailedTitle
    case importFailedText
    case delete
    case deleteQuestion

    // Search
    case searchPrompt
    case clearSearch
    case searchIdleTitle
    case searchIdleText
    case searchEmptyTitle
    case searchEmptyText

    // Player
    case nowPlaying
    case nothingPlaying
    case openPlayer
    case closePlayer
    case play
    case pause
    case nextTrack
    case previousTrack
    case playbackPosition

    // Shuffle and repeat
    case shuffleOff
    case shuffleOn
    case shuffleSmart
    case repeatOff
    case repeatAll
    case repeatOne

    // Sound
    case soundSection
    case equalizer
    case off
    case done
    case presets
    case presetMusic
    case presetBassBoosted
    case presetClub
    case presetVocal
    case presetElectronic
    case presetRock
    case presetLateNight
    case presetCustom
    case preamp
    case preampNote
    case reset
    case playback
    case normalization
    case normalizationHint
    case crossfade
    case crossfadeHint
    case gapless
    case gaplessHint
    case soundSaveFailed
    case hertz
    case decibel
    case secondsShort

    // Audio engine
    case audioEngine
    case source
    case output
    case synthesizer
    case stateIdle
    case statePreparing
    case statePlaying
    case statePaused
    case stateInterrupted
    case errorSession
    case errorEngine
    case errorSource
    case kilohertz
    case mono
    case stereo
    case channelsShort

    // Settings
    case theme
    case themeDark
    case themeLight
    case themeSystem
    case language
    case wallpaper
    case wallpaperGraphite
    case wallpaperSilk
    case wallpaperDunes
    case wallpaperMoss
    case wallpaperPhoto
    case choosePhoto
    case photoFailedTitle
    case photoFailedText
    case version
}
