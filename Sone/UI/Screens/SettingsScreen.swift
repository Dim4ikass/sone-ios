import ImageIO
import PhotosUI
import SwiftUI

struct SettingsScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager

    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var sound: SoundStore
    @EnvironmentObject private var recommendations: RecommendationStore
    @State private var pickingBackup = false
    @State private var backup: BackupDocument?
    @State private var isExporterPresented = false
    @State private var isBackupSaved = false

    var body: some View {
        ScreenScaffold(title: localization[.settings]) {
            SectionView(localization[.theme]) {
                Picker(localization[.theme], selection: $theme.appearance) {
                    ForEach(Appearance.allCases) { appearance in
                        Text(localization[appearance.titleKey]).tag(appearance)
                    }
                }
                .pickerStyle(.segmented)
            }

            SectionView(localization[.language]) {
                Picker(localization[.language], selection: $localization.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.nativeName).tag(language)
                    }
                }
                .pickerStyle(.segmented)
            }

            SectionView(localization[.soundSection]) {
                NavigationLink {
                    EqualizerScreen()
                } label: {
                    HStack(spacing: Metrics.gap) {
                        Label(localization[.equalizer], systemImage: "slider.vertical.3")
                        Spacer(minLength: 0)
                        Text(localization[sound.equalizer.isEnabled ? sound.equalizer.preset.titleKey : .off])
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .padding(Metrics.margin)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .glassPanel()
            }

            SectionView(localization[.recommendations]) {
                NavigationLink {
                    DislikesScreen()
                } label: {
                    HStack(spacing: Metrics.gap) {
                        Label(localization[.dislikes], systemImage: "minus.circle")
                        Spacer(minLength: 0)
                        Text(String(recommendations.dislikes.count)).monospacedDigit().foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .padding(Metrics.margin)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .glassPanel()
            }

            SectionView(localization[.wallpaper]) {
                WallpaperPicker()
            }

            SectionView(localization[.backupSection]) {
                VStack(alignment: .leading, spacing: Metrics.gap) {
                    Text(localization[.backupHint]).font(.footnote).foregroundStyle(.secondary)
                    AccentButton(title: localization[.importBackup], symbolName: "square.and.arrow.down") {
                        pickingBackup = true
                    }
                    .disabled(library.isBusy)
                    AccentButton(title: localization[.exportBackup], symbolName: "square.and.arrow.up") { export() }
                        .disabled(library.isBusy)
                    if library.isBusy { ProgressView() }
                    if let failure = library.backupError {
                        Text(localization[failure]).font(.footnote)
                    } else if isBackupSaved {
                        Text(localization[.backupExported]).font(.footnote)
                    } else if let result = library.summary {
                        Text(localization.summary(of: result))
                            .font(.footnote).monospacedDigit()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Metrics.margin)
                .glassPanel()
            }

            Text(verbatim: "Sone · \(localization[.version]) \(Self.version)")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $pickingBackup, allowedContentTypes: BackupImporter.contentTypes) { result in
            // Closing the picker without a file is not a failed import.
            if case .failure(let error) = result, (error as? CocoaError)?.code == .userCancelled { return }
            isBackupSaved = false
            Task { await library.restore(result) }
        }
        .fileExporter(
            isPresented: $isExporterPresented,
            document: backup,
            contentType: .soneBackup,
            defaultFilename: backup?.file.lastPathComponent
        ) { result in
            if case .success = result { isBackupSaved = true }
            backup = nil
        }
    }

    private func export() {
        isBackupSaved = false
        Task {
            backup = await library.makeBackup()
            isExporterPresented = backup != nil
        }
    }

    private static let version: String = {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "\(version) (\(build))"
    }()
}

/// Presets, the user's photo and the button to pick another one.
private struct WallpaperPicker: View {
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

            PhotosPicker(selection: $pickedItem, matching: .images) {
                Label(choosePhoto, systemImage: "photo")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
            }
            .glassSurface(in: Capsule(), interactive: true)

            Toggle(isOn: $appearance.isAdaptive) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(localization[.wallpaperAdaptive])
                    Text(localization[.wallpaperAdaptiveHint]).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(Metrics.margin)
            .glassPanel()

            Button(localization[.wallpaperReset], role: .destructive) { appearance.reset() }
                .frame(minHeight: Metrics.touchTarget)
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
