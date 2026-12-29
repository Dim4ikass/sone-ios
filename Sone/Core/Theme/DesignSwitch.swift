import SwiftUI
import UIKit

/// Lays pictures of the display over the app while its design changes, and only takes them away once the new one is
/// completely drawn. No bar, card or background can arrive on its own, and the old look never comes back into view.
///
/// The gallery is a picture of its own. It leaves downwards like any sheet and uncovers the finished design.
@MainActor
enum DesignSwitch {
    private static weak var cover: Cover?
    /// A sheet that does not go away must not keep the app covered.
    private static let patience = 40

    /// - Parameters:
    ///   - close: Lets go of the gallery, below its own picture.
    ///   - change: Everything that belongs to the new design, in one step and without animations.
    ///   - settle: Returns when the wallpaper of the new design is painted.
    static func run(close: () -> Void, change: () -> Void, settle: () async -> Void) async {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
        let cover = window.flatMap(Cover.init(of:))
        // A second change can begin before the first pictures have left. The new ones already show them.
        Self.cover?.removeFromSuperview()
        Self.cover = cover
        if let window, let cover { window.addSubview(cover) }

        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still, close)
        if let root = window?.rootViewController {
            // A sheet whose presenting screen is replaced meanwhile would stay open.
            for _ in 0..<patience where root.presentedViewController != nil { await frames(1) }
            if root.presentedViewController != nil { root.dismiss(animated: false) }
        }
        withTransaction(still, change)
        guard let cover else { return }
        // Light or dark arrives one pass after the design and may paint the wallpaper once more.
        await frames(3)
        await settle()
        await frames(2)
        cover.leave()
    }

    /// Goes on even in a cancelled task: a change that has begun is always finished.
    private static func frames(_ count: Int) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(count) / 60) { done.resume() }
        }
    }
}

/// What was on the display before the change. Swallows taps until the new design can take them.
private final class Cover: UIView {
    private let page = UIView()
    private let panel = UIView()

    init?(of window: UIWindow) {
        guard let picture = window.snapshotView(afterScreenUpdates: false) else { return nil }
        super.init(frame: window.bounds)
        accessibilityElementsHidden = true
        page.frame = bounds
        page.addSubview(picture)
        addSubview(page)
        guard let sheet = window.rootViewController?.presentedViewController?.view else { return }
        let area = sheet.convert(sheet.bounds, to: window).intersection(bounds)
        guard !area.isEmpty, let picture = window.resizableSnapshotView(
            from: area, afterScreenUpdates: false, withCapInsets: UIEdgeInsets()
        ) else { return }
        // The page keeps exactly what the panel does not show, corners included. Together they equal the display.
        let corner: CGFloat = 38
        var outline = area
        // At the lower edge of the display there are no corners to cut.
        if area.maxY >= bounds.maxY { outline.size.height += corner }
        let hole = UIBezierPath(rect: bounds)
        hole.append(UIBezierPath(roundedRect: outline, cornerRadius: corner))
        let rest = CAShapeLayer()
        rest.fillRule = .evenOdd
        rest.path = hole.cgPath
        page.layer.mask = rest
        let shape = CAShapeLayer()
        shape.path = UIBezierPath(roundedRect: CGRect(origin: .zero, size: outline.size), cornerRadius: corner).cgPath
        panel.frame = area
        panel.layer.mask = shape
        panel.addSubview(picture)
        addSubview(panel)
    }

    required init?(coder: NSCoder) { nil }

    /// The page fades quickly, so that nothing of the old design shows behind the leaving panel.
    func leave() {
        isUserInteractionEnabled = false
        let hasPanel = panel.superview != nil
        let fade = UIViewPropertyAnimator(duration: hasPanel ? 0.24 : 0.32, curve: .easeInOut) { [self] in page.alpha = 0 }
        defer { fade.startAnimation() }
        guard hasPanel, !UIAccessibility.isReduceMotionEnabled else {
            fade.addAnimations { [self] in panel.alpha = 0 }
            fade.addCompletion { [self] _ in removeFromSuperview() }
            return
        }
        // Critically damped with a response of 0.38 s: the speed of a sheet that the system closes.
        let spring = UISpringTimingParameters(mass: 1, stiffness: 273, damping: 33, initialVelocity: .zero)
        let slide = UIViewPropertyAnimator(duration: 0, timingParameters: spring)
        slide.addAnimations { [self] in
            panel.transform = CGAffineTransform(translationX: 0, y: bounds.height - panel.frame.minY)
        }
        slide.addCompletion { [self] _ in removeFromSuperview() }
        slide.startAnimation()
    }
}
