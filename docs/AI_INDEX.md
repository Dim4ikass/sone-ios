# Индекс кода

Создаёт `scripts/gen_index.py`, не править. Строка: файл, число строк, типы {функции(метки параметров)} без private.
`{` после файла — тип с его именем, `+Тип` — расширение, `+DB` — `LibraryDatabase`.
У объектов — и первые 3 свойства состояния. Остальные поля — в файле, назначение — в `ARCHITECTURE.md`.
Тексты: `Core/Localization/L10nKey.swift` (329 ключей) и `Strings+RU/DE/EN.swift`.

## App
AppContainer+Reset 41 {resetEverything()}
AppContainer 128
AppRouter 105 AppTab; AppRoute; QuickAddPage; {tab isPlayerPresented isDrawerOpen select(_) open(_) openPlaylist(_) reset() openMenuScreen(_) closeMenuScreen()}
DataResetService 15 {isRunning run()}
DrawerLayer 99 DrawerPull {progress isMoving begin() move(by) release(_,router)} {init(pull)}
MenuLayer 92
RootView 107
RouteView 27
SoneApp 30
TabPager 133 {shift neighbor width begin(_,side) catchPages() drag(to) end(_,select) place(of,current)} +AppTab {neighbor(side)} TabPagePlace {init(pager,tab,current)} StillBackground
TabPages 133

## Core/Audio
AudioEngineManager+Crossfade 174 {startMonitor() advance() disarm()}
AudioEngineManager+Loading 99 {loadCurrent() load(_,at,starts) prime(_) streamDidRunDry(_,_)}
AudioEngineManager+NowPlaying 115 {updateNowPlaying() beginListening() saveListening() saveListeningRegularly() endListening() handle(_)}
AudioEngineManager+Playback 148 {start() schedule(_) suspend(as) haltVoices() didFinish(_) show(_) fail(_) apply(_,_) level(of) measureGain()}
AudioEngineManager+Queue 74 {jump(to) playNext(_) enqueue(_) show(covers) setShuffle(_) setRepeat(_) requestSmartOrder() followingChanged()}
AudioEngineManager 211 {state currentTrack queue play(_,in) togglePlayPause() resume() pause() stop() seek(to) skipForward() skipBack() skipToPrevious() remove(_)}
AudioGraph 185 PlaybackDeck {volume elapsed init(bus) play() play(when,shows) halt()} {isRunning rebuild() start(sampleRate) pause() deck(for) deck(besides) connect(_,format) apply(_)}
AudioImporter 62 {copyIntoSandbox(_)}
AudioSessionController 121 {onEvent outputInfo hasJustLostExternalOutput activate()}
AudioStreamCache 185 actor {open(_) file(for) keep(_) storedKeys() storedFile(for) clear() remove(_)}
GrowingFile 109 {failure init(url,size) range(of) read(at,count,into) missingPiece() write(_,piece) fail(_)}
LibraryStore+Covers 73 {fillCovers()}
LibraryStore+Playlists 99 {playlist(_) createPlaylist(_,with) renamePlaylist(_,to) deletePlaylist(_) add(_,toPlaylist) remove(_,fromPlaylist) reorder(_,inPlaylist) importPlaylist(link) importPlaylist(csv)}
LibraryStore 227 {data isBusy failedImports reload() importFiles(_) delete(_) toggle(_) restore(_) makeBackup() reloadDownloads() change(_) reset() queue(_,playlistID) cover(of) cover(ofSongs) record(_)}
ListOrder 79 {arrange(_,matching,age,names)} +LibraryStore {arrange(_,by,matching,age)}
LoudnessMeter 82 {gain(of,at) storedGain(of) gain(blocks,peak)}
NowPlayingController 109 {onCommand update(_) clear()}
OfflineDownloadManager 131 {progress failed onChange download(_) cancel(_) delete(_) synchronize() reset()}
OfflineStorage 170 actor {file(for) contains(file) size(of) files() storedKeys() key(of) save(_,onProgress) remove(_) clear()} +DB {downloads() saveDownload(_,of) removeDownload(of) synchronizeDownloads()}
PlayableSource 90 {duration fileURL init(content,platform,fileKind)} AudioSourceLoader {load(_,isComplete)}
PlaybackModels 93 PlaybackState; PlaybackError {init(_)} AudioPlatform; SourceInfo; +AudioPlatform {init?(_)} OutputInfo; TrackPresentation
PlaybackQueue 161 ShuffleMode; RepeatMode; {start(_,at) move(to,isBack) setShuffle(_) apply(_) remove(_) insertNext(_) append(_) show(covers) clear()}
SleepTimer 62 {mode end onEnd set(_) trackDidEnd()}
SmartShuffle 113 {order(of,first) weight(plays,lastPlayed,now) arrange(_,first,now) primaryArtist(of)}
SoundSettings 103 EqualizerCurve; EqualizerPreset; EqualizerSettings; PlaybackEnhancements {crossfade(_) fade(from,to,left)}
SoundStore 145 {equalizer enhancements hasSaveFailed load() stopSaving() setEqualizerEnabled(_) select(_) setPreamp(_) setBand(_,to) resetCurve() setNormalization(_) setCrossfade(_) setGapless(_)} +Comparable {clamped(to)}
StreamDecoder 203 {progress open(_) prime(at) start(on) halt()}
Track 45 OnlineReference; {artwork(_)}
Voice 76 LoadedTrack {init(track,source,gain)} {position duration init(_,on,start,origin,level) schedule(onEnd) halt()} ListeningSession

