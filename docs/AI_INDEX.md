# Индекс кода

Создаёт `scripts/gen_index.py`, руками не править. Строка: файл, число строк, что в нём доступно снаружи.
`+Тип` — расширение (`+DB` — `LibraryDatabase`), в скобках члены. App и Core: функции (метки параметров) и свойства, без внутренних.
SharedUI и Features: типы и входные параметры. `…` — есть ещё,
`{` сразу после имени файла или `·` — тип с именем файла. Полные сигнатуры — в файле, назначение — в `ARCHITECTURE.md`.
Тексты не расписаны: `Core/Localization/L10nKey.swift` (327 ключей) и `Strings+RU/DE/EN.swift`.

## App
- AppContainer+Reset 41: +AppContainer {resetEverything()}
- AppContainer 124
- AppRouter 105: AppTab; AppRoute; QuickAddPage; {tab, isPlayerPresented, isDrawerOpen, …, select(_:), open(_:), openPlaylist(_:), reset(), openMenuScreen(_:), closeMenuScreen()}
- DataResetService 15: {isRunning, run()}
- DrawerLayer 81: DrawerPull {progress, width, distance, open(by:), close(by:), release(_:router:)}; {init(pull:)}
- MenuLayer 82: {dock}
- RootView 106
- RouteView 27: {route}
- SoneApp 29: ·: App
- TabPager 115: {shift, neighbor, width, begin(_:side:), drag(to:), end(_:select:), place(of:current:)}; +AppTab {neighbor(side:)}; TabPagePlace {init(pager:tab:current:)}; StillBackground {tab}
- TabPages 118: {pager, drawer, dock}

