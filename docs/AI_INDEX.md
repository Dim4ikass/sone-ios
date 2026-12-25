# Индекс кода

Создаёт `scripts/gen_index.py`, не править. Строка: файл, число строк, типы {функции(метки параметров)} без private.
`{` после файла — тип с его именем, `+Тип` — расширение, `+DB` — `LibraryDatabase`.
У объектов — и первые 2 свойства состояния. Остальные поля — в файле, назначение — в `ARCHITECTURE.md`.
Тексты: `Core/Localization/L10nKey.swift` (483 ключей) и `Strings+RU/DE/EN.swift`.

## App
AppContainer+Radio 57 {connectRadio() connectCar() showRadio()}
AppContainer+Reset 50 {resetEverything()}
AppContainer+Resume 67 {connectMemory() rememberPlayback()}
AppContainer 208 {show(_)}
AppRouter 109 AppTab; AppRoute; QuickAddPage; {tab isPlayerPresented select(_) open(_) openPlaylist(_) reset() openMenuScreen(_) closeMenuScreen()}
DataResetService 15 {isRunning run()}
DrawerLayer 99 DrawerPull {progress isMoving begin() move(by) release(_,router)} {init(pull)}
MenuLayer 92
RootView 111
RouteView 29
SoneApp 40
TabPager 133 {shift neighbor begin(_,side) catchPages() drag(to) end(_,select) place(of,current)} +AppTab {neighbor(side)} TabPagePlace {init(pager,tab,current)} StillBackground
TabPages 133

