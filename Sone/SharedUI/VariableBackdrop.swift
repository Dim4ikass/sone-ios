import SwiftUI
import UIKit

/// A continuous ease-in in radius space, with zero slope at both ends.
/// 0, 1, 2, 4, 8, 16, 28 are optical radii, never opacity stops.
enum EdgeRamp {
    static func reach(fromStart distance: CGFloat) -> CGFloat { min(44, max(0, distance)) }

    static func weight(_ t: CGFloat) -> CGFloat {
        let x = min(1, max(0, t))
        let eased = x * x * (3 - 2 * x)
        return eased * eased
    }
}

#if os(iOS)
/// The 18.x renderer needs a real backdrop, including native lists, sliders
/// and materials. A SwiftUI layerEffect cannot rasterize UIKit controls.
/// Keep the non-public Core Animation filter out of the native iOS 26 path.
struct VariableBackdrop: UIViewRepresentable {
    let reach: CGFloat

    func makeUIView(context: Context) -> Surface {
        let surface = Surface(effect: UIBlurEffect(style: .systemUltraThinMaterial))
        surface.isUserInteractionEnabled = false
        return surface
    }

    func updateUIView(_ surface: Surface, context: Context) {
        surface.configure(reach: reach)
    }

    final class Surface: UIVisualEffectView {
        private var reach: CGFloat = 0
        private var lastSize: CGSize = .zero
        private weak var configuredBackdrop: CALayer?
        private var retainedFilter: NSObject?

        func configure(reach: CGFloat) {
            guard self.reach != reach else { return }
            self.reach = reach
            lastSize = .zero
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.height > 0, reach > 0 else { return }
            let backdrop = subviews.first?.layer
            if lastSize == bounds.size, configuredBackdrop === backdrop {
                guard let backdrop, let retainedFilter else { return }
                if (backdrop.filters?.first as? NSObject) !== retainedFilter {
                    backdrop.filters = [retainedFilter]
                }
                return
            }
            lastSize = bounds.size
            configuredBackdrop = backdrop
            let factory = NSSelectorFromString("filterWithType:")
            guard let backdrop, let type = NSClassFromString("CAFilter") as? NSObject.Type,
                  type.responds(to: factory),
                  let filter = type.perform(factory, with: "variableBlur")?.takeUnretainedValue() as? NSObject,
                  let maskImage = rampImage() else {
                // A missing private capability must still leave a feathered system material.
                let feather = UIView(frame: bounds)
                let fade = CAGradientLayer()
                fade.frame = feather.bounds
                fade.startPoint = CGPoint(x: 0.5, y: 0)
                fade.endPoint = CGPoint(x: 0.5, y: 1)
                fade.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
                fade.locations = [0, NSNumber(value: Double(max(0, 1 - reach / bounds.height))), 1]
                feather.layer.addSublayer(fade)
                mask = feather
                retainedFilter = nil
                return
            }
            if mask != nil { mask = nil }
            filter.setValue(28.0, forKey: "inputRadius")
            filter.setValue(maskImage, forKey: "inputMaskImage")
            filter.setValue(true, forKey: "inputNormalizeEdges")
            retainedFilter = filter
            backdrop.filters = [filter]
            // The filter already samples the live view. A material tint above it
            // would create a visible rectangle at the end of the ramp.
            for tint in subviews.dropFirst() { tint.alpha = 0 }
        }

        private func rampImage() -> CGImage? {
            // Eight identical columns stretch across the width. Generate once per
            // layout size, independent of scrolling and video playback.
            let rows = max(2, Int((bounds.height * traitCollection.displayScale).rounded(.up)))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let size = CGSize(width: 8, height: CGFloat(rows))
            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                for row in 0..<rows {
                    let distance = CGFloat(rows - 1 - row) / CGFloat(rows - 1)
                    let weight = EdgeRamp.weight(distance * bounds.height / reach)
                    UIColor(white: 0, alpha: weight).setFill()
                    context.fill(CGRect(x: 0, y: CGFloat(row), width: 8, height: 1))
                }
            }.cgImage
        }
    }
}
#endif
