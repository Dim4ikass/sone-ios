# Индекс сигнатур

Создаёт `scripts/gen_index.py`, руками не править. Только объявления без тел; `private` пропущено.
Число после имени файла — строки. Описание модулей — в `ARCHITECTURE.md`. Тексты `Strings+*.swift` не входят.

## App

### Sone/App/

**AppContainer.swift** · 117
```swift
@MainActor class AppContainer: ObservableObject
  let localization = LocalizationManager()
  let theme = ThemeManager()
  let appearance = AppearanceStore()
  let audio = AudioEngineManager()
  let library = LibraryStore()
  let recommendations = RecommendationStore()
  let search = SearchStore()
  let sound = SoundStore()
  let sleepTimer = SleepTimer()
  let explore = ExploreService()
  let stats = ListeningStatsService()
  let updates = UpdatesService()
  let profile = UserProfileStore()
  let layout = LibraryLayoutStore()
  let router = AppRouter()
  init()
```

**AppRouter.swift** · 96
```swift
enum AppTab: Hashable, CaseIterable
  case home
  case search
  case library
struct ArtistLink: Hashable
  let name: String
  var deezerID: Int64?
enum AppRoute: Hashable
  case stats, recents, updates, settings
  case equalizer, dislikes, releases
  case mix(MixKind)
  case playlist(String)
  case category(LibraryCategory)
  case album(LibraryAlbum)
  case artist(ArtistLink)
  case release(DeezerRelease, artist: String)
  case explore(ExploreTopic)
  case genre(DeezerGenre)
  case onlinePlaylist(DeezerPlaylist)
enum QuickAddPage: Identifiable
  case menu, create, load
  var id: Self
@MainActor class AppRouter: ObservableObject
  @Published private(set) var tab: AppTab
  @Published var isPlayerPresented = false
  @Published var isDrawerOpen = false
  @Published var quickAdd: QuickAddPage?
  @Published private(set) var menuRoot: AppRoute?
  @Published var menuPath: [AppRoute]
  var isAtFirstScreen: Bool
  subscript(path tab: AppTab) -> [AppRoute]
  func select(_ tab: AppTab)
  func open(_ route: AppRoute)
  func openMenuScreen(_ route: AppRoute)
  func closeMenuScreen()
```

**DrawerLayer.swift** · 81
```swift
@MainActor class DrawerPull: ObservableObject
  @Published private(set) var progress: CGFloat?
  static let width: CGFloat
  static let distance = width + 24
  func open(by translation: CGFloat)
  func close(by translation: CGFloat)
  func release(_ value: PanValue?, router: AppRouter)
struct DrawerLayer: View
  init(pull: DrawerPull)
  var body: some View
```

**MenuLayer.swift** · 82
```swift
struct MenuLayer: View
  let dock: PlayerDock
  var body: some View
```

**RootView.swift** · 101
```swift
struct RootView: View
  var body: some View
```

**RouteView.swift** · 27
```swift
struct RouteView: View
  let route: AppRoute
  var body: some View
```

**SoneApp.swift** · 27
```swift
struct SoneApp: App
  var body: some Scene
```

**TabPager.swift** · 115
```swift
@MainActor class TabPager: ObservableObject
  @Published var shift: CGFloat
  @Published private(set) var neighbor: (tab: AppTab, side: CGFloat)?
  @Published var width: CGFloat
  func begin(_ tab: AppTab, side: CGFloat)
  func drag(to translation: CGFloat)
  func end(_ value: PanValue?, select: (AppTab) -> Void)
  func place(of tab: AppTab, current: AppTab) -> CGFloat
extension AppTab
  func neighbor(side: CGFloat) -> AppTab?
struct TabPagePlace: ViewModifier
  init(pager: TabPager, tab: AppTab, current: AppTab)
  func body(content: Content) -> some View
struct StillBackground: ViewModifier
  let tab: AppTab
  func body(content: Content) -> some View
```

**TabPages.swift** · 118
```swift
struct TabPages: View
  let pager: TabPager
  let drawer: DrawerPull
  let dock: PlayerDock
  var body: some View
```

## Core

### Sone/Core/Audio/

**AudioEngineManager+Crossfade.swift** · 174
```swift
extension AudioEngineManager
  func startMonitor()
  func advance()
  func disarm()
```

**AudioEngineManager+Loading.swift** · 99
```swift
extension AudioEngineManager
  func loadCurrent()
  func load(_ track: Track, at position: TimeInterval = 0, starts: Bool = true)
  func prime(_ decoder: StreamDecoder)
  func streamDidRunDry(_ voice: Voice, _ progress: StreamDecoder.Progress)
```

**AudioEngineManager+NowPlaying.swift** · 115
```swift
extension AudioEngineManager
  func updateNowPlaying()
  func beginListening()
  func saveListening()
  func saveListeningRegularly()
  func endListening()
  func handle(_ event: AudioSessionController.Event)
  func handle(_ command: NowPlayingController.Command)
```

**AudioEngineManager+Playback.swift** · 148
```swift
extension AudioEngineManager
  func start()
  func schedule(_ voice: Voice)
  func suspend(as newState: PlaybackState)
  func haltVoices()
  func didFinish(_ finished: Voice)
  func show(_ item: LoadedTrack)
  func fail(_ error: PlaybackError)
  func apply(_ equalizer: EqualizerSettings, _ enhancements: PlaybackEnhancements)
  func level(of item: LoadedTrack) -> Double
  func measureGain()
```

**AudioEngineManager+Queue.swift** · 55
```swift
extension AudioEngineManager
  func jump(to place: Int)
  func setShuffle(_ mode: ShuffleMode)
  func setRepeat(_ mode: RepeatMode)
  func requestSmartOrder()
  func followingChanged()
```

**AudioEngineManager.swift** · 211
```swift
@MainActor class AudioEngineManager: ObservableObject
  @Published var state: PlaybackState
  @Published var currentTrack: Track?
  @Published var queue = PlaybackQueue()
  @Published var sourceInfo = SourceInfo()
  @Published var outputInfo = OutputInfo()
  @Published private(set) var seekCount = 0
  @Published var startsWhenReady = false
  var stopsAfterTrack = …
  var presentation: ((Track) -> TrackPresentation)?
  var onListen: ((ListeningSession) -> Void)?
  var onStopAfterTrack: (() -> Void)?
  enum NextTrack
    case loading
    case ready(LoadedTrack)
    case failed
  struct Transition
    let voice: Voice
    let place: Int
    let time: TimeInterval
    let fade: TimeInterval
  static let frame = 1.0 / 60
  static let idleDelay = 0.5
  let session = AudioSessionController()
  let nowPlaying = NowPlayingController()
  let graph = AudioGraph()
  var enhancements = PlaybackEnhancements()
  var loaded: LoadedTrack?
  var voice: Voice?
  var basePosition: TimeInterval
  var primedPosition: TimeInterval?
  var next: NextTrack?
  var transition: Transition?
  var outgoing: (voice: Voice, fade: TimeInterval)?
  var listening: ListeningSession?
  var audibleSince: TimeInterval?
  var lastTick: TimeInterval
  var loadTask: Task<Void, Never>?
  var nextTask: Task<Void, Never>?
  var measureTask: Task<Void, Never>?
  var shuffleTask: Task<Void, Never>?
  var monitor: Task<Void, Never>?
  init()
  var isPlaying: Bool
  var isActive: Bool
  var duration: TimeInterval
  var currentTime: TimeInterval
  var canSkipForward: Bool
  var canSkipToPrevious: Bool
  func play(_ track: Track, in tracks: [Track])
  func togglePlayPause()
  func resume()
  func pause()
  func stop()
  func seek(to time: TimeInterval)
  func skipForward()
  func skipBack()
  func skipToPrevious()
  func remove(_ track: Track)
```

**AudioGraph.swift** · 185
```swift
@MainActor class PlaybackDeck
  let node = AVAudioPlayerNode()
  let bus: AVAudioNodeBus
  fileprivate(set) var format: AVAudioFormat?
  init(bus: AVAudioNodeBus)
  func play()
  func play(when other: PlaybackDeck, shows time: TimeInterval)
  var volume: Double
  func halt()
  var elapsed: TimeInterval
@MainActor class AudioGraph
  private(set) var decks: [PlaybackDeck]
  init()
  var isRunning: Bool
  func rebuild()
  func start(sampleRate: Double) throws
  func pause()
  func deck(for format: AVAudioFormat) -> PlaybackDeck
  func deck(besides other: PlaybackDeck) -> PlaybackDeck
  func connect(_ deck: PlaybackDeck, format: AVAudioFormat)
  func apply(_ curve: EqualizerCurve)
```

**AudioImporter.swift** · 62
```swift
enum AudioImporter
  static let directory = …
  static let contentTypes: [UTType]
  static func copyIntoSandbox(_ url: URL) throws -> URL
```

**AudioSessionController.swift** · 121
```swift
@MainActor class AudioSessionController
  enum Event
    case interruptionBegan
    case interruptionEnded(shouldResume: Bool)
    case outputLost
    case outputChanged
    case engineConfigurationChanged
    case servicesReset
  var onEvent: ((Event) -> Void)?
  init()
  func activate() throws
  var outputInfo: OutputInfo
  var hasJustLostExternalOutput: Bool
```

