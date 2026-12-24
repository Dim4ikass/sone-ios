import UIKit

extension UIImage {
    /// Decoded copy whose longer side has at most `limit` pixels.
    func downscaled(toLongSide limit: CGFloat) -> UIImage? {
        let pixels = CGSize(width: size.width * scale, height: size.height * scale)
        let longSide = max(pixels.width, pixels.height)
        guard longSide > 0 else { return nil }
        let factor = min(1, limit / longSide)
        let target = CGSize(
            width: max(1, (pixels.width * factor).rounded()),
            height: max(1, (pixels.height * factor).rounded())
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        // Drawing also bakes in the photo orientation, which `cgImage` would ignore.
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// The chosen part as a square picture with this many pixels at each side.
    func squared(_ crop: WallpaperCrop, side: CGFloat) -> UIImage {
        let square = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: square, format: format).image { _ in
            draw(in: crop.frame(of: size, in: square))
        }
    }
}
