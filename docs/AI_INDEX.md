# Индекс кода

gen_index.py: File(+Part) ≥150 lines, ~ folder, {.props methods}.
{ = file type, +Type extension. First 2 props, no private, * more.
DB LibraryDatabase, Env EnvironmentValues, L10n LocalizationManager, Lib LibraryStore, V View.
ARCHITECTURE.md · Core/Localization/L10nKey.swift (771) · Strings+RU/DE/EN.swift

## App
~Container 282{.rememberedQueue show}
+Background{warmNeighborCovers*}
+Feedback{.playingApp*}+RecommendationStore{hiddenSong}
+Launch{launch didBecomeActive}
+Radio{connectRadio*}
+Reset{resetEverything}
+Resume{endPlaybackForTermination*}
+Sync 154{connectSync*}
~Router ~Tab;~Route;QuickAddPage;{.tab*}
DataResetService{.isRunning run}
DrawerLayer DrawerPull{.progress.isMoving*}
HeadphoneTransfer HeadphoneRoute{update}{.chosen.current*}+~Container{connectHeadphones}
ImportActivity ImportDisplay{show finish notify}AudioFileImport{copy}
ImportExecution 264{register loadLibrary*}
InterfaceChoice{.showsStudioPhoto*}
MenuLayer
PlayerOrientation PlayerRotationPolicy;{applicationWillTerminate*}
RootView 184
RouteView
SoneApp
TabPager{.shift.neighbor begin*}+~Tab{neighbor}TabPagePlace;StillBackground
TabPages 152 RootTabSwipes

## Core/Audio
~EngineManager 270{.state.currentTrack*}
+Autoplay{playRadio setAutoplay*}
+Crossfade 231{startMonitor*}
+Loading{loadCurrent load prime*}
+NowPlaying 173{acceptArtwork*}
+Playback 212{start schedule suspend*}
+Queue{jump playNext enqueue*}
+Recovery{recover}
~Graph 243 PlaybackDeck{.volume.elapsed play*}{.isRunning*}
~Importer{copyIntoSandbox}
~SessionController 152 BluetoothDevice;{.onEvent.outputInfo*}
~StreamCache 275 actor{open file loadedFile*}
+Ahead{resolveUpcoming*}
AutoCachePlan{size next}
AutoCacheService 183{.saveFavorites.isOn*}+DB{favoriteOnlineSongs*}
CrossfadeCurve{saved save}
DeviceEqualizers{key save clear}
GrowingFile{.size.failure*}
ImportReport ImportTarget;ProfileImportResult;+PlaylistImportResult{adding}
LibraryStore 276{.data*}
+Covers{cover prioritizeCover*}
+Duplicates DuplicateQuestion;{offer answer*}
+Folders{folder playlists*}
+Import 239{importPlaylist*}
+Playlists{playlist*}
ListOrder PlaylistOrders{reset}{arrange}+Lib{arrange}
LiveRadioPlayer 219{.station.state play*}
LoudnessMeter{gain storedGain}
NowPlayingController 204{.onCommand.onFeedback*}
OfflineDownloadManager 247{.active*}
OfflineQuota{fits isFull stored save}OfflineQuotaExceeded;OfflineClaims{check claim release}
OfflineStorage 237 actor{.isBusy file contains*}+DB{downloads saveDownload*}
PlayableSource{.duration.fileURL}~SourceLoader{load}
PlaybackFocus{.trackID.isPlaying}PlayHistory{.revision didChange}ImportMeter{.progress}DownloadMeter{.shares set advance}+Env{.engine.libraryActions}+V{historyTask}
PlaybackMemory{Snapshot{update}*}+PlaybackQueue{.memory}
PlaybackModels PlaybackState{seekTarget}PlaybackError;~Platform;SourceInfo;OutputInfo;*
PlaybackPreferences PlaybackSpeed{rate}StreamQuality;{.autoplays.speed reset}
PlaybackQueue 242 ShuffleMode;RepeatMode;{start move select*}
ScreenAwake{set}
SignalEnvelope{setObserving measure*}
SkipCoalescer{tap}+PlaybackQueue{canUsePrepared}+~EngineManager{skip waitForSkips}
SleepTimer{.mode.end set*}
SmartShuffle 150{order weight arrange*}
SoundSettings EqualizerCurve{groups gain setGain}EqualizerPreset;EqualizerSettings;PlaybackEnhancements{crossfade}
SoundStore 184{.equalizer*}+Comparable{clamped}
StorageUsage{measure clear}
StreamDecoder 221{.progress.failure*}
Track OnlineReference;{hasSameAudio*}
TransitionTiming{fade levels*}
Voice LoadedTrack;{.position.duration*}ListeningSession

## Core/Database
AlbumLikes +DB{transferAlbumLikes*}
BackupExporter{clear create name}BackupDocument
BackupImporter 193 +UTType{.soneBackup}ImportSummary;{isBackup load}+DB{merge}
ImportLookup +SongLine{.importKey}+DB{importLookup*}
ImportRepository 245 +DB{enqueueImport*}
ImportWriter 152 +DB{writeImport}
LibraryCatalog LibraryAlbum{localID liked}LibraryArtist{followed}+DB{likedAlbums*}
LibraryRepository 247 LibraryItem;PlaylistEntry;LibraryPlaylist;LibrarySnapshot;+DB{.loudnessKey snapshot*}
LocalLibraryScanner 174 CoverCache{image save clear}ScannedAudio;{url scan}+DB{fileIndex synchronize}
OnlineLibrary 220 LocalSpelling{matches}+DB{.trackColumns track*}
PlaylistCoverStore{has image save delete clear}
PlaylistDetails +DB{.notePrefix.noteLimit*}
PlaylistDuplicates PlaylistMatch;+DB{duplicates*}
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
~Manager 161 +ImportPhase{.importLabel}{.language.locale*}

## Core/Network
ArtistProfiles 165 actor{cachedArtist portrait*}+Subscription{.portraitURL}
CoverAddress{alternate best*}
CoverFinder CoverlessSong;{cover}+DB{songsWithoutCover*}
CoverImageCache 175{Size{covering}image*}
Deezer 192 DeezerArtist;DeezerRelease;DeezerSong;{get rows artist*}+DeezerSong{.track}
ExportifyCSV{tracks}
FragmentedAudio 278{defaults fragment index}
HTTP 174 OnlineFailure;{data exchange*}JSON;+Sequence{concurrentMap}
ImageMemory{cost image keep remove clear}ByteCache{value keep remove clear}HeldImage{image hold upgrade release}
LinkRepair RepairLimits{mayRepair maySkip didPlay}{reconnectDelay*}actor LinkRepairer{repair}
Lyrics 155 LRCLIB{lyrics}LyricLine;LyricsParser{lines activeLine}LyricsLoader{lines lyrics}
~Status{.isCellular*}
OnlineSearch{Results{tracks failures}*}
OnlineTrack OnlineSite
PlaylistImporter 224 ImportedPlaylist;ImportSource;PlaylistImportFailure;*;{isCSV isZip load*}Spotify{playlist}
PlaylistLink 174{isLink resolve*}
RadioBrowserService RadioStation;{stations}
ReleaseDates actor{date}
RemoteAudio{bytes load renewed}
RemoteCovers{isAllowed stored*}
RequestLimiter 245 actor{Policy{standard}bulk*}
SongRanking SongPrint{matches}{searchPrint rank*}
SongResolver{audio platform}
SongText 183{fold words query split*}Credits{key primary split}
SoundCloud actor{search playlist get}
+Audio 185{formats audio renew}
StationLogos{stored cached load}
Wikipedia 184 Biography;{biography*}
YouTube 224 actor{search published*}
+Audio 155{audio renew}
+Mix{mix}

## Core/Recommendations
ArtistLink
AutoplayService{similar}+DB{recentSongs}
CatalogLoader ArtistPage;{playlists artist tracks}
Dislikes Dislike{covers}+DB{dislike removeDislike*}
GenreMixes 189 GenreRecipe;+MixKind{.recipe}{load blend}+Deezer{genres songs}+DB{save}
MixCatalog +MixPicks{load}
MixProfile 231 MixText{artistKey artistKeys key}MixIdentity{isEdition*}HiddenMusic{covers}LocalMixSong;{recognizes allows}+DB{hiddenMusic mixProfile*}
MixRanking MixCandidate;+MixPicks{select rank}
Mixes 201 MixKind{number}Mix{removingKnown}MixPicks;MixCalendar;+DB{migrateMixRetries*}
PlaylistSuggestions 171{load}+DB{playlistTaste*}
RadioService 218{trackRadio artistRadio}+DB{finishRadio songKeys}
RecommendationStore 279{.mixes.releases*}
+Suggestions{reloadDislikes*}
Subscriptions 208 Subscription;FollowedRelease;WatchedArtist;+DB{subscriptions*}
TasteFeedback{select reset weight rate}

## Core/Sync
ConnectTransfer 174 ConnectTrack{valid key}+DB{connectQueue}{automatic take send confirm}
~Account{load save device}~Keychain{save}
~Client 235{profile pull push failure}+~Client{canRetryRoster*}
~Cycle{capture exchange confirm}+~Journal{stores confirm resume}
~Journal 261{capture observe*}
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
DesignSurface 215 SurfaceFill;AeroChrome;SurfaceEdge;PrintFrame;SheetBackdrop
DesignSwitch{run}
DesignTokens 179{palette}
GlassSurface 203 SurfaceTone{rgb}GlassGroup;+V{glassSheet*}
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
WallpaperPhotoStore 161 WallpaperPhoto{Tone{apply}tone}StudioWallpaper{enabled persist clear*}actor{.screenLimit fileURL*}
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
CoverShelf 165 CoverCard;CardGrid;CompactCard;+Track{picture}
CoverView 257 CoverEntrance;+Env{.coverEntrance*}CoverReconnect;CoverSkeleton;NeonCoverEdge
Crossfade
DesignPreview 168
DirectionalPan PanValue;+UIView{.usesSidewaysTouches*}
EdgeFade +V{sharpShelf}
FeedMomentum
LensBar 228 LensPicker
LiveValue +V{reports}
MarqueeText
Memo
MixTrackActions
PaperCard +Env{.paperIndex}PaperForEach;Paper;+V{paperCard sectionLabel}
PinnedScaffold
PlaylistCover +Lib{art}ArtCover
PressableButtonStyle +ButtonStyle{.pressable.control*}+V{playbackFeedback}PlaybackButton
RecommendationActions +RecommendationStore{hide startTrackRadio*}
RoundGlassButton RoundShareButton
RowSwipe RowAction;+V{rowSwipe}
RowSwipeRule
ScaleTicks ScaleBar
ScreenEnvironment TabPresence;+Env{.playbackCovered*}+UIApplication{endEditing}+V{tabEntrance clearsBars*}
ScreenScaffold 249 TabScaffold;ScreenStack;SectionView;SectionLink;*
ScrollHeader 246 TabScroll;+Env{.homeStatusClearance}HomeStatusCutouts;+V{withoutScrollEffects}+V{navigationTopEdge*}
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
~Screen 250 ~Layer
~Settings

## Features/Home
AeroMixFace AeroMixFolder
BlockFlow ~Flow
~ArtistRadio 205 +Env{.radioViewport}ArtistRadioViewport;~RadioStation;~RadioLabel;*
~Layout 229 FeedShelf;ClassicShelf;StudioShelfKind;FeedOrder;*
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
AlbumHeart +~Album{.route}+~Store{picture portrait*}
CatalogScreens 172 ArtistsScreen;AlbumsScreen;CatalogRow;SongAges;+~Store{.ages}
CategoryScreen
DuplicateAlert +V{duplicateQuestions}
DuplicateReview
FolderDialogs +V{folderDialogs}
~Index 195 ~Letter;~Display{.grid.letters}~DisplayButton;~Anchor;CatalogItems;*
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
SongCollectionScreen 173
SongRows ArrangeKey;NothingFound
SongScreens FavoritesScreen;SongsScreen;DownloadedScreen;AlbumScreen
SongSelection SongChoice;SongSelectionBar
TrackSwipes +RowAction{playNext like}

## Features/Player
AboutArtistCard 255
ArtistDetails 181 ArtistDisclosure;ArtistBioPlaceholder;ArtistBioActions;*
ArtistListening ArtistPlay;+DB{artistListening}ArtistListeningSection
ArtistPortrait 212 ArtistMonogram
ArtistReleases ArtistReleaseKind;ArtistReleaseGroup;ArtistReleaseSection;*;+L10n{details day releaseDate}
ArtistScreen 265 ArtistCard;ArtistCardLink
ArtistScroll{.distance}ArtistParallax;ArtistStretch
ArtworkFlight 277 ArtworkSlots{.mini.full}ArtworkPath;+Env{.playerArtworkSlots*}LiftControls;ArtworkEndpoint;MiniArtworkAnchor;+Env{.miniArtworkSlots}
BlockJukebox 244 BlockSprite;BlockHeart;BlockSlot;BlockMeter;BlockInventory
DeviceEqualizerPanel
EngineStatusView +PlaybackError{.messageKey}+PlaybackState{.indicatorColor}
EqualizerScreen 283 SoundChoice;SoundRail
InteractiveCover 278 CoverAdjustment;CoverSwipe
LocalSoundProfiles
LyricsCard 218 LyricsModel{.textID.attempt}+[LyricLine]{.joinedText.isSynced}LyricsClock
LyricsScreen 279 +V{playerPaperLabel}
MiniPlayer 232 MiniLift
PlaybackControls 265 PlayPauseButton;PlaybackGlyph;SkipButton;LikeButton;*
~Actions ~Panel
~Artwork 201 ArtworkLight;VinylRotation;~Transport
~Details 192 DetailPosition;ReadingHeader;ReadingControls;OpenArtwork;*
~Focus ~ControlRows;~Column;InlinePlayerLyrics
~Header 217 +Env{.closePlayer}~Title;~Frame;~ScrollEdge;~Spacing
~Layer 184 ~Lift{.mounted.settled}~Pull
~Meters 286 SilkArc;SilkPortraitVinyl;SilkMeter;NeonMeter;LEDClock;*
~Screen 266
~Sheet 236{.closure}PlaybackCadence;PlaybackSample;PlaybackClock;SheetMotion;*
~Status 152{.light}~StatusContrast
QueueSheet 218
ResumeOffer
RoutePicker OutputPill
ScrapbookPlayer 175 ScrapbookLayout;ScrapbookPlay
SeekBar 215 +TimeInterval{.playbackText}LiveEnvelope
SeekGesture SeekPreview;SeekDrag;SeekHandle
SilkPlayer 217 SilkLandscape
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
ListeningStatsService 177{.period.stats}+DB{recentTracks*}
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
StationViews 158 StationLogo;LiveBadge;~PlayButton;StationStar;~Tile;+LiveRadioPlayer.State{.messageKey}

## Features/Search
ChartArchive actor ChartHistory
Deezer+Explore{chartCountries genres*}
ExploreModels ChartCountry;DeezerGenre;DeezerPlaylist;ExploreTopic;*
ExploreService 217{.countries.country}+DB{mostPlayedPlaylists}
LinkImportCard
~Filter 210 FoundArtist;~Index;~FilterChips;ExternalSearch;*
~History 152 RecentQuery;~HistoryList
~Results
~Screen TrackList
~Store 209{.query.library}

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
~Artist 186 ~ArtistActions;~ArtistHeading;+~CollectionSongs{artistPreview}
~Catalog 204 ~Tints;{.snapshot.failed}~CatalogLoader;~LibraryEntry
~CollectionHero 259 ~Fraction{.value}~ArtworkTransform;~CollectionMotion{.compact}~CollectionTitle;~CollectionPlay;*
~CollectionModel 203 ~CollectionData;~CollectionPlayback;*
~CollectionPanel ~LibraryPin
~CollectionRoute 193 ~ExplorePage;~ExploreStatus
~CollectionSongs ~CollectionRows;~CollectionSave
~CollectionView 276
~Components ~;~Icon;~Cover;~Button;~Palette;*
~Content 226 ~Backdrop;~Avatar;~Portrait;~Pill;*
~Create
~Details 181 ~FocusedArtwork;~TrackTitle;~Share;*
~Drawer ~Menu
~Explore 221 +ExploreService{loadStudioOverview}~ExploreGenre;~ExploreArtists;~ExploreTracks
~ExploreLibrary 156 ~ExplorePlaylists
~ExploreRadio 199 ~ExploreStation
~Home 275 ~Shortcut
~HomeFilters
~HomeRadio 269 ~LiveShelf;~ArtistStations;~StationCard;*
~Library 247 ~LibraryRow
~ListPanel ~AlbumPanel
~Mini 186 ~Save;~Play;~Output
~Motion ~Anchor;~PlayerLayer
~Panel 166 +V{studioPanel*}~ActionRow;~ActionLabel;~ActionHeader;*
~PlaybackPanel 156 +~Sheet{.label tools options}~PlayerTools
~Player 280 ~Layout;~Sheet
~Profile 166 +~{.panel}~ProfileDestination;~ProfilePage
~ProfileEditor
~Progress
~Queue 198
~QueuePlan ~QueueKey
~Results 178
~Root
~Search 209
~SeedPage ~RadioSeed
~Shelves 167 ~Shelf;~Card;~TrackShelf;*
~StationPanel ~StartPin
~Stats 240 +StatsPeriod{.studioLabel}
~Swipe 172 ~Shift{.x}
~TrackPanel 223 ~PlayerOptions;~PlaylistPicker
~Transfer 280 ~TransferSelection
