import SwiftUI

/// Menu behind the avatar.
struct ProfileDrawerView: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var profile: UserProfileStore
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var updates: UpdatesService
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduced

    @EnvironmentObject private var appearance: AppearanceStore
    @State private var isEditing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.margin) {
                header
                VStack(spacing: 0) {
                    row(.stats, symbolName: "chart.bar.fill", route: .stats)
                    divider
                    row(.recents, symbolName: "clock.fill", route: .recents)
                    divider
                    row(.updates, symbolName: "bell.fill", route: .updates, count: updates.unreadCount)
                }
                .glassPanel()
                VStack(spacing: 0) {
                    ForEach(SettingsPage.allCases) { page in
                        if page != .appearance { divider }
                        row(page.title, symbolName: page.symbol, route: .settings(page))
                    }
                }
                .glassPanel()
                if let version = AppVersion.installed?.version {
                    Text(verbatim: version).font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(Metrics.margin)
        }
        .sheetScrollEdges()
        .scrollBounceBehavior(.basedOnSize)
        .background {
            // The offscreen drawer can miss animation completions while Settings is open.
            AppBackground().id(appearance.look.id)
        }
        .sheet(isPresented: $isEditing) {
            ProfileEditSheet()
                .tint(theme.accent(for: colorScheme))
        }
    }

    private var header: some View {
        Button {
            isEditing = true
        } label: {
            HStack(spacing: Metrics.margin) {
                ProfileAvatar(size: 60)
                VStack(alignment: .leading, spacing: 3) {
                    Text(profile.name.isEmpty ? localization[.profileNameHint] : profile.name)
                        .font(.title3.weight(.bold))
                    Text(localization[.myProfile])
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable(haptic: true))
        .accessibilityHint(localization[.editProfile])
    }

    private var divider: some View {
        Divider().padding(.leading, 56)
    }

    private func row(_ title: L10nKey, symbolName: String, route: AppRoute, count: Int = 0) -> some View {
        Button {
            // The menu stays below until the screen has covered it. Closing it at the same time would move twice as much.
            withAnimation(Motion.overlay(reduced: reduced)) {
                router.openMenuScreen(route)
            } completion: {
                router.isDrawerOpen = false
            }
        } label: {
            HStack(spacing: Metrics.gap) {
                Image(systemName: symbolName)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 28)
                Text(localization[title])
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                if count > 0 {
                    Text(count > 99 ? "99+" : String(count))
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .frame(minWidth: 22, minHeight: 22)
                        .background(.red, in: Capsule())
                        .accessibilityLabel(String(format: localization[.updatesUnread], count))
                }
            }
            .padding(.horizontal, Metrics.margin)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }
}
