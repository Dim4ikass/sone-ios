import UIKit

/// A song on one of the sites, named by the number or code that it has there.
struct OnlineReference: Equatable {
    let site: OnlineSite
    let id: String
}

/// One playable item. `AudioSourceLoader` opens its source.
struct Track: Identifiable, Equatable {
    enum Source: Equatable {
        case file(URL)
        /// Audio from the internet, see `AudioStreamCache`.
        case online(OnlineReference)
    }

    let id: String
    let source: Source
    let title: String
    let artist: String?
    /// 0 when a site does not tell the length.
    let duration: TimeInterval
    let coverName: String?
    var coverURL: String? = nil
    var playlistID: String? = nil

    /// Artwork and playlist membership can change while audio is already prepared.
    func hasSameAudio(as other: Track?) -> Bool {
        guard let other else { return false }
        return id == other.id && source == other.source
    }

    var site: OnlineSite? {
        if case .online(let song) = source { return song.site }
        return nil
    }

    /// Names the song in the caches and in the log, such as "youtube:abc". Nil for a file of the user.
    var storedKey: String? {
        guard case .online(let song) = source else { return nil }
        return "\(song.site.rawValue):\(song.id)"
    }

    /// `storedKey` as a file name. Percent encoding keeps every name unique and leaves no character with a meaning in a
    /// path.
    var storageName: String? { storedKey?.addingPercentEncoding(withAllowedCharacters: .alphanumerics) }

    /// What is on the device already, decoded. Not for the main thread.
    private func storedArtwork(_ size: CoverImageCache.Size) -> UIImage? {
        coverName.flatMap { CoverCache.image($0, size) } ?? coverURL.flatMap { RemoteCovers.stored($0, size) }
    }

    /// Bounded prefetch and visible views use one decoder per artwork and pixel bucket.
    func localArtwork(_ size: CoverImageCache.Size) async -> UIImage? {
        guard let key = coverKey else { return nil }
        return await RemoteCovers.local(key, size) { storedArtwork(size) }
    }

    /// From memory alone, in any size: a picture that is there at once beats a sharper one that has to be read.
    func cachedArtwork(_ size: CoverImageCache.Size) -> UIImage? {
        coverName.flatMap { CoverImageCache.cached($0, size) } ?? coverURL.flatMap { CoverImageCache.cached($0, size) }
    }

    /// Whether `cachedArtwork` is as sharp as it should be.
    func hasCachedArtwork(_ size: CoverImageCache.Size) -> Bool {
        if let coverName, size.sharp.contains(where: { ImageMemory.image(coverName, $0) != nil }) { return true }
        guard let coverURL else { return false }
        return size.sharp.contains { ImageMemory.image(coverURL, $0) != nil }
    }

    /// Not on the main actor: reads the disk and asks the network if it has to.
    /// - Parameter pause: Before the network is asked. A row that only rushes by is cancelled within it.
    func loadArtwork(_ size: CoverImageCache.Size, pause: Duration = .zero) async -> UIImage? {
        guard !Task.isCancelled else { return nil }
        if let artwork = await localArtwork(size) { return artwork }
        guard let coverURL else { return nil }
        if pause > .zero { try? await Task.sleep(for: pause) }
        guard !Task.isCancelled else { return nil }
        return await RemoteCovers.loadAfterDiskMiss(coverURL, size)
    }
}