## Core/Audio
AudioEngineManager+Autoplay 65 {setAutoplay(_) requestSimilar() waitForSimilar() stopAutoplay()}
AudioEngineManager+Crossfade 181 {startMonitor() advance() disarm()}
AudioEngineManager+Loading 101 {loadCurrent() load(_,at,starts) prime(_) streamDidRunDry(_,_)}
AudioEngineManager+NowPlaying 123 {updateNowPlaying() beginListening() saveListening() saveListeningRegularly() reportProgress() endListening() handle(_)}
AudioEngineManager+Playback 181 {start() schedule(_) suspend(as) haltVoices() didFinish(_) endQueue() show(_) fail(_) apply(_,_) apply(_) level(of) measureGain()}
AudioEngineManager+Queue 106 {jump(to) playNext(_) enqueue(_) moveInQueue(from,to) removeFromQueue(_) clearQueue() show(covers) setShuffle(_) setRepeat(_) requestSmartOrder() followingChanged()}
AudioEngineManager 251 {state currentTrack play(_,in) restore(_,at) togglePlayPause() resume() pause() stop() seek(to) skipForward() skipBack() skipToPrevious() remove(_)}
AudioGraph 213 PlaybackDeck {volume elapsed init(bus) play() play(when,shows) halt()} {isRunning rebuild() start(sampleRate) pause() deck(for) deck(besides) connect(_,format) apply(_)}
AudioImporter 62 {copyIntoSandbox(_)}
AudioSessionController 137 BluetoothDevice; {onEvent outputInfo activate()}
AudioStreamCache 233 actor {open(_) file(for) loadedFile(for) keep(_) storedKeys() bestFile(for) clear() removeUnused() remove(_)}
DeviceEqualizers 47 {key(of) save() clear()}
GrowingFile 109 {failure init(url,size) range(of) read(at,count,into) missingPiece() write(_,piece) fail(_)}
ImportReport 38 ImportTarget; ProfileImportResult
LibraryStore+Covers 79 {fillCovers() retryCovers()}
LibraryStore+Duplicates 49 DuplicateQuestion; {offer(_,toPlaylist,onDone) answer(_,addsAnyway) removeDuplicates(fromPlaylist)}
LibraryStore+Folders 45 {folder(_) playlists(in) createFolder(_,with) renameFolder(_,to) deleteFolder(_) movePlaylist(_,toFolder) loadSmartPlaylists()}
LibraryStore+Import 228 {importPlaylist(link) importList(csv) importProfile(zip) importSongs(_,to) cancelImport()}
LibraryStore+Playlists 86 {playlist(_) createPlaylist(_,with) renamePlaylist(_,to) deletePlaylist(_) editPlaylist(_,title,note,cover) add(_,toPlaylist) remove(_,fromPlaylist) reorder(_,inPlaylist) name(_)}
LibraryStore 246 {data isBusy reload() importFiles(_) delete(_) toggle(_) restore(_) makeBackup() reloadDownloads() change(_) reset() queue(_,playlistID) cover(of) cover(ofSongs) record(_)}
ListOrder 79 {arrange(_,matching,age,names)} +LibraryStore {arrange(_,by,matching,age)}
LiveRadioPlayer 220 {station state play(_) restore(_) togglePlayPause() resume() pause() stop() handle(_)}
LoudnessMeter 84 {gain(of,at) storedGain(of) gain(blocks,peak)}
NowPlayingController 162 {onCommand onBroadcastCommand update(_) endBroadcast() clear()}
OfflineDownloadManager 152 {progress failed download(_) networkDidChange() cancel(_) delete(_) synchronize() reset()}
OfflineStorage 171 actor {file(for) contains(file) size(of) files() storedKeys() key(of) save(_,onProgress) remove(_) clear()} +DB {downloads() saveDownload(_,of) removeDownload(of) synchronizeDownloads()}
PlayableSource 90 {duration fileURL init(content,platform,fileKind)} AudioSourceLoader {load(_,isComplete)}
PlaybackMemory 92 {place(in) save(_,in) queue() save(_)} +PlaybackQueue {memory}
PlaybackModels 93 PlaybackState; PlaybackError {init(_)} AudioPlatform; SourceInfo; +AudioPlatform {init?(_)} OutputInfo; TrackPresentation
PlaybackPreferences 101 PlaybackSpeed {rate(_)} StreamQuality {< (left,right)} {autoplays speed reset()}
PlaybackQueue 215 ShuffleMode; RepeatMode; {start(_,at) move(to,isBack) select(_) setShuffle(_) apply(_) remove(_) move(from,to) removeOthers() insertNext(_) append(_) show(covers) clear()}
ScreenAwake 22 {init(apply) set(_,for)}
SleepTimer 63 {mode end set(_) trackDidEnd()}
SmartShuffle 113 {order(of,first) weight(plays,lastPlayed,now) arrange(_,first,now) primaryArtist(of)}
SoundSettings 103 EqualizerCurve; EqualizerPreset; EqualizerSettings; PlaybackEnhancements {crossfade(_) fade(from,to,left)}
SoundStore 183 {equalizer enhancements load() stopSaving() show(_) resetDevices() setEqualizerEnabled(_) select(_) setPreamp(_) setBand(_,to) resetCurve() setNormalization(_) setCrossfade(_) setGapless(_)} +Comparable {clamped(to)}
StorageUsage 55 {measure() clear(_)}
StreamDecoder 203 {progress open(_) prime(at) start(on) halt()}
Track 61 OnlineReference; {artwork(_) cachedArtwork(_) loadArtwork(_)}
Voice 76 LoadedTrack {init(track,source,gain)} {position duration init(_,on,start,origin,level) schedule(onEnd) halt()} ListeningSession

