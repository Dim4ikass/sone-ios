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
            if sound.crossfade > 0 {
                CrossfadeCurvePicker()
                    .padding(Metrics.margin)
                    .glassPanel()
            }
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
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.red)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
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

        return HStack(spacing: 6) {
            Text(label)
                .frame(width: 76, alignment: .leading)
                .accessibilityHidden(true)
            #if os(iOS)
            SoundRail(value: value, range: range, step: 0.5,
                      label: preamp ? label : label + " " + localization[.hertz],
                      readout: localization.decibels(gain))
                .frame(height: 38)
            #else
            Slider(value: value, in: range, step: 0.5) { Text(label) }
                .accessibilityValue(localization.decibels(gain))
            #endif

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

#if os(iOS)
import UIKit

/// Continuous native tracking avoids discrete system tick marks. Quantize at the binding.
struct SoundRail: UIViewRepresentable {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let label: String
    let readout: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(value: Binding<Double>, range: ClosedRange<Double>, step: Double, label: String, readout: String) {
        _value = value
        self.range = range
        self.step = step
        self.label = label
        self.readout = readout
    }

    final class Rail: UISlider {
        var increment: Float = 1
        override func accessibilityIncrement() { adjust(increment) }
        override func accessibilityDecrement() { adjust(-increment) }
        private func adjust(_ amount: Float) {
            setValue(min(maximumValue, max(minimumValue, value + amount)), animated: false)
            sendActions(for: .valueChanged)
        }
        override func trackRect(forBounds bounds: CGRect) -> CGRect {
            CGRect(x: 0, y: bounds.midY - 2, width: bounds.width, height: 4)
        }
    }

    @MainActor final class Coordinator: NSObject {
        var parent: SoundRail
        init(_ parent: SoundRail) { self.parent = parent }
        @objc func changed(_ sender: UISlider) {
            let start = parent.range.lowerBound
            let amount = ((Double(sender.value) - start) / parent.step).rounded()
            let next = min(parent.range.upperBound, max(start, start + amount * parent.step))
            if next != parent.value {
                if next == 0, parent.range.lowerBound < 0, parent.range.upperBound > 0 {
                    UISelectionFeedbackGenerator().selectionChanged()
                }
                parent.value = next
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> Rail {
        let slider = Rail(frame: .zero)
        slider.setContentHuggingPriority(.defaultLow, for: .horizontal)
        slider.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let thumb = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 24)).image { ctx in
            ctx.cgContext.setShadow(offset: CGSize(width: 0, height: 1), blur: 2, color: UIColor.black.withAlphaComponent(0.24).cgColor)
            UIColor.white.setFill()
            UIBezierPath(roundedRect: CGRect(x: 3, y: 3, width: 26, height: 18), cornerRadius: 9).fill()
        }
        slider.setThumbImage(thumb, for: .normal)
        slider.setThumbImage(thumb, for: .highlighted)
        slider.minimumValue = Float(range.lowerBound)
        slider.maximumValue = Float(range.upperBound)
        slider.value = Float(value)
        slider.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        return slider
    }

    func updateUIView(_ slider: Rail, context: Context) {
        context.coordinator.parent = self
        slider.increment = Float(step)
        slider.accessibilityLabel = label
        slider.accessibilityValue = readout
        if !slider.isTracking && slider.value != Float(value) {
            slider.setValue(Float(value), animated: !reduceMotion)
        }
    }
}
#endif
