# Индекс кода

`scripts/gen_index.py`, не править. Файл (`+Часть` — часть типа выше), строки (от 150), типы {.свойства функции}; `private` скрыт, `…` — список сокращён.
`{` сразу — тип с именем файла, `+Тип` — расширение, `+DB` — `LibraryDatabase`, у объектов первые 2 свойства. Назначение — в `ARCHITECTURE.md`.
Тексты: `Core/Localization/L10nKey.swift` (673 ключей) и `Strings+RU/DE/EN.swift`.

## App
AppContainer 250 {show}
+Background {connectRepairs connectAutoCache}
+Launch {launch didBecomeActive}
+Radio {connectRadio connectCar showRadio}
+Reset {resetEverything}
+Resume {connectMemory rememberPlayback}
+Sync 153 {connectSync applyStoredDesign syncInBackground}
AppRouter AppTab; AppRoute; QuickAddPage; {.tab .isPlayerPresented select open openPlaylist reset …}
DataResetService {.isRunning run}
DrawerLayer DrawerPull {.progress .isMoving begin move release}
HeadphoneTransfer HeadphoneRoute {update} {.chosen .current accountChanged chooseCurrent forget setActive handle} +AppContainer {connectHeadphones}
MenuLayer
PlayerOrientation PlayerRotationPolicy; {application update}
RootView
RouteView
SoneApp
TabPager {.shift .neighbor begin catchPages drag end place} +AppTab {neighbor} TabPagePlace; StillBackground
TabPages

## Core/Audio
AudioEngineManager 268 {.state .currentTrack play restore togglePlayPause resume pause …}
+Autoplay {playRadio setAutoplay requestSimilar waitForSimilar stopAutoplay}
+Crossfade 195 {startMonitor advance disarm}
+Loading {loadCurrent load prime streamDidRunDry}
+NowPlaying {updateNowPlaying beginListening saveListening …}
+Playback 184 {start schedule suspend haltVoices didFinish endQueue show fail …}
+Queue {jump playNext enqueue moveInQueue removeFromQueue clearQueue …}
+Recovery {recover}
AudioGraph 235 PlaybackDeck {.volume .elapsed play halt} {.isRunning observeSignal rebuild start pause deck connect apply}
AudioImporter {copyIntoSandbox}
AudioSessionController BluetoothDevice; {.onEvent .outputInfo activate}
AudioStreamCache 242 actor {open file loadedFile keep storedKeys bestFile clear …}
+Ahead {cacheAhead usedBytes}
AutoCachePlan {size next}
AutoCacheService 168 {.isOn .source wake networkDidChange refreshSoon refresh reset} +DB {favoriteOnlineSongs recentOnlineSongs}
CrossfadeCurve {saved save}
DeviceEqualizers {key save clear}
GrowingFile {.failure range read missingPiece write fail}
ImportReport ImportTarget; ProfileImportResult; +PlaylistImportResult {adding}
LibraryStore 279 {.data .isBusy loadStored reload importFiles delete toggle …}
+Covers {fillCovers retryCovers}
+Duplicates DuplicateQuestion; {offer answer removeReviewed}
+Folders {folder playlists createFolder renameFolder deleteFolder …}
+Import 278 {importPlaylist importList importProfile importSelection …}
+Playlists {playlist createPlaylist renamePlaylist deletePlaylist …}
ListOrder {arrange} +LibraryStore {arrange}
LiveRadioPlayer 219 {.station .state play restore togglePlayPause resume pause stop handle}
LoudnessMeter {gain storedGain}
NowPlayingController 162 {.onCommand .onBroadcastCommand update endBroadcast clear}
OfflineDownloadManager 202 {.active .failed download networkDidChange cancel delete …}
OfflineQuota {fits isFull stored save} OfflineQuotaExceeded; OfflineClaims {check claim release}
OfflineStorage 208 actor {file contains size files storedKeys key save remove clear} +DB {downloads saveDownload removeDownload synchronizeDownloads}
PlayableSource {.duration .fileURL} AudioSourceLoader {load}
PlaybackFocus {.trackID .isPlaying} PlayHistory {.revision didChange} ImportMeter {.progress} DownloadMeter {.shares set advance} +EnvironmentValues {.engine .libraryActions} +View {historyTask}
PlaybackMemory {place save savedAt queue} +PlaybackQueue {.memory}
PlaybackModels PlaybackState; PlaybackError; AudioPlatform; SourceInfo; OutputInfo; …
PlaybackPreferences PlaybackSpeed {rate} StreamQuality; {.autoplays .speed reset}
PlaybackQueue 215 ShuffleMode; RepeatMode; {start move select setShuffle apply remove removeOthers …}
ScreenAwake {set}
SignalEnvelope {measure attach publish read}
SkipCoalescer {tap} +AudioEngineManager {.isSkipping skip waitForSkips}
SleepTimer {.mode .end set trackDidEnd}
SmartShuffle {order weight arrange primaryArtist}
SoundSettings EqualizerCurve {groups gain setGain} EqualizerPreset; EqualizerSettings; PlaybackEnhancements {crossfade}
SoundStore 184 {.equalizer .enhancements load stopSaving show resetDevices …} +Comparable {clamped}
StorageUsage {measure clear}
StreamDecoder 206 {.progress .failure open prime start halt}
Track OnlineReference; {cachedArtwork hasCachedArtwork loadArtwork}
TransitionTiming {fade levels isTimeToOpen end}
Voice LoadedTrack; {.position .duration schedule halt} ListeningSession