**AudioStreamCache.swift** · 198
```swift
actor AudioStreamCache
  static let shared = AudioStreamCache()
  enum Stream
    case complete(URL)
    case growing(GrowingFile, duration: TimeInterval)
  func open(_ track: Track) async throws -> Stream
  func file(for track: Track) async throws -> URL
  func keep(_ tracks: [Track])
  func storedKeys() throws -> [String]
  func remove(_ track: Track)
```

**GrowingFile.swift** · 109
```swift
class GrowingFile: @unchecked Sendable
  static let pieceSize: Int64
  let url: URL
  let size: Int64
  init(url: URL, size: Int64) throws
  var failure: Error?
  func range(of piece: Int) -> Range<Int64>
  func read(at offset: Int64, count: Int, into target: UnsafeMutableRawPointer) -> Int?
  func missingPiece() -> Int?
  func write(_ data: Data, piece: Int) throws
  func fail(_ error: Error)
```

**LibraryStore.swift** · 226
```swift
@MainActor class LibraryStore: ObservableObject
  @Published private(set) var data = LibrarySnapshot()
  @Published private(set) var isBusy = false
  @Published private(set) var failedImports: [String]
  @Published private(set) var problem: L10nKey?
  @Published private(set) var summary: ImportSummary?
  @Published private(set) var backupError: L10nKey?
  @Published private(set) var importedPlaylist: PlaylistImportResult?
  @Published private(set) var playlistError: L10nKey?
  @Published private(set) var historyRevision = 0
  var onFilesImported: ((Int) -> Void)?
  var tracks: [Track]
  func reload() async
  func importFiles(_ urls: [URL]) async -> [Track]
  func delete(_ track: Track) async
  func toggle(_ id: String) async
  func restore(_ result: Result<URL, Error>) async
  func makeBackup() async -> BackupDocument?
  func createPlaylist(_ title: String) async -> String?
  func add(_ track: Track, toPlaylist id: String) async
  func queue(_ ids: [String], playlistID: String? = nil) -> [Track]
  func cover(of entries: [PlaylistEntry]) -> Track?
  func cover<IDs: Sequence>(ofSongs ids: IDs) -> Track? where IDs.Element == String
  func importPlaylist(link: String) async -> PlaylistImportResult?
  func importPlaylist(csv: URL) async -> PlaylistImportResult?
  func record(_ session: ListeningSession)
```

**LoudnessMeter.swift** · 82
```swift
enum LoudnessMeter
  static func gain(of track: Track, at url: URL) async -> Double
  static func storedGain(of track: Track) async -> Double?
  static func gain(blocks: [Double], peak: Double) -> Double
```

**NowPlayingController.swift** · 109
```swift
@MainActor class NowPlayingController
  enum Command
    case play
    case pause
    case togglePlayPause
    case next
    case previous
    case seek(TimeInterval)
    case setRepeat(RepeatMode)
    case setShuffle(Bool)
  struct Item
    let id: String
    let presentation: TrackPresentation
    let duration: TimeInterval
    let elapsed: TimeInterval
    let isPlaying: Bool
    let canSkipForward: Bool
    let shuffle: ShuffleMode
    let repeatMode: RepeatMode
  var onCommand: ((Command) -> Void)?
  init()
  func update(_ item: Item)
  func clear()
```

**PlayableSource.swift** · 85
```swift
class PlayableSource: @unchecked Sendable
  enum Content
    case file(AVAudioFile)
    case stream(StreamDecoder, duration: TimeInterval)
  let content: Content
  let format: AVAudioFormat
  let info: SourceInfo
  init(content: Content, platform: AudioPlatform?, fileKind: String?)
  var duration: TimeInterval
  var fileURL: URL?
enum AudioSourceLoader
  static func load(_ track: Track, isComplete: Bool = false) async throws -> PlayableSource
```

**PlaybackModels.swift** · 93
```swift
enum PlaybackState: Equatable
  case idle
  case preparing
  case playing
  case paused
  case interrupted
  case failed(PlaybackError)
enum PlaybackError: Error, Equatable
  case session
  case engine
  case unreadableSource
  case offline
  case notFound
  init(_ error: Error)
enum AudioPlatform: Equatable
  case youtube, soundcloud
  case local
struct SourceInfo: Equatable
  var platform: AudioPlatform?
  var fileKind: String?
  var sampleRate: Double
  var channelCount = 0
  init(expecting track: Track? = nil)
  init(platform: AudioPlatform?, fileKind: String?, sampleRate: Double, channelCount: Int)
extension AudioPlatform
  init?(_ site: OnlineSite)
struct OutputInfo: Equatable
  enum Kind
    case speaker, headphones, wireless
  var kind = Kind.speaker
  var name: String?
  var sampleRate: Double
struct TrackPresentation
  let title: String
  let artist: String
  let artwork: UIImage
```

**PlaybackQueue.swift** · 132
```swift
enum ShuffleMode: Equatable
  case off
  case normal
  case smart
  var next: ShuffleMode
enum RepeatMode: Equatable
  case off
  case all
  case one
  var next: RepeatMode
struct PlaybackQueue
  private(set) var shuffle = ShuffleMode.off
  var repeatMode = RepeatMode.off
  private(set) var list: [Track]
  private(set) var index = 0
  private(set) var revision = 0
  private(set) var isSteppingBack = false
  var playingOrder: [Track]
  var current: Track?
  var currentPosition: Int?
  subscript(index: Int) -> Track
  var following: Int?
  var skipTarget: Int?
  mutating func start(_ tracks: [Track], at position: Int)
  mutating func move(to index: Int, isBack: Bool = false)
  mutating func setShuffle(_ mode: ShuffleMode)
  mutating func apply(_ order: [Int])
  mutating func remove(_ id: Track.ID)
  mutating func clear()
```

**SleepTimer.swift** · 62
```swift
@MainActor class SleepTimer: ObservableObject
  enum Mode: Hashable, CaseIterable
    case off, quarter, half, hour, endOfTrack
    var minutes: Int?
  @Published private(set) var mode = Mode.off
  @Published private(set) var end: Date?
  var onEnd: (() -> Void)?
  var onEndOfTrack: ((Bool) -> Void)?
  var choice: Mode
  func set(_ mode: Mode)
  func trackDidEnd()
```

**SmartShuffle.swift** · 113
```swift
enum SmartShuffle
  struct Item
    let position: Int
    let plays: Int
    let lastPlayed: Int64?
    let artist: String
  static func order(of tracks: [Track], first: Int?) async throws -> [Int]
  static func weight(plays: Int, lastPlayed: Int64?, now: Int64) -> (plays: Int, age: Int)
  static func arrange(_ source: [Item], first: Int?, now: Int64) -> [Int]
  static func primaryArtist(of credit: String) -> String?
```

**SoundSettings.swift** · 103
```swift
struct EqualizerCurve: Equatable
  static let frequencies: [Double]
  static let bandRange: ClosedRange<Double>
  static let preampRange: ClosedRange<Double>
  static let flat = …
  var preamp: Double
  var bands: [Double]
enum EqualizerPreset: String, CaseIterable, Identifiable
  case music
  case bassBoosted = "bass_boosted" case club
  case vocal
  case electronic
  case rock
  case lateNight = "late_night" case custom
  var id: String
  var curve: EqualizerCurve?
  var titleKey: L10nKey
struct EqualizerSettings: Equatable
  var isEnabled = false
  var preset = EqualizerPreset.music
  var custom = EqualizerCurve.flat
  var curve: EqualizerCurve
  var active: EqualizerCurve
struct PlaybackEnhancements: Equatable
  static let crossfadeRange: ClosedRange<Double>
  static let crossfadeStep = 0.1
  static func crossfade(_ seconds: Double) -> Double
  var normalization = false
  var crossfade: TimeInterval
  var gapless = true
  var joinsTracks: Bool
  func fade(from current: TimeInterval, to next: TimeInterval, left: TimeInterval) -> TimeInterval
```

**SoundStore.swift** · 139
```swift
@MainActor class SoundStore: ObservableObject
  @Published private(set) var equalizer = EqualizerSettings()
  @Published private(set) var enhancements = PlaybackEnhancements()
  @Published private(set) var hasSaveFailed = false
  var onChange: ((EqualizerSettings, PlaybackEnhancements) -> Void)?
  func load() async
  var isEqualizerOn: Bool
  var preamp: Double
  var isNormalizationOn: Bool
  var crossfade: Double
  var isCrossfadeOn: Bool
  var isGaplessOn: Bool
  func setEqualizerEnabled(_ isEnabled: Bool)
  func select(_ preset: EqualizerPreset)
  func setPreamp(_ value: Double)
  func setBand(_ index: Int, to value: Double)
  func resetCurve()
  func setNormalization(_ isOn: Bool)
  func setCrossfade(_ seconds: TimeInterval)
  func setGapless(_ isOn: Bool)
extension Comparable
  func clamped(to range: ClosedRange<Self>) -> Self
```

