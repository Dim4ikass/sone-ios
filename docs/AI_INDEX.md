# Индекс кода

gen_index.py: File(+Part) ≥150 lines, ~ folder, {.props methods}.
{ = file type, +Type extension. First 2 props, no private, * more.
DB LibraryDatabase, Env EnvironmentValues, L10n LocalizationManager, Lib LibraryStore, V View.
ARCHITECTURE.md · Core/Localization/L10nKey.swift (760) · Strings+RU/DE/EN.swift

## App
~Container 269{.rememberedQueue show}
+Background{warmNeighborCovers*}
+Feedback{.playingApp*}+RecommendationStore{hiddenSong}
+Launch{launch didBecomeActive}
+Radio{connectRadio connectCar*}
+Reset{resetEverything}
+Resume{endPlaybackForTermination*}
+Sync 154{connectSync*}
~Router ~Tab;~Route;QuickAddPage;{.tab.isPlayerPresented*}
DataResetService{.isRunning run}
DrawerLayer DrawerPull{.progress.isMoving begin*}
HeadphoneTransfer HeadphoneRoute{update}{.chosen.current*}+~Container{connectHeadphones}
ImportActivity ImportDisplay{show finish notify}AudioFileImport{copy}
ImportExecution 264{register loadLibrary*}
InterfaceChoice{.showsStudioPhoto.mode select}
MenuLayer
PlayerOrientation PlayerRotationPolicy;{applicationWillTerminate*}
RootView 185
RouteView
SoneApp
TabPager{.shift.neighbor begin*}+~Tab{neighbor}TabPagePlace;StillBackground
TabPages 151 RootTabSwipes

## Core/Audio
~EngineManager 269{.state.currentTrack play*}
+Autoplay{playRadio setAutoplay*}
+Crossfade 221{startMonitor stopPrefetch*}
+Loading{loadCurrent load prime*}
+NowPlaying 163{updateNowPlaying*}
+Playback 212{start schedule suspend*}
+Queue{jump playNext enqueue*}
+Recovery{recover}
~Graph 249 PlaybackDeck{.volume.elapsed play*}{.isRunning observeSignal*}
~Importer{copyIntoSandbox}
~SessionController 152 BluetoothDevice;{.onEvent.outputInfo*}
~StreamCache 254 actor{open file loadedFile keep*}
+Ahead{cacheAhead usedBytes}
AutoCachePlan{size next}
AutoCacheService 183{.saveFavorites.isOn wake*}+DB{favoriteOnlineSongs*}
CrossfadeCurve{saved save}
DeviceEqualizers{key save clear}
GrowingFile{.size.failure*}
ImportReport ImportTarget;ProfileImportResult;+PlaylistImportResult{adding}
LibraryStore 276{.data.collectionRevision*}
+Covers{cover prioritizeCover*}
+Duplicates DuplicateQuestion;{offer answer removeReviewed}
+Folders{folder playlists*}
+Import 239{importPlaylist importList*}
+Playlists{playlist createPlaylist*}
ListOrder PlaylistOrders{reset}{arrange}+Lib{arrange}
LiveRadioPlayer 219{.station.state play*}
LoudnessMeter{gain storedGain}
NowPlayingController 204{.onCommand.onFeedback*}
OfflineDownloadManager 247{.active*}
OfflineQuota{fits isFull stored save}OfflineQuotaExceeded;OfflineClaims{check claim release}
OfflineStorage 237 actor{.isBusy file contains size*}+DB{downloads saveDownload*}
PlayableSource{.duration.fileURL}~SourceLoader{load}
PlaybackFocus{.trackID.isPlaying}PlayHistory{.revision didChange}ImportMeter{.progress}DownloadMeter{.shares set advance}+Env{.engine.libraryActions}+V{historyTask}
PlaybackMemory{Snapshot{update}place*}+PlaybackQueue{.memory}
PlaybackModels PlaybackState{seekTarget}PlaybackError;~Platform;SourceInfo;OutputInfo;*
PlaybackPreferences PlaybackSpeed{rate}StreamQuality;{.autoplays.speed reset}
PlaybackQueue 240 ShuffleMode;RepeatMode;{start move select*}
ScreenAwake{set}
SignalEnvelope{measure attach publish read}
SkipCoalescer{tap}+PlaybackQueue{canUsePrepared}+~EngineManager{skip waitForSkips}
SleepTimer{.mode.end set trackDidEnd}
SmartShuffle 150{order weight arrange*}
SoundSettings EqualizerCurve{groups gain setGain}EqualizerPreset;EqualizerSettings;PlaybackEnhancements{crossfade}
SoundStore 184{.equalizer.enhancements*}+Comparable{clamped}
StorageUsage{measure clear}
StreamDecoder 211{.progress.failure open*}
Track OnlineReference;{hasSameAudio localArtwork*}
TransitionTiming{fade levels isTimeToOpen end}
Voice LoadedTrack;{.position.duration*}ListeningSession

## Core/Database
AlbumLikes +DB{transferAlbumLikes*}
BackupExporter{clear create name}BackupDocument
BackupImporter 193 +UTType{.soneBackup}ImportSummary;{isBackup load}+DB{merge}
ImportLookup +SongLine{.importKey}+DB{importLookup rememberMisses}
ImportRepository 245 +DB{enqueueImport retryImport*}
ImportWriter 152 +DB{writeImport}
LibraryCatalog LibraryAlbum{localID liked}LibraryArtist{followed}+DB{likedAlbums*}
LibraryRepository 242 LibraryItem;PlaylistEntry;LibraryPlaylist;LibrarySnapshot;+DB{.loudnessKey snapshot*}
LocalLibraryScanner 174 CoverCache{image save clear}ScannedAudio;{url scan}+DB{fileIndex synchronize}
OnlineLibrary 220 LocalSpelling{matches}+DB{.trackColumns track tracks*}
PlaylistCoverStore{has image save delete clear}
PlaylistDetails +DB{.notePrefix.noteLimit*}
PlaylistDuplicates PlaylistMatch;+DB{duplicates playlistMatches*}
PlaylistFolders PlaylistFolder;+DB{folders createFolder*}
PlaylistRepository 204 LibraryRemoval;PlaylistImportResult;+DB{createPlaylist add*}
SQLite 170 LibraryFailure;{script rows forEachRow*}actor LibraryDatabase{open sync reset}
SmartPlaylists SmartPlaylist;+DB{songs}

## Core/Diagnostics
DiagnosticLog{.count add flush clear*}
LogBuffer LogEntry;{append}+LogBuffer{encode}

## Core/Import
AppleMusicXML{read parser}
BulkImport ~Progress;~Stop;{run isOffline}
ExportifyZipReader 162{lists}
~Job ~Phase;~Entry;~Packet;~Destination;*;~Keys{json read store}
~Pipeline 187 +BulkImport{process}
LikedSongs{isName}
MusicTransfer{selecting spotify load apple}AppleCollection{addTrack addList transfer}
SongMatcher 239{actor Pages{rows}*}
VKAndTextImporter 210 SongLine;{text songs song vk page}

## Core/Localization
AppLanguage
~Manager 161 +ImportPhase{.importLabel}{.language.locale title*}

## Core/Network
ArtistProfiles ArtistProfile;actor{profile}
CoverAddress{alternate best candidates*}
CoverFinder CoverlessSong;{cover}+DB{songsWithoutCover saveCovers}
CoverImageCache 161{Size{covering}image*}
Deezer 212 DeezerArtist;DeezerRelease;DeezerSong;DeezerCatalog;{get rows artist artistID*}+DeezerSong{.track}
ExportifyCSV{tracks}
FragmentedAudio 278{defaults fragment index}
HTTP 174 OnlineFailure;{data exchange destination*}JSON;+Sequence{concurrentMap}
ImageMemory{cost image keep remove clear}ByteCache{value keep remove clear}HeldImage{image hold release}
LinkRepair RepairLimits{mayRepair maySkip didPlay}{reconnectDelay isBroken*}actor LinkRepairer{repair}
Lyrics 155 LRCLIB{lyrics}LyricLine;LyricsParser{lines activeLine}LyricsLoader{lines lyrics}
~Status{.isCellular.isOnline*}
OnlineSearch{tracks search}
OnlineTrack OnlineSite
PlaylistImporter 224 ImportedPlaylist;ImportSource;PlaylistImportFailure;ImportedProfile;{isCSV isZip load profile*}Spotify{playlist}
PlaylistLink 174{isLink resolve isSpotifyID*}
RadioBrowserService RadioStation;{stations}
ReleaseDates actor{date}
RemoteAudio{bytes load renewed}
RemoteCovers{isAllowed stored local*}
RequestLimiter 245 actor{Policy{standard}bulk*}
SongRanking SongPrint{matches}{rank candidates}
SongResolver{audio platform}
SongText 183{fold words query split*}Credits{key primary split}
SoundCloud actor{search playlist get}
+Audio 185{formats audio renew}
StationLogos{stored cached load}
Wikipedia 172 Biography;{biography parseIntroduction}
YouTube 224 actor{search published playlist*}
+Audio 155{audio renew}
+Mix{mix}

## Core/Recommendations
ArtistLink
AutoplayService{similar}+DB{recentSongs}
CatalogLoader ArtistPage;{playlists artist tracks}
Dislikes Dislike{covers}+DB{dislike removeDislike*}
GenreMixes 189 GenreRecipe;+MixKind{.recipe}{load blend}+Deezer{genres songs}+DB{save}
MixCatalog +MixPicks{load}
MixProfile 231 MixText{artistKey artistKeys key}MixIdentity{isEdition originalTitle key}HiddenMusic{covers}LocalMixSong;{recognizes allows}+DB{hiddenMusic mixProfile*}
MixRanking MixCandidate;+MixPicks{select rank}
Mixes 201 MixKind{number}Mix{removingKnown}MixPicks;MixCalendar;+DB{migrateMixRetries calendar*}
PlaylistSuggestions 171{load}+DB{playlistTaste*}
RadioService 218{trackRadio artistRadio}+DB{finishRadio songKeys}
RecommendationStore 279{.mixes.releases*}
+Suggestions{reloadDislikes*}
Subscriptions 208 Subscription;FollowedRelease;WatchedArtist;+DB{subscriptions subscription*}
TasteFeedback{select reset weight rate}

## Core/Sync
ConnectTransfer 174 ConnectTrack{valid key}+DB{connectQueue}{automatic take send confirm}
~Account{load save device}~Keychain{save}
~Client 235{profile pull push failure}+~Client{canRetryRoster receivers control}
~Cycle{capture exchange confirm}+~Journal{stores confirm resume}
~Journal 261{capture observe compare*}
+Link 278{link}
~Local 197 ~Resume;+RadioStation{syncValue}+~Local.Resume{.maxTracks syncValue}+~Resume{playbackQueue keys}~Hash{hex}
~Protocol 218 ~Entity;~Item;~Value{encode number optional}~JSON;~Failure;~Server;~Batch{split}
~Service 275{.account.status pause*}

## Core/Theme
AppDesignStyle 171 ActiveDesign{.tokens}+Env{.appDesign.designGlow}DesignRoot;ControlShape{inset}
Appearance
AppearanceStore 279{.chosenDesign.design*}
ColorSampler{sample statusMap}
CoverTones ToneCurve{color}
DesignPreferences +AppearanceStore{StorageKey{restore}}{save removeAll resolve}
DesignSurface 213 SurfaceFill;AeroChrome;SurfaceEdge;PrintFrame;SheetBackdrop
DesignSwitch{run}
DesignTokens 179{palette}
GlassSurface 205 SurfaceTone{rgb}GlassGroup;+V{glassSheet glassSurface*}
LCH{turn}
Metrics{innerRadius playShift}Motion{overlay overlayRelease*}
PlaceholderArtwork{clear image}
RGB{contrast mixed readable}
~Manager{.appearance*}
UIImage+Downscale{downscaled squared}
Wallpaper 173{presets suits*}WallpaperScene{repainted}
WallpaperCrop{frame}WallpaperSmoothing
WallpaperLoops +Wallpaper{.loopAsset.loopAccent}
WallpaperPainter 249 WallpaperLook;actor{prepare paint}
WallpaperPhotoStore 161 WallpaperPhoto{Tone{apply}tone}StudioWallpaper{enabled persist clear*}actor{.screenLimit fileURL open*}
WallpaperPixels 223 PixelPlane{soften}BrightnessLevels;ToneTable{middle}wallpaperByte
WallpaperThumbnails{cached load clear}

## SharedUI
AppBackground PlayerBackdrop;MilkCoverGradient
AvatarView
BlockPanel +Env{.blockNightPalette}BlockBevel;BlockCube
BlockTap actor;BlockClickSetting
BlockTitle
BlockWeather
CoverArt +Track{.coverKey}CoverComposition
CoverShelf 169 CoverCard;CardGrid;CompactCard;+Track{picture}
CoverView 229 CoverEntrance;+Env{.coverEntrance.coverRefresh}CoverSkeleton
Crossfade
DesignPreview 168
DirectionalPan PanValue;+UIView{.usesSidewaysTouches*}
EdgeFade +V{fadesAtSides}
FeedMomentum
LensBar 228 LensPicker
LiveValue +V{reports}
MarqueeText
Memo
MixTrackActions
PaperCard +Env{.paperIndex}PaperForEach;Paper;+V{paperCard sectionLabel}
PinnedScaffold
PlaylistCover +Lib{art}ArtCover
PressableButtonStyle +ButtonStyle{.pressable.control*}
RecommendationActions +RecommendationStore{hide startTrackRadio rate*}
RoundGlassButton RoundShareButton
RowSwipe RowAction;+V{rowSwipe}
RowSwipeRule
ScaleTicks ScaleBar
ScreenEnvironment TabPresence;+Env{.playbackCovered*}+UIApplication{endEditing}+V{tabEntrance clearsBars*}
ScreenScaffold 244 TabScaffold;ScreenStack;SectionView;SectionLink;RefreshButton;*
ScrollHeader 155 TabScroll;+V{navigationTopEdge*}
SearchField ListTools
SectionCard +Env{.isInCard}+V{listCard}
SettingControls ValueSlider;HintedToggle;TransitionControls
StateViews EmptyStateView;LoadingRows
TabBar
Toast ToastCenter{.toast}ToastLayer
TrackMenu 187 TrackMenuExtras;DislikeButton
TrackRow PlayingMark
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
~Layout 224 FeedShelf;ClassicShelf;StudioShelfKind;FeedOrder;*
~Resume ~ResumeItem;~ResumePlay;~ResumeLog
~ResumeQueries +DB{recentlyPlayedPlaylists}
~ResumeShelf +V{recordsHomeResume}
~ResumeStore{.items}
~Screen 279 ~Refresh
MixCard ~Art
MixLook
MixMotif MixFinish
MixPrint
StartGrid 166 StartPinButton;PinBadge
StartPinStore StartPin;{.pins}

## Features/Library
AddTracksSheet
AlbumHeart +~Album{.route}+~Store{picture portrait toggleAlbum}
CatalogScreens 172 ArtistsScreen;AlbumsScreen;CatalogRow;SongAges;+~Store{.ages}
CategoryScreen
DuplicateAlert +V{duplicateQuestions}
DuplicateReview
FolderDialogs +V{folderDialogs}
~Index 195 ~Letter;~Display{.grid.letters}~DisplayButton;~Anchor;CatalogItems;PreviewArtwork
~LayoutStore ~Category;{.entries}
~Screen 259
~Shelves 231 PinButton;PinnedSection;SmartShelf;BlockCategories
PinStore Pin;{.pins}
PlaylistDialogs +V{playlistDialogs}
PlaylistEditSheet 177
PlaylistFolderScreen FolderActions;FolderRow
PlaylistHeader 268 ListPlaybackActions;DownloadButton;DownloadNote
PlaylistRow
PlaylistScreen 222
PlaylistSuggestionsSection 245
PlaylistsScreen
ReorderSheet
SelectionBar PlaylistPickerSheet
SmartPlaylistScreen +SmartPlaylist{.hintKey}SmartArtwork;+V{loadsSmartPlaylists}
SongCollectionResults{.songs}+StudioCollectionQuery{canUseResults collection}
SongCollectionScreen 175
SongRows ArrangeKey;NothingFound
SongScreens FavoritesScreen;SongsScreen;DownloadedScreen;AlbumScreen
SongSelection SongChoice;SongSelectionBar
TrackSwipes +RowAction{playNext like}

## Features/Player
AboutArtistCard 237
ArtistDetails ArtistDisclosure;ArtistBiography;ArtistPlaylists
ArtistListening ArtistPlay;+DB{artistListening}ArtistListeningSection
ArtistPortrait 150
ArtistReleases ArtistReleaseKind;ArtistReleaseGroup;ArtistReleaseSection;*;+L10n{details day releaseDate}
ArtistScreen 235 ArtistCard;ArtistCardLink
ArtistScroll{.distance}ArtistParallax;ArtistStretch
ArtworkFlight 259 ArtworkSlots{.mini.full}ArtworkPath;+Env{.playerArtworkSlots*}LiftControls;ArtworkEndpoint;MiniArtworkAnchor
BlockJukebox 244 BlockSprite;BlockHeart;BlockSlot;BlockMeter;BlockInventory
DeviceEqualizerPanel
EngineStatusView +PlaybackError{.messageKey}+PlaybackState{.indicatorColor}
EqualizerScreen 279 SoundChoice;SoundRail
InteractiveCover 267 CoverSwipe
LocalSoundProfiles
LyricsCard 213 LyricsModel{.content.textID}+[LyricLine]{.joinedText.isSynced}LyricsClock
LyricsScreen 278 +V{playerPaperLabel}
MiniPlayer 231 MiniLift
PlaybackControls 266 PlayPauseButton;PlaybackGlyph;SkipButton;LikeButton;*
~Artwork 241 ArtworkLight;VinylRotation;~Transport
~Details DetailPosition;ReadingHeader;ReadingControls;OpenArtwork;*
~Focus
~Header 200 +Env{.closePlayer}~Title;~Frame;~ScrollEdge;~Spacing
~Layer 191 ~Lift{.mounted.settled}~Pull
~Meters 275 SilkArc;SilkPortraitVinyl;SilkMeter;NeonMeter;LEDClock;*
~Screen 278
~Sheet 214{.closure}PlaybackCadence;PlaybackSample;PlaybackClock;SheetMotion;*
~Status 151{.light}~StatusContrast
QueueSheet 206
ResumeOffer
RoutePicker OutputPill
ScrapbookPlayer 171 ScrapbookLayout;ScrapbookPlay
SeekBar 205 +TimeInterval{.playbackText}
SeekGesture SeekPreview;SeekDrag;SeekHandle
SilkPlayer SilkLandscape
SleepTimerMenu SleepTimerNote
SleepTimerSheet
SpeedSheet SpeedControls
TrackTurn TrackHandover

## Features/Profile
ActivityChart 185 ActivityCurve
ChartParts ChartValue;ChartGrid;ChartScale;+V{chartTouch*}
FeedScreens ReleaseFeedScreen;FollowedReleaseRow;FollowedReleaseLink;*
HoursChart +L10n{hour}
ListeningStats 171 StatsPeriod
ListeningStatsService 177{.period.stats}+DB{recentTracks listeningStats}
MixScreen +MixKind{displayName}MixExplanation;+Mix{explanation}
~Avatar ~Badge;~Button
~DrawerView
~EditSheet
RecentsScreen
ReleaseScreen
StatsScreen 224 +L10n{listeningTime}
UpdatesScreen +L10n{title}
UpdatesService AppEvent;{.releases.events}AppVersion
UserProfileStore{.name.avatar}
WhatsNewSheet 209 WhatsNew;WhatsNewRow;WhatsNewPresentation;WhatsNewButton

## Features/QuickAdd
ImportStatus 258 ImportOutcome;+Lib{outcome}CancelImportButton;ImportText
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
ExploreModels ChartCountry;DeezerGenre;DeezerPlaylist;ExploreTopic;*
ExploreService 217{.countries.country}+DB{mostPlayedPlaylists}
LinkImportCard
~Filter FoundArtist;~Index;~FilterChips
~History 152 RecentQuery;~HistoryList
~Results
~Screen TrackList
~Store 208{.query.library}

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
DesignBackdrop
DesignPicker 214
DesignSample 275 GalleryBounds
DiagnosticsSection
GalleryCarousel GalleryMotion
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
WallpaperPicker 216

## Features/Studio
~Artist ~ArtistActions
~Catalog 204 ~Tints;{.snapshot.failed}~CatalogLoader;~LibraryEntry
~CollectionHero 246 ~Fraction{.value}~ArtworkTransform;~CollectionMotion{.compact}~CollectionTitle;~CollectionPlay;*
~CollectionModel 202 ~CollectionData;~CollectionPlayback;*
~CollectionPanel ~LibraryPin
~CollectionRoute 199 ~ExplorePage;~ExploreStatus
~CollectionSongs ~CollectionRows;~CollectionSave
~CollectionView 261
~Components ~;~Icon;~Cover;~Button;~Palette;*
~Content 226 ~Backdrop;~Avatar;~Portrait;~Pill;*
~Create
~Details ~TrackTitle;~Share
~Drawer ~Menu
~Explore 221 +ExploreService{loadStudioOverview}~ExploreGenre;~ExploreArtists;~ExploreTracks
~ExploreLibrary 156 ~ExplorePlaylists
~ExploreRadio 199 ~ExploreStation
~Home 271 ~Shortcut
~HomeFilters
~HomeRadio 182 ~LiveShelf;~ArtistStations;~RadioCard
~Library 246 ~LibraryRow
~ListPanel ~AlbumPanel
~Mini 181 ~Save;~Play;~Output
~Motion ~Anchor;~PlayerLayer
~Panel 166 +V{studioPanel*}~ActionRow;~ActionLabel;~ActionHeader;*
~PlaybackPanel
~Player 233 ~Layout;~Sheet
~Profile 166 +~{.panel}~ProfileDestination;~ProfilePage
~ProfileEditor
~Progress
~Queue 193
~QueuePlan ~QueueKey
~Results 170
~Root
~Search 208
~SeedPage ~RadioSeed
~Shelves 158 ~Shelf;~Card;~TrackShelf;~PlaylistShelf;*
~StationPanel ~StartPin
~Stats 240 +StatsPeriod{.studioLabel}
~Swipe 172 ~Shift{.x}
~TrackPanel 207 ~PlayerOptions;~PlaylistPicker
~Transfer 280 ~TransferSelection