## Core/Database
BackupExporter 86 {clear() create() name(for)} BackupDocument
BackupImporter 182 +UTType {soneBackup} ImportSummary; {isBackup(_) load(_)}
LibraryCatalog 68 LibraryAlbum; LibraryArtist; +DB {albums() artists() page(of) releaseDate(of)}
LibraryRepository 221 LibraryItem; PlaylistEntry; LibraryPlaylist; LibrarySnapshot; +DB {loudnessKey snapshot() toggleFavorite(_) history() record(_) playStatistics(_) loudness(of) saveLoudness(_,of) cacheLimit() soundSettings() saveSound(_,_) readEQ(_)}
LocalLibraryScanner 183 CoverCache {image(_,_) cached(_,_) save(_) clear()} ScannedAudio; {url(_) scan()} +DB {fileIndex() synchronize(_)}
OnlineLibrary 169 +DB {trackColumns track(_) tracks(_) store(_) insert(_,isPreview,into) removeUnusedPreviews(except) search(_) resolvedPage(of) soundCloudPage(title,artist,duration) saveResolved(_,duration,of) album(of) lyrics(of) save(_,of)}
PlaylistCoverStore 51 {image(_) save(_) delete(_) clear()}
PlaylistDetails 43 +DB {notePrefix noteLimit playlistNotes() saveNote(_,ofPlaylist) saveCover(_,ofPlaylist)}
PlaylistDuplicates 69 +DB {duplicates(of,inPlaylist) removeDuplicates(inPlaylist)}
PlaylistFolders 61 PlaylistFolder; +DB {folders() createFolder(_) renameFolder(_,to) deleteFolder(_) movePlaylist(_,toFolder)}
PlaylistRepository 159 PlaylistImportResult; +DB {createPlaylist(_) add(_,toPlaylist,moving) renamePlaylist(_,to) deletePlaylist(_) remove(_,fromPlaylist) reorder(_,inPlaylist) save(_) timeOfLikes(count) addFavorites(_,at)}
SQLite 151 LibraryFailure; {init(_,readOnly) script(_) rows(_,_) transaction(_) version() check() migrate()} actor LibraryDatabase {open() reset()}
SmartPlaylists 44 SmartPlaylist; +DB {songs(of,now)}

## Core/Import
BulkImport 113 ImportProgress; ImportStop; {run(_,pace,find,progress,save) isOffline(_)}
ExportifyZipReader 162 {lists(_)}
LikedSongs 23 {isName(_)}
SongMatcher 65 {best(_,for)}
VKAndTextImporter 212 SongLine; {text(_) songs(in) song(in) vk(_,hash) page(_)}

## Core/Localization
AppLanguage 38
LocalizationManager 145 {language locale title(of) artist(of) summary(of) text(of) sampleRate(_) signedNumber(_) decibels(_) seconds(_) speed(_) channels(_)}

## Core/Network
ArtistProfiles 44 ArtistProfile; actor {profile(of,language)}
CoverAddress 72 {best(_) candidates(_,for) isLetterboxed(_)}
CoverFinder 81 CoverlessSong; {cover(for)} +DB {songsWithoutCover(except,limit) saveCovers(_)}
CoverImageCache 115 {image(_,_) cached(_,_) thumbnail(of) save(_,for,_,isLetterboxed) clear() trim()}
Deezer 197 DeezerArtist; DeezerRelease; DeezerSong; DeezerCatalog; {get(_,_,language) rows(_,_,limit) artist(_,id) artistID(_) related(_,limit) artist(_) catalog(_,id,today) releases(_,pages) newestFirst(_) songs(of,limit) playlist(_,_,key) top(_,limit) radio(_,limit) song(_,album)} +DeezerSong {track}
ExportifyCSV 144 {tracks(_)}
FragmentedAudio 278 {defaults(_) fragment(_,at,defaults,needed) index(_,end)}
HTTP 139 OnlineFailure; {data(_) destination(of) json(_) bytes(_,of,headers) url(_,_)} JSON {init(_)} +Sequence {concurrentMap(limit,_)} +Result {init(_)}
Lyrics 136 LRCLIB {lyrics(artist,title,album,duration)} LyricLine; LyricsParser {lines(_) activeLine(_,at)} LyricsLoader {lyrics(for)}
NetworkStatus 46 {isCellular streamQuality setQualities(wifi,cellular) onChange(_)}
OnlineSearch 42 {tracks(_,on) search(_,library)}
OnlineTrack 65 OnlineSite; +OnlineTrack {init(youtube,title,channel,duration) init(soundcloud,page,title,artist,user,duration,cover)}
PlaylistImporter 215 ImportedPlaylist; ImportSource; PlaylistImportFailure; ImportedProfile; {isCSV(_) isZip(_) load(_) load(text) load(csv) load(zip) profile(zip,name) playlist(csv,name,title)} Spotify {playlist(_,_,key)}
PlaylistLink 165 {init?(_) isLink(_) resolve(_) isSpotifyID(_)}
RadioBrowserService 87 RadioStation; {stations(in,named)}
ReleaseDates 66 actor {date(of)}
RemoteAudio 78 {bytes(_) load(_) renewed()}
RemoteCovers 32 {isAllowed(_) stored(_,_) load(_,_)}
SongRanking 104 SongPrint {init(artist,title,duration) matches(_)} {rank(_,query,known,matching) candidates(_,artist,title,duration)}
SongResolver 88 {audio(for,quality) platform(of)}
SongText 183 {fold(_) words(_) query(_,_) split(_) bareTitle(_)} Credits {init(_) key(_) primary(_) split(_)}
SoundCloud+Audio 185 {formats(_,quality) audio(_,quality) renew(_,id,quality)}
SoundCloud 125 actor {search(_) playlist(_) get(_,_)}
StationLogos 54 {stored(_,_) load(_,_)}
Wikipedia 133 Biography; {biography(of,language)}
YouTube+Audio 147 {audio(_,quality) renew(_,id,itag,after)}
YouTube+Mix 24 {mix(of)}
YouTube 207 actor {search(_) published(_) playlist(_,key) single(_,key) isID(_) seconds(_) post(_,_,as)}

