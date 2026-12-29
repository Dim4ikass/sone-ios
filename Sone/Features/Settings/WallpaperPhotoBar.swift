import SwiftUI

/// "Choose a photo" and "Reset" in one capsule. The lens rests on the photo and moves to the reset only for as long
/// as the question about it is open.
struct WallpaperPhotoBar: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var appearance: AppearanceStore

    private enum Action {
        case choose, reset
    }

    private let onChoose: () -> Void

    @State private var place: Action = .choose
    @State private var isQuestionPresented = false

    init(onChoose: @escaping () -> Void) {
        self.onChoose = onChoose
    }

    var body: some View {
        let hasPhoto = appearance.photo != nil
        LensBar(items: hasPhoto ? [Action.choose, .reset] : [Action.choose], selection: place, height: 56, onSelect: select) { action, _ in
            Label(
                localization[action == .choose ? (hasPhoto ? .replaceWallpaperPhoto : .choosePhoto) : .wallpaperReset],
                systemImage: action == .choose ? "photo" : "trash"
            )
            .font(.footnote.weight(.semibold))
            .foregroundStyle(action == .choose ? AnyShapeStyle(.primary) : AnyShapeStyle(.red))
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
        }
        .insetSurface(in: ControlShape())
        .alert(localization[.wallpaperResetQuestion], isPresented: $isQuestionPresented) {
            Button(localization[.cancel], role: .cancel) {}
            Button(localization[.wallpaperResetConfirm], role: .destructive) { appearance.reset() }
        } message: {
            Text(localization[.wallpaperResetText])
        }
        // However the question was closed, the lens goes back.
        .onChange(of: isQuestionPresented) { _, isPresented in
            if !isPresented { place = .choose }
        }
    }

    private func select(_ action: Action) {
        switch action {
        case .choose:
            onChoose()
        case .reset:
            place = .reset
            isQuestionPresented = true
        }
    }
}
