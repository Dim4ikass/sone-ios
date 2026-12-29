import Combine
import SwiftUI
import UIKit

/// The design of the app and its background: a wallpaper of this design or a photo, on request in the colors of the
/// current cover.
@MainActor
final class AppearanceStore: ObservableObject {
    private enum StorageKey {
        static let design = "settings.design"
        static let wallpaper = "settings.wallpaper"
        static let isAdaptive = "settings.adaptiveWallpaper"
        static let blurred = "settings.wallpaperBlurred"
        static let legacySolid = "settings.opaqueSurfaces"
        static let crop = "settings.wallpaperCrop"
    }

    /// The design of the last tap, a moment before the app shows it.
    @Published private(set) var chosenDesign: AppDesignStyle

    /// A wallpaper of another design gives way to the default one. The user's photo stays.
    @Published private(set) var design: AppDesignStyle {
        didSet {
            guard design != oldValue else { return }
            defaults.set(design.rawValue, forKey: StorageKey.design)
            ActiveDesign.shared.style = design
            chosenDesign = design
            if !wallpaper.suits(design) { wallpaper = design.defaultWallpaper }
        }
    }

    @Published var wallpaper: Wallpaper {
        didSet {
            guard wallpaper != oldValue else { return }
            defaults.set(wallpaper.rawValue, forKey: StorageKey.wallpaper)
            resolvedWallpaper = wallpaper.resolvedBlock()
            updateAccent()
            if !isSwitching { render() }
        }
    }

    /// The current scene, without replacing an automatic choice in preferences.
    @Published private(set) var resolvedWallpaper: Wallpaper

    /// Repaints the wallpaper in the colors of the cover while a track with one is loaded.
    @Published var isAdaptive: Bool {
        didSet {
            defaults.set(isAdaptive, forKey: StorageKey.isAdaptive)
            if isAdaptive != oldValue, tones != nil, canRepaint(wallpaper) { render() }
        }
    }

    @Published var wallpaperBlurred: Bool {
        didSet { defaults.set(wallpaperBlurred, forKey: StorageKey.blurred) }
    }

    @Published private(set) var photo: WallpaperPhoto?
    /// The part of the photo that is shown.
    @Published private(set) var crop: WallpaperCrop
    @Published private(set) var look: WallpaperLook
    /// Color of the wallpaper itself, for tracks without a cover.
    @Published private(set) var accent: RGB

