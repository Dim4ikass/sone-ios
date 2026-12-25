import Combine
import Foundation

/// Mixes, dislikes, followed artists and their releases.
@MainActor
final class RecommendationStore: ObservableObject {
    @Published private(set) var mixes: [Mix] = []
    /// From new to old.
    @Published private(set) var releases: [FollowedRelease] = []
    @Published private(set) var subscriptions: [Subscription] = []
    @Published private(set) var dislikes: [Dislike] = []
    @Published private(set) var isRefreshing = false
    @Published private(set) var isCheckingReleases = false
    @Published private(set) var problem: L10nKey?

    private var hidden = HiddenMusic()
    private var isCleaned = false
    /// Something has changed during a refresh.
    private var isStale = false
    private var refreshing: Task<Void, Never>?
    private var checking: Task<Void, Never>?
    private let db = LibraryDatabase.shared

    func isDisliked(_ track: Track) -> Bool {
        hidden.covers(artist: track.artist ?? "", title: track.title)
    }

    func isFollowed(_ name: String, id: Int64?) -> Bool {
        subscriptions.contains { $0.key == Credits.key(name) || (id != nil && $0.deezerID == id) }
    }

    /// Shows what is stored, then asks Deezer for what is due.
    /// - Parameter force: Make new mixes even if the old ones are still fresh.
    func refresh(force: Bool = false) async {
        guard !isRefreshing else {
            isStale = true
            return
        }
        isRefreshing = true
        // A task of its own, so that `reset` can stop it.
        let task = Task {
            repeat {
                isStale = false
                await update(force: force)
            } while isStale && !Task.isCancelled
        }
        refreshing = task
        await task.value
        isRefreshing = false
    }

    /// Returns when nothing writes into the library any more.
    func reset() async {
        for task in [refreshing, checking] {
            task?.cancel()
            await task?.value
        }
        (mixes, releases, subscriptions, dislikes) = ([], [], [], [])
        hidden = HiddenMusic()
        problem = nil
    }

    private func update(force: Bool) async {
        problem = nil
        do {
            if !isCleaned {
                isCleaned = true
                try await db.removeUnusedPreviews(except: PlaybackMemory.queue()?.list.map(\.id) ?? [])
            }
            let cached = (try? await AudioStreamCache.shared.storedKeys()) ?? []
            let profile = try await db.mixProfile(cached: cached + OfflineStorage.storedKeys())
            try await reload(profile)
            try await refreshMixes(profile, force: force)
            try await refreshReleases(profile)
            try await reload(profile)
            try await refreshGenres(profile, force: force)
        } catch is CancellationError {
            return
        } catch { problem = .recommendationsFailure }
    }

    /// Asks for the news of all artists now, also of those that were looked up a moment ago.
    func checkReleases() async {
        guard !isRefreshing, !isCheckingReleases else { return }
        isCheckingReleases = true
        problem = nil
        let task = Task {
            do {
                let profile = try await db.mixProfile(cached: [])
                try await refreshReleases(profile, force: true)
                try await reload(profile)
            } catch { problem = .recommendationsFailure }
        }
        checking = task
        await task.value
        isCheckingReleases = false
    }

    private func reload(_ profile: MixProfile) async throws {
        subscriptions = try await db.subscriptions()
        try await reloadHidden()
        mixes = try await db.mixes()
        releases = try await db.releaseFeed(watched: db.watchedArtists(profile: profile))
    }

    private func reloadHidden() async throws {
        dislikes = try await db.dislikes()
        hidden = try await db.hiddenMusic()
    }

    private func refreshMixes(_ profile: MixProfile, force: Bool) async throws {
        let due = force ? MixKind.personal : try await db.dueMixes(MixKind.personal)
        guard !due.isEmpty else { return }
        let revision = try await db.mixRevision()
        var picks = MixPicks()
        if !profile.artists.isEmpty {
            let isTopDue = due.contains { $0 != .releases }
            do {
                picks = try await MixPicks.load(
                    for: profile, top: isTopDue, fresh: due.contains(.releases), calendar: db.calendar()
                )
            } catch {
                // The old mixes are better than what is on the device alone.
                if mixes.contains(where: { $0.kind.recipe == nil }) {
                    if force { problem = .recommendationsFailure }
                    return
                }
            }
        }
        _ = try await db.save(picks, as: due, profile: profile, revision: revision)
        mixes = try await db.mixes()
    }

    /// Last, because it has to wait when Deezer was asked too much. A genre without an answer keeps its songs.
    private func refreshGenres(_ profile: MixProfile, force: Bool) async throws {
        let due = force ? MixKind.genres : try await db.dueMixes(MixKind.genres)
        guard !due.isEmpty else { return }
        let revision = try await db.mixRevision()
        let songs = try await GenreMixes.load(due, for: profile)
        if songs.isEmpty, force { problem = .recommendationsFailure }
        try await db.save(songs, profile: profile, revision: revision)
        mixes = try await db.mixes()
    }

