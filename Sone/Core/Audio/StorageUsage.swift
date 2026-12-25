import Foundation

/// How much of the device the app fills with music from the internet and with covers, in bytes.
struct StorageUsage: Equatable {
    enum Kind: CaseIterable {
        /// Songs that the user keeps. Only the user deletes them.
        case downloads
        /// What was played lately.
        case audio
        case covers
    }

    private var sizes: [Kind: Int64] = [:]

    subscript(kind: Kind) -> Int64 { sizes[kind] ?? 0 }

    var total: Int64 { sizes.values.reduce(0, +) }

    /// Looks at every file, so it does not run on the main thread.
    static func measure() async -> StorageUsage {
        await Task.detached(priority: .userInitiated) {
            var usage = StorageUsage()
            for kind in Kind.allCases { usage.sizes[kind] = size(of: folder(of: kind)) }
            return usage
        }.value
    }

    /// Empties a cache. Downloads and the files of the user lie in other folders and are never touched.
    static func clear(_ kind: Kind) async {
        switch kind {
        case .downloads: break
        case .audio: await AudioStreamCache.shared.removeUnused()
        case .covers: await Task.detached(priority: .userInitiated) { CoverImageCache.clear() }.value
        }
    }

    private static func folder(of kind: Kind) -> URL {
        switch kind {
        case .downloads: return OfflineStorage.folder
        case .audio: return AudioStreamCache.folder
        case .covers: return CoverImageCache.directory
        }
    }

    /// 0 for a folder that does not exist yet.
    private static func size(of folder: URL) -> Int64 {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys) else { return 0 }
        return files.reduce(0) { sum, file in
            guard let url = file as? URL, let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true else { return sum }
            return sum + Int64(values.fileSize ?? 0)
        }
    }
}
