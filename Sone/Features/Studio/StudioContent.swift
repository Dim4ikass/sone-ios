import SwiftUI

struct StudioContent: View {
    let tab: AppTab
    let jump: Int

    var body: some View {
        Group {
            switch tab {
            case .home: StudioHome(jump: jump)
            case .search: StudioSearch(jump: jump)
            case .library: StudioLibrary(jump: jump)
            }
        }
        .background { StudioBackdrop() }
        .scrollDismissesKeyboard(.immediately)
    }
}

/// Studio keeps its black canvas until a photo is chosen in its own settings.
struct StudioBackdrop: View {
    @EnvironmentObject private var choice: InterfaceChoice
    @EnvironmentObject private var store: AppearanceStore

    var body: some View {
        let appearance = store.studio
        Studio.background
            .overlay {
                if choice.showsStudioPhoto, let photo = appearance.photo {
                    CroppedPhoto(image: photo.image, crop: appearance.crop)
                        .blur(radius: appearance.wallpaperBlurred ? 16 : 0, opaque: true)
                        .clipped()
                        // White text stays readable on any photo.
                        .overlay { Color.black.opacity(0.78) }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct StudioAvatar: View {
    @EnvironmentObject private var updates: UpdatesService
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        Button {
            UIApplication.shared.endEditing()
            router.isDrawerOpen = true
        } label: {
            StudioPortrait(size: 32)
                .overlay(alignment: .topTrailing) { ProfileBadge() }
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(localization[.profile])
        .accessibilityValue(updates.unreadCount > 0 ? String(format: localization[.updatesUnread], updates.unreadCount) : "")
    }
}

struct StudioPortrait: View {
    @EnvironmentObject private var profile: UserProfileStore
    let size: CGFloat

    var body: some View {
        ZStack {
            if let image = profile.avatar {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Circle().fill(RGB(0xF46693).color)
                Group {
                    if profile.initials.isEmpty { Image(systemName: "person.fill") }
                    else { Text(profile.initials) }
                }
                .font(.system(size: size * 0.43, weight: .heavy)).foregroundStyle(Color.black)
                .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

struct StudioPill: View {
    @EnvironmentObject private var localization: LocalizationManager
    let title: L10nKey
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(localization[title])
                .font(.caption.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.black : Color.white)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 32)
                .background(selected ? Studio.green : Studio.badge, in: Capsule())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct StudioField: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Binding var text: String
    var prompt: L10nKey = .searchPrompt
    var submit: () -> Void = {}

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .medium))
                .accessibilityHidden(true)
            TextField(localization[prompt], text: $text)
                .font(.subheadline.weight(.semibold))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .onSubmit { submit() }
            if !text.isEmpty {
                StudioButton(symbol: "xmark.circle.fill", title: .clearSearch) { text = "" }
            }
        }
        .padding(.leading, 16)
        .frame(minHeight: 48)
        .foregroundStyle(Color.black)
        .tint(Color.black)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 6))
        .environment(\.colorScheme, .light)
    }
}

struct StudioRow<Art: View>: View {
    let title: String
    let subtitle: String
    var pinned = false
    var grid = false
    var current = false
    @ViewBuilder let art: () -> Art

    var body: some View {
        Group {
            if grid {
                VStack(alignment: .leading, spacing: 10) {
                    art().aspectRatio(1, contentMode: .fit)
                    labels
                }
            } else {
                HStack(spacing: 12) {
                    art().frame(width: 64, height: 64)
                    labels
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 80)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var labels: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: title).font(.footnote).foregroundStyle(current ? Studio.green : Color.white)
            HStack(spacing: 5) {
                if pinned {
                    Image(systemName: "pin.fill").foregroundStyle(Studio.green)
                        .rotationEffect(.degrees(30))
                }
                Text(verbatim: subtitle).foregroundStyle(Studio.secondary)
            }
            .font(.caption)
        }
        .lineLimit(1)
        .multilineTextAlignment(.leading)
    }
}

struct StudioFavoriteArt: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [RGB(0x5131BC).color, RGB(0xAA98E3).color],
                           startPoint: .top, endPoint: .bottom)
            Image(systemName: "heart.fill").accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

/// The legacy convenience method checks custom paths synchronously. Resolve those off the UI thread.
struct StudioPlaylistArt: View {
    @EnvironmentObject private var library: LibraryStore
    @State private var missing: String?
    let list: LibraryPlaylist
    let radius: CGFloat

    let size: CoverImageCache.Size

    init(list: LibraryPlaylist, radius: CGFloat, size: CoverImageCache.Size = .row) {
        self.list = list
        self.radius = radius
        self.size = size
    }

    var body: some View {
        if let own = list.customCover {
            if missing == own {
                ArtCover(art: library.art(ofSongs: list.entries.lazy.map(\.trackID)), cornerRadius: radius, size: size)
            } else {
                ArtCover(art: CoverArt(own: own), cornerRadius: radius, size: size)
                    .task(id: own) {
                        guard CoverImageCache.cached(own, size) == nil else { return }
                        let exists = await Task.detached(priority: .utility) { PlaylistCoverStore.has(own) }.value
                        if !Task.isCancelled && !exists { missing = own }
                    }
            }
        } else {
            ArtCover(art: library.art(of: list), cornerRadius: radius, size: size)
        }
    }
}
