import SwiftUI

/// Equalizer and everything else that shapes the sound. Changes are audible at once.
struct EqualizerScreen: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var sound: SoundStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @State private var profiles = LocalSoundProfiles.load()

    private let isSheet: Bool

    /// `isSheet`: opened from the player, which has its own controls.
    init(isSheet: Bool = false) {
        self.isSheet = isSheet
    }

    var body: some View {
        ScreenScaffold(title: localization[.equalizer]) {
            equalizerSwitch
            DeviceEqualizerPanel()
            presets
            curvePanel
            LocalSoundProfiles(profiles: $profiles)
            TransitionControls()
            CrossfadeCurvePicker()
                .padding(Metrics.margin)
                .glassPanel()
            if sound.hasSaveFailed {
                Text(localization[.soundSaveFailed])
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .toolbar {
            if isSheet {
                ToolbarItem(placement: .confirmationAction) {
                    Button(localization[.done]) { dismiss() }
                }
            }
        }
    }

    // MARK: - Equalizer

    private var equalizerSwitch: some View {
        Toggle(
            localization[.equalizer],
            isOn: $sound.isEqualizerOn
        )
        .font(.headline)
        .padding(Metrics.margin)
        .glassPanel()
    }

    private var presets: some View {
        SectionView(localization[.presets]) {
            if design == .blockworld {
                BlockInventory(select: select)
            } else {
                standardPresets
            }
        }
    }

    private var standardPresets: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 94), spacing: 6)], spacing: 6) {
            ForEach(SoundChoice.all) { preset in
                chip(for: preset)
            }
        }
        .animation(Motion.snappy, value: sound.equalizer.preset)
        .sensoryFeedback(.selection, trigger: sound.equalizer.preset)
    }

    private func select(_ choice: SoundChoice) {
        if let preset = choice.preset {
            if preset == .custom && sound.equalizer.custom == .underwater {
                LocalSoundProfiles.apply(profiles[""] ?? .flat, to: sound, profiles: &profiles)
            } else {
                sound.select(preset)
            }
        } else {
            LocalSoundProfiles.apply(.underwater, to: sound, profiles: &profiles)
        }
    }

    private func chip(for preset: SoundChoice) -> some View {
        let isSelected = preset.matches(sound.equalizer)
        let label = Text(localization[preset.titleKey])
            .font(.subheadline.weight(.semibold))
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(minHeight: Metrics.touchTarget)

        return Button {
            select(preset)
        } label: {
            if isSelected {
                label
                    .foregroundStyle(theme.onAccent(for: colorScheme))
                    .background(theme.accent(for: colorScheme), in: ControlShape())
                    .opacity(sound.equalizer.isEnabled ? 1 : 0.5)
            } else {
                label.insetSurface(in: ControlShape()).contentShape(ControlShape())
            }
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var curvePanel: some View {
        let curve = sound.equalizer.curve

        return VStack(spacing: 0) {
            HStack {
                Spacer(minLength: 0)
                Button(role: .destructive) { sound.resetCurve() } label: {
                    Text(localization[.reset])
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.red)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.red.opacity(0.1), in: ControlShape())
                        .frame(minHeight: Metrics.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
            }
            ForEach(EqualizerCurve.groups(precise: false), id: \.lowerBound) { group in
                gainRow(frequencyLabel(group), value: $sound[gain: group])
            }
            Divider()
            gainRow(localization[.preamp], value: $sound.preamp, preamp: true)
            if sound.equalizer.preset == .bassBoosted {
                Text(String(format: localization[.preampNote], localization.decibels(curve.preamp)))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.vertical, 8)
        .opacity(sound.equalizer.isEnabled ? 1 : 0.72)
        .glassPanel()
    }

    private func gainRow(_ label: String, value: Binding<Double>, preamp: Bool = false) -> some View {
        let gain = value.wrappedValue
        let range = preamp ? EqualizerCurve.preampRange : EqualizerCurve.bandRange
        let scale: CGFloat = 0.75
        return HStack(spacing: 6) {
            Text(label)
                .frame(width: 76, alignment: .leading)
                .accessibilityHidden(true)
            Slider(value: value, in: range, step: 0.5) {
                Text(preamp ? label : label + " " + localization[.hertz])
            }
            #if os(iOS)
            .controlSize(.small)
            #endif
            // Thin the native control while keeping its full 44-point interaction area.
            .frame(height: Metrics.touchTarget / scale)
            .contentShape(Rectangle())
            .scaleEffect(x: 1, y: scale)
            .frame(height: Metrics.touchTarget)
            .accessibilityValue(localization.decibels(gain))
            .sensoryFeedback(.selection, trigger: gain == 0)
            Text(preamp ? localization.decibels(gain) : localization.signedNumber(gain))
                .frame(width: 52, alignment: .trailing)
                .accessibilityHidden(true)
        }
        .font(.caption.weight(.semibold))
        .monospacedDigit()
        .minimumScaleFactor(0.7)
    }

    private func frequencyLabel(_ group: Range<Int>) -> String {
        func label(_ index: Int) -> String {
            let hz = Int(EqualizerCurve.frequencies[index])
            return hz >= 1000 ? "\(hz / 1000)k" : "\(hz)"
        }
        let first = label(group.lowerBound)
        return group.count == 1 ? first : first + "–" + label(group.upperBound - 1)
    }
}

/// Underwater is a local curve, never a new value in the shared preset enum.
struct SoundChoice: Identifiable {
    let preset: EqualizerPreset?
    var id: String { preset?.rawValue ?? "underwater" }
    var titleKey: L10nKey { preset?.titleKey ?? .underwater }
    static let all = EqualizerPreset.allCases.map { SoundChoice(preset: $0) } + [SoundChoice(preset: nil)]

    func matches(_ settings: EqualizerSettings) -> Bool {
        if settings.curve == .underwater { return preset == nil }
        return preset == settings.preset
    }
}