## Core/Database
BackupExporter 81 {clear() create() name(for)} BackupDocument
BackupImporter 178 +UTType {soneBackup} ImportSummary; {isBackup(_) load(_)}
LibraryCatalog 68 LibraryAlbum; LibraryArtist; +DB {albums() artists() page(of) releaseDate(of)}
LibraryRepository 190 LibraryItem; PlaylistEntry; LibraryPlaylist; LibrarySnapshot; +DB {snapshot() toggleFavorite(_) history() record(_) playStatistics(_) loudness(of) saveLoudness(_,of) cacheLimit() soundSettings() saveSound(_,_) readEQ(_)}
LocalLibraryScanner 175 CoverCache {image(_) save(_) clear()} ScannedAudio; {url(_) scan()} +DB {fileIndex() synchronize(_)}
OnlineLibrary 166 +DB {trackColumns track(_) tracks(_) store(_) insert(_,isPreview,into) removeUnusedPreviews() search(_) resolvedPage(of) soundCloudPage(title,artist,duration) saveResolved(_,duration,of) album(of) lyrics(of) save(_,of)}
PlaylistRepository 124 PlaylistImportResult; +DB {createPlaylist(_) add(_,toPlaylist) renamePlaylist(_,to) deletePlaylist(_) remove(_,fromPlaylist) reorder(_,inPlaylist) save(_)}
SQLite 151 LibraryFailure; {init(_,readOnly) script(_) rows(_,_) transaction(_) version() check() migrate()} actor LibraryDatabase {open() reset()}

## Core/Localization
AppLanguage 38
LocalizationManager 111 {language locale title(of) artist(of) summary(of) sampleRate(_) signedNumber(_) decibels(_) seconds(_) channels(_)}

## Core/Network
ArtistProfiles 44 ArtistProfile; actor {profile(of,language)}
CoverAddress 72 {best(_) candidates(_,for) isLetterboxed(_)}
CoverFinder 81 CoverlessSong; {cover(for)} +DB {songsWithoutCover(except,limit) saveCovers(_)}
CoverImageCache 94 {image(_,_) save(_,for,_,isLetterboxed) clear() trim()}
Deezer 192 DeezerArtist; DeezerRelease; DeezerSong; DeezerCatalog; {get(_,_,language) rows(_,_,limit) artist(_,id) artistID(_) related(_,limit) artist(_) catalog(_,id,today) releases(_,pages) newestFirst(_) songs(of,limit) playlist(_,_,key) top(_,limit) song(_,album)} +DeezerSong {track}
ExportifyCSV 139 {tracks(_)}
FragmentedAudio 278 {defaults(_) fragment(_,at,defaults,needed) index(_,end)}
HTTP 139 OnlineFailure; {data(_) destination(of) json(_) bytes(_,of,headers) url(_,_)} JSON {init(_)} +Sequence {concurrentMap(limit,_)} +Result {init(_)}
Lyrics 136 LRCLIB {lyrics(artist,title,album,duration)} LyricLine; LyricsParser {lines(_) activeLine(_,at)} LyricsLoader {lyrics(for)}
OnlineSearch 42 {tracks(_,on) search(_,library)}
OnlineTrack 65 OnlineSite; +OnlineTrack {init(youtube,title,channel,duration) init(soundcloud,page,title,artist,user,duration,cover)}
PlaylistImporter 147 ImportedPlaylist; PlaylistImportFailure; {isCSV(_) load(_) load(csv) playlist(csv,name)} Spotify {playlist(_,_,key)}
PlaylistLink 141 {init?(_) isLink(_) resolve(_) isSpotifyID(_)}
ReleaseDates 66 actor {date(of)}
RemoteAudio 76 {bytes(_) load(_) renewed()}
RemoteCovers 32 {isAllowed(_) stored(_,_) load(_,_)}
SongRanking 104 SongPrint {init(artist,title,duration) matches(_)} {rank(_,query,known,matching) candidates(_,artist,title,duration)}
SongResolver 88 {audio(for) platform(of)}
SongText 177 {fold(_) words(_) split(_) bareTitle(_)} Credits {init(_) key(_) primary(_) split(_)}
SoundCloud+Audio 158 {formats(_) audio(_) renew(_,id)}
SoundCloud 125 actor {search(_) playlist(_) get(_,_)}
Wikipedia 117 Biography; {biography(of,language)}
YouTube+Audio 120 {audio(_) renew(_,id,after)}
YouTube 207 actor {search(_) published(_) playlist(_,key) single(_,key) isID(_) post(_,_,as)}

