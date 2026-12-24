import Combine
import Foundation

/// Something that happened in the app and is worth a look later.
struct AppEvent: Identifiable, Equatable, Codable {
    enum Kind: Equatable, Codable {
        case playlistImported(title: String, added: Int)
        case filesImported(count: Int)
        case backupImported(playlists: Int, favorites: Int)
        /// A newer build is waiting in the source of SideStore.
        case updateReady(version: String)
    }

    let id: UUID
    let date: Date
    let kind: Kind
    var isRead: Bool
}

/// The section "Updates": new releases of followed artists, events of the app and new versions of Sone.
///
/// The releases come from `RecommendationStore`, `AppContainer` passes them on.
@MainActor
final class UpdatesService: ObservableObject {
    private enum StorageKey {
        static let events = "updates.events"
        static let checkedAt = "updates.checkedAt"
        static let lastSeenWhatsNewVersion = "updates.lastSeenWhatsNewVersion"
    }

    /// From new to old.
    @Published private(set) var releases: [FollowedRelease] = []
    /// From new to old.
    @Published private(set) var events: [AppEvent] = [] {
        didSet { save() }
    }

    @Published var isWhatsNewPresented = false

    /// Marks the releases in the library.
    var onReadReleases: (() async -> Void)?

    var unreadReleases: Int { releases.filter(\.isUnread).count }
    var unreadEvents: Int { events.filter { !$0.isRead }.count }
    /// For the badge.
    var unreadCount: Int { unreadReleases + unreadEvents }

    private static let eventLimit = 50
    private static let checkInterval: TimeInterval = 24 * 3600
    /// The same file that SideStore reads.
    private static let source = "https://github.com/Dim4ikass/sone-ios/releases/latest/download/apps.json"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: StorageKey.events),
           let stored = try? JSONDecoder().decode([AppEvent].self, from: data) {
            events = stored
        }
    }

    // MARK: - Changes

    func show(_ releases: [FollowedRelease]) {
        if self.releases != releases { self.releases = releases }
    }

    func add(_ kind: AppEvent.Kind) {
        let event = AppEvent(id: UUID(), date: Date(), kind: kind, isRead: false)
        events = Array(([event] + events).prefix(Self.eventLimit))
    }

    func markRead(_ event: AppEvent) {
        guard let index = events.firstIndex(where: { $0.id == event.id }), !events[index].isRead else { return }
        events[index].isRead = true
    }

    func markAllRead() async {
        if unreadEvents > 0 {
            events = events.map { event in
                var event = event
                event.isRead = true
                return event
            }
        }
        if unreadReleases > 0 { await onReadReleases?() }
    }

    func clearEvents() { events = [] }

    func reset() {
        releases = []
        events = []
        defaults.removeObject(forKey: StorageKey.checkedAt)
    }

    // MARK: - New versions

    /// Opens the news once after an update. Resetting the app does not bring them back.
    func showWhatsNewOnce() {
        guard defaults.string(forKey: StorageKey.lastSeenWhatsNewVersion) != WhatsNew.version else { return }
        defaults.set(WhatsNew.version, forKey: StorageKey.lastSeenWhatsNewVersion)
        isWhatsNewPresented = true
    }

    /// Once a day. A failure stays silent, because nobody asked for the answer.
    func checkVersion(force: Bool = false) async {
        let last = defaults.object(forKey: StorageKey.checkedAt) as? Date ?? .distantPast
        let age = Date().timeIntervalSince(last)
        guard force || age < 0 || age >= Self.checkInterval, let installed = AppVersion.installed,
              let url = URL(string: Self.source), let answer = try? await HTTP.json(url) else { return }
        defaults.set(Date(), forKey: StorageKey.checkedAt)
        let app = answer["apps"].list.first { $0["bundleIdentifier"].string == Bundle.main.bundleIdentifier }
        guard let newest = app?["versions"].list.first, let version = newest["version"].string.map({
            AppVersion(version: $0, build: newest["buildVersion"].string ?? "0")
        }), installed < version else { return }
        let kind = AppEvent.Kind.updateReady(version: version.title)
        guard !events.contains(where: { $0.kind == kind }) else { return }
        // Only the newest version matters.
        events.removeAll { if case .updateReady = $0.kind { return true } else { return false } }
        add(kind)
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(events), forKey: StorageKey.events)
    }
}

/// "1.2.0" with a build number. The build decides between two builds of one version.
struct AppVersion: Comparable {
    let version: String
    let build: String

    var title: String { "\(version) (\(build))" }

    static var installed: AppVersion? {
        let info = Bundle.main.infoDictionary
        guard let version = info?["CFBundleShortVersionString"] as? String,
              let build = info?["CFBundleVersion"] as? String else { return nil }
        return AppVersion(version: version, build: build)
    }

    static func < (left: AppVersion, right: AppVersion) -> Bool {
        let versions = left.version.compare(right.version, options: .numeric)
        guard versions == .orderedSame else { return versions == .orderedAscending }
        return left.build.compare(right.build, options: .numeric) == .orderedAscending
    }
}