## Core/Database
BackupExporter {clear create name} BackupDocument
BackupImporter 192 +UTType {.soneBackup} ImportSummary; {isBackup load} +DB {merge}
LibraryCatalog LibraryAlbum; LibraryArtist; +DB {albums artists page releaseDate}
LibraryRepository 229 LibraryItem; PlaylistEntry; LibraryPlaylist; LibrarySnapshot; +DB {.loudnessKey snapshot toggleFavorite history record …}
LocalLibraryScanner 174 CoverCache {image save clear} ScannedAudio; {url scan} +DB {fileIndex synchronize}
OnlineLibrary 179 +DB {.trackColumns track tracks store insert removeUnusedPreviews …}
PlaylistCoverStore {has image save delete clear}
PlaylistDetails +DB {.notePrefix .noteLimit playlistNotes saveNote saveCover}
PlaylistDuplicates PlaylistMatch; +DB {duplicates playlistMatches removeReviewed}
PlaylistFolders PlaylistFolder; +DB {folders createFolder renameFolder deleteFolder movePlaylist}
PlaylistRepository 159 PlaylistImportResult; +DB {createPlaylist add renamePlaylist deletePlaylist remove reorder …}
SQLite 164 LibraryFailure; {script rows transaction version check migrate} actor LibraryDatabase {open sync reset}
SmartPlaylists SmartPlaylist; +DB {songs}

## Core/Diagnostics
DiagnosticLog {.count add flush clear report export text describe clean}
LogBuffer LogEntry; {append} +LogBuffer {encode}

## Core/Import
BulkImport ImportProgress; ImportStop; {run isOffline}
ExportifyZipReader 162 {lists}
LikedSongs {isName}
MusicTransfer {selecting spotify load apple} actor TransferMatches {find}
SongMatcher {best fits}
VKAndTextImporter 212 SongLine; {text songs song vk page}

## Core/Localization
AppLanguage
LocalizationManager {.language .locale title artist summary text sampleRate …}

## Core/Network
ArtistProfiles ArtistProfile; actor {profile}
CoverAddress {best candidates isLetterboxed}
CoverFinder CoverlessSong; {cover} +DB {songsWithoutCover saveCovers}
CoverImageCache {Size {covering} image cached decoded thumbnail save clear trim}
Deezer 203 DeezerArtist; DeezerRelease; DeezerSong; DeezerCatalog; {get rows artist artistID related catalog releases newestFirst …} +DeezerSong {.track}
ExportifyCSV {tracks}
FragmentedAudio 278 {defaults fragment index}
HTTP 156 OnlineFailure; {data exchange destination json bytes url} JSON; +Sequence {concurrentMap}
ImageMemory {cost image keep remove clear} ByteCache {value keep remove clear} HeldImage {image hold release}
LinkRepair RepairLimits {mayRepair maySkip didPlay} {isBroken candidates} actor LinkRepairer {repair}
Lyrics 155 LRCLIB {lyrics} LyricLine; LyricsParser {lines activeLine} LyricsLoader {lines lyrics}
NetworkStatus {.isCellular .isUnmeteredWiFi setQualities onChange}
OnlineSearch {tracks search}
OnlineTrack OnlineSite
PlaylistImporter 215 ImportedPlaylist; ImportSource; PlaylistImportFailure; ImportedProfile; {isCSV isZip load profile read playlist} Spotify {playlist}
PlaylistLink 174 {isLink resolve isSpotifyID isSpotifyProfile}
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
Wikipedia 172 Biography; {biography parseIntroduction}
YouTube 207 actor {search published playlist single isID seconds post}
+Audio {audio renew}
+Mix {mix}