    private let defaults: UserDefaults
    private let painter = WallpaperPainter()
    private var isDark = true
    private var tones: CoverTones?
    private var renderTask: Task<Void, Never>?
    private var switchTask: Task<Void, Never>?
    private var isSwitching = false
    /// While pictures of the old design lie over the app, nothing has to fade.
    private var isCovered = false
    private var isPhotoLoaded = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let storedDesign = defaults.string(forKey: StorageKey.design)
        let design = storedDesign.flatMap(AppDesignStyle.init(stored:))?.available ?? .standard
        if storedDesign != nil, storedDesign != design.rawValue {
            defaults.set(design.rawValue, forKey: StorageKey.design)
        }
        self.design = design
        chosenDesign = design
        ActiveDesign.shared.style = design
        let stored = defaults.string(forKey: StorageKey.wallpaper).flatMap(Wallpaper.init(rawValue:))
        let wallpaper = stored.flatMap { $0.suits(design) ? $0 : nil } ?? design.defaultWallpaper
        if defaults.string(forKey: StorageKey.wallpaper) != wallpaper.rawValue {
            defaults.set(wallpaper.rawValue, forKey: StorageKey.wallpaper)
        }
        // Keep the user's old preference once, then decouple wallpapers from card opacity.
        if defaults.object(forKey: StorageKey.blurred) == nil,
           let previous = defaults.object(forKey: StorageKey.legacySolid) as? Bool {
            defaults.set(previous, forKey: StorageKey.blurred)
        }
        defaults.removeObject(forKey: StorageKey.legacySolid)
        wallpaperBlurred = defaults.bool(forKey: StorageKey.blurred)
        self.wallpaper = wallpaper
        let resolved = wallpaper.resolvedBlock()
        resolvedWallpaper = resolved
        isAdaptive = defaults.object(forKey: StorageKey.isAdaptive) as? Bool ?? false
        crop = defaults.data(forKey: StorageKey.crop)
            .flatMap { try? JSONDecoder().decode(WallpaperCrop.self, from: $0) } ?? WallpaperCrop()
        accent = resolved.accent
        look = WallpaperLook(id: 0, content: .color(Wallpaper.plainColor(isDark: true)))
    }

    // MARK: - Design

    /// The only way to another design. Its wallpaper is painted first. Then everything changes in one step below a
    /// picture of the old look, see `DesignSwitch`. Of several quick taps only the last one counts.
    /// - Parameters:
    ///   - selection: Nil keeps the design, for the way to Studio.
    ///   - close: Lets go of the gallery.
    ///   - change: What belongs to the same step, such as the way out of Studio.
    func choose(_ selection: AppDesignStyle?, close: @escaping () -> Void = {}, change: (() -> Void)? = nil) {
        let style = selection?.available ?? design
        guard change != nil || style != chosenDesign else { return }
        chosenDesign = style
        switchTask?.cancel()
        // Back to the design that is still shown.
        guard change != nil || style != design else { return }
        let next = wallpaper.suits(style) ? wallpaper : style.defaultWallpaper
        switchTask = Task { [weak self] in
            guard let self else { return }
            let content = style == design ? nil : await paint(next)
            guard !Task.isCancelled else { return }
            isCovered = true
            await DesignSwitch.run(close: close) {
                if let content { self.show(style, content: content) }
                change?()
            } settle: {
                await self.renderTask?.value
            }
            isCovered = false
        }
    }

    private func show(_ style: AppDesignStyle, content: WallpaperLook.Content) {
        // What is being painted for the last design would come too late.
        renderTask?.cancel()
        isSwitching = true
        design = style
        isSwitching = false
        // Without the photo the background keeps its color, `loadPhoto` paints it.
        if wallpaper == .photo, photo == nil { return }
        look = WallpaperLook(id: look.id + 1, content: content, isOfDesign: true)
    }

    // MARK: - Input

    /// Runs once at the design root while active. Recalculate after a foreground change or local clock boundary.
    func followBlockClock() async {
        while !Task.isCancelled && wallpaper == .blockAuto {
            let now = Date()
            let calendar = Calendar.current
            let world = wallpaper.resolvedBlock(at: now, calendar: calendar)
            if world != resolvedWallpaper {
                resolvedWallpaper = world
                updateAccent()
                render()
            }
            let target = DateComponents(hour: world == .blockValley ? 20 : 6, minute: 0)
            let next = calendar.nextDate(after: now, matching: target, matchingPolicy: .nextTime)
            // Handle a clock or time-zone change while the app stays open too.
            let delay = min(900, max(1, next?.timeIntervalSince(now) ?? 900))
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
        }
    }

    /// The first call paints the first wallpaper.
    func show(_ scheme: ColorScheme) {
        guard look.id == 0 || isDark != (scheme == .dark) else { return }
        isDark = scheme == .dark
        render()
    }

    /// Colors of the current cover. Nil without one.
    func show(_ tones: CoverTones?) {
        guard tones != self.tones else { return }
        self.tones = tones
        // Somebody who skips through a list does not need every wallpaper on the way.
        if paintsCover { render(after: .milliseconds(180)) }
    }

    // MARK: - Photo

    func loadPhoto() async {
        guard !isPhotoLoaded else { return }
        let limit = WallpaperPhotoStore.screenLimit
        let stored = await Task.detached(priority: .userInitiated) { WallpaperPhotoStore.load(limit: limit) }.value
        // The user may have picked a new one in the meantime.
        guard !isPhotoLoaded else { return }
        isPhotoLoaded = true
        photo = stored
        guard wallpaper == .photo else { return }
        if stored == nil { wallpaper = design.defaultWallpaper } else { photoChanged() }
    }

    /// - Parameter isWallpaper: False for Studio, which leaves the wallpaper of the classic design alone.
    func setPhoto(_ image: UIImage, crop: WallpaperCrop, isWallpaper: Bool = true) async throws {
        photo = try await Task.detached(priority: .userInitiated) { try WallpaperPhotoStore.save(image) }.value
        isPhotoLoaded = true
        setCrop(crop)
        if wallpaper == .photo { photoChanged() } else if isWallpaper { wallpaper = .photo }
    }

    func setCrop(_ crop: WallpaperCrop) {
        self.crop = crop
        defaults.set(try? JSONEncoder().encode(crop), forKey: StorageKey.crop)
    }

    /// Back to the default wallpaper of the design. The photo is deleted.
    func reset() {
        removePhoto()
        wallpaper = design.defaultWallpaper
    }

    func removePhoto() {
        WallpaperPhotoStore.delete()
        isPhotoLoaded = true
        photo = nil
        if wallpaper == .photo { wallpaper = design.defaultWallpaper }
    }

    /// Everything as after installing.
    func resetAll() {
        switchTask?.cancel()
        reset()
        design = .standard
        isAdaptive = false
        wallpaperBlurred = false
        setCrop(WallpaperCrop())
    }

    private func photoChanged() {
        updateAccent()
        render()
    }

    private func updateAccent() {
        let own = wallpaper == .photo ? photo?.accent : nil
        accent = own ?? resolvedWallpaper.accent
    }

    // MARK: - Painting

    private var paintsCover: Bool { paintsCover(on: wallpaper) }

    private func paintsCover(on wallpaper: Wallpaper) -> Bool { isAdaptive && canRepaint(wallpaper) }

    private func canRepaint(_ wallpaper: Wallpaper) -> Bool {
        // Keep photos, videos and the original colors of these designs. Accents can still adapt.
        guard wallpaper != .photo, wallpaper.loopAsset == nil else { return false }
        return wallpaper.design != .blockworld && wallpaper.design != .aero && wallpaper.design != .neon
    }

    private func paint(_ wallpaper: Wallpaper) async -> WallpaperLook.Content {
        let scene = wallpaper == self.wallpaper ? resolvedWallpaper : wallpaper.resolvedBlock()
        return await painter.paint(WallpaperPainter.Request(
            wallpaper: scene,
            photo: photo,
            isDark: isDark,
            smoothing: .off,
            tones: paintsCover(on: wallpaper) ? tones : nil
        ))
    }

    private func render(after delay: Duration = .zero) {
        renderTask?.cancel()
        renderTask = Task { [weak self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled, let self else { return }
            // Until the photo is there, the background keeps its color.
            if wallpaper == .photo, photo == nil { return }
            let content = await paint(wallpaper)
            guard !Task.isCancelled else { return }
            look = WallpaperLook(id: look.id + 1, content: content, isOfDesign: isCovered)
        }
    }
}
