import PhotosUI
import SwiftUI

/// Presets of the design, the user's photo, and the buttons for another photo and for the way back. Studio offers its
/// black canvas instead of the presets.
struct WallpaperPicker: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var appearance: AppearanceStore
    @EnvironmentObject private var choice: InterfaceChoice
    @Environment(\.colorScheme) private var colorScheme

    @State private var pickedItem: PhotosPickerItem?
    @State private var isPickerPresented = false
    @State private var cropping: PhotoToCrop?
    @State private var isErrorPresented = false
    @State private var columnCount = 3

    private static let minTileWidth: CGFloat = 84

    var body: some View {
        let rows = wallpaperRows
        VStack(alignment: .leading, spacing: 16) {
            Text(localization[.wallpaper]).font(.subheadline.weight(.semibold))
            // At most a handful of tiles: an eager grid prevents destroying and re-rendering previews mid-scroll.
            VStack(spacing: Metrics.gap) {
                ForEach(0..<rows.count, id: \.self) { index in
                    let row = rows[index]
                    HStack(alignment: .top, spacing: Metrics.gap) {
                        ForEach(row, id: \.self) { wallpaper in
                            tileView(for: wallpaper)
                        }
                        if row.count < columnCount {
                            ForEach(0..<(columnCount - row.count), id: \.self) { _ in
                                Color.clear.frame(height: 1).frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
            }
            .onGeometryChange(for: Int.self) { geometry in
                Self.columns(for: geometry.size.width)
            } action: { count in
                columnCount = count
            }

            WallpaperPhotoBar { isPickerPresented = true }
        }
        .photosPicker(isPresented: $isPickerPresented, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            Task { await open(item) }
        }
        .fullScreenCover(item: $cropping) { photo in
            PhotoCropScreen(photo: photo, onCancel: { cropping = nil }, onDone: { use(photo, crop: $0) })
                .environment(\.isInCard, false)
        }
        .alert(localization[.photoFailedTitle], isPresented: $isErrorPresented) {
            Button(localization[.ok], role: .cancel) {}
        } message: {
            Text(localization[.photoFailedText])
        }
    }

    // MARK: - Tiles

    /// Nil stands for the black canvas of Studio.
    private var wallpaperRows: [[Wallpaper?]] {
        var items: [Wallpaper?] = choice.mode == .studio ? [nil] : Wallpaper.presets(for: appearance.design)
        if appearance.photo != nil { items.append(.photo) }
        let step = max(1, columnCount)
        return stride(from: 0, to: items.count, by: step).map {
            Array(items[$0..<min($0 + step, items.count)])
        }
    }

    private static func columns(for width: CGFloat) -> Int {
        guard width > 0 else { return 3 }
        return max(1, Int(floor((width + Metrics.gap) / (minTileWidth + Metrics.gap))))
    }

    @ViewBuilder
    private func tileView(for wallpaper: Wallpaper?) -> some View {
        if wallpaper == .photo, let photo = appearance.photo {
            tile(for: .photo) {
                WallpaperPhotoPreview(photo: photo, crop: appearance.crop, isDark: colorScheme == .dark)
            }
        } else if let wallpaper {
            tile(for: wallpaper) {
                WallpaperPreview(wallpaper: wallpaper, isDark: colorScheme == .dark, flattenScene: true)
                    .overlay(alignment: .topTrailing) {
                        if wallpaper.isAnimated {
                            if wallpaper.loopAsset == nil { WallpaperMotion(wallpaper: wallpaper) }
                            Image(systemName: "play.circle.fill")
                                .foregroundStyle(Color.white)
                                .background { Circle().fill(Color.black.opacity(0.56)) }
                                .padding(9)
                                .accessibilityHidden(true)
                        }
                    }
            }
        } else {
            tile(for: nil) { Studio.background }
        }
    }

    private func isShown(_ wallpaper: Wallpaper?) -> Bool {
        guard choice.mode == .studio else { return appearance.wallpaper == wallpaper }
        return (wallpaper == .photo) == (choice.showsStudioPhoto && appearance.photo != nil)
    }

    private func tile<Preview: View>(
        for wallpaper: Wallpaper?,
        @ViewBuilder preview: () -> Preview
    ) -> some View {
        let isSelected = isShown(wallpaper)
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
                Text(localization[wallpaper?.titleKey ?? .studioPlainBackground])
                    .font(.caption.weight(isSelected ? .semibold : .regular))
                    .fontDesign(.default)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// A second tap on the photo leads to its crop.
    private func choose(_ wallpaper: Wallpaper?) {
        if wallpaper == .photo, isShown(.photo), let photo = appearance.photo {
            cropping = PhotoToCrop(image: photo.image, crop: appearance.crop, isCurrent: true)
        } else if choice.mode == .studio {
            choice.showsStudioPhoto = wallpaper == .photo
        } else if let wallpaper {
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
            let limit = WallpaperPhotoStore.screenLimit
            let image = try await Task.detached(priority: .userInitiated) { try WallpaperPhotoStore.open(data, limit: limit) }.value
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
                let isStudio = choice.mode == .studio
                try await appearance.setPhoto(photo.image, crop: crop, isWallpaper: !isStudio)
                if isStudio { choice.showsStudioPhoto = true }
            } catch {
                isErrorPresented = true
            }
        }
    }
}
