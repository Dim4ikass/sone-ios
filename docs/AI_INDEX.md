# Индекс кода

Создаёт `scripts/gen_index.py`, не править. Строка: файл (`+Часть` — продолжение типа выше), типы {функции}; `private` не показан.
`{` сразу после файла — тип с его именем, `+Тип` — расширение, `+DB` — `LibraryDatabase`, `.имя` — свойство (у объектов первые 2). Число — строк в файле, если их от 150.
Параметры и остальные поля — в файле, назначение — в `ARCHITECTURE.md`.
Тексты: `Core/Localization/L10nKey.swift` (536 ключей) и `Strings+RU/DE/EN.swift`.

## App
AppContainer 238 {show}
+Background {connectRepairs connectAutoCache}
+Launch {launch didBecomeActive}
+Radio {connectRadio connectCar showRadio}
+Reset {resetEverything}
+Resume {connectMemory rememberPlayback}
+Sync 159 {connectSync applyStoredDesign syncInBackground}
AppRouter AppTab; AppRoute; QuickAddPage; {.tab .isPlayerPresented select open openPlaylist reset openMenuScreen closeMenuScreen}
DataResetService {.isRunning run}
DrawerLayer DrawerPull {.progress .isMoving begin move release}
MenuLayer
RootView
RouteView
SoneApp
TabPager {.shift .neighbor begin catchPages drag end place} +AppTab {neighbor} TabPagePlace; StillBackground
TabPages

## Core/Audio
AudioEngineManager 260 {.state .currentTrack play restore togglePlayPause resume pause stop seek skipForward skipBack skipToPrevious remove}
+Autoplay {setAutoplay requestSimilar waitForSimilar stopAutoplay}
+Crossfade 194 {startMonitor advance disarm}
+Loading {loadCurrent load prime streamDidRunDry}
+NowPlaying {updateNowPlaying beginListening saveListening saveListeningRegularly reportProgress endListening handle}
+Playback 184 {start schedule suspend haltVoices didFinish endQueue show fail apply level measureGain}
+Queue {jump playNext enqueue moveInQueue removeFromQueue clearQueue show setShuffle setRepeat requestSmartOrder followingChanged}
+Recovery {recover}
AudioGraph 213 PlaybackDeck {.volume .elapsed play halt} {.isRunning rebuild start pause deck connect apply}
AudioImporter {copyIntoSandbox}
AudioSessionController BluetoothDevice; {.onEvent .outputInfo activate}
AudioStreamCache 242 actor {open file loadedFile keep storedKeys bestFile clear removeUnused remove stored prepare store}
+Ahead {cacheAhead usedBytes}
AutoCachePlan {size next}
AutoCacheService 168 {.isOn .source wake networkDidChange refreshSoon refresh reset} +DB {favoriteOnlineSongs recentOnlineSongs}
DeviceEqualizers {key save clear}
GrowingFile {.failure range read missingPiece write fail}
ImportReport ImportTarget; ProfileImportResult
LibraryStore 279 {.data .isBusy loadStored reload importFiles delete toggle restore makeBackup reloadDownloads change reset queue cover record}
+Covers {fillCovers retryCovers}
+Duplicates DuplicateQuestion; {offer answer removeDuplicates}
+Folders {folder playlists createFolder renameFolder deleteFolder movePlaylist loadSmartPlaylists}
+Import 230 {importPlaylist importList importProfile importSongs cancelImport}
+Playlists {playlist createPlaylist renamePlaylist deletePlaylist editPlaylist add remove reorder name}
ListOrder {arrange} +LibraryStore {arrange}
LiveRadioPlayer 219 {.station .state play restore togglePlayPause resume pause stop handle}
LoudnessMeter {gain storedGain}
NowPlayingController 162 {.onCommand .onBroadcastCommand update endBroadcast clear}
OfflineDownloadManager 162 {.active .failed download networkDidChange cancel delete synchronize reset}
OfflineStorage 171 actor {file contains size files storedKeys key save remove clear} +DB {downloads saveDownload removeDownload synchronizeDownloads}
PlayableSource {.duration .fileURL} AudioSourceLoader {load}
PlaybackFocus {.trackID .isPlaying} PlayHistory {.revision didChange} ImportMeter {.progress} DownloadMeter {.shares set advance} +EnvironmentValues {.engine .libraryActions} +View {historyTask}
PlaybackMemory {place save savedAt queue} +PlaybackQueue {.memory}
PlaybackModels PlaybackState; PlaybackError; AudioPlatform; SourceInfo; OutputInfo; TrackPresentation
PlaybackPreferences PlaybackSpeed {rate} StreamQuality; {.autoplays .speed reset}
PlaybackQueue 215 ShuffleMode; RepeatMode; {start move select setShuffle apply remove removeOthers insertNext append show clear}
ScreenAwake {set}
SkipCoalescer {tap} +AudioEngineManager {.isSkipping skip waitForSkips}
SleepTimer {.mode .end set trackDidEnd}
SmartShuffle {order weight arrange primaryArtist}
SoundSettings EqualizerCurve; EqualizerPreset; EqualizerSettings; PlaybackEnhancements {crossfade}
SoundStore 171 {.equalizer .enhancements load stopSaving show resetDevices setEqualizerEnabled select setPreamp setBand resetCurve setNormalization setCrossfade setGapless} +Comparable {clamped}
StorageUsage {measure clear}
StreamDecoder 206 {.progress .failure open prime start halt}
Track OnlineReference; {cachedArtwork hasCachedArtwork loadArtwork}
TransitionTiming {fade levels isTimeToOpen end}
Voice LoadedTrack; {.position .duration schedule halt} ListeningSession