## Core/Recommendations
ArtistLink 5
AutoplayService 65 {similar(to,queue)} +DB {recentSongs(limit)}
Dislikes 56 Dislike; +DB {dislike(_,blockArtist) removeDislike(_) dislikes()}
GenreMixes 187 GenreRecipe; +MixKind {recipe} {load(_,for) blend(_,_,seen,profile)} +Deezer {genres(ofArtist) songs(ofStation,limit)} +DB {save(_,profile,revision)}
MixProfile 148 MixText {artistKey(_) artistKeys(_) key(_,_)} HiddenMusic {covers(artist,title)} {allows(artist,title)} +DB {hiddenMusic() mixProfile(cached) store(_,profile) save(_,profile,in)}
Mixes 204 MixKind; Mix; MixPicks {select(_,for)} +MixPicks {load(for,top,fresh,calendar)} MixCalendar; +DB {calendar() mixes() dueMixes(_) mixRevision() save(_,as,profile,revision)}
RecommendationStore 278 {mixes releases isDisliked(_) isFollowed(_,id) refresh(force) reset() checkReleases() dislike(_,blockArtist) remove(_) allow(_) toggleSubscription(_,id,cover) markRead(_) markAllRead()} ArtistPage; CatalogLoader {artist(_) tracks(of) tracks(_)}
Subscriptions 208 Subscription; FollowedRelease; WatchedArtist; +DB {subscriptions() subscription(_,deezerID) subscribe(_,deezerID,cover) unsubscribe(_) credits() librarySongs(of) watchedArtists(profile) dueArtists(_,force) save(_,for) cleanReleases(watched) releaseFeed(watched,limit) markRead(_) markAllRead()}

## Core/Theme
AppDesignStyle 125 ActiveDesign {tokens} +EnvironmentValues {appDesign designGlow} DesignRoot; ControlShape {init(_,padding) inset(by)}
Appearance 27
AppearanceStore 233 WallpaperLook; {chosenDesign design choose(_) show(_) loadPhoto() setPhoto(_,crop) setCrop(_) reset() resetAll()}
ColorSampler 101 {sample(_)}
CoverTones 146 ToneCurve {init(_,isDark) color(at)}
DesignSurface 138 SurfaceFill; SurfaceEdge; PrintFrame; SheetBackdrop
DesignTokens 117 {palette(isDark)}
GlassSurface 168 SurfaceTone {rgb(isDark)} GlassGroup; +View {withoutTopEdgeEffect() glassSheet() glassSurface(in,interactive,isDense) glassPanel(isDense) insetSurface(in)}
LCH 74 {turn(from,to)}
Metrics 57 {innerRadius(of,padding) playShift(_)} Motion {release(velocity,distance) projected(_,velocity)}
PlaceholderArtwork 83 {image(for)}
RGB 57 {contrast(with) mixed(with,amount) readable(on,ratio)}
ThemeManager 111 {appearance wallpaperAccent applyAppearance() clearCover() awaitCover() updateCover(_,key) accent(for) onAccent(for)}
UIImage+Downscale 34 {downscaled(toLongSide) squared(_,side)}
Wallpaper 186 {presets(for) suits(_) picture(isDark) plainColor(isDark) scene(isDark)} WallpaperScene {repainted(_)}
WallpaperCrop 50 {frame(of,in)} WallpaperSmoothing
WallpaperPainter 210 actor {paint(_)}
WallpaperPhotoStore 75 WallpaperPhoto {Tone {apply(_)} tone(isDark)} {open(_) save(_) load() delete()}
WallpaperPixels 221 PixelPlane {soften(spread)} BrightnessLevels; ToneTable {middle(isDark)} Dither {round(_,_)}
WallpaperThumbnails 67 {cached(_,isDark) cached(_) load(_,isDark) load(_)}

