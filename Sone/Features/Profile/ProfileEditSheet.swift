import PhotosUI
import SwiftUI

/// Name and picture of the user. Both are kept when the sheet closes, however it is closed.
struct ProfileEditSheet: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var profile: UserProfileStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var pickedItem: PhotosPickerItem?
    @State private var cropping: PhotoToCrop?
    @State private var isErrorPresented = false

    var body: some View {
        // The picker builds its label outside of the main actor, so the text is read here.
        let choosePhoto = localization[.choosePhoto]

        ScrollView {
            VStack(spacing: Metrics.margin) {
                ProfileAvatar(size: 112)
                    .accessibilityHidden(true)

                HStack(spacing: Metrics.gap) {
                    PhotosPicker(selection: $pickedItem, matching: .images) {
                        Label(choosePhoto, systemImage: "photo")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 18)
                            .frame(minHeight: 44)
                            .contentShape(ControlShape())
                    }
                    .insetSurface(in: ControlShape())
                    if profile.avatar != nil {
                        Button(role: .destructive) {
                            profile.removeAvatar()
                        } label: {
                            Image(systemName: "trash")
                                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                                .insetSurface(in: ControlShape())
                                .contentShape(Circle())
                        }
                        .buttonStyle(.pressable)
                        .accessibilityLabel(localization[.profileRemoveAvatar])
                        .transition(.opacity)
                    }
                }
                .animation(Motion.snappy, value: profile.avatar == nil)

                TextField(localization[.profileNameHint], text: $name)
                    .textContentType(.givenName)
                    .submitLabel(.done)
                    .onSubmit { dismiss() }
                    .padding(.horizontal, Metrics.margin)
                    .frame(minHeight: 50)
                    .insetSurface(in: ControlShape())
                    .accessibilityLabel(localization[.profileName])

                Text(localization[.profileLocal])
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                AccentButton(title: localization[.done], symbolName: "checkmark") { dismiss() }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, 36)
            .padding(.bottom, 24)
        }
        .sheetScrollEdges()
        .scrollBounceBehavior(.basedOnSize)
        .dismissesKeyboard()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .glassSheet()
        .onAppear { name = profile.name }
        .onDisappear { profile.rename(name) }
        .onChange(of: name) { _, newValue in
            if newValue.count > UserProfileStore.nameLimit { name = String(newValue.prefix(UserProfileStore.nameLimit)) }
        }
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            Task { await open(item) }
        }
        .fullScreenCover(item: $cropping) { photo in
            PhotoCropScreen(photo: photo, window: .circle, onCancel: { cropping = nil }, onDone: { use(photo, crop: $0) })
        }
        .alert(localization[.photoFailedTitle], isPresented: $isErrorPresented) {
            Button(localization[.ok], role: .cancel) {}
        } message: {
            Text(localization[.photoFailedText])
        }
    }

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
        Task {
            do {
                try await profile.setAvatar(photo.image, crop: crop)
            } catch {
                isErrorPresented = true
            }
        }
    }
}