## Core/Database
BackupExporter {clear create name} BackupDocument
BackupImporter 192 +UTType {.soneBackup} ImportSummary; {isBackup load} +DB {merge}
LibraryCatalog LibraryAlbum; LibraryArtist; +DB {albums artists page releaseDate}
LibraryRepository 229 LibraryItem; PlaylistEntry; LibraryPlaylist; LibrarySnapshot; +DB {.loudnessKey snapshot toggleFavorite history record playStatistics loudness saveLoudness cacheLimit soundSettings saveSound readEQ storedDesign}
LocalLibraryScanner 174 CoverCache {image save clear} ScannedAudio; {url scan} +DB {fileIndex synchronize}
OnlineLibrary 179 +DB {.trackColumns track tracks store insert removeUnusedPreviews search resolvedPage replacementPage soundCloudPage saveResolved album lyrics save}
PlaylistCoverStore {has image save delete clear}
PlaylistDetails +DB {.notePrefix .noteLimit playlistNotes saveNote saveCover}
PlaylistDuplicates +DB {duplicates removeDuplicates}
PlaylistFolders PlaylistFolder; +DB {folders createFolder renameFolder deleteFolder movePlaylist}
PlaylistRepository 159 PlaylistImportResult; +DB {createPlaylist add renamePlaylist deletePlaylist remove reorder save timeOfLikes addFavorites}
SQLite 164 LibraryFailure; {script rows transaction version check migrate} actor LibraryDatabase {open sync reset}
SmartPlaylists SmartPlaylist; +DB {songs}

## Core/Diagnostics
DiagnosticLog {.count add flush clear report export text describe clean}
LogBuffer LogEntry; {append} +LogBuffer {encode}

## Core/Import
BulkImport ImportProgress; ImportStop; {run isOffline}
ExportifyZipReader 162 {lists}
LikedSongs {isName}
SongMatcher {best fits}
VKAndTextImporter 212 SongLine; {text songs song vk page}

## Core/Localization
AppLanguage
LocalizationManager {.language .locale title artist summary text sampleRate signedNumber decibels seconds speed channels}

