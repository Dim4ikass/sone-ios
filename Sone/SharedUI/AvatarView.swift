import SwiftUI

/// Round picture of the user, or the initials.
struct AvatarView: View {
    @EnvironmentObject private var profile: UserProfileStore
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    let size: CGFloat

    var body: some View {
        ZStack {
            if let avatar = profile.avatar {
                Image(uiImage: avatar)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            } else {
                Circle().fill(theme.accent(for: colorScheme))
                Group {
                    if profile.initials.isEmpty {
                        Image(systemName: "person.fill")
                    } else {
                        Text(profile.initials)
                    }
                }
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(theme.onAccent(for: colorScheme))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay { Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5) }
        .animation(Motion.reveal, value: profile.avatar == nil)
    }
}

/// Upper right corner of every tab. Opens the menu of the profile.
struct ProfileButton: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var updates: UpdatesService

    var body: some View {
        Button {
            UIApplication.shared.endEditing()
            withAnimation(Motion.smooth) { router.isDrawerOpen = true }
        } label: {
            AvatarView(size: 38)
                .overlay(alignment: .topTrailing) {
                    if updates.unreadCount > 0 {
                        Circle()
                            .fill(.red)
                            .frame(width: 10, height: 10)
                            .overlay { Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5) }
                    }
                }
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.pressable(haptic: true))
        .accessibilityLabel(localization[.profile])
        .accessibilityValue(updates.unreadCount > 0 ? String(format: localization[.updatesUnread], updates.unreadCount) : "")
    }
}
