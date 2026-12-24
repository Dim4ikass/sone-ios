import UIKit

/// The part of the user's photo that fills the screen. It fits every screen, because it does not name any points.
struct WallpaperCrop: Codable, Equatable {
    /// 1 fills the screen without a gap.
    var zoom: Double = 1
    /// The place of the photo that lies in the middle of the screen, from 0 to 1.
    var x: Double = 0.5
    var y: Double = 0.5

    /// Where the photo lies in a frame of this size. No edge ever comes into view.
    func frame(of photo: CGSize, in size: CGSize) -> CGRect {
        guard photo.width > 0, photo.height > 0 else { return CGRect(origin: .zero, size: size) }
        let scale = max(size.width / photo.width, size.height / photo.height) * max(1, zoom)
        let shown = CGSize(width: photo.width * scale, height: photo.height * scale)
        func origin(_ middle: Double, _ length: CGFloat, _ room: CGFloat) -> CGFloat {
            min(0, max(room - length, room / 2 - middle * length))
        }
        return CGRect(
            x: origin(x, shown.width, size.width), y: origin(y, shown.height, size.height),
            width: shown.width, height: shown.height
        )
    }
}

/// How much grain and color steps of a picture are softened. The same three levels as on Windows, but wider:
/// a phone shows a landscape picture enlarged, and only about a quarter of its width.
enum WallpaperSmoothing: String, CaseIterable, Identifiable {
    case off, light, strong

    var id: String { rawValue }

    var titleKey: L10nKey {
        switch self {
        case .off: return .smoothingOff
        case .light: return .smoothingLight
        case .strong: return .smoothingStrong
        }
    }

    /// Width of the blur as a share of the longer side. On the screen of a phone, light is about 2.5 points and strong
    /// about 16 points: the first one takes the grain, the second one leaves only large, soft shapes.
    var spread: Double {
        switch self {
        case .off: return 0
        case .light: return 1.0 / 600
        case .strong: return 1.0 / 96
        }
    }
}