**StreamDecoder.swift** · 203
```swift
class StreamDecoder: @unchecked Sendable
  struct Progress
    var end: TimeInterval
    var isLast = false
    var hasFailed = false
  let format: AVAudioFormat
  var progress: Progress
  static func open(_ file: GrowingFile) async throws -> StreamDecoder
  func prime(at time: TimeInterval) async throws
  func start(on node: AVAudioPlayerNode)
  func halt()
```

**Track.swift** · 36
```swift
struct OnlineReference: Equatable
  let site: OnlineSite
  let id: String
struct Track: Identifiable, Equatable
  enum Source: Equatable
    case file(URL)
    case online(OnlineReference)
  let id: String
  let source: Source
  let title: String
  let artist: String?
  let duration: TimeInterval
  let coverName: String?
  var coverURL: String?
  var playlistID: String?
  var site: OnlineSite?
  var artwork: UIImage?
```

**Voice.swift** · 76
```swift
@MainActor class LoadedTrack
  let track: Track
  let source: PlayableSource
  var gain: Double?
  init(track: Track, source: PlayableSource, gain: Double?)
@MainActor class Voice
  let item: LoadedTrack
  let deck: PlaybackDeck
  let start: TimeInterval
  let origin: TimeInterval
  var level: Double
  init(_ item: LoadedTrack, on deck: PlaybackDeck, start: TimeInterval, origin: TimeInterval = 0, level: Double)
  var position: TimeInterval
  var duration: TimeInterval
  func schedule(onEnd: @escaping @Sendable () -> Void)
  func halt()
struct ListeningSession
  let track: Track
  let startedAt: Date
  var seconds: TimeInterval
```

### Sone/Core/Database/

**BackupExporter.swift** · 77
```swift
enum BackupExporter
  static func create() async throws -> URL
  static func name(for date: Date) -> String
extension LibraryDatabase
struct BackupDocument: FileDocument
  static let readableContentTypes: [UTType]
  let file: URL
  init(file: URL)
  init(configuration: ReadConfiguration) throws
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper
```

**BackupImporter.swift** · 172
```swift
extension UTType
  static let soneBackup = …
struct ImportSummary
  let playlists, favorites, subscriptions, history, eqKeys: Int
enum BackupImporter
  static let fileExtension = "sonebackup"
  static let contentTypes: [UTType]
  static func isBackup(_ url: URL) -> Bool
  static func load(_ source: URL) async throws -> ImportSummary
extension LibraryDatabase
```

**LibraryCatalog.swift** · 68
```swift
struct LibraryAlbum: Identifiable, Hashable
  let id: String
  let title: String
  let artist: String
  var trackIDs: [String]
struct LibraryArtist: Identifiable, Equatable
  let id: String
  let name: String
  var trackIDs: [String]
extension LibraryDatabase
  func albums() throws -> [LibraryAlbum]
  func artists() throws -> [LibraryArtist]
  func page(of id: String) throws -> URL?
  func releaseDate(of id: String) throws -> String?
```

**LibraryRepository.swift** · 195
```swift
struct LibraryItem: Identifiable
  let id: String
  let title: String
  let artist: String
  let playable: Track?
struct PlaylistEntry
  let trackID: String
  let position: Int64
  let addedAt: Int64
struct LibraryPlaylist: Identifiable
  let id: String
  let title: String
  var entries: [PlaylistEntry]
struct LibrarySnapshot
  var items: [String: LibraryItem]
  var tracks: [Track]
  var favorites: [String]
  var playlists: [LibraryPlaylist]
extension LibraryDatabase
  func snapshot() throws -> LibrarySnapshot
  func toggleFavorite(_ id: String) throws -> [String]
  func savedTracks() throws -> [SQLRow]
  func savedCollections() throws -> [SQLRow]
  func history() throws -> [SQLRow]
  func record(_ session: ListeningSession) throws
  func playStatistics(_ ids: [String]) throws -> [(plays: Int, lastPlayed: Int64?, artist: String)]
  func loudness(of id: String) throws -> Double?
  func saveLoudness(_ gain: Double, of id: String) throws
  func cacheLimit() throws -> Int64
  func soundSettings() throws -> (EqualizerSettings, PlaybackEnhancements)
  func saveSound(_ equalizer: EqualizerSettings, _ enhancements: PlaybackEnhancements) throws
  func readEQ(_ db: SQLite) throws -> EqualizerSettings
```

**LocalLibraryScanner.swift** · 170
```swift
enum CoverCache
  static let directory = …
  static func image(_ name: String) -> UIImage?
  static func save(_ data: Data) -> String?
struct ScannedAudio
  let path, stamp: String
  let fields: [String?]?
enum LocalLibraryScanner
  static let formats = Set(["flac","mp3","m4a","wav"])
  static var root: URL
  static func url(_ path: String) -> URL?
  static func scan() async throws -> (LibrarySnapshot, [String])
extension LibraryDatabase
  func fileIndex() throws -> [String: SQLRow]
  func synchronize(_ records: [ScannedAudio]) throws
```

**OnlineLibrary.swift** · 167
```swift
extension LibraryDatabase
  static let trackColumns = """
  static func track(_ row: SQLRow) -> Track?
  func tracks(_ ids: [String]) throws -> [Track]
  func store(_ songs: [OnlineTrack]) throws -> [Track]
  func insert(_ songs: [OnlineTrack], isPreview: Bool, into db: SQLite) throws -> [String]
  func removeUnusedPreviews() throws
  struct LibraryHit
    let track: Track
    let print: SongPrint
    let rank: Int
  func search(_ query: [String]) throws -> [LibraryHit]
  func resolvedPage(of id: String) throws -> String?
  func soundCloudPage(title: String, artist: String, duration: TimeInterval) throws -> String?
  func saveResolved(_ page: String, cover: String?, duration: TimeInterval, of id: String) throws
  func album(of id: String) throws -> String
  func lyrics(of id: String) throws -> Lyrics?
  func save(_ lyrics: Lyrics, of track: Track) throws
```

**PlaylistRepository.swift** · 77
```swift
struct PlaylistImportResult: Equatable
  let playlistID: String
  let title: String
  let added: Int
  let total: Int
  let isPartial: Bool
extension LibraryDatabase
  func createPlaylist(_ title: String) throws -> String
  func add(_ track: String, toPlaylist id: String) throws
  func save(_ playlist: ImportedPlaylist) throws -> PlaylistImportResult
```

**SQLite.swift** · 139
```swift
enum LibraryFailure: Error
  case sqlite(Int32), invalid, newer, missingResource
typealias SQLRow = [String: String]
class SQLite
  init(_ path: String, readOnly: Bool = false) throws
  func script(_ sql: String) throws
  func rows(_ sql: String, _ args: [String?] = []) throws -> [SQLRow]
  func transaction<T>(_ block: () throws -> T) throws -> T
  func version() throws -> Int
  func check() throws
  func migrate() throws
actor LibraryDatabase
  static let shared = LibraryDatabase()
  func open() throws -> SQLite
```

### Sone/Core/Localization/

**AppLanguage.swift** · 38
```swift
enum AppLanguage: String, CaseIterable, Identifiable
  case ru
  case de
  case en
  var id: String
  var nativeName: String
  var locale: Locale
  var strings: [L10nKey: String]
  static var deviceDefault: AppLanguage
```

**L10nKey.swift** · 336
```swift
enum L10nKey: String, CaseIterable
  // 292 cases, see the file
```

**LocalizationManager.swift** · 111
```swift
@MainActor class LocalizationManager: ObservableObject
  @Published var language: AppLanguage
  init(defaults: UserDefaults = .standard)
  var locale: Locale
  subscript(_ key: L10nKey) -> String
  func title(of track: Track) -> String
  func artist(of track: Track) -> String
  func title(of platform: AudioPlatform) -> String
  func summary(of result: PlaylistImportResult) -> String
  func summary(of result: ImportSummary) -> String
  func sampleRate(_ hertz: Double) -> String
  func signedNumber(_ value: Double) -> String
  func decibels(_ value: Double) -> String
  func seconds(_ value: Double) -> String
  func channels(_ count: Int) -> String
```

### Sone/Core/Network/

**ArtistProfiles.swift** · 44
```swift
struct ArtistProfile: Equatable
  enum Text: Equatable
    case biography(Biography)
    case missing
    case failed
  let artist: DeezerArtist?
  let text: Text
actor ArtistProfiles
  static let shared = ArtistProfiles()
  func profile(of name: String, language: String) async -> ArtistProfile
```

