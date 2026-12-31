import SwiftUI
import UIKit

/// Only active for a portrait player with artwork beneath the status bar.
/// Map the bitmap actually shown, including placeholders, retries and newly resolved covers.
@MainActor
final class PlayerStatus: ObservableObject {
    @Published private(set) var light: Bool?
    var frame = CGRect.zero { didSet { refresh() } }
    var width: CGFloat = 0 { didSet { refresh() } }
    var vinylStep = 0 { didSet { if vinyl && vinylStep != oldValue { refresh() } } }
    private var top: CGFloat = 0
    private var vinyl = false
    private var image: UIImage?
    private var map: (values: [Double], side: Int)?
    private var work: Task<Void, Never>?

    func configure(top: CGFloat, vinyl: Bool) {
        self.top = top
        self.vinyl = vinyl
        if top <= 0 {
            work?.cancel()
            work = nil
        } else if map == nil {
            sample()
        }
        refresh()
    }

    func display(_ image: UIImage?) {
        guard self.image !== image else { return }
        work?.cancel()
        work = nil
        self.image = image
        map = nil
        refresh()
        sample()
    }

    private func sample() {
        guard top > 0, work == nil, let image else { return }
        work = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let result = await Task.detached(priority: .utility) { ColorSampler.statusMap(image) }.value
            guard let self, !Task.isCancelled, self.image === image else { return }
            work = nil
            map = result
            refresh()
        }
    }

    private func refresh() {
        let next = map.flatMap {
            Self.background($0.values, side: $0.side, frame: frame, width: width,
                            top: top, vinylTurn: vinyl ? vinylStep : nil, previous: light)
        }
        if next != light { light = next }
    }

    nonisolated static func requested(_ light: Bool?, settled: Bool, active: Bool, covered: Bool) -> Bool? {
        settled && active && !covered ? light : nil
    }

    /// The existing vinyl clock advances six degrees per second. No extra timer.
    nonisolated static func turn(_ degrees: Double) -> Int {
        degrees.isFinite ? Int((degrees.truncatingRemainder(dividingBy: 360) / 6).rounded()) : 0
    }

    /// Read only the clock and signal areas. The measured rectangle includes scroll offset.
    /// Neon centres a tall crop horizontally, aligning shorter crops at the top.
    nonisolated static func background(_ values: [Double], side: Int, frame: CGRect,
                                       width: CGFloat, top: CGFloat, vinylTurn: Int?,
                                       previous: Bool? = nil) -> Bool? {
        guard top > 0, width > 0, side > 0, values.count == side * side,
              frame.width > 0, frame.height > 0, frame.maxY > 0, frame.minY < top else { return nil }
        let angle = Double(vinylTurn ?? 0) * .pi / 30
        let c = cos(angle), s = sin(angle)
        var sum = 0.0
        var count = 0
        for y: CGFloat in [0.42, 0.60, 0.78] {
            for x: CGFloat in [0.10, 0.16, 0.22, 0.78, 0.84, 0.90] {
                let point = CGPoint(x: x * width, y: y * top)
                guard frame.contains(point) else { continue }
                let extent = max(frame.width, frame.height)
                let dx = Double((point.x - frame.midX) / extent)
                let dy = Double((point.y - frame.minY) / extent) - 0.5
                if vinylTurn != nil && dx * dx + dy * dy > 0.25 { continue }
                let column = Int((0.5 + c * dx + s * dy) * Double(side))
                let row = Int((0.5 - s * dx + c * dy) * Double(side))
                guard (0..<side).contains(column), (0..<side).contains(row) else { continue }
                sum += values[row * side + column]
                count += 1
            }
        }
        guard count >= 6 else { return nil }
        let luminance = sum / Double(count)
        // Keep the last choice close to the equal-contrast threshold on a moving picture.
        if let previous, (0.16...0.20).contains(luminance) { return previous }
        return (luminance + 0.05) / 0.05 >= 1.05 / (luminance + 0.05)
    }
}

/// A temporary window trait chooses status icon contrast. Keep SwiftUI's original
/// palette, wallpaper and user preference intact, including on return from a sheet.
struct PlayerStatusContrast: ViewModifier {
    @ObservedObject var lift: PlayerLift
    @ObservedObject private var status: PlayerStatus
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var appearance: AppearanceStore
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var car: CarModeController
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    @State private var original: ColorScheme?
    @State private var adjusted: UIWindow?

    init(lift: PlayerLift) {
        self.lift = lift
        self.status = lift.slots.status
    }

    private var requested: Bool? {
        let covered = router.playerPanelPresented || router.playerArtworkPresented || router.quickAdd != nil || car.isPresented
        return PlayerStatus.requested(status.light, settled: lift.settled, active: phase == .active, covered: covered)
    }

    func body(content: Content) -> some View {
        let palette = original ?? scheme
        content
            .environment(\.colorScheme, palette)
            .tint(theme.accent(for: palette))
            .onChange(of: palette, initial: true) { _, value in appearance.show(value) }
            .onChange(of: requested, initial: true) { _, light in apply(light) }
            .onDisappear { apply(nil) }
    }

    private func apply(_ light: Bool?) {
        guard let light else {
            guard let adjusted else { return }
            adjusted.overrideUserInterfaceStyle = theme.appearance.interfaceStyle
            self.adjusted = nil
            original = nil
            return
        }
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }.filter { $0.isKeyWindow }
        guard windows.count == 1, let window = windows.first else { return }
        if original == nil { original = scheme }
        adjusted = window
        window.overrideUserInterfaceStyle = light ? .light : .dark
    }
}
