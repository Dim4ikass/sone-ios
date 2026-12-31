import Combine
import Foundation

/// Mixes, dislikes, followed artists and their releases.
@MainActor
final class RecommendationStore: ObservableObject {
    @Published private(set) var mixes: [Mix] = []
    @Published private(set) var releases: [FollowedRelease] = []
    @Published private(set) var subscriptions: [Subscription] = []
    @Published private(set) var dislikes: [Dislike] = []
    @Published private(set) var isRefreshing = false
    @Published private(set) var isCheckingReleases = false
    @Published var problem: L10nKey?
    @Published var suggestedPlaylistID: String?
    @Published var suggestedTracks: [Track] = []
    @Published var isLoadingSuggestions = false
    @Published var suggestionsFailed = false
    var suggestionRequestID = 0
    var radioRequestID = 0

    private var hidden = HiddenMusic()
    private var isCleaned = false
    private var isStale = false
    private var forcePending = false
    private var refreshing: Task<Void, Never>?
    private var checking: Task<Void, Never>?
    private var feedbackRevision = TasteFeedback.revision
    private var knownSinceRefresh: Set<MixText.SongKey> = []
    let db = LibraryDatabase.shared

    func isDisliked(_ track: Track) -> Bool {
        hidden.covers(artist: track.artist ?? "", title: track.title)
    }

    /// Only trim discovery results. Neither the active queue nor the daily selection follows these edits.
    func noteKnown(_ track: Track) {
        guard knownSinceRefresh.insert(MixIdentity.key(track.artist ?? "", track.title)).inserted else { return }
        publish(mixes)
    }

    func libraryChanged(_ data: LibrarySnapshot) {
        if let seed = mixes.first(where: { $0.kind == .forYou })?.seed, !data.favorites.contains(seed) {
            mixes.removeAll { $0.kind == .forYou }
        }
        let previous = knownSinceRefresh.count
        let discoveries = mixes.filter(\.kind.discovery).flatMap(\.tracks)
        for track in discoveries where data.items[track.id] != nil || data.favorites.first == track.id {
            knownSinceRefresh.insert(MixIdentity.key(track.artist ?? "", track.title))
        }
        if let favorite = data.favorites.first.flatMap({ data.items[$0] }) {
            knownSinceRefresh.insert(MixIdentity.key(favorite.artist, favorite.title))
        }
        if previous != knownSinceRefresh.count { publish(mixes) }
    }

    private func publish(_ stored: [Mix]) {
        let updated = stored.compactMap { $0.removingKnown(knownSinceRefresh) }
        if updated != mixes { mixes = updated }
    }

    func isFollowed(_ name: String, id: Int64?) -> Bool {
        subscriptions.contains { $0.key == Credits.key(name) || (id != nil && $0.deezerID == id) }
    }

    /// Shows what is stored and asks nobody. For the first screen.
    func loadStored() async {
        guard !isRefreshing, let profile = try? await db.mixProfile(cached: []) else { return }
        try? await reload(profile)
    }

    func refresh(force: Bool = false) async {
        forcePending = forcePending || force
        guard !isRefreshing else {
            isStale = true
            if force { await refreshing?.value }
            return
        }
        isRefreshing = true
        // A task of its own, so that `reset` can stop it.
        let task = RequestLimiter.bulk {
            Task {
                defer { isRefreshing = false }
                repeat {
                    isStale = false
                    let requested = forcePending
                    forcePending = false
                    await update(force: requested)
                } while isStale && !Task.isCancelled
            }
        }
        refreshing = task
        await task.value
    }

    /// Returns when nothing writes into the library any more.
    func reset() async {
        for task in [refreshing, checking] {
            task?.cancel()
            await task?.value
        }
        forcePending = false
        knownSinceRefresh.removeAll()
        (mixes, releases, subscriptions, dislikes) = ([], [], [], [])
        hidden = HiddenMusic()
        problem = nil
        suggestedPlaylistID = nil
        suggestedTracks = []
        isLoadingSuggestions = false
        suggestionsFailed = false
        suggestionRequestID += 1
        radioRequestID += 1
    }