## Core/Audio
- AudioEngineManager+Crossfade 174: +AudioEngineManager {startMonitor(), advance(), disarm()}
- AudioEngineManager+Loading 99: +AudioEngineManager {loadCurrent(), load(_:at:starts:), prime(_:), streamDidRunDry(_:_:)}
- AudioEngineManager+NowPlaying 115: +AudioEngineManager {updateNowPlaying(), beginListening(), saveListening(), saveListeningRegularly(), endListening(), handle(_:)}
- AudioEngineManager+Playback 148: +AudioEngineManager {start(), schedule(_:), suspend(as:), haltVoices(), didFinish(_:), show(_:), fail(_:), apply(_:_:), level(of:), measureGain()}
- AudioEngineManager+Queue 74: +AudioEngineManager {jump(to:), playNext(_:), enqueue(_:), show(covers:), setShuffle(_:), setRepeat(_:), requestSmartOrder(), followingChanged()}
- AudioEngineManager 211: {state, currentTrack, queue, …, play(_:in:), togglePlayPause(), resume(), pause(), stop(), seek(to:), skipForward(), skipBack(), skipToPrevious(), remove(_:)}
- AudioGraph 185: PlaybackDeck {volume, elapsed, init(bus:), play(), play(when:shows:), halt()}; {isRunning, rebuild(), start(sampleRate:), pause(), deck(for:), deck(besides:), connect(_:format:), apply(_:)}
- AudioImporter 62: {directory, contentTypes, copyIntoSandbox(_:)}
- AudioSessionController 121: {onEvent, outputInfo, hasJustLostExternalOutput, activate()}
- AudioStreamCache 185: actor AudioStreamCache {shared, open(_:), file(for:), keep(_:), storedKeys(), storedFile(for:), clear(), remove(_:)}
- GrowingFile 109: {pieceSize, failure, range(of:), read(at:count:into:), missingPiece(), write(_:piece:), fail(_:)}
- LibraryStore+Covers 73: +LibraryStore {fillCovers()}
- LibraryStore+Playlists 99: +LibraryStore {playlist(_:), createPlaylist(_:with:), renamePlaylist(_:to:), deletePlaylist(_:), add(_:toPlaylist:), remove(_:fromPlaylist:), reorder(_:inPlaylist:), importPlaylist(link:), importPlaylist(csv:)}
- LibraryStore 227: {data, isBusy, failedImports, …, reload(), importFiles(_:), delete(_:), toggle(_:), restore(_:), makeBackup(), reloadDownloads(), change(_:), reset(), queue(_:playlistID:), cover(of:), cover(ofSongs:), record(_:)}
- ListOrder 79: {titleKey, arrange(_:matching:age:names:)}; +LibraryStore {arrange(_:by:matching:age:)}
- LoudnessMeter 82: {gain(of:at:), storedGain(of:), gain(blocks:peak:)}
- NowPlayingController 109: {onCommand, update(_:), clear()}
- OfflineDownloadManager 121: {progress, failed, onChange, download(_:), cancel(_:), delete(_:), synchronize(), reset()}
- OfflineStorage 170: actor OfflineStorage {shared, file(for:), contains(file:), size(of:), files(), storedKeys(), key(of:), save(_:onProgress:), remove(_:), clear()}; +DB {downloads(), saveDownload(_:of:), removeDownload(of:), synchronizeDownloads()}
- PlayableSource 90: {duration, fileURL, init(content:platform:fileKind:)}; AudioSourceLoader {load(_:isComplete:)}
- PlaybackModels 93: PlaybackState; PlaybackError: Error {init(_:)}; AudioPlatform; SourceInfo {platform, fileKind, sampleRate, …}; +AudioPlatform {init?(_:)}; OutputInfo {kind, name, sampleRate}; TrackPresentation {title, artist, artwork}
- PlaybackQueue 161: ShuffleMode {next}; RepeatMode {next}; {shuffle, repeatMode, list, …, start(_:at:), move(to:isBack:), setShuffle(_:), apply(_:), remove(_:), insertNext(_:), append(_:), show(covers:), clear()}
- SleepTimer 62: {mode, end, onEnd, …, set(_:), trackDidEnd()}
- SmartShuffle 113: {order(of:first:), weight(plays:lastPlayed:now:), arrange(_:first:now:), primaryArtist(of:)}
- SoundSettings 103: EqualizerCurve {frequencies, bandRange, preampRange, …}; EqualizerPreset {curve, titleKey}; EqualizerSettings {isEnabled, preset, custom, …}; PlaybackEnhancements {crossfadeRange, crossfadeStep, normalization, …, crossfade(_:), fade(from:to:left:)}
- SoundStore 145: {equalizer, enhancements, hasSaveFailed, …, load(), stopSaving(), setEqualizerEnabled(_:), select(_:), setPreamp(_:), setBand(_:to:), resetCurve(), setNormalization(_:), setCrossfade(_:), setGapless(_:)}; +Comparable {clamped(to:)}
- StreamDecoder 203: {progress, open(_:), prime(at:), start(on:), halt()}
- Track 45: OnlineReference {site}; {source, title, artist, …, artwork(_:)}
- Voice 76: LoadedTrack {init(track:source:gain:)}; {position, duration, init(_:on:start:origin:level:), schedule(onEnd:), halt()}; ListeningSession {track, startedAt, seconds}

## Core/Database
- BackupExporter 81: {clear(), create(), name(for:)}; BackupDocument: FileDocument {readableContentTypes, file, fileWrapper(configuration:)}
- BackupImporter 178: +UTType {soneBackup}; ImportSummary {playlists, favorites, subscriptions, history, eqKeys}; {fileExtension, contentTypes, isBackup(_:), load(_:)}
- LibraryCatalog 68: LibraryAlbum {title, artist, trackIDs}; LibraryArtist {name, trackIDs}; +DB {albums(), artists(), page(of:), releaseDate(of:)}
- LibraryRepository 198: LibraryItem {title, artist, playable}; PlaylistEntry {trackID, position, addedAt}; LibraryPlaylist {title, entries}; LibrarySnapshot {items, tracks, favorites, …}; +DB {snapshot(), toggleFavorite(_:), savedTracks(), savedCollections(), history(), record(_:), playStatistics(_:), loudness(of:), saveLoudness(_:of:), cacheLimit(), soundSettings(), saveSound(_:_:), readEQ(_:)}
- LocalLibraryScanner 175: CoverCache {directory, image(_:), save(_:), clear()}; ScannedAudio {path, stamp, fields}; {formats, root, url(_:), scan()}; +DB {fileIndex(), synchronize(_:)}
- OnlineLibrary 166: +DB {trackColumns, track(_:), tracks(_:), store(_:), insert(_:isPreview:into:), removeUnusedPreviews(), search(_:), resolvedPage(of:), soundCloudPage(title:artist:duration:), saveResolved(_:duration:of:), album(of:), lyrics(of:), save(_:of:)}
- PlaylistRepository 124: PlaylistImportResult {playlistID, title, added, …}; +DB {createPlaylist(_:), add(_:toPlaylist:), renamePlaylist(_:to:), deletePlaylist(_:), remove(_:fromPlaylist:), reorder(_:inPlaylist:), save(_:)}
- SQLite 151: LibraryFailure: Error; {init(_:readOnly:), script(_:), rows(_:_:), transaction(_:), version(), check(), migrate()}; actor LibraryDatabase {shared, open(), reset()}