**Deezer.swift** · 192
```swift
struct DeezerArtist: Identifiable, Equatable
  let id: Int64
  let name: String
  let cover: String?
  let fans: Int64
  var photo: String?
struct DeezerRelease: Hashable
  let id: Int64
  let title: String
  let cover: String?
  let date: String?
  let type: String
struct DeezerSong: Equatable
  let id: Int64
  let artist: String
  let title: String
  let album: String
  let cover: String?
  let duration: Int64
  var date: String?
struct DeezerCatalog
  let artist: DeezerArtist
  let releases: [DeezerRelease]
  let popular: [DeezerSong]
  let related: [DeezerArtist]
enum Deezer
  static func get(_ path: String, _ query: [(String, String)] = [], language: String? = nil) async throws -> JSON
  static func rows(_ path: String, _ query: [(String, String)] = [], limit: Int) async throws -> [JSON]
  static func artist(_ name: String, id: Int64?) async throws -> DeezerArtist?
  static func artistID(_ name: String) async throws -> Int64?
  static func related(_ id: Int64, limit: Int) async throws -> [DeezerArtist]
  static func artist(_ row: JSON) -> DeezerArtist?
  static func catalog(_ name: String, id: Int64?, today: String) async throws -> DeezerCatalog?
  static func releases(_ artist: Int64, pages: Int = 1) async throws -> [DeezerRelease]
  static func newestFirst(_ releases: [DeezerRelease]) -> [DeezerRelease]
  static func songs(of release: Int64, limit: Int = 100) async throws -> [DeezerSong]
  static func playlist(_ kind: PlaylistLink.Kind, _ id: String, key: String) async throws -> ImportedPlaylist
  static func top(_ artist: Int64, limit: Int) async throws -> [DeezerSong]
  static func songs(of release: DeezerRelease, limit: Int) async throws -> [DeezerSong]
  static func song(_ row: JSON, album: JSON) -> DeezerSong?
extension DeezerSong
  var track: OnlineTrack
```

**ExportifyCSV.swift** · 133
```swift
enum ExportifyCSV
  enum Failure: Error
    case tooLarge, unreadable, noSongs
  static let sizeLimit = 16 * 1024 * 1024
  static func tracks(_ data: Data) throws -> [OnlineTrack]
```

**FragmentedAudio.swift** · 278
```swift
struct FragmentedAudio
  struct Fragment
    var offset: Int64
    var sizes: [UInt32]
    var durations: [UInt32]
  static let headLength: Int64
  let header: Data
  let duration: TimeInterval
  init(initialization: Data, fragments: [Fragment], mediaSize: Int64) throws
  static func defaults(_ initialization: Data) -> (duration: UInt32, size: UInt32)
  static func fragment(_ head: Data, at start: Int64, defaults: (duration: UInt32, size: UInt32), needed: inout Int64?) throws -> Fragment?
  static func index(_ sidx: Data, end: Int64) throws -> [Range<Int64>]
```

**HTTP.swift** · 139
```swift
enum OnlineFailure: Error, Equatable
  case refused(Int)
  case rateLimited
  case unavailable
  case noMatch
  case unexpected
  var isExpiredLink: Bool
enum HTTP
  static let browser = …
  static func data(_ request: URLRequest) async throws -> Data
  static func destination(of request: URLRequest) async throws -> URL?
  static func json(_ url: URL) async throws -> JSON
  static func bytes(_ range: Range<Int64>, of url: URL, headers: [String: String]) async throws -> (Data, total: Int64)
  static func url(_ address: String, _ query: [(String, String)]) throws -> URL
struct JSON
  init(_ data: Data) throws
  subscript(_ key: String) -> JSON
  var list: [JSON]
  var int: Int64?
  var double: Double?
  var isTrue: Bool
  var string: String?
extension Sequence where Element: Sendable
  func concurrentMap<T: Sendable>(limit: Int = 8, _ transform: @escaping @Sendable (Element) async throws -> T) async throws -> [T]
extension Result where Failure == Error
  init(_ work: () async throws -> Success) async
```

**Lyrics.swift** · 136
```swift
struct Lyrics: Equatable
  var synced: String?
  var plain: String?
  var isEmpty: Bool
enum LRCLIB
  static func lyrics(artist: String, title: String, album: String, duration: TimeInterval) async throws -> Lyrics?
struct LyricLine: Identifiable, Equatable
  let id: Int
  let time: TimeInterval?
  let text: String
enum LyricsParser
  static func lines(_ text: String) -> [LyricLine]
  static func activeLine(_ lines: [LyricLine], at time: TimeInterval) -> Int?
enum LyricsLoader
  static func lyrics(for track: Track) async throws -> Lyrics?
```

**OnlineSearch.swift** · 42
```swift
enum OnlineSearch
  static let sites: [OnlineSite]
  struct Results
    var all: [Track]
    var failed: [OnlineSite]
  static func tracks(_ query: String, on site: OnlineSite) async throws -> [OnlineTrack]
  static func search(_ query: String, library: [LibraryDatabase.LibraryHit]) async throws -> Results
```

**OnlineTrack.swift** · 68
```swift
enum OnlineSite: String, CaseIterable
  case youtube, soundcloud, deezer, spotify
  var hasAudio: Bool
struct OnlineTrack: Equatable
  let site: OnlineSite
  let id: String
  let page: String
  var title: String
  var artist: String
  var album: String
  let duration: TimeInterval
  let cover: String?
  var hasGenericCover = false
extension OnlineTrack
  init(youtube id: String, title: String, channel: String, duration: TimeInterval)
  init(soundcloud id: String, page: String, title: String, artist: String?, user: String, duration: TimeInterval, cover: String?)
```

**PlaylistImporter.swift** · 144
```swift
struct ImportedPlaylist
  let key: String
  let title: String
  let tracks: [OnlineTrack]
  var isPartial = false
enum PlaylistImportFailure: Error, Equatable
  case link
  case file
  case empty
enum PlaylistImporter
  static let contentTypes: [UTType]
  static let limit = 2000
  static func isCSV(_ url: URL) -> Bool
  static func load(_ text: String) async throws -> ImportedPlaylist
  static func load(csv source: URL) throws -> ImportedPlaylist
  static func playlist(csv data: Data, name: String) throws -> ImportedPlaylist
enum Spotify
  static func playlist(_ kind: PlaylistLink.Kind, _ id: String, key: String) async throws -> ImportedPlaylist
```

**PlaylistLink.swift** · 117
```swift
enum PlaylistLink: Equatable
  enum Kind: String
    case track, playlist, album
  case youtubePlaylist(String)
  case youtubeVideo(String)
  case soundcloud(String)
  case spotify(Kind, String)
  case deezer(Kind, String)
  init?(_ text: String)
  var canonical: String
  static func resolve(_ text: String) async throws -> PlaylistLink?
  static func isSpotifyID(_ id: String) -> Bool
```

**ReleaseDates.swift** · 66
```swift
actor ReleaseDates
  static let shared = ReleaseDates()
  func date(of track: Track) async -> String?
```

**RemoteAudio.swift** · 60
```swift
struct RemoteAudio
  enum Origin: Equatable
    case youtube(id: String, client: Int)
    case soundcloud(id: String)
  struct Part
    var url: URL
    let size: Int64
  static let sizeLimit: Int64
  var origin: Origin
  let fileExtension: String
  let duration: TimeInterval
  let header: Data
  var parts: [Part]
  var requestHeaders: [String: String]
  var size: Int64
  func bytes(_ range: Range<Int64>) async throws -> Data
  func renewed() async throws -> RemoteAudio
```

**RemoteCovers.swift** · 66
```swift
enum RemoteCovers
  static func isAllowed(_ address: String) -> Bool
  static func stored(_ address: String) -> UIImage?
  static func load(_ address: String) async -> UIImage?
```

**SongRanking.swift** · 104
```swift
struct SongPrint
  init(artist: String, title: String, duration: TimeInterval)
  func matches(_ other: SongPrint) -> Bool
enum SongRanking
  static func rank(_ lists: [[OnlineTrack]], query: [String], known: [SongPrint], matching: Int) -> [OnlineTrack]
  static func candidates(_ tracks: [OnlineTrack], artist: String, title: String, duration: TimeInterval) -> [OnlineTrack]
  static let tolerance: TimeInterval
```

**SongResolver.swift** · 88
```swift
enum SongResolver
  static func audio(for track: Track) async throws -> RemoteAudio
  static func platform(of track: Track) async -> AudioPlatform?
```

**SongText.swift** · 177
```swift
enum SongText
  static func fold(_ text: String) -> String
  static func words(_ text: String) -> [String]
  static func split(_ text: String) -> [String]
  static func bareTitle(_ title: String) -> String
struct Credits
  init(_ credits: [String] = [])
  static func key(_ name: String) -> String
  static func primary(_ credit: String) -> String?
  func split(_ credit: String) -> [String]
```

**SoundCloud+Audio.swift** · 158
```swift
extension SoundCloud
  struct Format
    let address: String
    let isSegmented: Bool
    let isMP3: Bool
  static func formats(_ entry: JSON) -> [Format]
  func audio(_ track: String) async throws -> RemoteAudio
  func renew(_ audio: RemoteAudio, id: String) async throws -> RemoteAudio
```

**SoundCloud.swift** · 125
```swift
actor SoundCloud
  static let shared = SoundCloud()
  static let api = "https://api-v2.soundcloud.com"
  func search(_ query: String) async throws -> [OnlineTrack]
  func playlist(_ address: String) async throws -> ImportedPlaylist
  func get(_ path: String, _ query: [(String, String)]) async throws -> JSON
```

**Wikipedia.swift** · 117
```swift
struct Biography: Equatable
  let text: String
  let page: URL?
enum Wikipedia
  static func biography(of name: String, language: String) async throws -> Biography?
```