    private func refreshReleases(_ profile: MixProfile, force: Bool = false) async throws {
        let watched = try await db.watchedArtists(profile: profile)
        for artist in try await db.dueArtists(watched, force: force) {
            try Task.checkCancellation()
            do {
                guard let found = try await Deezer.artist(artist.name, id: artist.deezerID) else {
                    try await db.save(nil, for: artist)
                    continue
                }
                try await db.save((found, Deezer.releases(found.id)), for: artist)
            } catch is LibraryFailure {
                throw LibraryFailure.invalid
            } catch {
                // Offline or throttled: the stored feed stays as it is.
                break
            }
        }
        try await db.cleanReleases(watched: watched)
    }

    // MARK: - Changes

    /// Returns false when the database did not take it.
    func dislike(_ track: Track, blockArtist: Bool = false) async -> Bool {
        do {
            try await db.dislike(track.id, blockArtist: blockArtist)
            try await reloadHidden()
            mixes = try await db.mixes()
            return true
        } catch {
            problem = .libraryFailure
            return false
        }
    }

    func remove(_ entry: Dislike) async {
        do {
            try await db.removeDislike(entry)
            try await reloadHidden()
        } catch { problem = .libraryFailure }
    }

    /// Takes back every entry that hides this track.
    func allow(_ track: Track) async {
        let key = MixText.key(track.artist ?? "", track.title).stored
        let artists = MixText.artistKeys(track.artist ?? "")
        for entry in dislikes where entry.isArtist ? artists.contains(entry.key) : entry.key == key {
            await remove(entry)
        }
    }

    func toggleSubscription(_ name: String, id: Int64?, cover: String?) async {
        do {
            let key = Credits.key(Credits.primary(name) ?? name)
            if let known = subscriptions.first(where: { $0.key == key || (id != nil && $0.deezerID == id) }) {
                try await db.unsubscribe(known.key)
            } else {
                try await db.subscribe(name, deezerID: id, cover: cover)
            }
            subscriptions = try await db.subscriptions()
        } catch { problem = .libraryFailure }
        await refresh()
    }

    func markRead(_ release: FollowedRelease) async {
        guard release.isUnread else { return }
        try? await db.markRead(release.id)
        showRead { $0.id == release.id }
    }

    func markAllRead() async {
        do {
            try await db.markAllRead()
            showRead { _ in true }
        } catch { problem = .libraryFailure }
    }

    private func showRead(_ isRead: (FollowedRelease) -> Bool) {
        releases = releases.map { item in
            guard item.isUnread, isRead(item) else { return item }
            return FollowedRelease(release: item.release, artist: item.artist, artistID: item.artistID, isUnread: false)
        }
    }
}

// MARK: - Pages

/// Everything on the page of an artist.
struct ArtistPage {
    /// Nil when Deezer does not know the artist or cannot be reached.
    var artist: DeezerArtist?
    var popular: [Track] = []
    /// From new to old.
    var releases: [DeezerRelease] = []
    var related: [DeezerArtist] = []
    var library: [Track] = []
    /// Deezer did not answer.
    var isOffline = false
}

enum CatalogLoader {
    static func artist(_ link: ArtistLink) async throws -> ArtistPage {
        let db = LibraryDatabase.shared
        guard let name = Credits.primary(link.name) else { return ArtistPage() }
        var page = ArtistPage()
        page.library = try await db.librarySongs(of: name)
        var id = link.deezerID
        if id == nil { id = try await db.subscription(Credits.key(name), deezerID: nil)?.deezerID }
        do {
            guard let found = try await Deezer.catalog(name, id: id, today: db.calendar().today) else { return page }
            let hidden = try await db.hiddenMusic()
            page.artist = found.artist
            page.releases = found.releases
            page.related = found.related.filter { !hidden.artists.contains(MixText.artistKey($0.name)) }
            page.popular = try await tracks(found.popular)
        } catch is LibraryFailure {
            throw LibraryFailure.invalid
        } catch {
            page.isOffline = true
        }
        return page
    }

    static func tracks(of release: DeezerRelease) async throws -> [Track] {
        try await tracks(Deezer.songs(of: release, limit: 100))
    }

    static func tracks(_ songs: [DeezerSong]) async throws -> [Track] {
        let db = LibraryDatabase.shared
        let profile = try await db.mixProfile(cached: [])
        var seen: Set<String> = []
        return try await db.tracks(db.store(songs, profile: profile)).filter { seen.insert($0.id).inserted }
    }
}
