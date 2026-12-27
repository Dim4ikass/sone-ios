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
    @State private var precise = false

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

        return VStack(spacing: 3) {
            Toggle(localization[.eqPrecision], isOn: $precise)
                .font(.subheadline.weight(.semibold))
                .padding(.bottom, 6)
            let groups = EqualizerCurve.groups(precise: precise)
            ForEach(groups, id: \.lowerBound) { group in
                let gain = curve.gain(in: group)
                let label = frequencyLabel(group)
                HStack(spacing: 8) {
                    Text(label)
                        .frame(width: 76, alignment: .leading)
                        .accessibilityHidden(true)
                    Slider(value: $sound[gain: group], in: EqualizerCurve.bandRange, step: 0.5) {
                        Text(label + " " + localization[.hertz])
                    }
                    #if os(iOS)
                    .controlSize(.small)
                    #endif
                    .frame(minHeight: Metrics.touchTarget)
                    .accessibilityValue(localization.decibels(gain))
                    .sensoryFeedback(.selection, trigger: gain == 0)
                    Text(localization.signedNumber(gain))
                        .frame(width: 52, alignment: .trailing)
                        .accessibilityHidden(true)
                }
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .minimumScaleFactor(0.7)
                .frame(minHeight: Metrics.touchTarget)
            }

            ValueSlider(
                title: localization[.preamp],
                valueText: localization.decibels(curve.preamp),
                value: $sound.preamp,
                range: EqualizerCurve.preampRange
            )
            #if os(iOS)
            .controlSize(.small)
            #endif

            HStack(spacing: Metrics.gap) {
                if sound.equalizer.preset == .bassBoosted {
                    Text(String(format: localization[.preampNote], localization.decibels(curve.preamp)))
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button {
                    sound.resetCurve()
                } label: {
                    Text(localization[.reset])
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 16)
                        .frame(minHeight: Metrics.touchTarget)
                        .insetSurface(in: ControlShape())
                        .contentShape(ControlShape())
                }
                .buttonStyle(.pressable)
            }
        }
        .padding(Metrics.margin)
        .opacity(sound.equalizer.isEnabled ? 1 : 0.72)
        .glassPanel()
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