**YouTube+Audio.swift** · 120
```swift
extension YouTube
  func audio(_ id: String) async throws -> RemoteAudio
  func renew(_ audio: RemoteAudio, id: String, after client: Int) async throws -> RemoteAudio
```

**YouTube.swift** · 207
```swift
actor YouTube
  static let shared = YouTube()
  struct Client
    let name: String
    let version: String
    let userAgent: String
    let device: [String: Any]
  static let clients: [Client]
  func search(_ query: String) async throws -> [OnlineTrack]
  func published(_ id: String) async throws -> String?
  func playlist(_ id: String, key: String) async throws -> ImportedPlaylist
  func single(_ id: String, key: String) async throws -> ImportedPlaylist
  static func isID(_ id: String) -> Bool
  func post(_ path: String, _ fields: [String: Any], as client: Client) async throws -> JSON
```

### Sone/Core/Recommendations/

**Dislikes.swift** · 56
```swift
struct Dislike: Identifiable, Equatable
  let type: String
  let key: String
  let title: String
  let artist: String
  var id: String
  var isArtist: Bool
extension LibraryDatabase
  func dislike(_ id: String, blockArtist: Bool) throws
  func removeDislike(_ entry: Dislike) throws
  func dislikes() throws -> [Dislike]
```

**MixProfile.swift** · 146
```swift
enum MixText
  struct SongKey: Hashable
    let artist: String
    let title: String
    var stored: String
  static func artistKey(_ credit: String) -> String
  static func artistKeys(_ credit: String) -> [String]
  static func key(_ artist: String, _ title: String) -> SongKey
struct HiddenMusic
  var artists: Set<String>
  var songs: Set<String>
  func covers(artist: String, title: String) -> Bool
struct MixProfile
  var artists: [String]
  var excluded: Set<String>
  var blocked: Set<MixText.SongKey>
  var known: [MixText.SongKey: String]
  var offline: [String]
  var hidden = HiddenMusic()
  func allows(artist: String, title: String) -> Bool
extension LibraryDatabase
  func hiddenMusic() throws -> HiddenMusic
  func mixProfile(cached: [String]) throws -> MixProfile
  func store(_ songs: [DeezerSong], profile: MixProfile) throws -> [String]
  func save(_ song: DeezerSong, profile: MixProfile, in db: SQLite) throws -> String?
```

**Mixes.swift** · 191
```swift
enum MixKind: String, CaseIterable, Identifiable
  case daily, weekly, releases
  var id: String
struct Mix: Identifiable
  let kind: MixKind
  let tracks: [Track]
  var id: MixKind
struct MixPicks
  var familiar: [DeezerSong]
  var related: [DeezerSong]
  var releases: [DeezerSong]
  func select(_ kind: MixKind, for profile: MixProfile) -> [DeezerSong]
extension MixPicks
  static func load(for profile: MixProfile, top: Bool, fresh: Bool, calendar: MixCalendar) async throws -> MixPicks
struct MixCalendar
  let today: String
  let oldest: String
  let day: Int
extension LibraryDatabase
  func calendar() throws -> MixCalendar
  func mixes() throws -> [Mix]
  func dueMixes() throws -> [MixKind]
  func mixRevision() throws -> String?
  func save(_ picks: MixPicks, as kinds: [MixKind], profile: MixProfile, revision: String?) throws -> Bool
```

**RecommendationStore.swift** · 242
```swift
@MainActor class RecommendationStore: ObservableObject
  @Published private(set) var mixes: [Mix]
  @Published private(set) var releases: [FollowedRelease]
  @Published private(set) var subscriptions: [Subscription]
  @Published private(set) var dislikes: [Dislike]
  @Published private(set) var isRefreshing = false
  @Published private(set) var isCheckingReleases = false
  @Published private(set) var problem: L10nKey?
  func isDisliked(_ track: Track) -> Bool
  func isFollowed(_ name: String, id: Int64?) -> Bool
  func refresh(force: Bool = false) async
  func checkReleases() async
  func dislike(_ track: Track, blockArtist: Bool = false) async -> Bool
  func remove(_ entry: Dislike) async
  func allow(_ track: Track) async
  func toggleSubscription(_ name: String, id: Int64?, cover: String?) async
  func markRead(_ release: FollowedRelease) async
  func markAllRead() async
struct ArtistPage
  var artist: DeezerArtist?
  var popular: [Track]
  var releases: [DeezerRelease]
  var related: [DeezerArtist]
  var library: [Track]
  var isOffline = false
enum CatalogLoader
  static func artist(_ link: ArtistLink) async throws -> ArtistPage
  static func tracks(of release: DeezerRelease) async throws -> [Track]
  static func tracks(_ songs: [DeezerSong]) async throws -> [Track]
```

**Subscriptions.swift** · 208
```swift
struct Subscription: Identifiable, Equatable
  let key: String
  let name: String
  let deezerID: Int64?
  let cover: String?
  var id: String
struct FollowedRelease: Identifiable, Equatable
  let release: DeezerRelease
  let artist: String
  let artistID: Int64?
  let isUnread: Bool
  var id: Int64
struct WatchedArtist
  let key: String
  let name: String
  var deezerID: Int64?
  let isSubscribed: Bool
extension LibraryDatabase
  func subscriptions() throws -> [Subscription]
  func subscription(_ key: String, deezerID: Int64?) throws -> Subscription?
  func subscribe(_ name: String, deezerID: Int64?, cover: String?) throws
  func unsubscribe(_ key: String) throws
  func credits() throws -> Credits
  func librarySongs(of name: String) throws -> [Track]
  func watchedArtists(profile: MixProfile) throws -> [WatchedArtist]
  func dueArtists(_ watched: [WatchedArtist], force: Bool = false) throws -> [WatchedArtist]
  func save(_ found: (artist: DeezerArtist, releases: [DeezerRelease])?, for watched: WatchedArtist) throws
  func cleanReleases(watched: [WatchedArtist]) throws
  func releaseFeed(watched: [WatchedArtist], limit: Int = 100) throws -> [FollowedRelease]
  func markRead(_ release: Int64) throws
  func markAllRead() throws
```

### Sone/Core/Theme/

**Appearance.swift** · 25
```swift
enum Appearance: String, CaseIterable, Identifiable
  case dark
  case light
  case system
  var id: String
  var titleKey: L10nKey
  var interfaceStyle: UIUserInterfaceStyle
```

**AppearanceStore.swift** · 162
```swift
struct WallpaperLook: Equatable
  enum Content
    case picture(UIImage)
    case photo(UIImage)
    case drawing(WallpaperPalette)
    case color(RGB)
  let id: Int
  let content: Content
  static func == (left: WallpaperLook, right: WallpaperLook) -> Bool
@MainActor class AppearanceStore: ObservableObject
  @Published var wallpaper: Wallpaper
  @Published var isAdaptive: Bool
  @Published var smoothing: WallpaperSmoothing
  @Published private(set) var photo: WallpaperPhoto?
  @Published private(set) var crop: WallpaperCrop
  @Published private(set) var look: WallpaperLook
  @Published private(set) var accent: RGB
  init(defaults: UserDefaults = .standard)
  func show(_ scheme: ColorScheme)
  func show(_ tones: CoverTones?)
  func loadPhoto() async
  func setPhoto(_ image: UIImage, crop: WallpaperCrop) async throws
  func setCrop(_ crop: WallpaperCrop)
  func reset()
```

**ColorSampler.swift** · 101
```swift
enum ColorSampler
  struct Result: Equatable
    let accent: RGB?
    let brightness: Double
    let tones: CoverTones
  static func sample(_ image: UIImage) -> Result?
```

**CoverTones.swift** · 146
```swift
struct CoverTones: Hashable
  let shadow: LCH
  let midtone: LCH
  let highlight: LCH
  static let graphite: CoverTones
  init(pixels: [RGB])
struct ToneCurve
  init(_ tones: CoverTones, isDark: Bool)
  func color(at place: Double) -> LCH
```

**GlassSurface.swift** · 122
```swift
struct GlassGroup<Content: View>: View
  let spacing: CGFloat
  @ViewBuilder let content: () -> Content
  var body: some View
extension View
  func withoutTopEdgeEffect() -> some View
  func glassSheet() -> some View
  func glassSurface<S: InsettableShape>(in shape: S, interactive: Bool = false) -> some View
  func glassPanel() -> some View
  func insetSurface<S: Shape>(in shape: S) -> some View
```

**LCH.swift** · 74
```swift
struct LCH: Hashable
  var lightness: Double
  var chroma: Double
  var hue: Double
  static let degree = Double.pi / 180
  init(_ lightness: Double, _ chroma: Double, _ hue: Double)
  init(_ color: RGB)
  var rgb: RGB
  static func turn(from: Double, to: Double) -> Double
```

**Metrics.swift** · 42
```swift
enum Metrics
  static let margin: CGFloat
  static let gap: CGFloat
  static let sectionSpacing: CGFloat
  static let panelRadius: CGFloat
  static let cardRadius: CGFloat
  static let coverRadius: CGFloat
  static let touchTarget: CGFloat
enum Motion
  static let snappy = Animation.spring(response: 0.3, dampingFraction: 0.86)
  static let smooth = Animation.spring(response: 0.42, dampingFraction: 1)
  static let bouncy = Animation.spring(response: 0.42, dampingFraction: 0.74)
  static let reveal = Animation.easeOut(duration: 0.25)
  static let backdrop = Animation.easeInOut(duration: 0.7)
  static let lyrics = Animation.spring(response: 0.6, dampingFraction: 1)
  static let follow = …
  static func release(velocity: CGFloat, distance: CGFloat) -> Animation
  static func projected(_ distance: CGFloat, velocity: CGFloat) -> CGFloat
```