## Core/Localization
- AppLanguage 38: {nativeName, locale, strings, …}
- LocalizationManager 111: {language, locale, title(of:), artist(of:), summary(of:), sampleRate(_:), signedNumber(_:), decibels(_:), seconds(_:), channels(_:)}

## Core/Network
- ArtistProfiles 44: ArtistProfile {artist, text}; actor ArtistProfiles {shared, profile(of:language:)}
- CoverAddress 72: {best(_:), candidates(_:for:), isLetterboxed(_:)}
- CoverFinder 81: CoverlessSong {reference, title, artist, …}; {cover(for:)}; +DB {songsWithoutCover(except:limit:), saveCovers(_:)}
- CoverImageCache 94: {image(_:_:), save(_:for:_:isLetterboxed:), clear(), trim()}
- Deezer 192: DeezerArtist {name, cover, fans, …}; DeezerRelease {title, cover, date, …}; DeezerSong {artist, title, album, …}; DeezerCatalog {artist, releases, popular, …}; {get(_:_:language:), rows(_:_:limit:), artist(_:id:), artistID(_:), related(_:limit:), artist(_:), catalog(_:id:today:), releases(_:pages:), newestFirst(_:), songs(of:limit:), playlist(_:_:key:), top(_:limit:), song(_:album:)}; +DeezerSong {track}
- ExportifyCSV 139: {sizeLimit, tracks(_:)}
- FragmentedAudio 278: {headLength, header, duration, defaults(_:), fragment(_:at:defaults:needed:), index(_:end:)}
- HTTP 139: OnlineFailure: Error {isExpiredLink}; {browser, data(_:), destination(of:), json(_:), bytes(_:of:headers:), url(_:_:)}; JSON {list, int, double, …, init(_:)}; +Sequence where Element {concurrentMap(limit:_:)}; +Result where Failure == Error {init(_:)}
- Lyrics 136: {synced, plain, isEmpty}; LRCLIB {lyrics(artist:title:album:duration:)}; LyricLine {time, text}; LyricsParser {lines(_:), activeLine(_:at:)}; LyricsLoader {lyrics(for:)}
- OnlineSearch 42: {sites, tracks(_:on:), search(_:library:)}
- OnlineTrack 68: OnlineSite {hasAudio}; {site, page, title, …}; +OnlineTrack {init(youtube:title:channel:duration:), init(soundcloud:page:title:artist:user:duration:cover:)}
- PlaylistImporter 147: ImportedPlaylist {key, title, tracks, …}; PlaylistImportFailure: Error; {contentTypes, limit, isCSV(_:), load(_:), load(csv:), playlist(csv:name:)}; Spotify {playlist(_:_:key:)}
- PlaylistLink 141: {canonical, site, isSong, init?(_:), isLink(_:), resolve(_:), isSpotifyID(_:)}
- ReleaseDates 66: actor ReleaseDates {shared, date(of:)}
- RemoteAudio 76: {sizeLimit, origin, fileExtension, …, bytes(_:), load(_:), renewed()}
- RemoteCovers 32: {isAllowed(_:), stored(_:_:), load(_:_:)}
- SongRanking 104: SongPrint {init(artist:title:duration:), matches(_:)}; {tolerance, rank(_:query:known:matching:), candidates(_:artist:title:duration:)}
- SongResolver 88: {audio(for:), platform(of:)}
- SongText 177: {fold(_:), words(_:), split(_:), bareTitle(_:)}; Credits {init(_:), key(_:), primary(_:), split(_:)}
- SoundCloud+Audio 158: +SoundCloud {formats(_:), audio(_:), renew(_:id:)}
- SoundCloud 125: actor SoundCloud {shared, api, search(_:), playlist(_:), get(_:_:)}
- Wikipedia 117: Biography {text, page}; {biography(of:language:)}
- YouTube+Audio 120: +YouTube {audio(_:), renew(_:id:after:)}
- YouTube 207: actor YouTube {shared, clients, search(_:), published(_:), playlist(_:key:), single(_:key:), isID(_:), post(_:_:as:)}

