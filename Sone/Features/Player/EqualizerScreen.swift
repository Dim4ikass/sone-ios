import SwiftUI

/// Equalizer and everything else that shapes the sound. Changes are audible at once.
struct EqualizerScreen: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var sound: SoundStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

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
            TransitionControls()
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
                BlockInventory()
            } else {
                standardPresets
            }
        }
    }

    private var standardPresets: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(EqualizerPreset.allCases) { preset in
                    chip(for: preset)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .fadesAtSides()
        .animation(Motion.snappy, value: sound.equalizer.preset)
        .sensoryFeedback(.selection, trigger: sound.equalizer.preset)
    }

    private func chip(for preset: EqualizerPreset) -> some View {
        let isSelected = sound.equalizer.preset == preset
        let label = Text(localization[preset.titleKey])
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16)
            .frame(minHeight: Metrics.touchTarget)

        return Button {
            sound.select(preset)
        } label: {
            if isSelected {
                label
                    .foregroundStyle(theme.onAccent(for: colorScheme))
                    .background(theme.accent(for: colorScheme), in: ControlShape())
                    .opacity(sound.equalizer.isEnabled ? 1 : 0.5)
            } else {
                // Glass would lose its blur below the soft edges of the row.
                label.insetSurface(in: ControlShape()).contentShape(ControlShape())
            }
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var curvePanel: some View {
        let curve = sound.equalizer.curve

        return VStack(spacing: Metrics.margin) {
            Toggle(localization[.eqPrecision], isOn: $precise)
                .font(.subheadline.weight(.semibold))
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