## Core/Network
ArtistProfiles ArtistProfile; actor {profile}
CoverAddress {best candidates isLetterboxed}
CoverFinder CoverlessSong; {cover} +DB {songsWithoutCover saveCovers}
CoverImageCache {Size {covering} image cached decoded thumbnail save clear trim}
Deezer 198 DeezerArtist; DeezerRelease; DeezerSong; DeezerCatalog; {get rows artist artistID related catalog releases newestFirst songs playlist top radio song} +DeezerSong {.track}
ExportifyCSV {tracks}
FragmentedAudio 278 {defaults fragment index}
HTTP 156 OnlineFailure; {data exchange destination json bytes url} JSON; +Sequence {concurrentMap}
ImageMemory {cost image keep remove clear} ByteCache {value keep remove clear} HeldImage {image hold release}
LinkRepair RepairLimits {mayRepair maySkip didPlay} {isBroken candidates} actor LinkRepairer {repair}
Lyrics LRCLIB {lyrics} LyricLine; LyricsParser {lines activeLine} LyricsLoader {lyrics}
NetworkStatus {.isCellular .isUnmeteredWiFi setQualities onChange}
OnlineSearch {tracks search}
OnlineTrack OnlineSite
PlaylistImporter 215 ImportedPlaylist; ImportSource; PlaylistImportFailure; ImportedProfile; {isCSV isZip load profile playlist} Spotify {playlist}
PlaylistLink 165 {isLink resolve isSpotifyID}
RadioBrowserService RadioStation; {stations}
ReleaseDates actor {date}
RemoteAudio {bytes load renewed}
RemoteCovers {isAllowed stored load}
RequestLimiter 182 actor {Policy {standard} bulk attempts backoff run}
SongRanking SongPrint {matches} {rank candidates}
SongResolver {audio platform}
SongText 183 {fold words query split bareTitle} Credits {key primary split}
SoundCloud actor {search playlist get}
+Audio 185 {formats audio renew}
StationLogos {stored cached load}
Wikipedia Biography; {biography}
YouTube 207 actor {search published playlist single isID seconds post}
+Audio {audio renew}
+Mix {mix}

## Core/Recommendations
ArtistLink
AutoplayService {similar} +DB {recentSongs}
CatalogLoader ArtistPage; {artist tracks}
Dislikes Dislike; +DB {dislike removeDislike dislikes}
GenreMixes 178 GenreRecipe; +MixKind {.recipe} {load blend} +Deezer {genres songs} +DB {save}
MixProfile MixText {artistKey artistKeys key} HiddenMusic {covers} {allows} +DB {hiddenMusic mixProfile store save}
Mixes 204 MixKind; Mix; MixPicks {select} +MixPicks {load} MixCalendar; +DB {calendar mixes dueMixes mixRevision save}
RecommendationStore 238 {.mixes .releases isDisliked isFollowed loadStored refresh reset checkReleases dislike remove allow toggleSubscription markRead markAllRead}
Subscriptions 208 Subscription; FollowedRelease; WatchedArtist; +DB {subscriptions subscription subscribe unsubscribe credits librarySongs watchedArtists dueArtists save cleanReleases releaseFeed markRead markAllRead}

## Core/Sync
SyncAccount {load save device} SyncKeychain {save}
SyncClient {profile pull push failure}
SyncCycle {capture exchange confirm} +SyncJournal {stores confirm resume}
SyncJournal 261 {capture observe compare receive outgoing finish retryRejected clear}
+Link 278 {link}
SyncLocal 185 SyncResume; +RadioStation {syncValue} +SyncLocal.Resume {.maxTracks syncValue} +SyncResume {keys} SyncHash {hex}
SyncProtocol 218 SyncEntity; SyncItem; SyncValue {encode number optional} SyncJSON; SyncFailure; SyncServer; SyncBatch {split}
SyncService 270 {.account .status pause wake setActive pull networkDidChange changed finishChanges connect syncNow disconnect takeResume dismissResume}

