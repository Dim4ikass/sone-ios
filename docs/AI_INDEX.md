# Индекс кода

gen_index.py: File(+Part) ≥150 lines, ~ folder, {.props methods}.
{ = file type, +Type extension. First 2 props, no private, * more.
DB LibraryDatabase, Env EnvironmentValues, L10n LocalizationManager, Lib LibraryStore, V View.
ARCHITECTURE.md · Core/Localization/L10nKey.swift (735) · Strings+RU/DE/EN.swift

## App
~Container 259{show}
+Background{connectRepairs connectAutoCache*}
+Feedback{.playingApp connectFeedback*}+RecommendationStore{hiddenSong}
+Launch{launch didBecomeActive}
+Radio{connectRadio connectCar showRadio}
+Reset{resetEverything}
+Resume{endPlaybackForTermination*}
+Sync 153{connectSync applyStoredDesign*}
~Router ~Tab;~Route;QuickAddPage;{.tab.isPlayerPresented select*}
DataResetService{.isRunning run}
DrawerLayer DrawerPull{.progress.isMoving begin move release}
HeadphoneTransfer HeadphoneRoute{update}{.chosen.current accountChanged*}+~Container{connectHeadphones}
ImportActivity ImportDisplay{show finish notify}AudioFileImport{copy}
ImportExecution 245{register loadLibrary setForeground}
InterfaceChoice{.showsStudioPhoto.mode select}
MenuLayer
PlayerOrientation PlayerRotationPolicy;{applicationWillTerminate*}
RootView 184
RouteView
SoneApp
TabPager{.shift.neighbor begin cancelSwipe*}+~Tab{neighbor}TabPagePlace;StillBackground
TabPages

## Core/Audio
~EngineManager 256{.state.currentTrack play restore*}
+Autoplay{playRadio setAutoplay*}
+Crossfade 207{startMonitor advance disarm}
+Loading{loadCurrent load prime*}
+NowPlaying 158{updateNowPlaying beginListening*}
+Playback 208{start schedule suspend haltVoices*}
+Queue{jump playNext enqueue moveInQueue*}
+Recovery{recover}
~Graph 249 PlaybackDeck{.volume.elapsed play pause halt}{.isRunning observeSignal stop*}
~Importer{copyIntoSandbox}
~SessionController 152 BluetoothDevice;{.onEvent.outputInfo activate*}
~StreamCache 250 actor{open file loadedFile keep*}
+Ahead{cacheAhead usedBytes}
AutoCachePlan{size next}
AutoCacheService 183{.saveFavorites.isOn wake*}+DB{favoriteOnlineSongs*}
CrossfadeCurve{saved save}
DeviceEqualizers{key save clear}
GrowingFile{.size.failure*}
ImportReport ImportTarget;ProfileImportResult;+PlaylistImportResult{adding}
LibraryStore 278{.data.isBusy loadStored reload*}
+Covers{fillCovers retryCovers}
+Duplicates DuplicateQuestion;{offer answer removeReviewed}
+Folders{folder playlists createFolder*}
+Import 234{importPlaylist importList*}
+Playlists{playlist createPlaylist*}
ListOrder PlaylistOrders{reset}{arrange}+Lib{arrange}
LiveRadioPlayer 219{.station.state play restore*}
LoudnessMeter{gain storedGain}
NowPlayingController 204{.onCommand.onFeedback update*}
OfflineDownloadManager 247{.active.downloadBytesReceived*}
OfflineQuota{fits isFull stored save}OfflineQuotaExceeded;OfflineClaims{check claim release}
OfflineStorage 237 actor{.isBusy file contains size files*}+DB{downloads saveDownload*}
PlayableSource{.duration.fileURL}~SourceLoader{load}
PlaybackFocus{.trackID.isPlaying}PlayHistory{.revision didChange}ImportMeter{.progress}DownloadMeter{.shares set advance}+Env{.engine.libraryActions}+V{historyTask}
PlaybackMemory{place save savedAt queue}+PlaybackQueue{.memory}
PlaybackModels PlaybackState{seekTarget}PlaybackError;~Platform;SourceInfo;OutputInfo;TrackPresentation;*
PlaybackPreferences PlaybackSpeed{rate}StreamQuality;{.autoplays.speed reset}
PlaybackQueue 218 ShuffleMode;RepeatMode;{start move select setShuffle apply*}
ScreenAwake{set}
SignalEnvelope{measure attach publish read}
SkipCoalescer{tap}+~EngineManager{.isSkipping skip waitForSkips}
SleepTimer{.mode.end set trackDidEnd}
SmartShuffle{order weight arrange primaryArtist}
SoundSettings EqualizerCurve{groups gain setGain}EqualizerPreset;EqualizerSettings;PlaybackEnhancements{crossfade}
SoundStore 184{.equalizer.enhancements load*}+Comparable{clamped}
StorageUsage{measure clear}
StreamDecoder 211{.progress.failure open prime*}
Track OnlineReference;{cachedArtwork hasCachedArtwork*}
TransitionTiming{fade levels isTimeToOpen end}
Voice LoadedTrack;{.position.duration schedule halt}ListeningSession

## Core/Database
AlbumLikes +DB{transferAlbumLikes likedAlbums setLike}
BackupExporter{clear create name}BackupDocument
BackupImporter 193 +UTType{.soneBackup}ImportSummary;{isBackup load}+DB{merge}
ImportLookup +SongLine{.importKey}+DB{importLookup rememberMisses}
ImportRepository 207 +DB{enqueueImport retryImport*}
ImportWriter 152 +DB{writeImport}
LibraryCatalog LibraryAlbum{localID liked}LibraryArtist{followed}+DB{likedAlbums followedArtists albums*}
LibraryRepository 230 LibraryItem;PlaylistEntry;LibraryPlaylist;LibrarySnapshot;+DB{.loudnessKey snapshot*}
LocalLibraryScanner 174 CoverCache{image save clear}ScannedAudio;{url scan}+DB{fileIndex synchronize}
OnlineLibrary 179 +DB{.trackColumns track tracks store*}
PlaylistCoverStore{has image save delete clear}
PlaylistDetails +DB{.notePrefix.noteLimit*}
PlaylistDuplicates PlaylistMatch;+DB{duplicates playlistMatches*}
PlaylistFolders PlaylistFolder;+DB{folders createFolder renameFolder*}
PlaylistRepository 159 PlaylistImportResult;+DB{createPlaylist add renamePlaylist*}
SQLite 170 LibraryFailure;{script rows forEachRow transaction*}actor LibraryDatabase{open sync reset}
SmartPlaylists SmartPlaylist;+DB{songs}

## Core/Diagnostics
DiagnosticLog{.count add flush clear report*}
LogBuffer LogEntry;{append}+LogBuffer{encode}

## Core/Import
AppleMusicXML{read parser}
BulkImport ~Progress;~Stop;{run isOffline}
ExportifyZipReader 162{lists}
~Job ~Phase;~Entry;~Packet;~Destination;~Answer;~Keys{json read store}
~Pipeline +BulkImport{process}
LikedSongs{isName}
MusicTransfer{selecting spotify load apple}AppleCollection{addTrack addList transfer}
SongMatcher{best fits}
VKAndTextImporter 210 SongLine;{text songs song vk page}

## Core/Localization
AppLanguage
~Manager 161 +ImportPhase{.importLabel}{.language.locale title artist*}

## Core/Network
ArtistProfiles ArtistProfile;actor{profile}
CoverAddress{alternate best candidates*}
CoverFinder CoverlessSong;{cover}+DB{songsWithoutCover saveCovers}
CoverImageCache 161{Size{covering}image cached*}
Deezer 212 DeezerArtist;DeezerRelease;DeezerSong;DeezerCatalog;{get rows artist artistID related*}+DeezerSong{.track}
ExportifyCSV{tracks}
FragmentedAudio 278{defaults fragment index}
HTTP 174 OnlineFailure;{data exchange destination json*}JSON;+Sequence{concurrentMap}
ImageMemory{cost image keep remove clear}ByteCache{value keep remove clear}HeldImage{image hold release}
LinkRepair RepairLimits{mayRepair maySkip didPlay}{isBroken candidates}actor LinkRepairer{repair}
Lyrics 155 LRCLIB{lyrics}LyricLine;LyricsParser{lines activeLine}LyricsLoader{lines lyrics}
~Status{.isCellular.isOnline setQualities onChange}
OnlineSearch{tracks search}
OnlineTrack OnlineSite
PlaylistImporter 224 ImportedPlaylist;ImportSource;PlaylistImportFailure;ImportedProfile;{isCSV isZip load profile read*}Spotify{playlist}
PlaylistLink 174{isLink resolve isSpotifyID*}
RadioBrowserService RadioStation;{stations}
ReleaseDates actor{date}
RemoteAudio{bytes load renewed}
RemoteCovers{isAllowed stored loadAfterDiskMiss}
RequestLimiter 245 actor{Policy{standard}bulk retryAfter*}
SongRanking SongPrint{matches}{rank candidates}
SongResolver{audio platform}
SongText 183{fold words query split bareTitle}Credits{key primary split}
SoundCloud actor{search playlist get}
+Audio 185{formats audio renew}
StationLogos{stored cached load}
Wikipedia 172 Biography;{biography parseIntroduction}
YouTube 224 actor{search published playlist single*}
+Audio 155{audio renew}
+Mix{mix}

## Core/Recommendations
ArtistLink
AutoplayService{similar}+DB{recentSongs}
CatalogLoader ArtistPage;{playlists artist tracks}
Dislikes Dislike;+DB{dislike removeDislike*}
GenreMixes 178 GenreRecipe;+MixKind{.recipe}{load blend}+Deezer{genres songs}+DB{save}
MixProfile 150 MixText{artistKey artistKeys key}HiddenMusic{covers}{allows}+DB{hiddenMusic mixProfile store save}
Mixes 215 MixKind{number}Mix;MixPicks{select}+MixPicks{load}MixCalendar;+DB{calendar mixes dueMixes*}
PlaylistSuggestions 170{load}+DB{playlistTaste*}
RadioService 218{trackRadio artistRadio}+DB{finishRadio songKeys}
RecommendationStore 256{.mixes.releases isDisliked*}
+Suggestions{reloadDislikes undoDislikes*}
Subscriptions 208 Subscription;FollowedRelease;WatchedArtist;+DB{subscriptions subscription*}

## Core/Sync
ConnectTransfer 174 ConnectTrack{valid key}+DB{connectQueue}{automatic take send confirm}
~Account{load save device}~Keychain{save}
~Client 235{profile pull push failure}+~Client{canRetryRoster receivers control}
~Cycle{capture exchange confirm}+~Journal{stores confirm resume}
~Journal 261{capture observe compare receive*}
+Link 278{link}
~Local 197 ~Resume;+RadioStation{syncValue}+~Local.Resume{.maxTracks syncValue}+~Resume{playbackQueue keys}~Hash{hex}
~Protocol 218 ~Entity;~Item;~Value{encode number optional}~JSON;~Failure;~Server;~Batch{split}
~Service 275{.account.status pause wake*}

## Core/Theme
AppDesignStyle 171 ActiveDesign{.tokens}+Env{.appDesign.designGlow}DesignRoot;ControlShape{inset}
Appearance
AppearanceStore 279{.chosenDesign.design preheat*}
ColorSampler{sample}
CoverTones ToneCurve{color}
DesignSurface 213 SurfaceFill;AeroChrome;SurfaceEdge;PrintFrame;SheetBackdrop
DesignSwitch{run}
DesignTokens 179{palette}
GlassSurface 205 SurfaceTone{rgb}GlassGroup;+V{glassSheet glassSurface glassPanel*}
LCH{turn}
Metrics{innerRadius playShift}Motion{overlay overlayRelease release*}
PlaceholderArtwork{clear image}
RGB{contrast mixed readable}
~Manager{.appearance.wallpaperAccent*}
UIImage+Downscale{downscaled squared}
Wallpaper 173{presets suits resolvedBlock*}WallpaperScene{repainted}
WallpaperCrop{frame}WallpaperSmoothing
WallpaperLoops +Wallpaper{.loopAsset.loopAccent}
WallpaperPainter 247 WallpaperLook;actor{prepare paint}
WallpaperPhotoStore WallpaperPhoto{Tone{apply}tone}{open save load delete}
WallpaperPixels 223 PixelPlane{soften}BrightnessLevels;ToneTable{middle}wallpaperByte
WallpaperThumbnails{cached load clear}

## SharedUI
AppBackground PlayerBackdrop;MilkCoverGradient
AvatarView
BlockPanel +Env{.blockNightPalette}BlockBevel;BlockCube
BlockTap actor;BlockClickSetting
BlockTitle
BlockWeather
CoverArt +Track{.coverKey}
CoverShelf 169 CoverCard;CardGrid;CompactCard;+Track{picture}
CoverView 213 CoverSkeleton;ArtworkFocus
Crossfade
DesignPreview 168
DirectionalPan PanValue;+UIView{.usesSidewaysTouches*}
EdgeFade +V{fadesAtSides}
FeedMomentum
LensBar 228 LensPicker
LiveValue +V{reports}
MarqueeText
Memo
PaperCard +Env{.paperIndex}PaperForEach;Paper;+V{paperCard sectionLabel}
PinnedScaffold BarBackdrop
PlaylistCover +Lib{art}ArtCover
PressableButtonStyle +ButtonStyle{.pressable.control pressable}
RecommendationActions +RecommendationStore{hide startTrackRadio*}
RoundGlassButton RoundShareButton
RowSwipe RowAction;+V{rowSwipe}
RowSwipeRule
ScaleTicks ScaleBar
ScreenEnvironment TabPresence;+Env{.visualsPaused.tabPresence}+UIApplication{endEditing}+V{tabEntrance clearsBars*}
ScreenScaffold 256 TabScaffold;ScreenStack;SectionView;SectionLink;RefreshButton;AccentButton
ScrollHeader +V{navigationUnderlay*}
SearchField ListTools
SectionCard +Env{.isInCard}+V{listCard}
SettingControls ValueSlider;HintedToggle;TransitionControls
StateViews EmptyStateView;LoadingRows
TabBar
Toast ToastCenter{.toast}ToastLayer
TrackMenu 179 TrackMenuExtras;DislikeButton
TrackRow
WallpaperPreview WallpaperPhotoPreview
WallpaperScenes WallpaperSceneView
WallpaperVideo 152 +Wallpaper{loopVeil}WallpaperAnimation
WallpaperView WallpaperMotion;CroppedPhoto
WindowSafeArea

## Features/CarMode
CarControls CarStyle;CarButton;CarTab;CarRow
CarLists CarList;CarListView;+RadioStore{.carStations loadForCar}
~Controller{.isPresented.connected}
~Screen 252 ~Layer
~Settings

## Features/Home
AeroMixFace AeroMixFolder
BlockFlow ~Flow
~Layout ~LayoutEditor;~Pull
~Resume ~ResumeItem;~ResumePlay;~ResumeLog
~ResumeQueries +DB{recentlyPlayedPlaylists}
~ResumeShelf +V{recordsHomeResume}
~ResumeStore{.items}
~Screen 274 ~Refresh
MixCard ~Art
MixLook
MixMotif MixFinish
MixPrint
StartGrid 159 StartPinButton;PinBadge
StartPinStore StartPin;{.pins}

## Features/Library
AddTracksSheet
AlbumHeart +~Album{.route}+~Store{picture portrait toggleAlbum}
CatalogScreens 156 ArtistsScreen;AlbumsScreen;CatalogRow;SongAges;+~Store{.ages}
CategoryScreen
DuplicateAlert +V{duplicateQuestions}
DuplicateReview
FolderDialogs +V{folderDialogs}
~LayoutStore ~Category;{.entries}
~Screen 259
~Shelves 216 PinButton;PinnedSection;SmartShelf;BlockCategories
PinStore Pin;{.pins}
PlaylistDialogs +V{playlistDialogs}
PlaylistEditSheet 177
PlaylistFolderScreen FolderActions;FolderRow
PlaylistHeader 249 ListPlaybackActions;DownloadButton;DownloadNote
PlaylistRow
PlaylistScreen 228
PlaylistSuggestionsSection 245
PlaylistsScreen
ReorderSheet
SelectionBar PlaylistPickerSheet
SmartPlaylistScreen +SmartPlaylist{.hintKey}+V{loadsSmartPlaylists}
SongCollectionScreen 178
SongRows 178 ArrangeKey;NothingFound
SongScreens FavoritesScreen;SongsScreen;DownloadedScreen;AlbumScreen
SongSelection SongChoice;SongSelectionBar
TrackSwipes +RowAction{playNext like}

## Features/Player
AboutArtistCard 237
ArtistDetails ArtistDisclosure;ArtistBiography;ArtistPlaylists
ArtistListening ArtistPlay;+DB{artistListening}ArtistListeningSection
ArtistPortrait 162
ArtistReleases ArtistReleaseKind;ArtistReleaseGroup;ArtistReleaseSection;ReleaseRow;+L10n{details day releaseDate}
ArtistScreen 237 ArtistCard;ArtistCardLink
ArtistScroll{.distance}ArtistParallax;ArtistStretch
BlockJukebox 244 BlockSprite;BlockHeart;BlockSlot;BlockMeter;BlockInventory
DeviceEqualizerPanel
EngineStatusView +PlaybackError{.messageKey}+PlaybackState{.indicatorColor}
EqualizerScreen 279 SoundChoice;SoundRail
InteractiveCover 257 CoverSwipe
LocalSoundProfiles
LyricsCard 213 LyricsModel{.content.textID}+[LyricLine]{.joinedText.isSynced}LyricsClock
LyricsScreen 264
MiniPlayer 235 MiniLift
PlaybackControls 220 PlayPauseButton;SkipButton;LikeButton;ShuffleButton;RepeatButton;ModeIcon
~Artwork 254 ~Transport
~Focus
~Header 192 +Env{.closePlayer}~Title;~Frame;~ScrollEdge;~Spacing
~Layer 152 ~Lift{.mounted.settled}
~Meters 260 SilkArc;SilkPortraitVinyl;SilkMeter;NeonMeter;LEDClock;StudioMeter
~Screen 276
~Sheet{.closure}SheetMotion;MovingPlayer;SheetPlace;BehindPlayer
QueueSheet 169
ResumeOffer
RoutePicker OutputPill
SeekBar 203 +TimeInterval{.playbackText}
SeekGesture SeekDrag;SeekHandle
SilkPlayer SilkLandscape
SleepTimerMenu SleepTimerNote
SleepTimerSheet
SpeedSheet SpeedControls
TrackTurn 154 TrackHandover

## Features/Profile
ActivityChart 185 ActivityCurve
ChartParts ChartValue;ChartGrid;ChartScale;+V{chartTouch chartAccessibility}
FeedScreens ReleaseFeedScreen;FollowedReleaseRow;FollowedReleaseLink;DislikesScreen
HoursChart +L10n{hour}
ListeningStats 161 StatsPeriod
ListeningStatsService 163{.period.stats}+DB{recentTracks listeningStats}
MixScreen +MixKind{displayName}
~Avatar ~Badge;~Button
~DrawerView
~EditSheet
RecentsScreen
ReleaseScreen
StatsScreen 215 +L10n{listeningTime}
UpdatesScreen +L10n{title}
UpdatesService AppEvent;{.releases.events}AppVersion
UserProfileStore{.name.avatar}
WhatsNewSheet 209 WhatsNew;WhatsNewRow;WhatsNewPresentation;WhatsNewButton

## Features/QuickAdd
ImportStatus 248 ImportOutcome;+Lib{outcome}CancelImportButton;ImportText
~Import 266 ImportFilesLabel
~Option
~Sheet
SongListImport 182

## Features/Radio
~MiniBar
~PlayerScreen
~Screen
~Store ~Section;{.section.query}
StationViews 160 StationLogo;LiveBadge;~PlayButton;StationStar;~Tile;+LiveRadioPlayer.State{.messageKey}

## Features/Search
ChartArchive actor ChartHistory
Deezer+Explore{chartCountries genres*}
ExploreModels ChartCountry;DeezerGenre;DeezerPlaylist;ExploreTopic;GenreTrends;*
ExploreService 193{.countries.country}+DB{mostPlayedPlaylists}
LinkImportCard
~Filter FoundArtist;~Index;~FilterChips
~History ~HistoryList
~Results
~Screen TrackList
~Store{.query.library}

## Features/Search/Explore
~Overview
~Parts PlaylistShelf;~Problem;PlayableList
~TopicScreen ChartFilters;ChartCountryMenu
GenreScreen
OnlinePlaylistScreen

## Features/Settings
AppearanceSection
AutoCacheSettings
BackupSection
ConnectQueue
ConnectSheet 242
CrossfadeCurvePicker
DesignPicker 279
DesignSample 257 GalleryBounds
DiagnosticsSection
LibraryDataSettings
OfflineQuotaRow
PhotoCropScreen 236 PhotoToCrop;CropWindow;CropPosition
PlaybackSettings QualitySettings
~Card +V{settingsCard}
~Page
~Screen
SoundSection
StorageSection
StudioDesignSample 162 StudioSwatch
SyncSection 256 SyncLinkQuestion
WallpaperPhotoBar
WallpaperPicker 190

## Features/Studio
~Artist ~ArtistActions
~Catalog 202 ~Tints;{.snapshot.failed}~CatalogLoader;~LibraryEntry
~CollectionHero 241 ~Fraction{.value}~ArtworkTransform;~CollectionMotion{.compact}~CollectionTitle;~CollectionPlay;~CollectionPlaySlot;*
~CollectionModel 152 ~CollectionData;~CollectionPlayback;~CollectionQuery;*
~CollectionPanel ~LibraryPin
~CollectionRoute 197 ~ExplorePage;~ExploreStatus
~CollectionSongs ~CollectionRows;~CollectionSave
~CollectionView 260
~Components ~;~Icon;~Cover;~Button;~Palette;~Scroll
~Content 225 ~Backdrop;~Avatar;~Portrait;~Pill;~Field;*
~Create
~Details ~TrackTitle;~Share
~Drawer 173 ~Menu
~Explore 221 +ExploreService{loadStudioOverview}~ExploreGenre;~ExploreArtists;~ExploreTracks
~ExploreLibrary 156 ~ExplorePlaylists
~ExploreRadio 199 ~ExploreStation
~Home 244 ~Shortcut
~HomeFilters
~HomeRadio 181 ~LiveShelf;~ArtistStations;~RadioCard
~Library 234 ~LibraryRow
~ListPanel ~AlbumPanel
~Mini 180 ~Save;~Play;~Output
~Motion ~Anchor;~PlayerLayer
~Panel 166 +V{studioPanel studioTrackMenus*}~ActionRow;~ActionLabel;~ActionHeader;~ListMenuButton;*
~PlaybackPanel
~Player 224 ~Layout;~Sheet
~Profile 166 +~{.panel}~ProfileDestination;~ProfilePage
~ProfileEditor
~Progress
~Queue 193
~QueuePlan ~QueueKey
~Results 169
~Root
~Search 209
~SeedPage ~RadioSeed
~Shelves 156 ~Shelf;~Card;~TrackShelf;~PlaylistShelf;*
~StationPanel ~StartPin
~Stats 239 +StatsPeriod{.studioLabel}
~Swipe 175
~TrackPanel 198 ~PlayerOptions;~PlaylistPicker
~Transfer 280 ~TransferSelection