## Core/Recommendations
- ArtistLink 5: {name, deezerID}
- Dislikes 56: Dislike {type, key, title, …}; +DB {dislike(_:blockArtist:), removeDislike(_:), dislikes()}
- MixProfile 148: MixText {artistKey(_:), artistKeys(_:), key(_:_:)}; HiddenMusic {artists, songs, covers(artist:title:)}; {artists, excluded, blocked, …, allows(artist:title:)}; +DB {hiddenMusic(), mixProfile(cached:), store(_:profile:), save(_:profile:in:)}
- Mixes 191: MixKind; Mix {kind, tracks}; MixPicks {familiar, related, releases, select(_:for:)}; +MixPicks {load(for:top:fresh:calendar:)}; MixCalendar {today, oldest, day}; +DB {calendar(), mixes(), dueMixes(), mixRevision(), save(_:as:profile:revision:)}
- RecommendationStore 266: {mixes, releases, subscriptions, …, isDisliked(_:), isFollowed(_:id:), refresh(force:), reset(), checkReleases(), dislike(_:blockArtist:), remove(_:), allow(_:), toggleSubscription(_:id:cover:), markRead(_:), markAllRead()}; ArtistPage {artist, popular, releases, …}; CatalogLoader {artist(_:), tracks(of:), tracks(_:)}
- Subscriptions 208: Subscription {key, name, deezerID, …}; FollowedRelease {release, artist, artistID, …}; WatchedArtist {key, name, deezerID, …}; +DB {subscriptions(), subscription(_:deezerID:), subscribe(_:deezerID:cover:), unsubscribe(_:), credits(), librarySongs(of:), watchedArtists(profile:), dueArtists(_:force:), save(_:for:), cleanReleases(watched:), releaseFeed(watched:limit:), markRead(_:), markAllRead()}

## Core/Theme
- Appearance 27: {standard, titleKey, interfaceStyle}
- AppearanceStore 170: WallpaperLook {content, == (left:right:)}; {wallpaper, isAdaptive, smoothing, …, show(_:), loadPhoto(), setPhoto(_:crop:), setCrop(_:), reset(), resetAll()}
- ColorSampler 101: {sample(_:)}
- CoverTones 146: {shadow, midtone, highlight, …}; ToneCurve {init(_:isDark:), color(at:)}
- GlassSurface 122: GlassGroup {spacing, content}; +View {withoutTopEdgeEffect(), glassSheet(), glassSurface(in:interactive:), glassPanel(), insetSurface(in:)}
- LCH 74: {lightness, chroma, hue, …, turn(from:to:)}
- Metrics 42: {margin, gap, sectionSpacing, …}; Motion {snappy, smooth, bouncy, …, release(velocity:distance:), projected(_:velocity:)}
- PlaceholderArtwork 75: {image(for:)}
- RGB 77: {red, green, blue, …, contrast(with:), mixed(with:amount:), toned(to:), readable(on:ratio:)}
- ThemeManager 99: {appearance, wallpaperAccent, cover, …, applyAppearance(), clearCover(), updateCover(_:key:), accent(for:), onAccent(for:)}
- UIImage+Downscale 22: +UIImage {downscaled(toLongSide:)}
- Wallpaper 113: {presets, titleKey, accent, picture(isDark:), plainColor(isDark:), palette(isDark:)}; WallpaperPalette {base, middle, light, …, repainted(_:isDark:)}
- WallpaperCrop 48: {zoom, x, y, frame(of:in:)}; WallpaperSmoothing {titleKey, spread}
- WallpaperPainter 202: actor WallpaperPainter {paint(_:)}
- WallpaperPhotoStore 67: WallpaperPhoto {image, accent, brightness, Tone {shift, contrast, apply(_:)}, == (left:right:), tone(isDark:)}; {open(_:), save(_:), load(), delete()}
- WallpaperPixels 154: PixelPlane {width, height, values, soften(spread:)}; BrightnessLevels {low, high, median}; ToneTable {count, values, middle(isDark:)}; Dither {side, noise, round(_:_:)}

