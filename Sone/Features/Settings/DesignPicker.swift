import SwiftUI

/// The settings page keeps only the current look alive. Browsing never changes the active design.
struct DesignPicker: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var appearance: AppearanceStore
    @Environment(\.colorScheme) private var scheme
    @State private var browsing = false

    var body: some View {
        let design = appearance.chosenDesign
        Button { browsing = true } label: {
            HStack(spacing: 10) {
                DesignPreview(design: design, isMini: true)
                    .frame(width: 50, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text(localization[.design]).font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                Text(localization[design.titleKey])
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .sheet(isPresented: $browsing) {
            DesignGallery(design: design, dark: scheme == .dark)
                .presentationDragIndicator(.visible)
                .presentationBackground(Material.regular)
        }
    }
}

private struct DesignGallery: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var appearance: AppearanceStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme
    @State private var index: Int
    @State private var dark: Bool
    @State private var page: L10nKey = .home
    @State private var drag: CGFloat = 0

    private let designs = AppDesignStyle.allCases
    private var selected: AppDesignStyle { designs[index] }

    init(design: AppDesignStyle, dark: Bool) {
        _index = State(initialValue: AppDesignStyle.allCases.firstIndex(of: design) ?? 0)
        _dark = State(initialValue: dark)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(localization[.cancel]) { dismiss() }
                Spacer(minLength: 4)
                Button {
                    appearance.choose(selected)
                    dismiss()
                } label: {
                    Text(localization[.designApply])
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .foregroundStyle(scheme == .dark ? Color.black : Color.white)
                        .background { Capsule().fill(Color.primary) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 8)
            ScrollView {
                VStack(spacing: 16) {
                    heading
                    Picker(localization[.design], selection: $page) {
                        ForEach([L10nKey.home, .designPlayer, .library], id: \.self) { key in
                            Text(localization[key]).tag(key)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)
                    carousel
                    dots
                    if selected != .blockworld {
                        Picker(localization[.theme], selection: $dark) {
                            Text(localization[.themeLight]).tag(false)
                            Text(localization[.themeDark]).tag(true)
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 216)
                    }
                    Text(localization[.designHint])
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                }
                .padding(.vertical, 12)
            }
        }
        .fontDesign(.default)
        .sensoryFeedback(.selection, trigger: index)
    }

    private var heading: some View {
        HStack(spacing: 4) {
            arrow(-1)
            VStack(spacing: 4) {
                Text(localization[selected.titleKey])
                    .font(.title2.weight(.bold))
                Text(localization[selected.hintKey])
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            arrow(1)
        }
        .padding(.horizontal, 12)
    }

    private func arrow(_ step: Int) -> some View {
        Button { move(step) } label: {
            Image(systemName: step > 0 ? "chevron.right" : "chevron.left")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background { Circle().fill(Color.primary.opacity(0.08)) }
        }
        .disabled(!designs.indices.contains(index + step))
        .accessibilityLabel(localization[step > 0 ? .designNext : .designPrevious])
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(designs.indices, id: \.self) { item in
                Capsule().fill(Color.primary.opacity(index == item ? 1 : 0.18))
                    .frame(width: index == item ? 18 : 6, height: 6)
            }
        }
        .accessibilityHidden(true)
    }

    /// Only the selected scene and immediate neighbours participate in a gesture.
    private var carousel: some View {
        GeometryReader { proxy in
            let stride = max(20, min(268, proxy.size.width * 0.78))
            let scale = min(1, (stride - 16) / 244)
            ZStack {
                ForEach(designs.indices, id: \.self) { item in
                    if abs(item - index) <= 1 {
                        let shift = CGFloat(item - index) * stride + drag
                        let distance = min(1, abs(shift) / max(1, stride))
                        DesignSample(design: designs[item], page: page, dark: dark)
                            .scaleEffect(scale * (reduced ? 1 : 1 - distance * 0.08))
                            .opacity(1 - Double(distance) * 0.6)
                            .offset(x: shift)
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .contentShape(Rectangle())
            .gesture(DirectionalPan(axis: .horizontal, isExclusive: true, onChange: { value in
                guard !reduced else { return }
                let x = value.translation.x
                let edge = !designs.indices.contains(index + (x < 0 ? 1 : -1))
                drag = min(stride, max(-stride, x)) * (edge ? 0.2 : 1)
            }, onEnd: { value in
                guard let value else { move(0); return }
                let projected = value.translation.x + value.velocity.x * 0.12
                move(abs(projected) > stride * 0.25 ? (projected < 0 ? 1 : -1) : 0)
            }))
        }
        .frame(height: 384)
        .accessibilityHidden(true)
    }

    private func move(_ step: Int) {
        withAnimation(reduced ? nil : Motion.smooth) {
            drag = 0
            if designs.indices.contains(index + step) { index += step }
        }
    }
}