## SharedUI
AppBackground 83 PlayerBackdrop
AvatarView 37
CoverArt 60 +Track {coverKey}
CoverShelf 130 CoverCard; CardGrid; CompactCard; +Track {picture(_,seed)}
CoverView 106 CoverSkeleton
Crossfade 55
DesignPreview 156
DirectionalPan 118 PanValue; +UIView {usesSidewaysTouches isScrolledToTop}
EdgeFade 107 WallpaperFade; BarFade; +View {fadesAtTop(of) fadesAtSides(margin)}
LensBar 205 LensPicker
LiveValue 38 +View {reports(_,to)}
MarqueeText 93
PinnedScaffold 76 BarBackdrop
PlaylistCover 72 +LibraryStore {art(of) art(ofSongs)} ArtCover
PressableButtonStyle 25 +ButtonStyle {pressable pressable(haptic)}
RoundGlassButton 62 RoundShareButton
RowSwipe 125 RowAction; +View {rowSwipe(right,farRight,left)}
ScaleTicks 64 ScaleBar
ScreenEnvironment 81 TabPresence; +EnvironmentValues {tabPresence isActiveTab} +UIApplication {endEditing()} +View {tabEntrance() clearsBars() dismissesKeyboard()}
ScreenScaffold 204 TabScaffold; ScreenStack; SectionView; SectionLink; RefreshButton; AccentButton
SearchField 79 ListTools
SectionCard 60 +EnvironmentValues {isInCard} +View {sectionCard(isShown,verticalPadding) listCard(isShown)}
SettingControls 91 ValueSlider; HintedToggle; TransitionControls
StateViews 82 EmptyStateView; LoadingRows
TabBar 85
Toast 98 ToastCenter {toast} ToastLayer
TopEdgeBlur 145 TopEdgeTint; +View {floatingTopBar(height,gap,_)}
TrackMenu 172 TrackMenuExtras; DislikeButton; +RecommendationStore {hide(_,blockArtist,from,skips)}
TrackRow 97
WallpaperPreview 61 WallpaperPhotoPreview
WallpaperScenes 173 WallpaperSceneView
WallpaperView 44 CroppedPhoto
WindowSafeArea 30

## Features/CarMode
CarControls 116 CarStyle; CarButton; CarTab; CarRow
CarLists 136 CarList; CarListView; +RadioStore {carStations loadForCar()}
CarModeController 129 {isPresented connected}
CarModeScreen 214 CarModeLayer
CarModeSettings 67

## Features/Home
HomeScreen 136
MixCard 70
StartGrid 128 StartPinButton; PinBadge
StartPinStore 94 StartPin; {pins}

## Features/Library
AddTracksSheet 110
CatalogScreens 138 ArtistsScreen; AlbumsScreen; CatalogRow; SongAges; +LibraryStore {ages}
CategoryScreen 18
DuplicateAlert 51 +View {duplicateQuestions()}
FolderDialogs 82 +View {folderDialogs(_,onDelete)}
LibraryLayoutStore 89 LibraryCategory; {entries}
LibraryScreen 277
LibraryShelves 118 PinButton; PinnedSection; SmartShelf
PinStore 73 Pin; {pins}
PlaylistDialogs 65 +View {playlistDialogs(_,onDelete)}
PlaylistEditSheet 176
PlaylistFolderScreen 97 FolderActions; FolderRow
PlaylistHeader 180 DownloadButton; DownloadNote
PlaylistRow 71
PlaylistScreen 170
PlaylistsScreen 63
ReorderSheet 64
SelectionBar 119 PlaylistPickerSheet
SmartPlaylistScreen 100 +SmartPlaylist {hintKey} +View {loadsSmartPlaylists()}
SongRows 234 +RowAction {playNext(_,_,_) enqueue(_,_,_) like(_,_,_)} SongList; NothingFound
SongScreens 126 FavoritesScreen; SongsScreen; DownloadedScreen; AlbumScreen