## SharedUI
- AppBackground 83: ·; PlayerBackdrop
- AvatarView 37: {image, initials, size}
- CoverShelf 95: {items, card}; CoverCard {track, title, subtitle, …}; CardGrid {columns}; CompactCard {track, title, isGlass}; +Track {picture(_:seed:)}
- CoverView 63: {track, cornerRadius, size, …}
- Crossfade 38: {init(_:content:)}
- DirectionalPan 118: PanValue {start, translation, velocity}; ·: UIGestureRecognizerRepresentable {axis, isExclusive, canBegin, …, Coordinator: UIGestureRecognizerDelegate {init(pan:converter:)}}; +UIView {usesSidewaysTouches, isScrolledToTop}
- LensBar 169: {init(items:selection:height:lean:isEnabled:onSelect:cell:)}; LensPicker {title, selection, items, …}
- PressableButtonStyle 25: ·: ButtonStyle {isHaptic}; +ButtonStyle where Self == PressableButtonStyle {pressable, pressable(haptic:)}
- RoundGlassButton 60: {symbolName, title, shift, …}; RoundShareButton {url, text, title}
- RowSwipe 103: RowAction {title, symbolName, color, …}; +View {rowSwipe(right:farRight:left:)}
- ScreenEnvironment 81: TabPresence; +EnvironmentValues {tabPresence, isActiveTab, barHeight}; +UIApplication {endEditing()}; +View {tabEntrance(), clearsBars(), dismissesKeyboard()}
- ScreenScaffold 194: {title, content}; TabScaffold {tab, title, actions, …}; SectionView {title, accessory, content}; +SectionView where Accessory == EmptyView {init(_:content:)}; SectionLink {title, route}; RefreshButton {isRunning, action}; AccentButton {title, symbolName, action}
- SearchField 75: {text, prompt, height}; ListTools {text, order, orders, …}
- SettingControls 76: ValueSlider {title, valueText, hint, …}; HintedToggle {title, hint, isOn}; TransitionControls
- StateViews 81: EmptyStateView {symbolName, title, text, …}; LoadingRows {count}
- TabBar 85: +AppTab {titleKey, symbolName}; {init(pager:)}
- TrackMenu 171: +OnlineSite {title}; TrackMenuExtras {onRemove, onSelect, onDelete}; {track, linksArtist, extras}; DislikeButton {track, skips}; +RecommendationStore {hide(_:blockArtist:from:skips:)}
- TrackRow 80: {track, queue, linksArtist, …}
- WallpaperView 123: ·; CroppedPhoto {image, crop}; WallpaperPresetView {palette}

## Features/Home
- HomeScreen 155

## Features/Library
- AddTracksSheet 110: {playlistID}
- CatalogScreens 134: ArtistsScreen; AlbumsScreen; CatalogRow {cover, title, subtitle, …}; SongAges; +LibraryStore {ages}
- CategoryScreen 17: {category}
- LibraryLayoutStore 87: LibraryCategory {titleKey, symbolName}; {standard, entries}
- LibraryScreen 270
- PlaylistDialogs 65: ·; +View {playlistDialogs(_:onDelete:)}
- PlaylistHeader 155: {list, songs, onAdd}; DownloadButton {songs}; DownloadNote {songs}
- PlaylistScreen 151
- PlaylistsScreen 66
- ReorderSheet 64: {playlistID, onSave}
- SelectionBar 117: {count, isAll, onAll, …}; PlaylistPickerSheet {tracks, excluded, onDone}
- SongRows 221: +RowAction {playNext(_:_:_:), enqueue(_:_:_:), like(_:_:_:)}; {ids, playlistID, allowsSwipes, …}; SongList {init(ids:symbolName:orders:emptyText:allowsSwipes:onDelete:)}; NothingFound
- SongScreens 113: FavoritesScreen; SongsScreen; DownloadedScreen; AlbumScreen {album}

