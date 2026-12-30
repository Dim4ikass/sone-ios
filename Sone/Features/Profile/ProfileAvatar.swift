import SwiftUI

/// The picture of the user of this app.
struct ProfileAvatar: View {
    @EnvironmentObject private var profile: UserProfileStore

    let size: CGFloat

    var body: some View {
        AvatarView(image: profile.avatar, initials: profile.initials, size: size)
    }
}

/// The photo alone is clipped. Keep the whole indicator inside the surrounding tap target.
struct ProfileBadge: View {
    @EnvironmentObject private var updates: UpdatesService

    var body: some View {
        if updates.unreadCount > 0 {
            Circle().fill(Color.red)
                .frame(width: 10, height: 10)
                .padding(1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Upper right corner of every tab. Opens the menu of the profile.
struct ProfileButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var updates: UpdatesService

    var body: some View {
        Button {
            UIApplication.shared.endEditing()
            withAnimation(Motion.overlay(reduced: reduced)) { router.isDrawerOpen = true }
        } label: {
            ProfileAvatar(size: 38)
                .overlay(alignment: .topTrailing) { ProfileBadge() }
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.pressable(haptic: true))
        .accessibilityLabel(localization[.profile])
        .accessibilityValue(updates.unreadCount > 0 ? String(format: localization[.updatesUnread], updates.unreadCount) : "")
    }
}
