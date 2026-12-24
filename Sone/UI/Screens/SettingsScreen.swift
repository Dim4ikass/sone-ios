import PhotosUI
import UniformTypeIdentifiers
import SwiftUI

struct SettingsScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager

    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var sound: SoundStore
    @EnvironmentObject private var recommendations: RecommendationStore
    @State private var pickingBackup = false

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
                    if library.isBusy { ProgressView() }
                    if let failure = library.backupError {
                        Text(localization[failure]).font(.footnote)
                    } else if let result = library.summary {
                        Text(String(format: localization[.backupSummary], result.playlists, result.favorites,
                                    result.subscriptions, result.history, result.eqKeys))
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
        .fileImporter(isPresented: $pickingBackup, allowedContentTypes: [.data]) { result in
            Task { await library.restore(result) }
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
    @EnvironmentObject private var theme: ThemeManager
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
                        WallpaperPresetView(palette: wallpaper.palette(for: colorScheme))
                    }
                }
                if let photo = theme.photo {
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
        let isSelected = theme.wallpaper == wallpaper
        let shape = RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)

        return Button {
            theme.wallpaper = wallpaper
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
            try await theme.setPhoto(from: data)
        } catch {
            isErrorPresented = true
        }
    }
}