## Core/Recommendations
ArtistLink
AutoplayService {similar} +DB {recentSongs}
CatalogLoader ArtistPage; {playlists artist tracks}
Dislikes Dislike; +DB {dislike removeDislike removeDislikes dislikes}
GenreMixes 178 GenreRecipe; +MixKind {.recipe} {load blend} +Deezer {genres songs} +DB {save}
MixProfile 150 MixText {artistKey artistKeys key} HiddenMusic {covers} {allows} +DB {hiddenMusic mixProfile store save}
Mixes 215 MixKind {number} Mix; MixPicks {select} +MixPicks {load} MixCalendar; +DB {calendar mixes dueMixes mixRevision save}
PlaylistSuggestions 170 {load} +DB {playlistTaste finishPlaylistSuggestions}
RadioService 218 {trackRadio artistRadio} +DB {finishRadio songKeys}
RecommendationStore 256 {.mixes .releases isDisliked isFollowed loadStored refresh reset …}
+Suggestions {reloadDislikes undoDislikes loadSuggestions dropSuggested}
Subscriptions 208 Subscription; FollowedRelease; WatchedArtist; +DB {subscriptions subscription subscribe unsubscribe credits …}

## Core/Sync
ConnectTransfer 174 ConnectTrack {valid key} +DB {connectQueue} {automatic take send confirm}
SyncAccount {load save device} SyncKeychain {save}
SyncClient 235 {profile pull push failure} +SyncClient {canRetryRoster receivers control}
SyncCycle {capture exchange confirm} +SyncJournal {stores confirm resume}
SyncJournal 261 {capture observe compare receive outgoing finish retryRejected clear}
+Link 278 {link}
SyncLocal 197 SyncResume; +RadioStation {syncValue} +SyncLocal.Resume {.maxTracks syncValue} +SyncResume {playbackQueue keys} SyncHash {hex}
SyncProtocol 218 SyncEntity; SyncItem; SyncValue {encode number optional} SyncJSON; SyncFailure; SyncServer; SyncBatch {split}
SyncService 275 {.account .status pause wake setActive pull networkDidChange …}

## Core/Theme
AppDesignStyle 183 ActiveDesign {.tokens} +EnvironmentValues {.appDesign .designGlow} DesignRoot; ControlShape {inset}
Appearance
AppearanceStore 264 WallpaperLook; {.chosenDesign .design choose followBlockClock show loadPhoto …}
ColorSampler {sample}
CoverTones ToneCurve {color}
DesignSurface 200 SurfaceFill; AeroChrome; SurfaceEdge; PrintFrame; SheetBackdrop
DesignTokens 179 {palette}
GlassSurface 177 SurfaceTone {rgb} GlassGroup; +View {glassSheet glassSurface glassPanel insetSurface}
LCH {turn}
Metrics {innerRadius playShift} Motion {release sheetRelease projected}
PlaceholderArtwork {clear image}
RGB {contrast mixed readable}
ThemeManager {.appearance .wallpaperAccent applyAppearance clearCover …}
UIImage+Downscale {downscaled squared}
Wallpaper 279 {presets suits resolvedBlock picture plainColor scene} WallpaperScene {repainted}
WallpaperCrop {frame} WallpaperSmoothing
WallpaperPainter 210 actor {paint}
WallpaperPhotoStore WallpaperPhoto {Tone {apply} tone} {open save load delete}
WallpaperPixels 221 PixelPlane {soften} BrightnessLevels; ToneTable {middle} Dither {round}
WallpaperThumbnails {cached load clear}