    private func update(force: Bool) async {
        problem = nil
        do {
            if !isCleaned {
                isCleaned = true
                let queued = await Task.detached(priority: .utility) { PlaybackMemory.queue()?.list.map(\.id) ?? [] }.value
                try await db.removeUnusedPreviews(except: queued + SearchHistory.retainedTracks(in: .standard))
            }
            let cached = (try? await AudioStreamCache.shared.storedKeys()) ?? []
            knownSinceRefresh.removeAll()
            let offline = await Task.detached(priority: .utility) { OfflineStorage.storedKeys() }.value
            let profile = try await db.mixProfile(cached: cached + offline)
            let changed = profile.feedbackRevision != feedbackRevision
            try await reload(profile)
            let saved = try await refreshMixes(profile, force: force || changed)
            try await refreshReleases(profile, force: force)
            try await reload(profile)
            try await refreshGenres(profile, force: force || changed)
            if saved { feedbackRevision = profile.feedbackRevision }
        } catch is CancellationError {
            return
        } catch { problem = .recommendationsFailure }
    }

    func checkReleases() async {
        guard !isRefreshing, !isCheckingReleases else { return }
        isCheckingReleases = true
        problem = nil
        let task = RequestLimiter.bulk {
            Task {
                do {
                    let profile = try await db.mixProfile(cached: [])
                    try await refreshReleases(profile, force: true)
                    try await reload(profile)
                } catch { problem = .recommendationsFailure }
            }
        }
        checking = task
        await task.value
        isCheckingReleases = false
    }

    private func reload(_ profile: MixProfile) async throws {
        subscriptions = try await db.subscriptions()
        try await reloadHidden()
        publish(try await db.mixes(using: profile))
        releases = try await db.releaseFeed(watched: db.watchedArtists(profile: profile))
    }

    func reloadHidden() async throws {
        dislikes = try await db.dislikes()
        hidden = try await db.hiddenMusic()
    }

    private func refreshMixes(_ profile: MixProfile, force: Bool) async throws -> Bool {
        var due = try await db.dueMixes(MixKind.personal, force: force, profile: profile)
        if profile.favorites.isEmpty { due.removeAll { $0 == .forYou } }
        if profile.artists.isEmpty { due.removeAll { $0 == .releases } }
        guard !due.isEmpty else { return false }
        let revision = try await db.mixRevision()
        var picks = MixPicks()
        if due.contains(where: { $0 != .forgotten }) {
            let isTopDue = due.contains { $0 != .releases && $0 != .forgotten }
            do {
                picks = try await MixPicks.load(
                    for: profile, top: isTopDue, fresh: due.contains(.releases), calendar: db.calendar()
                )
            } catch is CancellationError { throw CancellationError() }
            catch { if force { problem = .recommendationsFailure } }
        }
        try Task.checkCancellation()
        let saved = try await db.save(picks, as: due, profile: profile, revision: revision)
        publish(try await db.mixes(using: profile))
        return saved
    }

    private func refreshGenres(_ profile: MixProfile, force: Bool) async throws {
        let due = force ? MixKind.genres : try await db.dueMixes(MixKind.genres)
        guard !due.isEmpty else { return }
        let revision = try await db.mixRevision()
        let songs = try await GenreMixes.load(due, for: profile)
        if songs.isEmpty, force { problem = .recommendationsFailure }
        try await db.save(songs, profile: profile, revision: revision)
        publish(try await db.mixes(using: profile))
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

    /// Stores a dislike and returns the newly inserted entries, or nil when the database did not take it.
    func dislike(_ track: Track, blockArtist: Bool = false) async -> [Dislike]? {
        do {
            let inserted = try await db.dislike(track.id, blockArtist: blockArtist)
            try await reloadHidden()
            publish(try await db.mixes())
            return inserted
        } catch {
            problem = .libraryFailure
            return nil
        }
    }

    func remove(_ entry: Dislike) async {
        _ = await undoDislikes([entry])
    }

    /// Takes back every entry that hides this track.
    func allow(_ track: Track) async {
        _ = await undoDislikes(dislikes.filter { $0.covers(track) })
    }

    func reloadFilteredMixes() async throws {
        try await reloadHidden()
        publish(try await db.mixes())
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
