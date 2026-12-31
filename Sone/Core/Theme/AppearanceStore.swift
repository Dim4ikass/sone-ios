import Combine
import SwiftUI
import UIKit

/// The design of the app and its background: a wallpaper of this design or a photo, on request in the colors of the
/// current cover.
@MainActor
final class AppearanceStore: ObservableObject {
    /// The design of the last tap, a moment before the app shows it.
    @Published private(set) var chosenDesign: AppDesignStyle

    func preferences(for style: AppDesignStyle) -> DesignPreferences {
        let active = DesignPreferences(wallpaper: wallpaper, adaptive: isAdaptive, blurred: wallpaperBlurred)
        return design == style ? active : active.resolve(style, in: defaults)
    }

    @Published private(set) var design: AppDesignStyle {
        didSet {
            guard design != oldValue else { return }
            defaults.set(design.rawValue, forKey: StorageKey.design)
            ActiveDesign.shared.style = design
            chosenDesign = design
            let previous = DesignPreferences(wallpaper: wallpaper, adaptive: isAdaptive, blurred: wallpaperBlurred)
            previous.save(oldValue, in: defaults)
            let next = previous.resolve(design, in: defaults)
            wallpaper = next.wallpaper
            isAdaptive = next.adaptive
            wallpaperBlurred = next.blurred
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
            if !isSwitching, isAdaptive != oldValue, tones != nil, canRepaint(wallpaper) { render() }
        }
    }

    @Published var wallpaperBlurred: Bool {
        didSet { defaults.set(wallpaperBlurred, forKey: StorageKey.blurred) }
    }

    @Published private(set) var photo: WallpaperPhoto?
    @Published var studio: StudioWallpaper { didSet { studio.persist(in: defaults) } }
    @Published private(set) var photoBusy = false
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
        let (design, wallpaper) = StorageKey.restore(in: defaults)
        self.design = design
        chosenDesign = design
        ActiveDesign.shared.style = design
        wallpaperBlurred = defaults.bool(forKey: StorageKey.blurred)
        studio = StudioWallpaper(defaults: defaults)
        self.wallpaper = wallpaper
        let resolved = wallpaper.resolvedBlock()
        resolvedWallpaper = resolved
        isAdaptive = defaults.object(forKey: StorageKey.isAdaptive) as? Bool ?? false
        crop = defaults.data(forKey: StorageKey.crop)
            .flatMap { try? JSONDecoder().decode(WallpaperCrop.self, from: $0) } ?? WallpaperCrop()
        accent = resolved.accent
        look = WallpaperLook(id: 0, content: .color(Wallpaper.plainColor(isDark: true)))
    }

    func preheat(_ selection: AppDesignStyle?) async {
        let next = selection.map { preferences(for: $0).wallpaper }
        let target = next.flatMap { wallpaper == .photo || (tones != nil && paintsCover(on: $0)) ? nil : $0.resolvedBlock() }
        await painter.prepare(target, isDark: isDark)
    }

    /// Paint first, then switch the gallery and the active shell together. Nil keeps the classic design for Studio.
    func choose(_ selection: AppDesignStyle?, close: (() -> Void)? = nil, change: (() -> Void)? = nil) {
        let style = selection?.available ?? design
        guard change != nil || style != chosenDesign else { return }
        chosenDesign = style
        switchTask?.cancel()
        // Back to the design that is still shown.
        guard change != nil || style != design else { return }
        let next = preferences(for: style)
        switchTask = Task { [weak self] in
            guard let self else { return }
            let content = style == design ? nil : await paint(next.wallpaper, adaptive: next.adaptive)
            guard !Task.isCancelled else { return }
            isCovered = true
            await DesignSwitch.run(close: close) {
                if let content { self.show(style, content: content) }
                change?()
            } settle: {
                if selection != nil { await self.renderTask?.value }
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

    /// Recalculate after a foreground change or local clock boundary.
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
        let (stored, own) = await WallpaperPhotoStore.restore(in: defaults)
        // The user may have picked a new one in the meantime.
        guard !isPhotoLoaded else { return }
        isPhotoLoaded = true
        photo = stored
        if let own { studio.photo = own }
        guard wallpaper == .photo else { return }
        if stored == nil { wallpaper = design.defaultWallpaper } else { photoChanged() }
    }

    func setPhoto(_ image: UIImage, crop: WallpaperCrop, forStudio: Bool) async throws {
        guard !photoBusy else { throw CancellationError() }
        photoBusy = true
        defer { photoBusy = false }
        await loadPhoto()
        let saved = try await WallpaperPhotoStore.shared.save(image, studio: forStudio)
        if forStudio {
            studio.crop = crop
            studio.photo = saved
            return
        }
        photo = saved
        setCrop(crop)
        if wallpaper == .photo { photoChanged() } else { wallpaper = .photo }
    }

    func setCrop(_ crop: WallpaperCrop) {
        self.crop = crop
        defaults.set(try? JSONEncoder().encode(crop), forKey: StorageKey.crop)
    }

    func resetPhoto(forStudio: Bool) async {
        guard !photoBusy else { return }
        photoBusy = true
        defer { photoBusy = false }
        if forStudio {
            studio.clear()
            defaults.set(false, forKey: StudioWallpaper.key)
        } else {
            photo = nil
            wallpaper = design.defaultWallpaper
        }
        await WallpaperPhotoStore.shared.delete(studio: forStudio)
    }

    /// Everything as after installing.
    func resetAll() async {
        switchTask?.cancel()
        isPhotoLoaded = true
        await resetPhoto(forStudio: true)
        await resetPhoto(forStudio: false)
        studio.wallpaperBlurred = false
        design = .standard
        DesignPreferences.removeAll(in: defaults)
        wallpaper = design.defaultWallpaper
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

    private func paint(_ wallpaper: Wallpaper, adaptive: Bool? = nil) async -> WallpaperLook.Content {
        let scene = wallpaper == self.wallpaper ? resolvedWallpaper : wallpaper.resolvedBlock()
        return await painter.paint(WallpaperPainter.Request(
            wallpaper: scene,
            photo: photo,
            isDark: isDark,
            smoothing: .off,
            tones: (adaptive ?? isAdaptive) && canRepaint(wallpaper) ? tones : nil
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
