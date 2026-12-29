import PhotosUI
import SwiftUI

/// Name, description and cover of a playlist. Nothing changes before "Done".
struct PlaylistEditSheet: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss

    private let list: LibraryPlaylist

    @State private var name: String
    @State private var note: String
    @State private var cover = LibraryStore.CoverChange.unchanged
    @State private var pickedItem: PhotosPickerItem?
    @State private var cropping: PhotoToCrop?
    @State private var isPhotoErrorPresented = false
    @State private var isSaveErrorPresented = false
    @State private var isSaving = false

    init(list: LibraryPlaylist) {
        self.list = list
        _name = State(initialValue: list.title)
        _note = State(initialValue: list.note)
    }

    private var isNameEmpty: Bool { name.allSatisfy(\.isWhitespace) }

    /// The cover as it will be.
    private var art: CoverArt {
        switch cover {
        case .unchanged: return library.art(of: list)
        case .automatic: return library.art(ofSongs: list.entries.map(\.trackID))
        case .picture(let image): return CoverArt(picture: image)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(localization[.cancel]) { dismiss() }
                Spacer(minLength: Metrics.gap)
                Button(localization[.done], action: save).fontWeight(.semibold).disabled(isNameEmpty || isSaving)
            }
            .frame(minHeight: Metrics.touchTarget)
            .padding(.top, 16)

            ScrollView {
                VStack(spacing: Metrics.margin) {
                    ArtCover(art: art, cornerRadius: Metrics.panelRadius).frame(width: 180, height: 180)
                    coverButtons
                    field(.playlistName) {
                        TextField(localization[.playlistName], text: $name).submitLabel(.done).frame(minHeight: 50)
                    }
                    field(.playlistNote) {
                        TextField(localization[.playlistNoteHint], text: $note, axis: .vertical)
                            .lineLimit(3...8)
                            .padding(.vertical, 14)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, Metrics.gap)
                .padding(.bottom, 24)
            }
            .sheetScrollEdges()
            .scrollBounceBehavior(.basedOnSize)
            .dismissesKeyboard()
        }
        .padding(.horizontal, 20)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .glassSheet()
        .onChange(of: note) { _, text in
            if text.count > LibraryDatabase.noteLimit { note = String(text.prefix(LibraryDatabase.noteLimit)) }
        }
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            Task { await open(item) }
        }
        .fullScreenCover(item: $cropping) { photo in
            PhotoCropScreen(photo: photo, window: .square, onCancel: { cropping = nil }, onDone: { use(photo, crop: $0) })
        }
        .alert(localization[.photoFailedTitle], isPresented: $isPhotoErrorPresented) {
            Button(localization[.ok], role: .cancel) {}
        } message: {
            Text(localization[.photoFailedText])
        }
        .alert(localization[.playlistSaveFailed], isPresented: $isSaveErrorPresented) {
            Button(localization[.ok], role: .cancel) {}
        }
    }

    // MARK: - Parts

    private var coverButtons: some View {
        // The picker builds its label outside of the main actor, so the text is read here.
        let chooseCover = localization[.chooseCover]
        return HStack(spacing: Metrics.gap) {
            PhotosPicker(selection: $pickedItem, matching: .images) {
                Label(chooseCover, systemImage: "photo")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .contentShape(ControlShape())
            }
            .insetSurface(in: ControlShape())
            if art.isOfUser {
                Button { cover = .automatic } label: {
                    Label(localization[.automaticCover], systemImage: "arrow.uturn.backward")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18)
                        .frame(minHeight: Metrics.touchTarget)
                        .insetSurface(in: ControlShape())
                        .contentShape(ControlShape())
                }
                .buttonStyle(.pressable)
                .transition(.opacity)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .animation(Motion.snappy, value: art.isOfUser)
    }

    private func field<Field: View>(_ title: L10nKey, @ViewBuilder content: () -> Field) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(localization[title])
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
                .accessibilityHidden(true)
            content()
                .padding(.horizontal, Metrics.margin)
                .insetSurface(in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
                .accessibilityLabel(localization[title])
        }
    }

    // MARK: - Actions

    private func open(_ item: PhotosPickerItem) async {
        do {
            // The next screen can only open when the picker has gone.
            async let pause: Void? = try? Task.sleep(for: .milliseconds(500))
            guard let data = try await item.loadTransferable(type: Data.self) else {
                isPhotoErrorPresented = true
                return
            }
            let image = try await Task.detached(priority: .userInitiated) { try WallpaperPhotoStore.open(data) }.value
            await pause
            cropping = PhotoToCrop(image: image)
        } catch {
            isPhotoErrorPresented = true
        }
    }

    private func use(_ photo: PhotoToCrop, crop: WallpaperCrop) {
        cropping = nil
        Task {
            let image = photo.image
            cover = .picture(await Task.detached(priority: .userInitiated) {
                image.squared(crop, side: PlaylistCoverStore.side)
            }.value)
        }
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        Task {
            let isDone = await library.editPlaylist(list.id, title: name, note: note, cover: cover)
            isSaving = false
            if isDone { dismiss() } else { isSaveErrorPresented = true }
        }
    }
}