## Core/Recommendations
ArtistLink 5
Dislikes 56 Dislike; +DB {dislike(_,blockArtist) removeDislike(_) dislikes()}
MixProfile 148 MixText {artistKey(_) artistKeys(_) key(_,_)} HiddenMusic {covers(artist,title)} {allows(artist,title)} +DB {hiddenMusic() mixProfile(cached) store(_,profile) save(_,profile,in)}
Mixes 191 MixKind; Mix; MixPicks {select(_,for)} +MixPicks {load(for,top,fresh,calendar)} MixCalendar; +DB {calendar() mixes() dueMixes() mixRevision() save(_,as,profile,revision)}
RecommendationStore 266 {mixes releases subscriptions isDisliked(_) isFollowed(_,id) refresh(force) reset() checkReleases() dislike(_,blockArtist) remove(_) allow(_) toggleSubscription(_,id,cover) markRead(_) markAllRead()} ArtistPage; CatalogLoader {artist(_) tracks(of) tracks(_)}
Subscriptions 208 Subscription; FollowedRelease; WatchedArtist; +DB {subscriptions() subscription(_,deezerID) subscribe(_,deezerID,cover) unsubscribe(_) credits() librarySongs(of) watchedArtists(profile) dueArtists(_,force) save(_,for) cleanReleases(watched) releaseFeed(watched,limit) markRead(_) markAllRead()}

## Core/Theme
Appearance 27
AppearanceStore 170 WallpaperLook; {wallpaper isAdaptive smoothing show(_) loadPhoto() setPhoto(_,crop) setCrop(_) reset() resetAll()}
ColorSampler 101 {sample(_)}
CoverTones 146 ToneCurve {init(_,isDark) color(at)}
GlassSurface 169 SurfaceTone {rgb(isDark)} GlassGroup; +View {withoutTopEdgeEffect() glassSheet() glassSurface(in,interactive,isDense) glassPanel(isDense) insetSurface(in)}
LCH 74 {turn(from,to)}
Metrics 48 {innerRadius(of,padding) playShift(_)} Motion {release(velocity,distance) projected(_,velocity)}
PlaceholderArtwork 75 {image(for)}
RGB 57 {contrast(with) mixed(with,amount) readable(on,ratio)}
ThemeManager 98 {appearance wallpaperAccent cover applyAppearance() clearCover() updateCover(_,key) accent(for) onAccent(for)}
UIImage+Downscale 34 {downscaled(toLongSide) squared(_,side)}
Wallpaper 113 {picture(isDark) plainColor(isDark) palette(isDark)} WallpaperPalette {repainted(_,isDark)}
WallpaperCrop 50 {frame(of,in)} WallpaperSmoothing
WallpaperPainter 202 actor {paint(_)}
WallpaperPhotoStore 67 WallpaperPhoto {Tone {apply(_)} tone(isDark)} {open(_) save(_) load() delete()}
WallpaperPixels 221 PixelPlane {soften(spread)} BrightnessLevels; ToneTable {middle(isDark)} Dither {round(_,_)}