## Core/Theme
AppDesignStyle ActiveDesign {.tokens} +EnvironmentValues {.appDesign .designGlow} DesignRoot; ControlShape {inset}
Appearance
AppearanceStore 237 WallpaperLook; {.chosenDesign .design choose show loadPhoto setPhoto setCrop reset resetAll}
ColorSampler {sample}
CoverTones ToneCurve {color}
DesignSurface 167 SurfaceFill; SurfaceEdge; PrintFrame; SheetBackdrop
DesignTokens {palette}
GlassSurface 168 SurfaceTone {rgb} GlassGroup; +View {withoutTopEdgeEffect glassSheet glassSurface glassPanel insetSurface}
LCH {turn}
Metrics {innerRadius playShift} Motion {release sheetRelease projected}
PlaceholderArtwork {clear image}
RGB {contrast mixed readable}
ThemeManager {.appearance .wallpaperAccent applyAppearance clearCover awaitCover updateCover accent onAccent}
UIImage+Downscale {downscaled squared}
Wallpaper 186 {presets suits picture plainColor scene} WallpaperScene {repainted}
WallpaperCrop {frame} WallpaperSmoothing
WallpaperPainter 210 actor {paint}
WallpaperPhotoStore WallpaperPhoto {Tone {apply} tone} {open save load delete}
WallpaperPixels 221 PixelPlane {soften} BrightnessLevels; ToneTable {middle} Dither {round}
WallpaperThumbnails {cached load clear}

## SharedUI
AppBackground PlayerBackdrop
AvatarView
CoverArt +Track {.coverKey}
CoverShelf CoverCard; CardGrid; CompactCard; +Track {picture}
CoverView CoverSkeleton
Crossfade
DesignPreview 156
DirectionalPan PanValue; +UIView {.usesSidewaysTouches .isScrolledToTop}
EdgeFade WallpaperFade; BarFade; +View {fadesAtTop fadesAtSides}
LensBar 205 LensPicker
LiveValue +View {reports}
MarqueeText
Memo
PinnedScaffold BarBackdrop
PlaylistCover +LibraryStore {art} ArtCover
PressableButtonStyle +ButtonStyle {.pressable .control pressable}
RoundGlassButton RoundShareButton
RowSwipe RowAction; +View {rowSwipe}
RowSwipeRule
ScaleTicks ScaleBar
ScreenEnvironment TabPresence; +EnvironmentValues {.tabPresence .isActiveTab} +UIApplication {endEditing} +View {tabEntrance clearsBars dismissesKeyboard}
ScreenScaffold 204 TabScaffold; ScreenStack; SectionView; SectionLink; RefreshButton; AccentButton
SearchField ListTools
SectionCard +EnvironmentValues {.isInCard} +View {sectionCard listCard}
SettingControls ValueSlider; HintedToggle; TransitionControls
StateViews EmptyStateView; LoadingRows
TabBar
Toast ToastCenter {.toast} ToastLayer
TopEdgeBlur TopEdgeTint; +View {floatingTopBar}
TrackMenu 173 TrackMenuExtras; DislikeButton; +RecommendationStore {hide}
TrackRow
WallpaperPreview WallpaperPhotoPreview
WallpaperScenes 173 WallpaperSceneView
WallpaperView CroppedPhoto
WindowSafeArea

## Features/CarMode
CarControls CarStyle; CarButton; CarTab; CarRow
CarLists CarList; CarListView; +RadioStore {.carStations loadForCar}
CarModeController {.isPresented .connected}
CarModeScreen 214 CarModeLayer
CarModeSettings

## Features/Home
HomeScreen
MixCard
ResumeOffer
StartGrid StartPinButton; PinBadge
StartPinStore StartPin; {.pins}

## Features/Library
AddTracksSheet
CatalogScreens ArtistsScreen; AlbumsScreen; CatalogRow; SongAges; +LibraryStore {.ages}
CategoryScreen
DuplicateAlert +View {duplicateQuestions}
FolderDialogs +View {folderDialogs}
LibraryLayoutStore LibraryCategory; {.entries}
LibraryScreen 277
LibraryShelves PinButton; PinnedSection; SmartShelf
PinStore Pin; {.pins}
PlaylistDialogs +View {playlistDialogs}
PlaylistEditSheet 176
PlaylistFolderScreen FolderActions; FolderRow
PlaylistHeader 198 DownloadButton; DownloadNote
PlaylistRow
PlaylistScreen 177
PlaylistsScreen
ReorderSheet
SelectionBar PlaylistPickerSheet
SmartPlaylistScreen +SmartPlaylist {.hintKey} +View {loadsSmartPlaylists}
SongRows 244 ArrangeKey; SongList; NothingFound
SongScreens FavoritesScreen; SongsScreen; DownloadedScreen; AlbumScreen
TrackSwipes +RowAction {playNext like}

