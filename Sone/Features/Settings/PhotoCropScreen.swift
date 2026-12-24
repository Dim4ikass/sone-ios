import SwiftUI

/// A photo that still has to get its place, or that gets another one.
struct PhotoToCrop: Identifiable {
    let id = UUID()
    let image: UIImage
    var crop = WallpaperCrop()
    /// Already the wallpaper, only the part that is shown changes.
    var isCurrent = false
}

/// The photo as large as the screen, exactly as it will lie behind the app. Two fingers zoom, one moves it.
struct PhotoCropScreen: View {
    @EnvironmentObject private var localization: LocalizationManager

    let photo: PhotoToCrop
    let onCancel: () -> Void
    let onDone: (WallpaperCrop) -> Void

    /// Changes with every step of the fingers, so nothing here may observe it.
    @State private var position = CropPosition()

    var body: some View {
        CropView(image: photo.image, start: photo.crop, position: position)
            .ignoresSafeArea()
            .accessibilityLabel(localization[.wallpaperPhoto])
            .overlay {
                VStack(spacing: 0) {
                    HStack {
                        button(.cancel, symbolName: "xmark", action: onCancel)
                        Spacer(minLength: Metrics.gap)
                        button(.done, symbolName: "checkmark") { onDone(position.crop ?? photo.crop) }
                    }
                    Spacer(minLength: 0)
                    Text(localization[.cropHint])
                        .font(.footnote.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .glassSurface(in: Capsule())
                        .allowsHitTesting(false)
                }
                .padding(Metrics.margin)
            }
            .background { Color.black.ignoresSafeArea() }
    }

    private func button(_ title: L10nKey, symbolName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(localization[title], systemImage: symbolName)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 18)
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(Capsule())
        }
        .buttonStyle(.pressable(haptic: true))
        .glassSurface(in: Capsule(), interactive: true)
    }
}

/// Carries the current place of the photo from UIKit to the button.
@MainActor
final class CropPosition {
    var crop: WallpaperCrop?
}

/// `UIScrollView` brings pinching, momentum and the soft edges.
private struct CropView: UIViewRepresentable {
    let image: UIImage
    let start: WallpaperCrop
    let position: CropPosition

    func makeCoordinator() -> Coordinator { Coordinator(position: position) }

    func makeUIView(context: Context) -> CropScrollView {
        let view = CropScrollView()
        view.delegate = context.coordinator
        view.show(image, start: start)
        return view
    }

    func updateUIView(_ view: CropScrollView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIScrollViewDelegate {
        private let position: CropPosition

        init(position: CropPosition) {
            self.position = position
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            (scrollView as? CropScrollView)?.picture
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) { read(scrollView) }

        func scrollViewDidZoom(_ scrollView: UIScrollView) { read(scrollView) }

        private func read(_ scrollView: UIScrollView) {
            guard let view = scrollView as? CropScrollView, view.isReady else { return }
            position.crop = view.crop
        }
    }
}

private final class CropScrollView: UIScrollView {
    private(set) var picture: UIImageView?
    private var start = WallpaperCrop()
    private var photoSize = CGSize.zero
    private var laidOut = CGSize.zero

    private static let maximumZoom: CGFloat = 5

    /// False until the photo has its size on the screen.
    var isReady: Bool { laidOut.width > 0 && contentSize.width > 0 }

    var crop: WallpaperCrop {
        WallpaperCrop(
            zoom: Double(max(1, zoomScale)),
            x: Double((contentOffset.x + bounds.width / 2) / contentSize.width).clamped(to: 0...1),
            y: Double((contentOffset.y + bounds.height / 2) / contentSize.height).clamped(to: 0...1)
        )
    }

    func show(_ image: UIImage, start: WallpaperCrop) {
        self.start = start
        photoSize = image.size
        backgroundColor = .black
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        minimumZoomScale = 1
        maximumZoomScale = Self.maximumZoom
        let picture = UIImageView(image: image)
        addSubview(picture)
        self.picture = picture
    }

    /// Runs with every step of scrolling as well, but the size of the screen is news only once.
    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, bounds.size != laidOut, let picture else { return }
        let place = isReady ? crop : start
        laidOut = .zero
        let size = bounds.size
        zoomScale = 1
        picture.frame = CGRect(origin: .zero, size: WallpaperCrop().frame(of: photoSize, in: size).size)
        contentSize = picture.frame.size
        zoomScale = min(Self.maximumZoom, max(1, place.zoom))
        let frame = place.frame(of: photoSize, in: size)
        contentOffset = CGPoint(x: -frame.minX, y: -frame.minY)
        laidOut = size
    }
}