## SharedUI
AppBackground PlayerBackdrop; MilkCoverGradient
AvatarView
BlockPanel +EnvironmentValues {.blockNightPalette} BlockBevel; BlockCube
BlockTap actor; BlockClickSetting
BlockTitle
BlockWeather
CoverArt +Track {.coverKey}
CoverShelf 169 CoverCard; CardGrid; CompactCard; +Track {picture}
CoverView CoverSkeleton
Crossfade
DesignPreview 168
DirectionalPan PanValue; +UIView {.usesSidewaysTouches .isScrolledToTop}
EdgeFade WallpaperFade; BarFade; +View {fadesAtSides}
LensBar 227 LensPicker
LiveValue +View {reports}
MarqueeText
Memo
PaperCard +EnvironmentValues {.paperIndex} PaperForEach; Paper; +View {paperCard sectionLabel}
PinnedScaffold BarBackdrop
PlaylistCover +LibraryStore {art} ArtCover
PressableButtonStyle +ButtonStyle {.pressable .control pressable}
RecommendationActions +RecommendationStore {hide startTrackRadio startArtistRadio}
RoundGlassButton RoundShareButton
RowSwipe RowAction; +View {rowSwipe}
RowSwipeRule
ScaleTicks ScaleBar
ScreenEnvironment TabPresence; +EnvironmentValues {.visualsPaused .tabPresence} +UIApplication {endEditing} +View {tabEntrance clearsBars dismissesKeyboard}
ScreenScaffold 252 TabScaffold; ScreenStack; SectionView; SectionLink; RefreshButton; AccentButton
SearchField ListTools
SectionCard +EnvironmentValues {.isInCard} +View {listCard}
SettingControls ValueSlider; HintedToggle; TransitionControls
StateViews EmptyStateView; LoadingRows
TabBar
Toast ToastCenter {.toast} ToastLayer
TopEdgeBlur 184 TopEdgeTint; +View {navigationTopEdge floatingTopBar}
TrackMenu 176 TrackMenuExtras; DislikeButton
TrackRow
WallpaperPreview WallpaperPhotoPreview
WallpaperScenes 173 WallpaperSceneView
WallpaperView 202 WallpaperMotion; CroppedPhoto
WindowSafeArea

## Features/CarMode
CarControls CarStyle; CarButton; CarTab; CarRow
CarLists CarList; CarListView; +RadioStore {.carStations loadForCar}
CarModeController {.isPresented .connected}
CarModeScreen 258 CarModeLayer
CarModeSettings

## Features/Home
AeroMixFace AeroMixFolder
BlockFlow HomeFlow
HomeLayout HomeLayoutEditor; HomePull
HomeResume HomeResumeItem; HomeResumePlay; HomeResumeLog
HomeResumeQueries +DB {recentlyPlayedPlaylists}
HomeResumeShelf +View {recordsHomeResume}
HomeResumeStore {.items}
HomeScreen 273 HomeRefresh
MixCard
MixLook
MixMotif MixFinish
MixPrint
StartGrid StartPinButton; PinBadge
StartPinStore StartPin; {.pins}

## Features/Library
AddTracksSheet
CatalogScreens ArtistsScreen; AlbumsScreen; CatalogRow; SongAges; +LibraryStore {.ages}
CategoryScreen
DuplicateAlert +View {duplicateQuestions}
DuplicateReview
FolderDialogs +View {folderDialogs}
LibraryLayoutStore LibraryCategory; {.entries}
LibraryScreen 280
LibraryShelves 207 PinButton; PinnedSection; SmartShelf; BlockCategories
PinStore Pin; {.pins}
PlaylistDialogs +View {playlistDialogs}
PlaylistEditSheet 176
PlaylistFolderScreen FolderActions; FolderRow
PlaylistHeader 229 ListPlaybackActions; DownloadButton; DownloadNote
PlaylistRow
PlaylistScreen 228
PlaylistSuggestionsSection 245
PlaylistsScreen
ReorderSheet
SelectionBar PlaylistPickerSheet
SmartPlaylistScreen +SmartPlaylist {.hintKey} +View {loadsSmartPlaylists}
SongCollectionScreen 179
SongRows 178 ArrangeKey; NothingFound
SongScreens FavoritesScreen; SongsScreen; DownloadedScreen; AlbumScreen
SongSelection SongChoice; SongSelectionBar
TrackSwipes +RowAction {playNext like}

