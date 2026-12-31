import Foundation
import SwiftUI

/// Only offer a reset while a photo or custom wallpaper can be removed.
struct WallpaperPhotoBar: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var appearance: AppearanceStore
    @EnvironmentObject private var choice: InterfaceChoice
    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo: .footnote) private var barHeight: CGFloat = 44

    private enum Action {
        case choose, reset
    }

    private let onChoose: () -> Void

    @State private var place: Action = .choose
    @State private var isQuestionPresented = false
    @State private var resetPhotoID: UUID?
    @State private var resetDesign: AppDesignStyle?

    init(onChoose: @escaping () -> Void) {
        self.onChoose = onChoose
    }

    private var selectedPhoto: WallpaperPhoto? {
        if choice.mode == .studio { return choice.showsStudioPhoto ? appearance.studio.photo : nil }
        return appearance.photo
    }

    var body: some View {
        let custom = choice.mode == .classic && appearance.wallpaper != appearance.design.defaultWallpaper
        let height = max(Metrics.touchTarget, barHeight)
        Group {
            if selectedPhoto != nil || custom {
                LensBar(items: [Action.choose, .reset], selection: place, height: height, onSelect: select) { action, _ in
                    label(action)
                }
            } else {
                Button(action: onChoose) {
                    label(.choose)
                        .frame(maxWidth: .infinity, minHeight: height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
            }
        }
        .environment(\.appDesign, .liquidGlass)
        .insetSurface(in: Capsule())
        .alert(localization[.wallpaperResetQuestion], isPresented: $isQuestionPresented) {
            Button(localization[.cancel], role: .cancel) {}
            Button(localization[.wallpaperResetConfirm], role: .destructive) {
                // Never remove a photo that arrived after the confirmation appeared.
                Task {
                    let studio = choice.mode == .studio
                    guard !appearance.photoBusy, selectedPhoto?.id == resetPhotoID,
                          resetDesign == (studio ? nil : appearance.design) else { return }
                    if studio { choice.showsStudioPhoto = false }
                    if resetPhotoID != nil { await appearance.resetPhoto(forStudio: studio) }
                    else if !studio { appearance.wallpaper = appearance.design.defaultWallpaper }
                }
            }
        } message: {
            if resetPhotoID != nil { Text(localization[choice.mode == .studio ? .studioResetText : .wallpaperResetText]) }
        }
        // However the question was closed, the lens goes back.
        .onChange(of: isQuestionPresented) { _, isPresented in
            if !isPresented { place = .choose }
        }
    }

    private func label(_ action: Action) -> some View {
        let coral = RGB(scheme == .dark ? 0xFF8980 : 0xB6322B).color
        let choose: L10nKey = choice.mode == .studio && selectedPhoto != nil ? .changePhoto : .choosePhoto
        let reset: L10nKey = choice.mode == .studio ? .wallpaperResetConfirm : .wallpaperReset
        return Label(
            localization[action == .choose ? choose : reset],
            systemImage: action == .choose ? "photo" : "arrow.uturn.backward"
        )
        .font(.footnote.weight(.semibold))
        .foregroundStyle(action == .choose ? AnyShapeStyle(.primary) : AnyShapeStyle(coral))
        .multilineTextAlignment(.center)
        .lineLimit(2)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 5)
    }

    private func select(_ action: Action) {
        switch action {
        case .choose:
            onChoose()
        case .reset:
            resetDesign = choice.mode == .studio ? nil : appearance.design
            resetPhotoID = selectedPhoto?.id
            place = .reset
            isQuestionPresented = true
        }
    }
}
