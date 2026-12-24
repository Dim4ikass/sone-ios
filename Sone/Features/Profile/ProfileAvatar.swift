import SwiftUI

/// The picture of the user of this app.
struct ProfileAvatar: View {
    @EnvironmentObject private var profile: UserProfileStore

    let size: CGFloat

    var body: some View {
        AvatarView(image: profile.avatar, initials: profile.initials, size: size)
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
            ProfileAvatar(size: 38)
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
