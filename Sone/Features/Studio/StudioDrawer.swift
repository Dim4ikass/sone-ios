import SwiftUI

struct StudioDrawer: View {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var profile: UserProfileStore
    @EnvironmentObject private var updates: UpdatesService
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var offset: CGFloat = 0
    @State private var live = LiveValue()
    @State private var editing = false
    @State private var query = ""

    var body: some View {
        GeometryReader { proxy in
            if router.isDrawerOpen {
                let width = min(420, proxy.size.width * 0.9)
                Color.black.opacity(0.55 * Double(1 + offset / max(width, 1)))
                    .ignoresSafeArea()
                    .onTapGesture(perform: close)
                    .accessibilityElement()
                    .accessibilityLabel(localization[.closeMenu])
                    .accessibilityAddTraits(.isButton)
                    .transition(.opacity)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Button { editing = true } label: {
                            HStack(spacing: 12) {
                                StudioPortrait(size: 48)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(profile.name.isEmpty ? "Sone" : profile.name)
                                        .font(.body.weight(.bold)).lineLimit(2)
                                    Text(localization[.myProfile])
                                        .font(.caption).foregroundStyle(Studio.secondary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Studio.secondary)
                            }
                            .padding(8)
                            .background(RGB(0x252525).color, in: RoundedRectangle(cornerRadius: 8))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.pressable)
                        .accessibilityHint(localization[.editProfile])
                        .padding(.horizontal, 8).padding(.bottom, 8)
                        row(.stats, "chart.xyaxis.line") { open(.stats) }
                        row(.recents, "clock.arrow.circlepath") { open(.recents) }
                        row(.updates, "bell.fill") { open(.updates) }
                            .accessibilityValue(updates.unreadCount > 0 ? String(format: localization[.updatesUnread], updates.unreadCount) : "")
                        Divider().padding(.horizontal, 16).padding(.vertical, 8)
                        ForEach(SettingsPage.allCases.filter { $0.matches(query, language: localization.language) }) { page in
                            row(page.title, page.symbol) { open(.settings(page)) }
                        }
                        StudioField(text: $query, prompt: .studioSearchSettings)
                            .padding(.horizontal, 16).padding(.top, 8)
                        if let version = AppVersion.installed?.version {
                            Text(verbatim: version).font(.footnote).foregroundStyle(Studio.secondary)
                                .frame(maxWidth: .infinity).padding(.top, 16)
                        }
                    }
                    .padding(.vertical, 20)
                }
                .sheetScrollEdges()
                .frame(width: width)
                .background { RGB(0x1C1C1C).color.ignoresSafeArea() }
                .offset(x: reduced ? 0 : offset)
                .opacity(reduced ? 1 + offset / max(width, 1) : 1)
                .reports(offset, to: live)
                .gesture(DirectionalPan(
                    axis: .horizontal,
                    canBegin: { value, _ in
                        guard StudioMotion.horizontal(value.velocity), value.velocity.x < 0 || live.value < -1 else { return false }
                        live.grab()
                        return true
                    },
                    onChange: { offset = max(-width, min(0, live.grabbed + $0.translation.x)) },
                    onEnd: { end in
                        if let end, Motion.projected(offset, velocity: end.velocity.x) < -width / 3 {
                            close()
                        } else {
                            let back = Motion.overlayRelease(velocity: end?.velocity.x ?? 0, distance: -offset, reduced: reduced)
                            withAnimation(back) { offset = 0 }
                        }
                    }
                ))
                .transition(reduced ? .opacity : .move(edge: .leading))
                .onDisappear { offset = 0; query = "" }
                .accessibilityAction(.escape, close)
                .sheet(isPresented: $editing) { StudioProfileEditor() }
            }
        }
        .allowsHitTesting(router.isDrawerOpen)
    }

    private func row(_ key: L10nKey, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                StudioIcon(symbol: symbol)
                Text(localization[key]).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if key == .updates && updates.unreadCount > 0 {
                    Text(updates.unreadCount > 99 ? "99+" : String(updates.unreadCount))
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 7)
                        .frame(minWidth: 22, minHeight: 22)
                        .background(Studio.green, in: Capsule())
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }

    private func close() { router.isDrawerOpen = false }

    private func open(_ route: AppRoute) {
        close()
        router.open(route)
    }
}

/// Restored menu routes from the previous interface still need their own close action.
struct StudioMenu: View {
    @EnvironmentObject private var router: AppRouter
    let route: AppRoute

    var body: some View {
        NavigationStack(path: $router.menuPath) {
            RouteView(route: route)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        StudioButton(symbol: "chevron.left", title: .back) { router.closeMenuScreen() }
                    }
                }
                .navigationDestination(for: AppRoute.self) { target in StudioCollectionRoute(route: target) }
        }
        .modifier(StudioBackEdge(enabled: router.menuPath.isEmpty) { router.closeMenuScreen() })
    }
}

/// Only for root overlays. Deeper destinations keep their own native interactive back gesture.
private struct StudioBackEdge: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var offset: CGFloat = 0
    let enabled: Bool
    let close: () -> Void

    init(enabled: Bool, close: @escaping () -> Void) {
        self.enabled = enabled
        self.close = close
    }

    func body(content: Content) -> some View {
        content
            .offset(x: reduced ? 0 : offset)
            .gesture(DirectionalPan(
                axis: .horizontal,
                canBegin: { value, _ in
                    enabled && value.screenStart.x <= 24 && value.velocity.x > 0 && StudioMotion.horizontal(value.velocity)
                },
                onChange: { value in offset = max(0, value.translation.x) },
                onEnd: { value in
                    if let value, enabled, Motion.projected(offset, velocity: value.velocity.x) > 90 { close() }
                    withAnimation(reduced ? nil : Motion.snappy) { offset = 0 }
                }
            ))
    }
}
