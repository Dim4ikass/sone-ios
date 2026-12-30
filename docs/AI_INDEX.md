# Индекс кода

gen_index.py: File(+Part) ≥150 lines, ~ folder, {.props methods}.
{ = file type, +Type extension, +DB LibraryDatabase. First 2 props, no private, … more.
ARCHITECTURE.md · Core/Localization/L10nKey.swift (706) · Strings+RU/DE/EN.swift

## App
~Container 257{show}
+Background{connectRepairs connectAutoCache …}
+Feedback{.playingApp connectFeedback applyFeedback}+RecommendationStore{hiddenSong}
+Launch{launch didBecomeActive}
+Radio{connectRadio connectCar showRadio}
+Reset{resetEverything}
+Resume{endPlaybackForTermination connectMemory …}
+Sync 153{connectSync applyStoredDesign …}
~Router ~Tab;~Route;QuickAddPage;{.tab.isPlayerPresented select open …}
DataResetService{.isRunning run}
DrawerLayer DrawerPull{.progress.isMoving begin move release}
HeadphoneTransfer HeadphoneRoute{update}{.chosen.current accountChanged …}+~Container{connectHeadphones}
InterfaceChoice{.showsStudioPhoto.mode select}
MenuLayer
PlayerOrientation PlayerRotationPolicy;{applicationWillTerminate application update}
RootView 182
RouteView
SoneApp
TabPager{.shift.neighbor begin cancelSwipe …}+~Tab{neighbor}TabPagePlace;StillBackground
TabPages

## Core/Audio
~EngineManager 256{.state.currentTrack play restore …}
+Autoplay{playRadio setAutoplay requestSimilar …}
+Crossfade 207{startMonitor advance disarm}
+Loading{loadCurrent load prime streamDidRunDry}
+NowPlaying 158{updateNowPlaying beginListening …}
+Playback 208{start schedule suspend haltVoices …}
+Queue{jump playNext enqueue moveInQueue …}
+Recovery{recover}
~Graph 249 PlaybackDeck{.volume.elapsed play pause halt}{.isRunning observeSignal stop rebuild …}
~Importer{copyIntoSandbox}
~SessionController 152 BluetoothDevice;{.onEvent.outputInfo activate deactivate}
~StreamCache 250 actor{open file loadedFile keep storedKeys …}
+Ahead{cacheAhead usedBytes}
AutoCachePlan{size next}
AutoCacheService 183{.saveFavorites.isOn wake …}+DB{favoriteOnlineSongs recentOnlineSongs}
CrossfadeCurve{saved save}
DeviceEqualizers{key save clear}
GrowingFile{.size.failure Layout{piece range}read …}
ImportReport ImportTarget;ProfileImportResult;+PlaylistImportResult{adding}
LibraryStore 279{.data.isBusy loadStored reload …}
+Covers{fillCovers retryCovers}
+Duplicates DuplicateQuestion;{offer answer removeReviewed}
+Folders{folder playlists createFolder …}
+Import 278{importPlaylist importList importProfile …}
+Playlists{playlist createPlaylist renamePlaylist …}
ListOrder{arrange}+LibraryStore{arrange}
LiveRadioPlayer 219{.station.state play restore …}
LoudnessMeter{gain storedGain}
NowPlayingController 204{.onCommand.onFeedback update …}
OfflineDownloadManager 247{.active.downloadBytesReceived download …}
OfflineQuota{fits isFull stored save}OfflineQuotaExceeded;OfflineClaims{check claim release}
OfflineStorage 237 actor{.isBusy file contains size files …}+DB{downloads saveDownload removeDownload …}
PlayableSource{.duration.fileURL}~SourceLoader{load}
PlaybackFocus{.trackID.isPlaying}PlayHistory{.revision didChange}ImportMeter{.progress}DownloadMeter{.shares set advance}+EnvironmentValues{.engine.libraryActions}+View{historyTask}
PlaybackMemory{place save savedAt queue}+PlaybackQueue{.memory}
PlaybackModels PlaybackState{seekTarget}PlaybackError;~Platform;SourceInfo;OutputInfo;TrackPresentation;…
PlaybackPreferences PlaybackSpeed{rate}StreamQuality;{.autoplays.speed reset}
PlaybackQueue 218 ShuffleMode;RepeatMode;{start move select setShuffle apply …}
ScreenAwake{set}
SignalEnvelope{measure attach publish read}
SkipCoalescer{tap}+~EngineManager{.isSkipping skip waitForSkips}
SleepTimer{.mode.end set trackDidEnd}
SmartShuffle{order weight arrange primaryArtist}
SoundSettings EqualizerCurve{groups gain setGain}EqualizerPreset;EqualizerSettings;PlaybackEnhancements{crossfade}
SoundStore 184{.equalizer.enhancements load stopSaving …}+Comparable{clamped}
StorageUsage{measure clear}
StreamDecoder 211{.progress.failure open prime start halt}
Track OnlineReference;{cachedArtwork hasCachedArtwork loadArtwork}
TransitionTiming{fade levels isTimeToOpen end}
Voice LoadedTrack;{.position.duration schedule halt}ListeningSession

## Core/Database
AlbumLikes +DB{transferAlbumLikes likedAlbums setLike}
BackupExporter{clear create name}BackupDocument
BackupImporter 193 +UTType{.soneBackup}ImportSummary;{isBackup load}+DB{merge}
LibraryCatalog LibraryAlbum{localID liked}LibraryArtist{followed}+DB{likedAlbums followedArtists albums …}
LibraryRepository 231 LibraryItem;PlaylistEntry;LibraryPlaylist;LibrarySnapshot;+DB{.loudnessKey snapshot toggleFavorite …}
LocalLibraryScanner 174 CoverCache{image save clear}ScannedAudio;{url scan}+DB{fileIndex synchronize}
OnlineLibrary 179 +DB{.trackColumns track tracks store insert …}
PlaylistCoverStore{has image save delete clear}
PlaylistDetails +DB{.notePrefix.noteLimit playlistNotes …}
PlaylistDuplicates PlaylistMatch;+DB{duplicates playlistMatches removeReviewed}
PlaylistFolders PlaylistFolder;+DB{folders createFolder renameFolder …}
PlaylistRepository 159 PlaylistImportResult;+DB{createPlaylist add renamePlaylist …}
SQLite 164 LibraryFailure;{script rows transaction version check migrate}actor LibraryDatabase{open sync reset}
SmartPlaylists SmartPlaylist;+DB{songs}

## Core/Diagnostics
DiagnosticLog{.count add flush clear report export …}
LogBuffer LogEntry;{append}+LogBuffer{encode}

## Core/Import
BulkImport ~Progress;~Stop;{run isOffline}
ExportifyZipReader 162{lists}
LikedSongs{isName}
MusicTransfer{selecting spotify load apple}actor TransferMatches{find}
SongMatcher{best fits}
VKAndTextImporter 212 SongLine;{text songs song vk page}

## Core/Localization
AppLanguage
~Manager{.language.locale title artist summary …}

## Core/Network
ArtistProfiles ArtistProfile;actor{profile}
CoverAddress{best candidates isLetterboxed}
CoverFinder CoverlessSong;{cover}+DB{songsWithoutCover saveCovers}
CoverImageCache 161{Size{covering}image cached preview …}
Deezer 212 DeezerArtist;DeezerRelease;DeezerSong;DeezerCatalog;{get rows artist artistID related catalog …}+DeezerSong{.track}
ExportifyCSV{tracks}
FragmentedAudio 278{defaults fragment index}
HTTP 169 OnlineFailure;{data exchange destination json …}JSON;+Sequence{concurrentMap}
ImageMemory{cost image keep remove clear}ByteCache{value keep remove clear}HeldImage{image hold release}
LinkRepair RepairLimits{mayRepair maySkip didPlay}{isBroken candidates}actor LinkRepairer{repair}
Lyrics 155 LRCLIB{lyrics}LyricLine;LyricsParser{lines activeLine}LyricsLoader{lines lyrics}
~Status{.isCellular.isUnmeteredWiFi …}
OnlineSearch{tracks search}
OnlineTrack OnlineSite
PlaylistImporter 215 ImportedPlaylist;ImportSource;PlaylistImportFailure;ImportedProfile;{isCSV isZip load profile read playlist}Spotify{playlist}
PlaylistLink 174{isLink resolve isSpotifyID …}
RadioBrowserService RadioStation;{stations}
ReleaseDates actor{date}
RemoteAudio{bytes load renewed}
RemoteCovers{isAllowed stored loadAfterDiskMiss}
RequestLimiter 182 actor{Policy{standard}bulk attempts backoff run}
SongRanking SongPrint{matches}{rank candidates}
SongResolver{audio platform}
SongText 183{fold words query split bareTitle}Credits{key primary split}
SoundCloud actor{search playlist get}
+Audio 185{formats audio renew}
StationLogos{stored cached load}
Wikipedia 172 Biography;{biography parseIntroduction}
YouTube 224 actor{search published playlist single isID …}
+Audio 155{audio renew}
+Mix{mix}

## Core/Recommendations
ArtistLink
AutoplayService{similar}+DB{recentSongs}
CatalogLoader ArtistPage;{playlists artist tracks}
Dislikes Dislike;+DB{dislike removeDislike removeDislikes dislikes}
GenreMixes 178 GenreRecipe;+MixKind{.recipe}{load blend}+Deezer{genres songs}+DB{save}
MixProfile 150 MixText{artistKey artistKeys key}HiddenMusic{covers}{allows}+DB{hiddenMusic mixProfile store save}
Mixes 215 MixKind{number}Mix;MixPicks{select}+MixPicks{load}MixCalendar;+DB{calendar mixes dueMixes mixRevision save}
PlaylistSuggestions 170{load}+DB{playlistTaste finishPlaylistSuggestions}
RadioService 218{trackRadio artistRadio}+DB{finishRadio songKeys}
RecommendationStore 256{.mixes.releases isDisliked isFollowed …}
+Suggestions{reloadDislikes undoDislikes …}
Subscriptions 208 Subscription;FollowedRelease;WatchedArtist;+DB{subscriptions subscription subscribe …}

## Core/Sync
ConnectTransfer 174 ConnectTrack{valid key}+DB{connectQueue}{automatic take send confirm}
~Account{load save device}~Keychain{save}
~Client 235{profile pull push failure}+~Client{canRetryRoster receivers control}
~Cycle{capture exchange confirm}+~Journal{stores confirm resume}
~Journal 261{capture observe compare receive outgoing …}
+Link 278{link}
~Local 197 ~Resume;+RadioStation{syncValue}+~Local.Resume{.maxTracks syncValue}+~Resume{playbackQueue keys}~Hash{hex}
~Protocol 218 ~Entity;~Item;~Value{encode number optional}~JSON;~Failure;~Server;~Batch{split}
~Service 275{.account.status pause wake setActive …}

## Core/Theme
AppDesignStyle 171 ActiveDesign{.tokens}+EnvironmentValues{.appDesign.designGlow}DesignRoot;ControlShape{inset}
Appearance
AppearanceStore 279{.chosenDesign.design preheat choose …}
ColorSampler{sample}
CoverTones ToneCurve{color}
DesignSurface 213 SurfaceFill;AeroChrome;SurfaceEdge;PrintFrame;SheetBackdrop
DesignSwitch{run}
DesignTokens 179{palette}
GlassSurface 205 SurfaceTone{rgb}GlassGroup;+View{glassSheet glassSurface glassPanel …}
LCH{turn}
Metrics{innerRadius playShift}Motion{overlay overlayRelease release …}
PlaceholderArtwork{clear image}
RGB{contrast mixed readable}
~Manager{.appearance.wallpaperAccent …}
UIImage+Downscale{downscaled squared}
Wallpaper 173{presets suits resolvedBlock picture …}WallpaperScene{repainted}
WallpaperCrop{frame}WallpaperSmoothing
WallpaperLoops +Wallpaper{.loopAsset.loopAccent}
WallpaperPainter 247 WallpaperLook;actor{prepare paint}
WallpaperPhotoStore WallpaperPhoto{Tone{apply}tone}{open save load delete}
WallpaperPixels 223 PixelPlane{soften}BrightnessLevels;ToneTable{middle}wallpaperByte
WallpaperThumbnails{cached load clear}

## SharedUI
AppBackground PlayerBackdrop;MilkCoverGradient
AvatarView
BlockPanel +EnvironmentValues{.blockNightPalette}BlockBevel;BlockCube
BlockTap actor;BlockClickSetting
BlockTitle
BlockWeather
CoverArt +Track{.coverKey}
CoverShelf 169 CoverCard;CardGrid;CompactCard;+Track{picture}
CoverView 178 CoverSkeleton;ArtworkFocus
Crossfade
DesignPreview 168
DirectionalPan PanValue;+UIView{.usesSidewaysTouches.isScrolledToTop}
EdgeFade +View{fadesAtSides}
FeedMomentum
LensBar 228 LensPicker
LiveValue +View{reports}
MarqueeText
Memo
PaperCard +EnvironmentValues{.paperIndex}PaperForEach;Paper;+View{paperCard sectionLabel}
PinnedScaffold BarBackdrop
PlaylistCover +LibraryStore{art}ArtCover
PressableButtonStyle +ButtonStyle{.pressable.control pressable}
RecommendationActions +RecommendationStore{hide startTrackRadio startArtistRadio}
RoundGlassButton RoundShareButton
RowSwipe RowAction;+View{rowSwipe}
RowSwipeRule
ScaleTicks ScaleBar
ScreenEnvironment TabPresence;+EnvironmentValues{.visualsPaused.tabPresence}+UIApplication{endEditing}+View{tabEntrance clearsBars dismissesKeyboard}
ScreenScaffold 256 TabScaffold;ScreenStack;SectionView;SectionLink;RefreshButton;AccentButton
ScrollHeader +View{navigationUnderlay navigationTopEdge …}
SearchField ListTools
SectionCard +EnvironmentValues{.isInCard}+View{listCard}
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
~ResumeShelf +View{recordsHomeResume}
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
DuplicateAlert +View{duplicateQuestions}
DuplicateReview
FolderDialogs +View{folderDialogs}
~LayoutStore ~Category;{.entries}
~Screen 259
~Shelves 216 PinButton;PinnedSection;SmartShelf;BlockCategories
PinStore Pin;{.pins}
PlaylistDialogs +View{playlistDialogs}
PlaylistEditSheet 177
PlaylistFolderScreen FolderActions;FolderRow
PlaylistHeader 249 ListPlaybackActions;DownloadButton;DownloadNote
PlaylistRow
PlaylistScreen 227
PlaylistSuggestionsSection 245
PlaylistsScreen
ReorderSheet
SelectionBar PlaylistPickerSheet
SmartPlaylistScreen +SmartPlaylist{.hintKey}+View{loadsSmartPlaylists}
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
ArtistReleases ArtistReleaseKind;ArtistReleaseGroup;ArtistReleaseSection;ReleaseRow;+LocalizationManager{details day releaseDate}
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
~Header 192 +EnvironmentValues{.closePlayer}~Title;~Frame;~ScrollEdge;~Spacing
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
ChartParts ChartValue;ChartGrid;ChartScale;+View{chartTouch chartAccessibility}
FeedScreens ReleaseFeedScreen;FollowedReleaseRow;FollowedReleaseLink;DislikesScreen
HoursChart +LocalizationManager{hour}
ListeningStats 161 StatsPeriod
ListeningStatsService 163{.period.stats}+DB{recentTracks listeningStats}
MixScreen +MixKind{displayName}
~Avatar ~Badge;~Button
~DrawerView
~EditSheet
RecentsScreen
ReleaseScreen
StatsScreen 215 +LocalizationManager{listeningTime}
UpdatesScreen +LocalizationManager{title}
UpdatesService AppEvent;{.releases.events}AppVersion
UserProfileStore{.name.avatar}
WhatsNewSheet 209 WhatsNew;WhatsNewRow;WhatsNewPresentation;WhatsNewButton

## Features/QuickAdd
ImportStatus ImportOutcome;+LibraryStore{outcome}CancelImportButton;ImportText
~Import 251
~Option
~Sheet
SongListImport 167

## Features/Radio
~MiniBar
~PlayerScreen
~Screen
~Store ~Section;{.section.query}
StationViews 160 StationLogo;LiveBadge;~PlayButton;StationStar;~Tile;+LiveRadioPlayer.State{.messageKey}

## Features/Search
ChartArchive actor ChartHistory
Deezer+Explore{chartCountries genres trendingSongs …}
ExploreModels ChartCountry;DeezerGenre;DeezerPlaylist;ExploreTopic;GenreTrends;…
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
~Card +View{settingsCard}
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
~CollectionHero 241 ~Fraction{.value}~ArtworkTransform;~CollectionMotion{.compact}~CollectionTitle;~CollectionPlay;~CollectionPlaySlot;…
~CollectionModel 152 ~CollectionData;~CollectionPlayback;~CollectionQuery;…
~CollectionPanel ~LibraryPin
~CollectionRoute 197 ~ExplorePage;~ExploreStatus
~CollectionSongs ~CollectionRows;~CollectionSave
~CollectionView 254
~Components ~;~Icon;~Cover;~Button;~Palette;~Scroll
~Content 225 ~Backdrop;~Avatar;~Portrait;~Pill;~Field;…
~Create
~Details ~TrackTitle;~Share
~Drawer 169 ~Menu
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
~Panel 166 +View{studioPanel studioTrackMenus studioHold}~ActionRow;~ActionLabel;~ActionHeader;~ListMenuButton;…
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
~Shelves 156 ~Shelf;~Card;~TrackShelf;~PlaylistShelf;…
~StationPanel ~StartPin
~Stats 239 +StatsPeriod{.studioLabel}
~Swipe 175
~TrackPanel 198 ~PlayerOptions;~PlaylistPicker
~Transfer 243 ~TransferSelection