## SharedUI
AppBackground 83 PlayerBackdrop
AvatarView 37
CoverShelf 97 CoverCard; CardGrid; CompactCard; +Track {picture(_,seed)}
CoverView 63
Crossfade 38
DirectionalPan 118 PanValue; +UIView {usesSidewaysTouches isScrolledToTop}
EdgeFade 107 WallpaperFade; BarFade; +View {fadesAtTop(of) fadesAtSides(margin)}
LensBar 171 LensPicker
LiveValue 38 +View {reports(_,to)}
MarqueeText 93
PressableButtonStyle 25 +ButtonStyle {pressable pressable(haptic)}
RoundGlassButton 62 RoundShareButton
RowSwipe 125 RowAction; +View {rowSwipe(right,farRight,left)}
ScreenEnvironment 81 TabPresence; +EnvironmentValues {tabPresence isActiveTab barHeight} +UIApplication {endEditing()} +View {tabEntrance() clearsBars() dismissesKeyboard()}
ScreenScaffold 199 TabScaffold; SectionView; SectionLink; RefreshButton; AccentButton
SearchField 75 ListTools
SettingControls 77 ValueSlider; HintedToggle; TransitionControls
StateViews 81 EmptyStateView; LoadingRows
TabBar 85
Toast 98 ToastCenter {toast} ToastLayer
TrackMenu 172 TrackMenuExtras; DislikeButton; +RecommendationStore {hide(_,blockArtist,from,skips)}
TrackRow 97
WallpaperView 124 CroppedPhoto; WallpaperPresetView

## Features/Home
HomeScreen 155

## Features/Library
AddTracksSheet 110
CatalogScreens 134 ArtistsScreen; AlbumsScreen; CatalogRow; SongAges; +LibraryStore {ages}
CategoryScreen 17
LibraryLayoutStore 87 LibraryCategory; {entries}
LibraryScreen 271
PlaylistDialogs 65 +View {playlistDialogs(_,onDelete)}
PlaylistHeader 162 DownloadButton; DownloadNote
PlaylistScreen 151
PlaylistsScreen 66
ReorderSheet 64
SelectionBar 117 PlaylistPickerSheet
SongRows 222 +RowAction {playNext(_,_,_) enqueue(_,_,_) like(_,_,_)} SongList; NothingFound
SongScreens 114 FavoritesScreen; SongsScreen; DownloadedScreen; AlbumScreen

## Features/Player
AboutArtistCard 164
ArtistScreen 182 ArtistCard; ArtistCardLink; ReleaseRow; +LocalizationManager {details(of) day(_) releaseDate(_) day(_,_)}
EngineStatusView 101 +PlaybackError {messageKey} +PlaybackState {indicatorColor}
EqualizerScreen 245
LyricsCard 145 LyricsModel {content textID attempt} +[LyricLine] {joinedText isSynced} LyricsClock
LyricsScreen 275
MiniPlayer 172
PlaybackControls 193 PlayPauseButton; SkipButton; LikeButton; ShuffleButton; RepeatButton; ModeIcon
PlayerLayer 251 PlayerDock {tabFrame menuFrame}
PlayerScreen 234
QueueSheet 123
RoutePicker 51 OutputPill
SeekBar 88 +TimeInterval {playbackText}
SleepTimerMenu 49 SleepTimerNote
TrackSlide 72

## Features/Profile
FeedScreens 85 ReleaseFeedScreen; FollowedReleaseRow; FollowedReleaseLink; DislikesScreen
ListeningStatsService 198 StatsPeriod; ListeningStats; {period stats isLoading} +DB {recentTracks(limit) listeningStats(_)}
MixScreen 59
ProfileAvatar 41 ProfileButton
ProfileDrawerView 102
ProfileEditSheet 121
RecentsScreen 19
ReleaseScreen 61
StatsScreen 263 +LocalizationManager {listeningTime(_)}
UpdatesScreen 113 +LocalizationManager {title(of)}
UpdatesService 139 AppEvent; {releases events onReadReleases} AppVersion
UserProfileStore 74 {name avatar initials}

## Features/QuickAdd
QuickAddOption 37
QuickAddSheet 279

## Features/Search
Deezer+Explore 64 {chartCountries() genres(language) trendingSongs(genre,limit) trendingArtists(genre,limit) trendingPlaylists(genre,limit) songs(inPlaylist,limit)}
ExploreModels 65 ChartCountry; DeezerGenre; DeezerPlaylist; ExploreTopic; GenreTrends; PlayedPlaylist
ExploreService 151 {countries country chart} +DB {mostPlayedPlaylists(limit)}
LinkImportCard 89
SearchScreen 116 TrackList
SearchStore 84 {query library online}

## Features/Search/Explore
ExploreOverview 133
ExploreParts 55 PlaylistShelf; ExploreProblem; PlayableList
ExploreTopicScreen 114
GenreScreen 58
OnlinePlaylistScreen 104

## Features/Settings
AppearanceSection 24
BackupSection 62
PhotoCropScreen 201 PhotoToCrop; CropPosition
SettingsAccordion 59
SettingsScreen 55
SoundSection 40
WallpaperPicker 215
