import ImageIO
import PhotosUI
import SwiftUI

/// Presets, the user's photo and the button to pick another one.
struct WallpaperPicker: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var appearance: AppearanceStore
    @Environment(\.colorScheme) private var colorScheme

    @State private var pickedItem: PhotosPickerItem?
    @State private var isErrorPresented = false

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: Metrics.gap)]

    var body: some View {
        // The picker builds its label outside of the main actor, so the text is read here.
        let choosePhoto = localization[.choosePhoto]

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
                        WallpaperPhotoView(photo: photo, colorScheme: colorScheme)
                    }
                }
            }

            HintedToggle(
                title: localization[.wallpaperAdaptive],
                hint: localization[.wallpaperAdaptiveHint],
                isOn: $appearance.isAdaptive
            )

            PhotosPicker(selection: $pickedItem, matching: .images) {
                Label(choosePhoto, systemImage: "photo")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Capsule())
            }
            .insetSurface(in: Capsule())

            Button(role: .destructive) { appearance.reset() } label: {
                Label(localization[.wallpaperReset], systemImage: "arrow.uturn.backward")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget)
                    .insetSurface(in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.pressable)
            .disabled(appearance.wallpaper == .standard && appearance.photo == nil)
        }
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            Task { await usePhoto(item) }
        }
        .alert(localization[.photoFailedTitle], isPresented: $isErrorPresented) {
            Button(localization[.ok], role: .cancel) {}
        } message: {
            Text(localization[.photoFailedText])
        }
    }

    private func tile<Preview: View>(
        for wallpaper: Wallpaper,
        @ViewBuilder preview: () -> Preview
    ) -> some View {
        let isSelected = appearance.wallpaper == wallpaper
        let shape = RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)

        return Button {
            appearance.wallpaper = wallpaper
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

    private func usePhoto(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                isErrorPresented = true
                return
            }
            try await appearance.setPhoto(from: data)
        } catch {
            isErrorPresented = true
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