**PlaceholderArtwork.swift** · 75
```swift
@MainActor enum PlaceholderArtwork
  static func image(for track: Track?) -> UIImage
```

**RGB.swift** · 77
```swift
struct RGB: Hashable
  var red: Double
  var green: Double
  var blue: Double
  init(red: Double, green: Double, blue: Double)
  init(_ hex: UInt32)
  static let white = RGB(0xFFFFFF)
  static let black = RGB(0x000000)
  var color: Color
  var luminance: Double
  func contrast(with other: RGB) -> Double
  func mixed(with other: RGB, amount: Double) -> RGB
  func toned(to range: ClosedRange<Double>) -> RGB
  func readable(on background: RGB, ratio: Double = 4.5) -> RGB
```

**ThemeManager.swift** · 99
```swift
@MainActor class ThemeManager: ObservableObject
  @Published var appearance: Appearance
  @Published var wallpaperAccent = Wallpaper.standard.accent
  @Published private(set) var cover: ColorSampler.Result?
  init(defaults: UserDefaults = .standard)
  func applyAppearance()
  var coverTones: CoverTones?
  func clearCover()
  func updateCover(_ artwork: UIImage, key: String)
  func accent(for scheme: ColorScheme) -> Color
  func onAccent(for scheme: ColorScheme) -> Color
```

**UIImage+Downscale.swift** · 22
```swift
extension UIImage
  func downscaled(toLongSide limit: CGFloat) -> UIImage?
```

**Wallpaper.swift** · 113
```swift
enum Wallpaper: String, CaseIterable, Identifiable
  case standard, waves, liquidSilk, geometry, aurora, paper
  case plain
  case graphite, silk, dunes, moss
  case photo
  static let presets: [Wallpaper]
  var id: String
  var titleKey: L10nKey
  var accent: RGB
  func picture(isDark: Bool) -> URL?
  static func plainColor(isDark: Bool) -> RGB
  func palette(isDark: Bool) -> WallpaperPalette?
struct WallpaperPalette: Equatable
  let base: RGB
  let middle: RGB
  let light: RGB
  let hasRidges: Bool
  init(base: UInt32, middle: UInt32, light: UInt32, hasRidges: Bool)
  func repainted(_ curve: ToneCurve, isDark: Bool) -> WallpaperPalette
```

**WallpaperCrop.swift** · 48
```swift
struct WallpaperCrop: Codable, Equatable
  var zoom: Double
  var x: Double
  var y: Double
  func frame(of photo: CGSize, in size: CGSize) -> CGRect
enum WallpaperSmoothing: String, CaseIterable, Identifiable
  case off, light, strong
  var id: String
  var titleKey: L10nKey
  var spread: Double
```

**WallpaperPainter.swift** · 202
```swift
actor WallpaperPainter
  struct Request
    let wallpaper: Wallpaper
    let photo: WallpaperPhoto?
    let isDark: Bool
    let smoothing: WallpaperSmoothing
    let tones: CoverTones?
  func paint(_ request: Request) -> WallpaperLook.Content
```

**WallpaperPhotoStore.swift** · 67
```swift
struct WallpaperPhoto: Equatable
  struct Tone
    let shift: Double
    func apply(_ value: Double) -> Double
    static let contrast = 0.9
  let id = UUID()
  let image: UIImage
  let accent: RGB?
  let brightness: Double
  static func == (left: WallpaperPhoto, right: WallpaperPhoto) -> Bool
  func tone(isDark: Bool) -> Tone
enum WallpaperPhotoStore
  static func open(_ data: Data) throws -> UIImage
  static func save(_ image: UIImage) throws -> WallpaperPhoto
  static func load() -> WallpaperPhoto?
  static func delete()
```

**WallpaperPixels.swift** · 154
```swift
struct PixelPlane
  let width: Int
  let height: Int
  var values: [UInt16]
  mutating func soften(spread: Double)
struct BrightnessLevels
  let low: Double
  let high: Double
  let median: Double
  init(pixels: [UInt8])
struct ToneTable
  static let count = 4096
  let values: [UInt16]
  static func middle(isDark: Bool) -> Double
  init(_ curve: ToneCurve, levels: BrightnessLevels, isDark: Bool)
enum Dither
  static let side = 64
  static let noise: [UInt32]
  static func round(_ value: UInt16, _ threshold: UInt32) -> UInt8
```

## SharedUI

### Sone/SharedUI/

**AppBackground.swift** · 83
```swift
struct AppBackground: View
  var body: some View
struct PlayerBackdrop: View
  var body: some View
```

**AvatarView.swift** · 65
```swift
struct AvatarView: View
  let size: CGFloat
  var body: some View
struct ProfileButton: View
  var body: some View
```

**CoverShelf.swift** · 95
```swift
struct CoverShelf<Item: Identifiable, Card: View>: View
  let items: [Item]
  @ViewBuilder let card: (Item) -> Card
  var body: some View
struct CoverCard: View
  let track: Track?
  let title: String
  let subtitle: String
  var isRound = false
  var isNew = false
  var width: CGFloat?
  var body: some View
enum CardGrid
  static let columns = …
struct CompactCard: View
  let track: Track?
  let title: String
  var isGlass = true
  var body: some View
extension Track
  static func picture(_ address: String?, seed: String) -> Track
```

**CoverView.swift** · 57
```swift
struct CoverView: View
  let track: Track?
  var cornerRadius: CGFloat
  var showsProgress = false
  var body: some View
```

**Crossfade.swift** · 38
```swift
struct Crossfade<Value: Equatable, Content: View>: View
  init(_ value: Value, @ViewBuilder content: @escaping (Value) -> Content)
  var body: some View
```

**DirectionalPan.swift** · 118
```swift
struct PanValue: Equatable
  let start: CGPoint
  let translation: CGPoint
  let velocity: CGPoint
  var location: CGPoint
struct DirectionalPan: UIGestureRecognizerRepresentable
  enum Axis
    case horizontal, vertical
  let axis: Axis
  var isExclusive = false
  var canBegin: (PanValue, UIView?) -> Bool
  let onChange: (PanValue) -> Void
  let onEnd: (PanValue?) -> Void
  func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator
  func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer
  func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context)
  func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context)
  @MainActor class Coordinator: NSObject, UIGestureRecognizerDelegate
    var pan: DirectionalPan
    init(pan: DirectionalPan, converter: CoordinateSpaceConverter)
    func value(of recognizer: UIPanGestureRecognizer) -> PanValue
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool
extension UIView
  var usesSidewaysTouches: Bool
  var isScrolledToTop: Bool
```

**LensBar.swift** · 169
```swift
struct LensBar<Item: Hashable, Cell: View>: View
  init(items: [Item], selection: Item?, height: CGFloat, lean: CGFloat = 0, isEnabled: @escaping (Item) -> Bool = { _ in true }, onSelect: @escaping (Item) -> Void, @ViewBuilder cell: @escaping (Item, Bool) -> Cell)
  var body: some View
struct LensPicker<Item: Hashable>: View
  let title: String
  var selection: Item
  let items: [Item]
  let name: (Item) -> String
  var body: some View
```

**PressableButtonStyle.swift** · 25
```swift
struct PressableButtonStyle: ButtonStyle
  var isHaptic = false
  func makeBody(configuration: Configuration) -> some View
extension ButtonStyle where Self == PressableButtonStyle
  static var pressable: PressableButtonStyle
  static func pressable(haptic: Bool) -> PressableButtonStyle
```

**RoundGlassButton.swift** · 60
```swift
struct RoundGlassButton: View
  let symbolName: String
  let title: String
  var shift: CGFloat
  let action: () -> Void
  var body: some View
struct RoundShareButton: View
  let url: URL?
  let text: String
  let title: String
  var body: some View
```

**ScreenEnvironment.swift** · 81
```swift
enum TabPresence
  case hidden
  case beside
  case shown
extension EnvironmentValues
  var tabPresence: TabPresence
  var isActiveTab: Bool
  var barHeight: CGFloat
extension UIApplication
  func endEditing()
extension View
  func tabEntrance() -> some View
  func clearsBars() -> some View
  func dismissesKeyboard() -> some View
```

