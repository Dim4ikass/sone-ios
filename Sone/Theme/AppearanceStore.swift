import Combine
import SwiftUI
import UIKit

/// What `WallpaperView` shows. Pictures are finished here, so that drawing them costs nothing.
struct WallpaperLook: Equatable {
    enum Content: Equatable {
        case picture(UIImage)
        /// The user's photo in its own colors. The view tones it, so that text stays readable.
        case photo(WallpaperPhoto)
        case drawing(WallpaperPalette)
        case color(RGB)
    }

    /// Changes with every new look and starts the cross-fade.
    let id: Int
    let content: Content

    static func == (left: WallpaperLook, right: WallpaperLook) -> Bool { left.id == right.id }
}

/// The background of the app: a built-in wallpaper or a photo, on request in the colors of the current cover.
@MainActor
final class AppearanceStore: ObservableObject {
    private enum StorageKey {
        static let wallpaper = "settings.wallpaper"
        static let isAdaptive = "settings.adaptiveWallpaper"
    }

    @Published var wallpaper: Wallpaper {
        didSet {
            guard wallpaper != oldValue else { return }
            defaults.set(wallpaper.rawValue, forKey: StorageKey.wallpaper)
            updateAccent()
            render()
        }
    }

    /// Repaints the wallpaper in three tones of the cover. Off, it keeps its own colors.
    @Published var isAdaptive: Bool {
        didSet {
            guard isAdaptive != oldValue else { return }
            defaults.set(isAdaptive, forKey: StorageKey.isAdaptive)
            render()
        }
    }

    @Published private(set) var photo: WallpaperPhoto?
    @Published private(set) var look: WallpaperLook
    /// Color of the wallpaper itself, for tracks without a cover.
    @Published private(set) var accent: RGB

    private let defaults: UserDefaults
    private var isDark = true
    private var tones: CoverTones?
    private var renderTask: Task<Void, Never>?
    private var isPhotoLoaded = false

    /// Skipping through the queue must not paint every cover on the way.
    private static let settling = Duration.milliseconds(180)

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let wallpaper = defaults.string(forKey: StorageKey.wallpaper).flatMap(Wallpaper.init(rawValue:)) ?? .standard
        self.wallpaper = wallpaper
        isAdaptive = defaults.object(forKey: StorageKey.isAdaptive) as? Bool ?? true
        accent = wallpaper.accent
        look = WallpaperLook(id: 0, content: .color(Wallpaper.plainColor(isDark: true)))
    }

    // MARK: - Input

    /// The first call paints the first wallpaper.
    func show(_ scheme: ColorScheme) {
        guard look.id == 0 || isDark != (scheme == .dark) else { return }
        isDark = scheme == .dark
        render()
    }

    /// - Parameter tones: Nil when no track is loaded or its cover is unknown.
    func show(_ tones: CoverTones?) {
        guard tones != self.tones else { return }
        self.tones = tones
        if isAdaptive { render(after: Self.settling) }
    }

    // MARK: - Photo

    func loadPhoto() async {
        guard !isPhotoLoaded else { return }
        let stored = await Task.detached(priority: .userInitiated) { WallpaperPhotoStore.load() }.value
        // The user may have picked a new one in the meantime.
        guard !isPhotoLoaded else { return }
        isPhotoLoaded = true
        photo = stored
        guard wallpaper == .photo else { return }
        if stored == nil { wallpaper = .standard } else { photoChanged() }
    }

    func setPhoto(from data: Data) async throws {
        photo = try await Task.detached(priority: .userInitiated) { try WallpaperPhotoStore.save(data) }.value
        isPhotoLoaded = true
        if wallpaper == .photo { photoChanged() } else { wallpaper = .photo }
    }

    /// Back to the standard wallpaper. The photo is deleted.
    func reset() {
        WallpaperPhotoStore.delete()
        isPhotoLoaded = true
        photo = nil
        wallpaper = .standard
    }

    private func photoChanged() {
        updateAccent()
        render()
    }

    private func updateAccent() {
        let own = wallpaper == .photo ? photo?.accent : nil
        accent = own ?? wallpaper.accent
    }

    // MARK: - Painting

    private func render(after delay: Duration = .zero) {
        renderTask?.cancel()
        // Until the photo is there, the background keeps its color.
        if wallpaper == .photo, photo == nil { return }
        let (wallpaper, photo, isDark) = (wallpaper, photo, isDark)
        let curve = isAdaptive ? tones.map { ToneCurve($0, isDark: isDark) } : nil
        renderTask = Task { [weak self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled else { return }
            let content = await Task.detached(priority: .userInitiated) {
                WallpaperPainter.paint(wallpaper, photo: photo, curve: curve, isDark: isDark)
            }.value
            guard !Task.isCancelled, let self else { return }
            look = WallpaperLook(id: look.id + 1, content: content)
        }
    }
}

/// Runs off the main thread.
enum WallpaperPainter {
    /// Enough for the largest iPhone, whose screen is 2868 pixels high, and still quick to paint.
    private static let longSide = 2400

    static func paint(_ wallpaper: Wallpaper, photo: WallpaperPhoto?, curve: ToneCurve?, isDark: Bool) -> WallpaperLook.Content {
        if let palette = wallpaper.palette(isDark: isDark) {
            return .drawing(curve.map { WallpaperPalette($0, hasRidges: palette.hasRidges) } ?? palette)
        }
        if wallpaper == .photo, let photo {
            guard let curve, let image = photo.image.cgImage.flatMap({ recolored($0, curve) }) else { return .photo(photo) }
            return .picture(image)
        }
        if let url = wallpaper.picture(isDark: isDark), let image = UIImage(contentsOfFile: url.path) {
            if let curve, let painted = image.cgImage.flatMap({ recolored($0, curve) }) { return .picture(painted) }
            // Decoded here, otherwise the main thread would do it in the first frame.
            return .picture(image.preparingForDisplay() ?? image)
        }
        return .color(curve?.evenColor ?? Wallpaper.plainColor(isDark: isDark))
    }

    private static func recolored(_ image: CGImage, _ curve: ToneCurve) -> UIImage? {
        let factor = min(1, Double(longSide) / Double(max(image.width, image.height)))
        let width = max(1, Int(Double(image.width) * factor)), height = max(1, Int(Double(image.height) * factor))
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ),
            let data = context.data
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let count = width * height * 4
        Recolor.apply(curve, to: UnsafeMutableBufferPointer(start: data.bindMemory(to: UInt8.self, capacity: count), count: count))
        return context.makeImage().map { UIImage(cgImage: $0) }
    }
}
