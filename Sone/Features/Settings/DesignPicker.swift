import SwiftUI

/// The settings page keeps only the current look alive. Browsing never changes the active design.
struct DesignPicker: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var appearance: AppearanceStore
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var choice: InterfaceChoice
    @EnvironmentObject private var router: AppRouter
    @State private var browsing = false

    var body: some View {
        let design: AppDesignStyle? = choice.mode == .studio ? nil : appearance.design
        Button { browsing = true } label: {
            HStack(spacing: 10) {
                Group {
                    if let design { DesignPreview(design: design, isMini: true) }
                    else { StudioSwatch() }
                }
                .frame(width: 50, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .scaleEffect(0.8)
                .frame(width: 40, height: 36)
                .accessibilityHidden(true)
                Text(localization[.design]).font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                Text(localization[design?.titleKey ?? .shellStudio])
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Metrics.touchTarget)
            .settingsCard(verticalPadding: 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .sheet(isPresented: $browsing) {
            DesignGallery(design: design, dark: scheme == .dark) { apply($0, instead: design) }
                .presentationDragIndicator(.visible)
                .presentationBackground(Material.regular)
        }
    }

    /// The gallery closes together with the change, see `DesignSwitch`. Nil stands for Studio.
    private func apply(_ selection: AppDesignStyle?, instead current: AppDesignStyle?) {
        guard selection != current else { browsing = false; return }
        appearance.choose(selection, close: { browsing = false }, change: { [choice, router] in
            choice.select(selection == nil ? .studio : .classic, router: router)
        })
    }
}

private struct DesignGallery: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var appearance: AppearanceStore
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var reset: DataResetService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var index: Int
    @State private var dark: Bool
    @State private var page: L10nKey = .home
    @State private var jump = 0
    @State private var applying = false

    private let designs = GalleryBounds.choices
    private let current: AppDesignStyle?
    private let onApply: (AppDesignStyle?) -> Void
    private var selected: AppDesignStyle? { designs[index] }

    private var blocked: Bool {
        library.isBusy || library.isImporting || library.duplicateQuestion != nil || reset.isRunning
    }

    init(design: AppDesignStyle?, dark: Bool, onApply: @escaping (AppDesignStyle?) -> Void) {
        self.current = design
        self.onApply = onApply
        _index = State(initialValue: GalleryBounds.choices.firstIndex(of: design) ?? 0)
        _dark = State(initialValue: dark)
    }

    var body: some View {
        let target = phase == .active && selected != current ? selected : nil
        ScrollView {
            VStack(spacing: 10) {
                heading
                Picker(localization[.design], selection: $page) {
                    ForEach([L10nKey.home, .designPlayer, .library], id: \.self) { key in
                        Text(localization[key]).tag(key)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                GalleryCarousel(index: $index, page: page, dark: dark)
                    .id(jump)
                    .transition(.opacity)
                swatches
                Text(localization[selected?.hintKey ?? .studioDesignHint])
                    .font(.footnote)
                    .animation(nil, value: index)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
            }
            .padding(.top, 24)
            .padding(.bottom, 4)
        }
        .floatingTopBar { controls }
        .disabled(applying)
        .background {
            RadialGradient(colors: [(selected.map { appearance.preferences(for: $0).wallpaper.accent.color } ?? Studio.green).opacity(0.30), .clear],
                           center: .center, startRadius: 40, endRadius: 370)
            .allowsHitTesting(false)
        }
        .fontDesign(.default)
        .task(id: target) {
            if target != nil {
                do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
            }
            await appearance.preheat(ProcessInfo.processInfo.isLowPowerModeEnabled ? nil : target)
        }
        .onDisappear { Task { await appearance.preheat(nil) } }
        .sensoryFeedback(.selection, trigger: index)
    }

    private var controls: some View {
        HStack(spacing: 4) {
            Button { dismiss() } label: { icon("xmark") }
                .accessibilityLabel(localization[.cancel])
            if let selected, selected != .blockworld {
                Button { dark.toggle() } label: { icon(dark ? "moon.fill" : "sun.max.fill") }
                    .accessibilityLabel(localization[.theme])
                    .accessibilityValue(localization[dark ? .themeDark : .themeLight])
            }
            Spacer(minLength: 4)
            if selected != current {
                Button {
                    guard !blocked, !applying else { return }
                    applying = true
                    onApply(selected)
                } label: {
                    Text(localization[.designApply])
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .frame(minHeight: 36)
                        .foregroundStyle(scheme == .dark ? Color.black : Color.white)
                        .background { Capsule().fill(Color.primary) }
                        .frame(minHeight: Metrics.touchTarget)
                        .contentShape(Rectangle())
                }
                .disabled(blocked)
            }
        }
        .buttonStyle(.pressable)
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 4)
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .frame(width: 36, height: 36)
            .background { Circle().fill(Color.primary.opacity(0.09)) }
            .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
            .contentShape(Rectangle())
    }

    private var heading: some View {
        Text(localization[selected?.titleKey ?? .shellStudio])
            .font(.title2.weight(.bold))
            .animation(nil, value: index)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
    }

    private var swatches: some View {
        HStack(spacing: 0) {
            ForEach(designs.indices, id: \.self) { item in
                let style = designs[item]
                Button {
                    // Only slide adjacent cards. A distant swatch must not fly through unrelated designs.
                    guard item != index else { return }
                    let distant = abs(item - index) > 1
                    withAnimation(reduced ? nil : (distant ? .easeOut(duration: 0.15) : Motion.tab)) {
                        if distant { jump += 1 }
                        index = item
                    }
                } label: {
                    Group {
                        if let style {
                            DesignBackdrop(style: style, dark: style == .blockworld || dark)
                        } else { StudioSwatch() }
                    }
                        .frame(width: 32, height: 32)
                        .clipShape(Circle())
                        .overlay {
                            if item == index {
                                Circle().strokeBorder(Color.primary, lineWidth: 2)
                                    .frame(width: 40, height: 40)
                            }
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(localization[style?.titleKey ?? .shellStudio])
                .accessibilityAddTraits(item == index ? .isSelected : [])
            }
        }
    }
}
