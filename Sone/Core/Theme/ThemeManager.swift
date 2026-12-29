import SwiftUI
import UIKit

/// Light and dark, and the accent color that follows the track or the wallpaper.
@MainActor
final class ThemeManager: ObservableObject {
    private enum StorageKey {
        static let appearance = "settings.appearance"
    }

    @Published var appearance: Appearance {
        didSet {
            defaults.set(appearance.rawValue, forKey: StorageKey.appearance)
            applyAppearance()
        }
    }

    /// From `AppearanceStore`, for tracks without a cover.
    @Published var wallpaperAccent = Wallpaper.standard.accent
    /// Colors of the current cover. Nil without one.
    @Published private(set) var cover: ColorSampler.Result?

    private let defaults: UserDefaults
    private var coverTask: Task<Void, Never>?
    /// Somebody who flips through a list does not need the colors of every cover on the way.
    private static let calm = Duration.milliseconds(150)
    /// Keep only compact color samples. Never retain the decoded bitmaps here.
    private var samples: [String: ColorSampler.Result] = [:]
    private var sampleOrder: [String] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = defaults.string(forKey: StorageKey.appearance).flatMap(Appearance.init(rawValue:)) ?? .standard
    }

    // MARK: - Appearance

    /// Overrides the style of the windows. Unlike `preferredColorScheme(nil)`, this also switches
    /// open sheets back to the system style at once.
    func applyAppearance() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.overrideUserInterfaceStyle = ActiveDesign.shared.style == .blockworld ? .dark : appearance.interfaceStyle
            }
        }
    }

    // MARK: - Colors of the cover

    /// Colors for the backgrounds that follow the cover. Nil without one, they then show the wallpaper.
    var coverTones: CoverTones? { cover?.tones }

    /// Tracks without artwork use the color of the wallpaper.
    func clearCover() {
        coverTask?.cancel()
        guard cover != nil else { return }
        coverTask = Task { [weak self] in
            try? await Task.sleep(for: Self.calm)
            guard !Task.isCancelled else { return }
            self?.show(nil)
        }
    }

    nonisolated static func trackSampleKey(id: String, source: String) -> String {
        "track \(id.utf8.count):\(id)\(source)"
    }

    /// A known color can be displayed before the large artwork finishes loading.
    func awaitCover(key: String) {
        coverTask?.cancel()
        if let known = samples[key] { show(known) }
    }

    /// Takes the colors from the artwork, away from the main thread.
    /// - Parameter key: Names the picture, so that its colors can be found again.
    func updateCover(_ artwork: UIImage, key: String) {
        coverTask?.cancel()
        if let known = samples[key] {
            show(known)
            return
        }
        coverTask = Task { [weak self] in
            // The first cover has nothing to wait for.
            if self?.cover != nil { try? await Task.sleep(for: Self.calm) }
            guard !Task.isCancelled else { return }
            let sample = await Task.detached(priority: .utility) { ColorSampler.sample(artwork) }.value
            guard !Task.isCancelled, let self else { return }
            if let sample {
                if sampleOrder.count >= 64 { samples.removeValue(forKey: sampleOrder.removeFirst()) }
                sampleOrder.append(key)
                samples[key] = sample
            }
            show(sample)
        }
    }

    /// The accent color glides over at the same speed as the background.
    private func show(_ sample: ColorSampler.Result?) {
        guard sample != cover else { return }
        withAnimation(Motion.backdrop) { cover = sample }
    }

    // MARK: - Accent

    /// Always readable on the surfaces of the given theme.
    func accent(for scheme: ColorScheme) -> Color {
        readableAccent(for: scheme).color
    }

    /// Text and icons on top of a surface filled with the accent color.
    func onAccent(for scheme: ColorScheme) -> Color {
        let accent = readableAccent(for: scheme)
        return accent.contrast(with: .black) >= accent.contrast(with: .white) ? .black : .white
    }

    private func readableAccent(for scheme: ColorScheme) -> RGB {
        baseAccent.readable(on: SurfaceTone.rgb(isDark: scheme == .dark))
    }

    private var baseAccent: RGB {
        if ActiveDesign.shared.style == .blockworld { return wallpaperAccent }
        return cover?.accent ?? wallpaperAccent
    }
}