## Features/Player
- AboutArtistCard 164: {name}
- ArtistScreen 182: {link}; ArtistCard {name, deezerID, cover}; ArtistCardLink {artist}; ReleaseRow {release}; +LocalizationManager {details(of:), day(_:), releaseDate(_:), day(_:_:)}
- EngineStatusView 101: +PlaybackError {messageKey}; +PlaybackState {titleKey, indicatorColor}; ·
- EqualizerScreen 242: {init(isSheet:)}
- LyricsCard 145: LyricsModel {content, textID, attempt, …}; +[LyricLine] {joinedText, isSynced}; LyricsClock {lines, active}; {lines, shareTitle, onExpand}
- LyricsScreen 275
- MiniPlayer 160: {onPlace}
- PlaybackControls 190: PlayPauseButton {init(iconSize:targetSize:)}; SkipButton {direction, iconSize, targetSize}; LikeButton {trackID, isLiked, iconSize}; ShuffleButton; RepeatButton; ModeIcon {symbolName, isOn, isSmart}
- PlayerLayer 252: PlayerDock {tabFrame, menuFrame}; {init(dock:)}
- PlayerScreen 231: {insets, isCoverHidden, onCoverPlace}
- QueueSheet 123
- RoutePicker 51: OutputPill
- SeekBar 88: ·; +TimeInterval {playbackText}
- SleepTimerMenu 49: ·; SleepTimerNote
- TrackSlide 72: {init(track:gap:content:)}

## Features/Profile
- FeedScreens 85: ReleaseFeedScreen; FollowedReleaseRow {item}; FollowedReleaseLink {item, label}; DislikesScreen
- ListeningStatsService 198: StatsPeriod {days, titleKey}; ListeningStats {period, totalMinutes, previousMinutes, …}; {period, stats, isLoading, …}; +DB {recentTracks(limit:), listeningStats(_:)}
- MixScreen 59: +MixKind {titleKey}; {kind}
- ProfileAvatar 41: {size}; ProfileButton
- ProfileDrawerView 102
- ProfileEditSheet 102
- RecentsScreen 19
- ReleaseScreen 61: {release, artist}
- StatsScreen 262: ·; +LocalizationManager {listeningTime(_:)}
- UpdatesScreen 113: +AppEvent.Kind {symbolName}; +LocalizationManager {title(of:)}; ·
- UpdatesService 139: AppEvent {date, kind, isRead}; {releases, events, onReadReleases, …}; AppVersion: Comparable {version, build}
- UserProfileStore 73: {nameLimit, name, avatar, …}

## Features/QuickAdd
- QuickAddOption 37: {title, hint, symbolName, …}
- QuickAddSheet 267: {init(page:)}

## Features/Search
- ExploreService 280: ChartCountry {code, playlist}; DeezerGenre {name, cover}; DeezerPlaylist {title, author, cover, …}; ExploreTopic {titleKey}; GenreTrends {songs, artists, playlists}; PlayedPlaylist {title, plays, minutes, …}; {countries, country, chart, …}; +Deezer {chartCountries(), genres(language:), trendingSongs(genre:limit:), trendingArtists(genre:limit:), trendingPlaylists(genre:limit:), songs(inPlaylist:limit:)}; +DB {mostPlayedPlaylists(limit:)}
- LinkImportCard 89: {link}
- SearchScreen 111: ·; TrackList {tracks, queue, linksArtist}
- SearchStore 84: {query, library, online, …}

## Features/Search/Explore
- ExploreOverview 133
- ExploreParts 55: PlaylistShelf {playlists}; ExploreProblem {problem}; PlayableList {tracks}
- ExploreTopicScreen 114: {topic}
- GenreScreen 58: {genre}
- OnlinePlaylistScreen 103: {playlist}

## Features/Settings
- AppearanceSection 24
- BackupSection 62: {isImporterPresented, isSaved, export}
- PhotoCropScreen 155: PhotoToCrop {image, crop, isCurrent}; {photo, onCancel, onDone}; CropPosition
- SettingsAccordion 59: {init(title:symbolName:startsOpen:content:)}
- SettingsScreen 55
- SoundSection 40
- WallpaperPicker 215