## Features/Player
AboutArtistCard 234
ArtistScreen 182 ArtistCard; ArtistCardLink; ReleaseRow; +LocalizationManager {details(of) day(_) releaseDate(_) day(_,_)}
DeviceEqualizerPanel 56
EngineStatusView 101 +PlaybackError {messageKey} +PlaybackState {indicatorColor}
EqualizerScreen 260
LyricsCard 145 LyricsModel {content textID} +[LyricLine] {joinedText isSynced} LyricsClock
LyricsScreen 275
MiniPlayer 195
PlaybackControls 193 PlayPauseButton; SkipButton; LikeButton; ShuffleButton; RepeatButton; ModeIcon
PlayerHeader 32
PlayerLayer 267 PlayerDock {tabFrame menuFrame}
PlayerScreen 224
QueueSheet 173
RoutePicker 43 OutputPill
SeekBar 95 +TimeInterval {playbackText}
SleepTimerMenu 75 SleepTimerNote
SleepTimerSheet 107
SpeedSheet 61
TrackSlide 75

## Features/Profile
ActivityChart 185 ActivityCurve
ChartParts 135 ChartValue; ChartGrid; ChartScale; +View {chartTouch(count,selected) chartAccessibility(title,value,count,shown,select)}
FeedScreens 87 ReleaseFeedScreen; FollowedReleaseRow; FollowedReleaseLink; DislikesScreen
HoursChart 88 +LocalizationManager {hour(_,_)}
ListeningStats 161 StatsPeriod
ListeningStatsService 163 {period stats} +DB {recentTracks(limit) listeningStats(_)}
MixScreen 66
ProfileAvatar 41 ProfileButton
ProfileDrawerView 102
ProfileEditSheet 121
RecentsScreen 19
ReleaseScreen 61
StatsScreen 216 +LocalizationManager {listeningTime(_)}
UpdatesScreen 114 +LocalizationManager {title(of)}
UpdatesService 149 AppEvent; {releases events} AppVersion
UserProfileStore 74 {name avatar}
WhatsNewSheet 192 WhatsNew; WhatsNewPresentation; WhatsNewButton

## Features/QuickAdd
ImportStatus 84 ImportOutcome; +LibraryStore {outcome(of,_)} CancelImportButton
QuickAddImport 136
QuickAddOption 46
QuickAddSheet 141
SongListImport 167

## Features/Radio
RadioMiniBar 66
RadioPlayerScreen 135
RadioScreen 101
RadioStore 119 RadioSection; {section query}
StationViews 157 StationLogo; LiveBadge; RadioPlayButton; StationStar; RadioTile; +LiveRadioPlayer.State {messageKey}

## Features/Search
Deezer+Explore 64 {chartCountries() genres(language) trendingSongs(genre,limit) trendingArtists(genre,limit) trendingPlaylists(genre,limit) songs(inPlaylist,limit)}
ExploreModels 65 ChartCountry; DeezerGenre; DeezerPlaylist; ExploreTopic; GenreTrends; PlayedPlaylist
ExploreService 151 {countries country} +DB {mostPlayedPlaylists(limit)}
LinkImportCard 109
SearchScreen 117 TrackList
SearchStore 85 {query library}

## Features/Search/Explore
ExploreOverview 134
ExploreParts 55 PlaylistShelf; ExploreProblem; PlayableList
ExploreTopicScreen 114
GenreScreen 58
OnlinePlaylistScreen 104

## Features/Settings
AppearanceSection 25
BackupSection 90
DesignPicker 59
PhotoCropScreen 236 PhotoToCrop; CropWindow; CropPosition
PlaybackSettings 30
SettingsAccordion 60
SettingsScreen 71
SoundSection 44
StorageSection 104
WallpaperPhotoBar 57
WallpaperPicker 148
