import ImageIO
import PhotosUI
import SwiftUI

struct SettingsScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var sound: SoundStore
    @State private var pickingBackup = false
    @State private var backup: BackupDocument?
    @State private var isExporterPresented = false
    @State private var isBackupSaved = false

    var body: some View {
        ScreenScaffold(title: localization[.settings]) {
            VStack(spacing: Metrics.gap) {
                Accordion(title: localization[.appearanceSection], symbolName: "paintpalette", startsOpen: true) {
                    appearance
                }
                Accordion(title: localization[.soundSection], symbolName: "speaker.wave.2") { soundControls }
                Accordion(title: localization[.backupSection], symbolName: "externaldrive") { backupControls }
            }

            Text(verbatim: "Sone · \(localization[.version]) \(AppVersion.installed?.version ?? "–")")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 18)
                .frame(minHeight: 36)
                .glassSurface(in: Capsule())
                .frame(maxWidth: .infinity)
        }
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

    // MARK: - Sections

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 20) {
            choice(.theme) {
                Picker(localization[.theme], selection: $theme.appearance) {
                    ForEach(Appearance.allCases) { appearance in
                        Text(localization[appearance.titleKey]).tag(appearance)
                    }
                }
            }
            choice(.language) {
                Picker(localization[.language], selection: $localization.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.nativeName).tag(language)
                    }
                }
            }
            WallpaperPicker()
        }
    }

    private func choice<Content: View>(_ title: L10nKey, @ViewBuilder picker: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(localization[title]).font(.subheadline.weight(.semibold)).accessibilityHidden(true)
            picker().pickerStyle(.segmented)
        }
    }

    private var soundControls: some View {
        VStack(alignment: .leading, spacing: Metrics.margin) {
            NavigationLink(value: AppRoute.equalizer) {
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
                .padding(.horizontal, Metrics.margin)
                .frame(minHeight: 50)
                .insetSurface(in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.pressable(haptic: true))

            HintedToggle(
                title: localization[.normalization],
                hint: localization[.normalizationHint],
                isOn: $sound.isNormalizationOn
            )
            Divider()
            ValueSlider(
                title: localization[.crossfade],
                valueText: localization.seconds(sound.enhancements.crossfade),
                hint: localization[.crossfadeHint],
                value: $sound.crossfade,
                range: PlaybackEnhancements.crossfadeRange
            )
            if sound.hasSaveFailed {
                Text(localization[.soundSaveFailed]).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var backupControls: some View {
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
                Text(localization.summary(of: result)).font(.footnote).monospacedDigit()
            }
        }
    }

    private func export() {
        isBackupSaved = false
        Task {
            backup = await library.makeBackup()
            isExporterPresented = backup != nil
        }
    }
}

/// Glass panel that opens and closes with the round arrow at its right side. The whole head is the button.
private struct Accordion<Content: View>: View {
    @EnvironmentObject private var localization: LocalizationManager

    private let title: String
    private let symbolName: String
    private let content: Content

    @State private var isOpen: Bool

    init(title: String, symbolName: String, startsOpen: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbolName = symbolName
        self.content = content()
        _isOpen = State(initialValue: startsOpen)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Motion.smooth) { isOpen.toggle() }
            } label: {
                HStack(spacing: Metrics.gap) {
                    Image(systemName: symbolName)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.tint)
                        .frame(width: 28)
                    Text(title)
                        .font(.headline)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                        .frame(width: 32, height: 32)
                        .insetSurface(in: Circle())
                }
                .padding(Metrics.margin)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable(haptic: true))
            .accessibilityValue(localization[isOpen ? .expanded : .collapsed])

            if isOpen {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Metrics.margin)
                    .padding(.top, 4)
                    .padding(.bottom, 20)
                    .transition(.opacity)
            }
        }
        // The content is cut off at the edge while the panel grows.
        .clipShape(RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous))
        .glassPanel()
    }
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
