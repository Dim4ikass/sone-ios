import ImageIO
import PhotosUI
import SwiftUI

/// Presets, the user's photo, how both are painted, and the buttons for another photo and for the way back.
struct WallpaperPicker: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var appearance: AppearanceStore
    @Environment(\.colorScheme) private var colorScheme

    private enum PhotoAction {
        case choose, reset
    }

    @State private var pickedItem: PhotosPickerItem?
    @State private var isPickerPresented = false
    @State private var cropping: PhotoToCrop?
    @State private var isErrorPresented = false

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: Metrics.gap)]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(localization[.wallpaper]).font(.subheadline.weight(.semibold))
            LazyVGrid(columns: columns, spacing: Metrics.gap) {
                ForEach(Wallpaper.presets) { wallpaper in
                    tile(for: wallpaper) {
                        WallpaperPreview(wallpaper: wallpaper, isDark: colorScheme == .dark)
                    }
                }
                if let photo = appearance.photo {
                    tile(for: .photo) {
                        CroppedPhoto(image: photo.image, crop: appearance.crop)
                            .contrast(WallpaperPhoto.Tone.contrast)
                            .brightness(photo.tone(isDark: colorScheme == .dark).shift)
                    }
                }
            }

            HintedToggle(
                title: localization[.wallpaperAdaptive],
                hint: localization[.wallpaperAdaptiveHint],
                isOn: $appearance.isAdaptive
            )
            smoothing
            photoBar
        }
        .photosPicker(isPresented: $isPickerPresented, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            Task { await open(item) }
        }
        .fullScreenCover(item: $cropping) { photo in
            PhotoCropScreen(photo: photo, onCancel: { cropping = nil }, onDone: { use(photo, crop: $0) })
        }
        .alert(localization[.photoFailedTitle], isPresented: $isErrorPresented) {
            Button(localization[.ok], role: .cancel) {}
        } message: {
            Text(localization[.photoFailedText])
        }
    }

    private var smoothing: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(localization[.wallpaperSmoothing])
            LensPicker(
                title: localization[.wallpaperSmoothing],
                selection: $appearance.smoothing,
                items: Array(WallpaperSmoothing.allCases)
            ) { localization[$0.titleKey] }
            Text(localization[.wallpaperSmoothingHint])
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Buttons

    /// Both buttons share one capsule. Nothing is chosen here, so the lens shows only under a moving finger.
    private var photoBar: some View {
        let canReset = appearance.wallpaper != .standard || appearance.photo != nil
        return LensBar(
            items: [PhotoAction.choose, .reset],
            selection: nil,
            height: 56,
            isEnabled: { $0 == .choose || canReset },
            onSelect: { action in
                switch action {
                case .choose: isPickerPresented = true
                case .reset: appearance.reset()
                }
            }
        ) { action, _ in
            Label(
                localization[action == .choose ? .choosePhoto : .wallpaperReset],
                systemImage: action == .choose ? "photo" : "arrow.uturn.backward"
            )
            .font(.footnote.weight(.semibold))
            .foregroundStyle(action == .choose ? AnyShapeStyle(.primary) : AnyShapeStyle(.red))
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
        }
        .insetSurface(in: Capsule())
    }

    private func tile<Preview: View>(
        for wallpaper: Wallpaper,
        @ViewBuilder preview: () -> Preview
    ) -> some View {
        let isSelected = appearance.wallpaper == wallpaper
        let shape = RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)

        return Button {
            choose(wallpaper)
        } label: {
            VStack(spacing: 6) {
                preview()
                    .frame(height: 132)
                    .clipShape(shape)
                    .overlay {
                        shape.strokeBorder(
                            isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.15)),
                            lineWidth: isSelected ? 3 : 1
                        )
                    }
                Text(localization[wallpaper.titleKey])
                    .font(.caption.weight(isSelected ? .semibold : .regular))
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// A second tap on the photo leads to its crop.
    private func choose(_ wallpaper: Wallpaper) {
        if wallpaper == .photo, appearance.wallpaper == .photo, let photo = appearance.photo {
            cropping = PhotoToCrop(image: photo.image, crop: appearance.crop, isCurrent: true)
        } else {
            appearance.wallpaper = wallpaper
        }
    }

    // MARK: - Photo

    private func open(_ item: PhotosPickerItem) async {
        do {
            // The next screen can only open when the picker has gone.
            async let pause: Void? = try? Task.sleep(for: .milliseconds(500))
            guard let data = try await item.loadTransferable(type: Data.self) else {
                isErrorPresented = true
                return
            }
            let image = try await Task.detached(priority: .userInitiated) { try WallpaperPhotoStore.open(data) }.value
            await pause
            cropping = PhotoToCrop(image: image)
        } catch {
            isErrorPresented = true
        }
    }

    private func use(_ photo: PhotoToCrop, crop: WallpaperCrop) {
        cropping = nil
        if photo.isCurrent {
            appearance.setCrop(crop)
            return
        }
        Task {
            do {
                try await appearance.setPhoto(photo.image, crop: crop)
            } catch {
                isErrorPresented = true
            }
        }
    }
}
/// A small copy of a built-in wallpaper in its own colors.
private struct WallpaperPreview: View {
    let wallpaper: Wallpaper
    let isDark: Bool

    @State private var picture: UIImage?

    var body: some View {
        if let palette = wallpaper.palette(isDark: isDark) {
            WallpaperPresetView(palette: palette)
        } else {
            Wallpaper.plainColor(isDark: isDark).color
                .overlay {
                    if let picture {
                        Image(uiImage: picture).resizable().scaledToFill()
                    }
                }
                .clipped()
                .task(id: isDark) {
                    guard let url = wallpaper.picture(isDark: isDark) else { return }
                    picture = await Task.detached(priority: .utility) { Self.thumbnail(url) }.value
                }
        }
    }

    /// Reads only as much of the file as the small size needs.
    private nonisolated static func thumbnail(_ url: URL) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 540
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }
}