**ScreenScaffold.swift** · 194
```swift
struct ScreenScaffold<Content: View>: View
  let title: String
  let content: Content
  init(title: String, @ViewBuilder content: () -> Content)
  var body: some View
struct TabScaffold<Actions: View, Content: View>: View
  let tab: AppTab
  let title: String
  let actions: Actions
  let content: Content
  init(_ tab: AppTab, title: String, @ViewBuilder actions: () -> Actions, @ViewBuilder content: () -> Content)
  var body: some View
struct SectionView<Accessory: View, Content: View>: View
  let title: String
  let accessory: Accessory
  let content: Content
  init(_ title: String, @ViewBuilder accessory: () -> Accessory, @ViewBuilder content: () -> Content)
  var body: some View
extension SectionView where Accessory == EmptyView
  init(_ title: String, @ViewBuilder content: () -> Content)
struct SectionLink: View
  let title: String
  let route: AppRoute
  var body: some View
struct RefreshButton: View
  let isRunning: Bool
  let action: () -> Void
  var body: some View
struct AccentButton: View
  let title: String
  let symbolName: String
  let action: () -> Void
  var body: some View
```

**SettingControls.swift** · 76
```swift
struct ValueSlider: View
  let title: String
  let valueText: String
  var hint: String?
  var value: Double
  let range: ClosedRange<Double>
  var step = 0.5
  var body: some View
struct HintedToggle: View
  let title: String
  let hint: String
  var isOn: Bool
  var body: some View
struct TransitionControls: View
  var body: some View
```

**StateViews.swift** · 81
```swift
struct EmptyStateView: View
  let symbolName: String
  let title: String
  let text: String
  var retry: (() -> Void)?
  var body: some View
struct LoadingRows: View
  var count = 6
  var body: some View
```

**TabBar.swift** · 85
```swift
extension AppTab
  var titleKey: L10nKey
  var symbolName: String
struct TabBar: View
  static let maxWidth: CGFloat
  static let margin: CGFloat
  init(pager: TabPager)
  var body: some View
```

**TrackMenu.swift** · 136
```swift
extension OnlineSite
  var title: String
struct TrackMenu: View
  let track: Track
  var linksArtist = true
  var onDelete: ((Track) -> Void)?
  var body: some View
struct DislikeButton: View
  let track: Track
  var skips = false
  var body: some View
extension RecommendationStore
  func hide(_ track: Track, blockArtist: Bool, from audio: AudioEngineManager, skips: Bool) async
```

**TrackRow.swift** · 71
```swift
struct TrackRow: View
  let track: Track
  let queue: [Track]
  var linksArtist = true
  var onDelete: ((Track) -> Void)?
  var body: some View
```

**WallpaperView.swift** · 123
```swift
struct WallpaperView: View
  var body: some View
struct CroppedPhoto: View
  let image: UIImage
  let crop: WallpaperCrop
  var body: some View
struct WallpaperPresetView: View
  let palette: WallpaperPalette
  var body: some View
```

## Features

### Sone/Features/Home/

**HomeScreen.swift** · 155
```swift
struct HomeScreen: View
  var body: some View
```

### Sone/Features/Library/

**CategoryScreen.swift** · 277
```swift
struct CategoryScreen: View
  let category: LibraryCategory
  var body: some View
struct AlbumScreen: View
  let album: LibraryAlbum
  var body: some View
struct LibraryList: View
  let ids: [String]
  let symbolName: String
  var playlistID: String?
  var onDelete: ((Track) -> Void)?
  var body: some View
```

**LibraryLayoutStore.swift** · 85
```swift
enum LibraryCategory: String, CaseIterable, Identifiable, Codable
  case favorites, playlists, artists, albums, songs, downloaded
  var id: String
  var titleKey: L10nKey
  var symbolName: String
@MainActor class LibraryLayoutStore: ObservableObject
  struct Entry: Identifiable, Equatable, Codable
    let category: LibraryCategory
    var isVisible: Bool
    var id: String
  static let standard = …
  @Published private(set) var entries: [Entry]
  init(defaults: UserDefaults = .standard)
  func move(from source: IndexSet, to destination: Int)
  func setVisible(_ isVisible: Bool, _ category: LibraryCategory)
  static func restore(_ stored: [[String: String]]) -> [Entry]
```

**LibraryScreen.swift** · 270
```swift
struct LibraryScreen: View
  var body: some View
```

**PlaylistScreen.swift** · 86
```swift
struct PlaylistScreen: View
  let id: String
  var body: some View
struct LibraryRows: View
  let ids: [String]
  var playlistID: String?
  var onDelete: ((Track) -> Void)?
  var body: some View
```

### Sone/Features/Player/

**AboutArtistCard.swift** · 164
```swift
struct AboutArtistCard: View
  let name: String
  var body: some View
```

**ArtistScreen.swift** · 182
```swift
struct ArtistScreen: View
  let link: ArtistLink
  var body: some View
struct ArtistCard: Identifiable
  let name: String
  let deezerID: Int64?
  let cover: String?
  var id: String
struct ArtistCardLink: View
  let artist: ArtistCard
  var body: some View
struct ReleaseRow: View
  let release: DeezerRelease
  var body: some View
extension LocalizationManager
  func details(of release: DeezerRelease) -> String
  func day(_ text: String) -> String
  func releaseDate(_ text: String) -> String
  func day(_ text: String, _ style: Date.FormatStyle) -> String
```

**EngineStatusView.swift** · 101
```swift
extension PlaybackError
  var messageKey: L10nKey
extension PlaybackState
  var titleKey: L10nKey
  var indicatorColor: Color
struct EngineStatusView: View
  var body: some View
```

**EqualizerScreen.swift** · 242
```swift
struct EqualizerScreen: View
  init(isSheet: Bool = false)
  var body: some View
```

**LyricsCard.swift** · 145
```swift
@MainActor class LyricsModel: ObservableObject
  enum Content: Equatable
    case loading
    case failed(isOffline: Bool)
    case lines([LyricLine])
  @Published private(set) var content = Content.loading
  @Published private(set) var textID = UUID()
  @Published private(set) var attempt = 0
  var lines: [LyricLine]
  func retry()
  func load(for track: Track?) async
extension [LyricLine]
  var joinedText: String
  var isSynced: Bool
struct LyricsClock: View
  let lines: [LyricLine]
  var active: LyricLine.ID?
  static let lead: TimeInterval
  var body: some View
struct LyricsCard: View
  let lines: [LyricLine]
  let shareTitle: String
  let onExpand: () -> Void
  var body: some View
```

**LyricsScreen.swift** · 275
```swift
struct LyricsScreen: View
  var model: LyricsModel
  var body: some View
```

**MiniPlayer.swift** · 160
```swift
struct MiniPlayer: View
  let onPlace: (CGRect) -> Void
  static func coverFrame(in frame: CGRect) -> CGRect
  var body: some View
```

**PlaybackControls.swift** · 190
```swift
struct PlayPauseButton: View
  init(iconSize: CGFloat = 22, targetSize: CGFloat = Metrics.touchTarget)
  var body: some View
struct SkipButton: View
  enum Direction
    case back
    case forward
  let direction: Direction
  var iconSize: CGFloat
  var targetSize: CGFloat
  var body: some View
struct LikeButton: View
  let trackID: Track.ID
  let isLiked: Bool
  var iconSize: CGFloat
  var body: some View
struct ShuffleButton: View
  var body: some View
struct RepeatButton: View
  var body: some View
struct ModeIcon: View
  let symbolName: String
  let isOn: Bool
  var isSmart = false
  var body: some View
```

**PlayerLayer.swift** · 252
```swift
@MainActor class PlayerDock: ObservableObject
  @Published var tabFrame = CGRect.zero
  @Published var menuFrame = CGRect.zero
struct PlayerLayer: View
  init(dock: PlayerDock)
  var body: some View
```

**PlayerScreen.swift** · 231
```swift
struct PlayerScreen: View
  let insets: EdgeInsets
  let isCoverHidden: Bool
  let onCoverPlace: (CGRect) -> Void
  static let space = "player"
  static let pausedScale: CGFloat
  var body: some View
```

**QueueSheet.swift** · 117
```swift
struct QueueSheet: View
  var body: some View
```

**RoutePicker.swift** · 51
```swift
struct OutputPill: View
  var body: some View
```

**SeekBar.swift** · 88
```swift
struct SeekBar: View
  var body: some View
extension TimeInterval
  var playbackText: String
```

**SleepTimerMenu.swift** · 49
```swift
struct SleepTimerMenu: View
  var body: some View
struct SleepTimerNote: View
  var body: some View
```

**TrackSlide.swift** · 72
```swift
struct TrackSlide<Content: View>: View
  init(track: Track?, gap: CGFloat = 0, @ViewBuilder content: @escaping (Track?) -> Content)
  var body: some View
```

### Sone/Features/Profile/

**FeedScreens.swift** · 85
```swift
struct ReleaseFeedScreen: View
  var body: some View
struct FollowedReleaseRow: View
  let item: FollowedRelease
  var body: some View
struct FollowedReleaseLink<Label: View>: View
  let item: FollowedRelease
  @ViewBuilder let label: () -> Label
  var body: some View
struct DislikesScreen: View
  var body: some View
```

