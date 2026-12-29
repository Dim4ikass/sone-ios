import SwiftUI
import UIKit

/// A continuous ease-in in radius space, with zero slope at both ends.
/// The weights are optical radii, never the opacity of one flat blur.
enum EdgeRamp {
    /// The transition below a header, once the content has moved that far.
    static let length: CGFloat = 44
    static let radius: CGFloat = 28

    static func reach(fromStart distance: CGFloat) -> CGFloat { min(length, max(0, distance)) }

    /// Two points are finer than the eye can follow and keep the number of filters for one scroll small.
    static func step(fromStart distance: CGFloat) -> CGFloat {
        (reach(fromStart: distance) / 2).rounded(.up) * 2
    }

    static func weight(_ t: CGFloat) -> CGFloat {
        let eased = smooth(t)
        return eased * eased
    }

    /// The first rows only touch the empty margin of the header. Reaching the full radius over that way
    /// keeps a detailed wallpaper behind the title from changing at once.
    static func strength(at reach: CGFloat) -> CGFloat { smooth(reach / 16) }

    private static func smooth(_ t: CGFloat) -> CGFloat {
        let x = min(1, max(0, t))
        return x * x * (3 - 2 * x)
    }
}

/// Blurs the live view below it, at the full radius behind the header and down to nothing over `reach`.
/// The view always keeps `EdgeRamp.length` below the header, so scrolling never changes its layout.
///
/// Only a real backdrop sees native lists, sliders, videos and materials. The filter is not public. Without it the
/// view falls back to a feathered system material.
struct VariableBackdrop: UIViewRepresentable {
    let reach: CGFloat

    func makeUIView(context: Context) -> Surface { Surface(frame: .zero) }

    func updateUIView(_ surface: Surface, context: Context) { surface.reach = reach }

    final class Surface: UIView {
        private let effectView = UIVisualEffectView(effect: UIBlurEffect(style: .regular))
        private weak var installed: NSObject?
        private var installedHeight: CGFloat = 0
        private var isStale = true

        var reach: CGFloat = 0 {
            didSet {
                guard reach != oldValue else { return }
                isStale = true
                setNeedsLayout()
            }
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isHidden = true
            addSubview(effectView)
            // UIKit rebuilds the material with its own filters when the appearance changes.
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: Surface, _: UITraitCollection) in
                view.rebuild()
            }
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            rebuild()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            // At the start of a list nothing is sampled at all.
            isHidden = reach <= 0
            guard reach > 0, bounds.height > EdgeRamp.length else { return }
            if effectView.frame != bounds { effectView.frame = bounds }
            install()
        }

        private func rebuild() {
            isStale = true
            setNeedsLayout()
        }

        private func install() {
            guard let backdrop = effectView.subviews.last(where: {
                NSStringFromClass(type(of: $0)).lowercased().contains("backdrop")
            }) else { return feather() }
            let isCurrent = installed != nil && (backdrop.layer.filters?.first as? NSObject) === installed
            guard isStale || !isCurrent || installedHeight != bounds.height else { return }
            // A filter that is in use ignores new values, so every step gets a new one.
            guard let filter = Self.makeFilter(),
                  let ramp = RampImages.image(height: bounds.height, reach: reach) else { return feather() }
            filter.setValue(EdgeRamp.radius * EdgeRamp.strength(at: reach), forKey: "inputRadius")
            filter.setValue(ramp, forKey: "inputMaskImage")
            filter.setValue(true, forKey: "inputNormalizeEdges")
            backdrop.layer.filters = [filter]
            // Fewer pixels to blur. Coarser copies show steps where the ramp ends.
            backdrop.layer.setValue(0.75, forKey: "scale")
            effectView.mask = nil
            // The tint of the material would end in a visible line.
            for view in effectView.subviews where view !== backdrop { view.isHidden = true }
            installed = filter
            installedHeight = bounds.height
            isStale = false
        }

        private static func makeFilter() -> NSObject? {
            let factory = NSSelectorFromString("filterWithType:")
            guard let type = NSClassFromString("CAFilter") as? NSObject.Type, type.responds(to: factory) else { return nil }
            return type.perform(factory, with: "variableBlur")?.takeUnretainedValue() as? NSObject
        }

        private func feather() {
            let fade = CAGradientLayer()
            fade.frame = bounds
            fade.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
            let start = bounds.height - EdgeRamp.length
            fade.locations = [0, NSNumber(value: Double(start / bounds.height)),
                              NSNumber(value: Double((start + reach) / bounds.height))]
            let view = UIView(frame: bounds)
            view.layer.addSublayer(fade)
            effectView.mask = view
            installed = nil
            isStale = false
        }
    }
}

/// The alpha of a ramp is the share of the radius at that height. Every header needs the same few pictures again
/// with each scroll from the top.
@MainActor
private enum RampImages {
    private struct Key: Hashable {
        let height: Int
        let reach: Int
    }

    private static var stored: [Key: CGImage] = [:]

    static func image(height: CGFloat, reach: CGFloat) -> CGImage? {
        let key = Key(height: Int(height.rounded(.up)), reach: Int(reach.rounded(.up)))
        if let image = stored[key] { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // One row for each point. The filter interpolates between them.
        let size = CGSize(width: 4, height: CGFloat(key.height))
        let end = CGFloat(key.height) - EdgeRamp.length + CGFloat(key.reach)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            for row in 0..<key.height {
                let weight = EdgeRamp.weight((end - CGFloat(row) - 0.5) / CGFloat(max(1, key.reach)))
                guard weight > 0 else { break }
                UIColor(white: 0, alpha: weight).setFill()
                context.fill(CGRect(x: 0, y: CGFloat(row), width: 4, height: 1))
            }
        }.cgImage
        // Rotation and large text add a few heights. Nothing worth keeping for good.
        if stored.count > 200 { stored.removeAll() }
        stored[key] = image
        return image
    }
}
