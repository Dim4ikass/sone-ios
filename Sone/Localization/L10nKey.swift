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

    // Online
    case searchScope
    case searchAll
    case searchOnline
    case searchRunning
    case searchPartly
    case showAll
    case tryAgain
    case loading
    case checkConnection
    case trackCount
    case errorOffline
    case errorNotFound

    // Recommendations
    case recommendations
    case mixes
    case mixDaily
    case mixWeekly
    case mixReleases
    case mixHint
    case refreshMixes
    case recommendationsFailure
    case newReleases
    case newReleasesHint
    case dislike
    case blockArtist
    case allowAgain
    case dislikes
    case dislikesHint
    case wholeArtist

    // Artist
    case goToArtist
    case follow
    case following
    case followHint
    case unfollowHint
    case followedArtists
    case popular
    case releases
    case relatedArtists
    case artistOffline
    case artistUnknown
    case artistUnknownText
    case artistFailed
    case releaseFailed
    case releaseEmptyText
    case typeAlbum
    case typeSingle
    case typeEP
    case typeCompilation

    // Lyrics
    case lyrics
    case lyricsLoading
    case lyricsMissing
    case lyricsMissingText
    case lyricsFailed
    case copyLyrics
    case lyricsCopied
    case lyricsInterlude

    // Playlists from elsewhere
    case importPlaylist
    case importPlaylistHint
    case playlistLink
    case importAction
    case playlistImported
    case playlistPartial
    case playlistLinkUnsupported
    case playlistFileInvalid
    case playlistEmpty
    case playlistRateLimited
    case playlistImportFailed

    // Backup export
    case exportBackup
    case backupExported
    case backupExportFailed
    case openBackupQuestion

    // Explore
    case explore
    case charts
    case chartCountry
    case genres
    case trends
    case popularArtists
    case popularPlaylists
    case mostPlayedPlaylists
    case mostPlayedEmpty
    case exploreFailed

    // Listening stats
    case stats
    case statsLocal
    case statsPeriod
    case statsWeek
    case statsMonth
    case statsTotal
    case statsPlays
    case statsAverage
    case statsPerDay
    case statsMore
    case statsLess
    case statsSame
    case statsPlaysPerDay
    case statsPlaysFew
    case statsPeak
    case statsUnderMinute
    case statsTopTracks
    case statsTopArtists
    case statsShare
    case statsEmpty
    case statsEmptyHint
    case statsEmptyTop
    case statsFailed

    // Updates
    case updates
    case updatesEvents
    case updatesEmpty
    case updatesMarkRead
    case updatesClear
    case updatesUnread
    case eventPlaylist
    case eventFiles
    case eventBackup
    case eventVersion

    // Profile
    case profile
    case profileName
    case profileNameHint
    case profileAvatar
    case profileRemoveAvatar
    case profileLocal

    // Wallpapers and library layout
    case wallpaperStandard
    case wallpaperWaves
    case wallpaperLiquidSilk
    case wallpaperGeometry
    case wallpaperAurora
    case wallpaperPaper
    case wallpaperPlain
    case wallpaperAdaptive
    case wallpaperAdaptiveHint
    case wallpaperReset
    case categoryArtists
    case categoryAlbums
    case categorySongs
    case categoryDownloaded
    case editCategories
    case sourceLocal
}