## Features/Player
AboutArtistCard 237
ArtistScreen 182 ArtistCard; ArtistCardLink; ReleaseRow; +LocalizationManager {details day releaseDate}
DeviceEqualizerPanel
EngineStatusView +PlaybackError {.messageKey} +PlaybackState {.indicatorColor}
EqualizerScreen 260
LyricsCard 207 LyricsModel {.content .textID} +[LyricLine] {.joinedText .isSynced} LyricsClock
LyricsScreen 275
MiniPlayer 177
PlaybackControls 209 PlayPauseButton; SkipButton; LikeButton; ShuffleButton; RepeatButton; ModeIcon
PlayerHeader
PlayerLayer
PlayerScreen 215
PlayerSheet {.closure} SheetMotion; SheetPlace; BehindPlayer
QueueSheet 175
RoutePicker OutputPill
SeekBar +TimeInterval {.playbackText}
SleepTimerMenu SleepTimerNote
SleepTimerSheet
SpeedSheet
TrackTurn

## Features/Profile
ActivityChart 185 ActivityCurve
ChartParts ChartValue; ChartGrid; ChartScale; +View {chartTouch chartAccessibility}
FeedScreens ReleaseFeedScreen; FollowedReleaseRow; FollowedReleaseLink; DislikesScreen
HoursChart +LocalizationManager {hour}
ListeningStats 161 StatsPeriod
ListeningStatsService 163 {.period .stats} +DB {recentTracks listeningStats}
MixScreen
ProfileAvatar ProfileButton
ProfileDrawerView
ProfileEditSheet
RecentsScreen
ReleaseScreen
StatsScreen 215 +LocalizationManager {listeningTime}
UpdatesScreen +LocalizationManager {title}
UpdatesService AppEvent; {.releases .events} AppVersion
UserProfileStore {.name .avatar}
WhatsNewSheet 203 WhatsNew; WhatsNewPresentation; WhatsNewButton

## Features/QuickAdd
ImportStatus ImportOutcome; +LibraryStore {outcome} CancelImportButton; ImportText
QuickAddImport
QuickAddOption
QuickAddSheet
SongListImport 167

## Features/Radio
RadioMiniBar
RadioPlayerScreen
RadioScreen
RadioStore RadioSection; {.section .query}
StationViews 160 StationLogo; LiveBadge; RadioPlayButton; StationStar; RadioTile; +LiveRadioPlayer.State {.messageKey}

## Features/Search
Deezer+Explore {chartCountries genres trendingSongs trendingArtists trendingPlaylists songs}
ExploreModels ChartCountry; DeezerGenre; DeezerPlaylist; ExploreTopic; GenreTrends; PlayedPlaylist
ExploreService 151 {.countries .country} +DB {mostPlayedPlaylists}
LinkImportCard
SearchFilter FoundArtist; SearchIndex; SearchFilterChips
SearchHistory SearchHistoryList
SearchResults
SearchScreen TrackList
SearchStore {.query .library}

## Features/Search/Explore
ExploreOverview
ExploreParts PlaylistShelf; ExploreProblem; PlayableList
ExploreTopicScreen
GenreScreen
OnlinePlaylistScreen

## Features/Settings
AppearanceSection
AutoCacheSettings
BackupSection
DesignPicker
DiagnosticsSection
PhotoCropScreen 236 PhotoToCrop; CropWindow; CropPosition
PlaybackSettings
SettingsAccordion
SettingsScreen
SoundSection
StorageSection
SyncSection 211 SyncLinkQuestion
WallpaperPhotoBar
WallpaperPicker
