import SwiftUI

/// A photo that still has to get its place, or that gets another one.
struct PhotoToCrop: Identifiable {
    let id = UUID()
    let image: UIImage
    var crop = WallpaperCrop()
    /// Already the wallpaper, only the part that is shown changes.
    var isCurrent = false
}

/// The part of the crop screen that will be kept.
enum CropWindow {
    /// Everything, for a wallpaper.
    case screen
    /// The picture of the profile. The crop then belongs to the square around the circle.
    case circle
    /// The cover of a playlist.
    case square
}

/// The photo as large as the screen, exactly as it will lie behind the app, or below a window for smaller pictures.
/// Two fingers zoom, one moves it.
struct PhotoCropScreen: View {
    @EnvironmentObject private var localization: LocalizationManager

    let photo: PhotoToCrop
    var window = CropWindow.screen
    let onCancel: () -> Void
    let onDone: (WallpaperCrop) -> Void

    /// Changes with every step of the fingers, so nothing here may observe it.
    @State private var position = CropPosition()

    var body: some View {
        GeometryReader { geometry in
            let insets = WindowSafeArea.atLeast(geometry.safeAreaInsets)
            // Everything is measured from the edges of the display. Here the bars get their distance as plain numbers
            // that are never smaller than those of the window: a cover can be given a safe area of zero.
            ZStack {
                Color.black
                picture.accessibilityLabel(localization[window == .square ? .playlistCover : .wallpaperPhoto])
                VStack(spacing: 0) {
                    buttons.padding(.top, insets.top + 8)
                    Spacer(minLength: 0)
                    hint.padding(.bottom, insets.bottom + 12)
                }
            }
            .ignoresSafeArea()
        }
        .background { Color.black.ignoresSafeArea() }
    }

    private var buttons: some View {
        HStack {
            button(.cancel, symbolName: "xmark", action: onCancel)
            Spacer(minLength: Metrics.gap)
            button(.done, symbolName: "checkmark") { onDone(position.crop ?? photo.crop) }
        }
        .padding(.horizontal, Metrics.margin)
    }

    private var hint: some View {
        Text(localization[.cropHint])
            .font(.footnote.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .glassSurface(in: ControlShape())
            .padding(.horizontal, Metrics.margin)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private var picture: some View {
        if window != .screen {
            GeometryReader { geometry in
                let side = max(1, min(geometry.size.width, geometry.size.height) - 2 * Metrics.margin)
                CropView(image: photo.image, start: photo.crop, position: position, showsSurroundings: true)
                    .frame(width: side, height: side)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .overlay { WindowShade(window: window, side: side) }
            }
        } else {
            CropView(image: photo.image, start: photo.crop, position: position, showsSurroundings: false)
        }
    }

    private func button(_ title: L10nKey, symbolName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(localization[title], systemImage: symbolName)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 18)
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(ControlShape())
        }
        .buttonStyle(.pressable(haptic: true))
        .glassSurface(in: ControlShape(), interactive: true)
    }
}

/// Darkens everything that will not be part of the picture.
private struct WindowShade: View {
    let window: CropWindow
    let side: CGFloat

    private var radius: CGFloat { window == .circle ? side / 2 : Metrics.panelRadius }
    private var style: RoundedCornerStyle { window == .circle ? .circular : .continuous }

    private struct Surroundings: Shape {
        let side: CGFloat
        let radius: CGFloat
        let style: RoundedCornerStyle

        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            path.addRect(rect)
            path.addRoundedRect(
                in: CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side),
                cornerSize: CGSize(width: radius, height: radius), style: style
            )
            return path
        }
    }

    var body: some View {
        ZStack {
            Surroundings(side: side, radius: radius, style: style)
                .fill(Color.black.opacity(0.62), style: FillStyle(eoFill: true))
            RoundedRectangle(cornerRadius: radius, style: style)
                .strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5)
                .frame(width: side, height: side)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
    /// Draws the photo beyond the frame as well.
    let showsSurroundings: Bool

    func makeCoordinator() -> Coordinator { Coordinator(position: position) }

    func makeUIView(context: Context) -> CropScrollView {
        let view = CropScrollView()
        view.delegate = context.coordinator
        view.clipsToBounds = !showsSurroundings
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