## Features/Player
AboutArtistCard 237
ArtistDetails ArtistDisclosure; ArtistBiography; ArtistPlaylists
ArtistListening ArtistPlay; +DB {artistListening} ArtistListeningSection
ArtistPortrait 161
ArtistReleases ArtistReleaseKind; ArtistReleaseGroup; ArtistReleaseSection; ReleaseRow; +LocalizationManager {details day releaseDate}
ArtistScreen 246 ArtistCard; ArtistCardLink
ArtistScroll {.distance} ArtistParallax; ArtistStretch
BlockJukebox 245 BlockSprite; BlockHeart; BlockSlot; BlockMeter; BlockInventory
DeviceEqualizerPanel
EngineStatusView +PlaybackError {.messageKey} +PlaybackState {.indicatorColor}
EqualizerScreen 277 SoundChoice; SoundRail
InteractiveCover 257 CoverSwipe
LocalSoundProfiles
LyricsCard 213 LyricsModel {.content .textID} +[LyricLine] {.joinedText .isSynced} LyricsClock
LyricsScreen 280
MiniPlayer 252
PlaybackControls 220 PlayPauseButton; SkipButton; LikeButton; ShuffleButton; RepeatButton; ModeIcon
PlayerArtwork 255 PlayerTransport
PlayerFocus
PlayerHeader 182 +EnvironmentValues {.closePlayer} PlayerFrame; PlayerScrollEdge; PlayerSpacing
PlayerLayer
PlayerMeters 258 SilkArc; SilkPortraitVinyl; SilkMeter; NeonMeter; LEDClock; StudioMeter
PlayerScreen 275
PlayerSheet {.closure} SheetMotion; MovingPlayer; SheetPlace; BehindPlayer
QueueSheet 176
ResumeOffer
RoutePicker OutputPill
SeekBar 251 SeekHandle; +TimeInterval {.playbackText}
SilkPlayer 187 SilkLandscape; isSilkVolume
SleepTimerMenu SleepTimerNote
SleepTimerSheet
SpeedSheet
TrackTurn 154 TrackHandover

## Features/Profile
ActivityChart 185 ActivityCurve
ChartParts ChartValue; ChartGrid; ChartScale; +View {chartTouch chartAccessibility}
FeedScreens ReleaseFeedScreen; FollowedReleaseRow; FollowedReleaseLink; DislikesScreen
HoursChart +LocalizationManager {hour}
ListeningStats 161 StatsPeriod
ListeningStatsService 163 {.period .stats} +DB {recentTracks listeningStats}
MixScreen +MixKind {displayName}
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
QuickAddImport 251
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
ChartArchive actor ChartHistory
Deezer+Explore {chartCountries genres trendingSongs trendingArtists …}
ExploreModels ChartCountry; DeezerGenre; DeezerPlaylist; ExploreTopic; GenreTrends; …
ExploreService 193 {.countries .country} +DB {mostPlayedPlaylists}
LinkImportCard
SearchFilter FoundArtist; SearchIndex; SearchFilterChips
SearchHistory SearchHistoryList
SearchResults
SearchScreen TrackList
SearchStore {.query .library}

## Features/Search/Explore
ExploreOverview
ExploreParts PlaylistShelf; ExploreProblem; PlayableList
ExploreTopicScreen ChartFilters; ChartCountryMenu
GenreScreen
OnlinePlaylistScreen

## Features/Settings
AppearanceSection
AutoCacheSettings
BackupSection
ConnectQueue
ConnectSheet 243
CrossfadeCurvePicker
DesignPicker 224 GalleryBounds
DesignSample 238
DiagnosticsSection
OfflineQuotaRow
PhotoCropScreen 236 PhotoToCrop; CropWindow; CropPosition
PlaybackSettings
SettingsAccordion
SettingsScreen
SoundSection
StorageSection
SyncSection 256 SyncLinkQuestion
WallpaperPhotoBar
WallpaperPicker 198
