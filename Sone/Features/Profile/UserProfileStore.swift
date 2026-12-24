import Combine
import UIKit

/// Name and picture of the user. Both stay on this device: they are neither sent nor part of a backup.
@MainActor
final class UserProfileStore: ObservableObject {
    private enum StorageKey {
        static let name = "profile.name"
    }

    static let nameLimit = 40

    @Published private(set) var name: String
    @Published private(set) var avatar: UIImage?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        name = defaults.string(forKey: StorageKey.name) ?? ""
    }

    /// First letters of up to two words, for a profile without a picture.
    var initials: String {
        name.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first).map { String($0).uppercased() }.joined()
    }

    func rename(_ name: String) {
        self.name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.nameLimit))
        defaults.set(self.name, forKey: StorageKey.name)
    }

    func reset() {
        rename("")
        removeAvatar()
    }

    func loadAvatar() async {
        guard avatar == nil else { return }
        avatar = await Task.detached(priority: .userInitiated) { AvatarStore.load() }.value
    }

    /// Keeps the part of the photo that was chosen in the circle.
    func setAvatar(_ photo: UIImage, crop: WallpaperCrop) async throws {
        avatar = try await Task.detached(priority: .userInitiated) { try AvatarStore.save(photo, crop: crop) }.value
    }

    func removeAvatar() {
        AvatarStore.delete()
        avatar = nil
    }
}

/// Keeps the picture in Application Support. Call it off the main thread.
private enum AvatarStore {
    private static let fileURL = URL.applicationSupportDirectory
        .appending(path: "Profile", directoryHint: .isDirectory)
        .appending(path: "avatar.jpg", directoryHint: .notDirectory)

    /// Enough for the largest avatar on a 3x screen.
    private static let side: CGFloat = 640

    static func save(_ photo: UIImage, crop: WallpaperCrop) throws -> UIImage {
        let image = photo.squared(crop, side: side)
        guard let jpeg = image.jpegData(compressionQuality: 0.9) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try jpeg.write(to: fileURL, options: .atomic)
        return image
    }

    static func load() -> UIImage? { UIImage(contentsOfFile: fileURL.path) }

    static func delete() { try? FileManager.default.removeItem(at: fileURL) }
}