**ListeningStatsService.swift** · 192
```swift
enum StatsPeriod: String, CaseIterable, Identifiable
  case week, month
  var id: String
  var days: Int
  var titleKey: L10nKey
struct ListeningStats: Equatable
  struct Day: Identifiable, Equatable
    let date: String
    let minutes: Int
    var id: String
  struct TopTrack: Identifiable, Equatable
    let id: String
    let title: String
    let artist: String
    let plays: Int
    let playable: Track?
  struct TopArtist: Identifiable, Equatable
    let name: String
    let minutes: Int
    let track: Track?
    var id: String
  let period: StatsPeriod
  let totalMinutes: Int
  let previousMinutes: Int
  let playCount: Int
  let days: [Day]
  let topTracks: [TopTrack]
  let topArtists: [TopArtist]
  var isEmpty: Bool
  var change: Int
  var averageMinutes: Int
  var playsPerDay: Int
  var bestDay: Day?
  func share(of track: TopTrack) -> Double
  func share(of artist: TopArtist) -> Double
@MainActor class ListeningStatsService: ObservableObject
  @Published private(set) var period: StatsPeriod
  @Published private(set) var stats: ListeningStats?
  @Published private(set) var isLoading = false
  @Published private(set) var problem: L10nKey?
  @Published private(set) var recent: [Track]
  func choose(_ period: StatsPeriod) async
  func load() async
  func loadRecent() async
extension LibraryDatabase
  func recentTracks(limit: Int = 100) throws -> [Track]
  func listeningStats(_ period: StatsPeriod) throws -> ListeningStats
```

**MixScreen.swift** · 59
```swift
extension MixKind
  var titleKey: L10nKey
struct MixScreen: View
  let kind: MixKind
  var body: some View
```

**ProfileDrawerView.swift** · 102
```swift
struct ProfileDrawerView: View
  var body: some View
```

**ProfileEditSheet.swift** · 102
```swift
struct ProfileEditSheet: View
  var body: some View
```

**RecentsScreen.swift** · 19
```swift
struct RecentsScreen: View
  var body: some View
```

**ReleaseScreen.swift** · 61
```swift
struct ReleaseScreen: View
  let release: DeezerRelease
  let artist: String
  var body: some View
```

**StatsScreen.swift** · 262
```swift
struct StatsScreen: View
  var body: some View
extension LocalizationManager
  func listeningTime(_ minutes: Int) -> String
```

**UpdatesScreen.swift** · 113
```swift
extension AppEvent.Kind
  var symbolName: String
extension LocalizationManager
  func title(of event: AppEvent.Kind) -> String
struct UpdatesScreen: View
  var body: some View
```

**UpdatesService.swift** · 133
```swift
struct AppEvent: Identifiable, Equatable, Codable
  enum Kind: Equatable, Codable
    case playlistImported(title: String, added: Int)
    case filesImported(count: Int)
    case backupImported(playlists: Int, favorites: Int)
    case updateReady(version: String)
  let id: UUID
  let date: Date
  let kind: Kind
  var isRead: Bool
@MainActor class UpdatesService: ObservableObject
  @Published private(set) var releases: [FollowedRelease]
  @Published private(set) var events: [AppEvent]
  var onReadReleases: (() async -> Void)?
  var unreadReleases: Int
  var unreadEvents: Int
  var unreadCount: Int
  init(defaults: UserDefaults = .standard)
  func show(_ releases: [FollowedRelease])
  func add(_ kind: AppEvent.Kind)
  func markRead(_ event: AppEvent)
  func markAllRead() async
  func clearEvents()
  func checkVersion(force: Bool = false) async
struct AppVersion: Comparable
  let version: String
  let build: String
  var title: String
  static var installed: AppVersion?
  static func < (left: AppVersion, right: AppVersion) -> Bool
```

**UserProfileStore.swift** · 68
```swift
@MainActor class UserProfileStore: ObservableObject
  static let nameLimit = 40
  @Published private(set) var name: String
  @Published private(set) var avatar: UIImage?
  init(defaults: UserDefaults = .standard)
  var initials: String
  func rename(_ name: String)
  func loadAvatar() async
  func setAvatar(from data: Data) async throws
  func removeAvatar()
```

### Sone/Features/QuickAdd/

**QuickAddOption.swift** · 37
```swift
struct QuickAddOption: View
  static let cardShape = …
  let title: String
  let hint: String
  let symbolName: String
  let action: () -> Void
  var body: some View
```

**QuickAddSheet.swift** · 272
```swift
struct QuickAddSheet: View
  init(page: QuickAddPage)
  var body: some View
```

### Sone/Features/Search/

**ExploreService.swift** · 272
```swift
struct ChartCountry: Identifiable, Equatable
  let code: String
  let playlist: DeezerPlaylist
  var id: String
  static let world = "001"
  func name(in locale: Locale) -> String?
struct DeezerGenre: Identifiable, Hashable
  static let all: Int64
  let id: Int64
  let name: String
  let cover: String?
struct DeezerPlaylist: Identifiable, Hashable
  let id: Int64
  let title: String
  let author: String?
  let cover: String?
  let trackCount: Int
  var link: String
enum ExploreTopic: String, CaseIterable, Identifiable
  case charts, trends, genres, artists
  var id: String
  var titleKey: L10nKey
struct GenreTrends
  var songs: [Track]
  var artists: [DeezerArtist]
  var playlists: [DeezerPlaylist]
struct PlayedPlaylist: Identifiable, Equatable
  let id: String
  let title: String
  let plays: Int
  let minutes: Int
  let trackCount: Int
@MainActor class ExploreService: ObservableObject
  @Published private(set) var countries: [ChartCountry]
  @Published private(set) var country: ChartCountry?
  @Published private(set) var chart: [Track]
  @Published private(set) var genres: [DeezerGenre]
  @Published private(set) var trends = GenreTrends()
  @Published private(set) var mostPlayed: [PlayedPlaylist]
  @Published private(set) var isLoading = false
  @Published private(set) var problem: L10nKey?
  init(defaults: UserDefaults = .standard)
  func load(locale: Locale, force: Bool = false) async
  func choose(_ country: ChartCountry) async
  func tracks(of playlist: DeezerPlaylist) async throws -> [Track]
  func trends(of genre: Int64) async throws -> GenreTrends
  func loadMostPlayed() async
  static func message(for error: Error) -> L10nKey
extension Deezer
  static func chartCountries() async throws -> [ChartCountry]
  static func genres(language: String) async throws -> [DeezerGenre]
  static func trendingSongs(genre: Int64, limit: Int) async throws -> [DeezerSong]
  static func trendingArtists(genre: Int64, limit: Int) async throws -> [DeezerArtist]
  static func trendingPlaylists(genre: Int64, limit: Int) async throws -> [DeezerPlaylist]
  static func songs(inPlaylist id: Int64, limit: Int) async throws -> [DeezerSong]
extension LibraryDatabase
  func mostPlayedPlaylists(limit: Int = 10) throws -> [PlayedPlaylist]
```

**SearchScreen.swift** · 147
```swift
struct SearchScreen: View
  var body: some View
struct TrackList: View
  let tracks: [Track]
  let queue: [Track]
  var linksArtist = true
  var body: some View
```

**SearchStore.swift** · 46
```swift
@MainActor class SearchStore: ObservableObject
  @Published var query = ""
  @Published private(set) var library: [Track]
  @Published private(set) var online = OnlineSearch.Results()
  @Published private(set) var isSearching = false
  func search() async
```

### Sone/Features/Search/Explore/

**ExploreOverview.swift** · 133
```swift
struct ExploreOverview: View
  var body: some View
```

**ExploreParts.swift** · 55
```swift
struct PlaylistShelf: View
  let playlists: [DeezerPlaylist]
  var body: some View
struct ExploreProblem: View
  let problem: L10nKey
  var body: some View
struct PlayableList: View
  let tracks: [Track]
  var body: some View
```

**ExploreTopicScreen.swift** · 114
```swift
struct ExploreTopicScreen: View
  let topic: ExploreTopic
  var body: some View
```

**GenreScreen.swift** · 58
```swift
struct GenreScreen: View
  let genre: DeezerGenre
  var body: some View
```

**OnlinePlaylistScreen.swift** · 103
```swift
struct OnlinePlaylistScreen: View
  let playlist: DeezerPlaylist
  var body: some View
```

### Sone/Features/Settings/

**AppearanceSection.swift** · 24
```swift
struct AppearanceSection: View
  var body: some View
```

**BackupSection.swift** · 31
```swift
struct BackupSection: View
  var isImporterPresented: Bool
  let isSaved: Bool
  let export: () -> Void
  var body: some View
```

**PhotoCropScreen.swift** · 155
```swift
struct PhotoToCrop: Identifiable
  let id = UUID()
  let image: UIImage
  var crop = WallpaperCrop()
  var isCurrent = false
struct PhotoCropScreen: View
  let photo: PhotoToCrop
  let onCancel: () -> Void
  let onDone: (WallpaperCrop) -> Void
  var body: some View
@MainActor class CropPosition
  var crop: WallpaperCrop?
```

**SettingsAccordion.swift** · 59
```swift
struct SettingsAccordion<Content: View>: View
  init(title: String, symbolName: String, startsOpen: Bool = false, @ViewBuilder content: () -> Content)
  var body: some View
```

**SettingsScreen.swift** · 55
```swift
struct SettingsScreen: View
  var body: some View
```

**SoundSection.swift** · 40
```swift
struct SoundSection: View
  var body: some View
```

**WallpaperPicker.swift** · 215
```swift
struct WallpaperPicker: View
  var body: some View
```
