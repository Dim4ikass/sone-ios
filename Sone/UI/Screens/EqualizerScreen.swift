import SwiftUI

/// Equalizer and everything else that shapes the sound. Changes are audible at once.
struct EqualizerScreen: View {
    @EnvironmentObject private var sound: SoundStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    /// The page must not scroll while a fader moves.
    @State private var isFaderMoving = false

    private let isSheet: Bool

    /// `isSheet`: opened from the player, which has its own controls.
    init(isSheet: Bool = false) {
        self.isSheet = isSheet
    }

    var body: some View {
        ScreenScaffold(title: localization[.equalizer], showsMiniPlayer: !isSheet) {
            equalizerSwitch
            presets
            curvePanel
            transitionPanel
            if sound.hasSaveFailed {
                Text(localization[.soundSaveFailed])
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .scrollDisabled(isFaderMoving)
        .navigationBarTitleDisplayMode(.inline)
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
            isOn: Binding(get: { sound.equalizer.isEnabled }, set: { sound.setEqualizerEnabled($0) })
        )
        .font(.headline)
        .padding(Metrics.margin)
        .glassPanel()
    }

    private var presets: some View {
        SectionView(localization[.presets]) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(EqualizerPreset.allCases) { preset in
                        chip(for: preset)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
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
                    .background(theme.accent(for: colorScheme), in: Capsule())
                    .opacity(sound.equalizer.isEnabled ? 1 : 0.5)
            } else {
                label.glassSurface(in: Capsule(), interactive: true)
            }
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var curvePanel: some View {
        let curve = sound.equalizer.curve

        return VStack(spacing: Metrics.margin) {
            HStack(spacing: 0) {
                ForEach(EqualizerCurve.frequencies.indices, id: \.self) { index in
                    BandFader(
                        frequency: EqualizerCurve.frequencies[index],
                        value: curve.bands[index],
                        isMoving: $isFaderMoving
                    ) { value in
                        sound.setBand(index, to: value)
                    }
                }
            }
            .frame(height: 230)

            ValueSlider(
                title: localization[.preamp],
                valueText: localization.decibels(curve.preamp),
                value: curve.preamp,
                range: EqualizerCurve.preampRange
            ) { value in
                sound.setPreamp(value)
            }

            HStack(spacing: Metrics.gap) {
                if sound.equalizer.preset == .bassBoosted {
                    Text(String(format: localization[.preampNote], localization.decibels(curve.preamp)))
                        .font(.footnote)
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
                        .insetSurface(in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.pressable)
            }
        }
        .padding(Metrics.margin)
        .opacity(sound.equalizer.isEnabled ? 1 : 0.55)
        .glassPanel()
    }

    // MARK: - Transitions

    private var transitionPanel: some View {
        SectionView(localization[.playback]) {
            VStack(spacing: Metrics.margin) {
                HintedToggle(
                    title: localization[.normalization],
                    hint: localization[.normalizationHint],
                    isOn: Binding(get: { sound.enhancements.normalization }, set: { sound.setNormalization($0) })
                )
                Divider()
                ValueSlider(
                    title: localization[.crossfade],
                    valueText: localization.seconds(sound.enhancements.crossfade),
                    hint: localization[.crossfadeHint],
                    value: sound.enhancements.crossfade,
                    range: PlaybackEnhancements.crossfadeRange
                ) { value in
                    sound.setCrossfade(value)
                }
                Divider()
                HintedToggle(
                    title: localization[.gapless],
                    hint: localization[.gaplessHint],
                    isOn: Binding(get: { sound.enhancements.gapless }, set: { sound.setGapless($0) })
                )
            }
            .padding(Metrics.margin)
            .glassPanel()
        }
    }
}

/// Vertical slider of one band. The knob moves along with the finger from where it stands, so a
/// touch never makes the sound jump. A double tap returns to 0 dB.
private struct BandFader: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Value at the start of the drag. Resets itself when the system cancels the gesture.
    @GestureState private var startValue: Double? = nil
    @Binding private var isMoving: Bool

    private let frequency: Double
    private let value: Double
    private let onChange: (Double) -> Void

    private static let knobSize: CGFloat = 20
    private static let step = 0.5

    init(frequency: Double, value: Double, isMoving: Binding<Bool>, onChange: @escaping (Double) -> Void) {
        self.frequency = frequency
        self.value = value
        self.onChange = onChange
        _isMoving = isMoving
    }

    var body: some View {
        VStack(spacing: 8) {
            Text(localization.signedNumber(value))
                .foregroundStyle(value == 0 ? .secondary : .primary)
            GeometryReader { geometry in
                track(height: geometry.size.height)
            }
            Text(shortFrequency)
                .foregroundStyle(.secondary)
        }
        .font(.caption2.weight(.medium))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .onChange(of: startValue != nil) { _, isDragging in isMoving = isDragging }
        .sensoryFeedback(.selection, trigger: value == 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int(frequency)) \(localization[.hertz])")
        .accessibilityValue(localization.decibels(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(value + 1)
            case .decrement: onChange(value - 1)
            @unknown default: break
            }
        }
    }

    private func track(height: CGFloat) -> some View {
        let range = EqualizerCurve.bandRange
        let travel = max(1, height - Self.knobSize)
        let offset = CGFloat(-value / (range.upperBound - range.lowerBound)) * travel

        return ZStack {
            Capsule()
                .fill(Color.primary.opacity(0.16))
                .frame(width: 4)
            Capsule()
                .fill(.tint)
                .frame(width: 4, height: abs(offset))
                .offset(y: offset / 2)
            Circle()
                .fill(.tint)
                .frame(width: Self.knobSize, height: Self.knobSize)
                .offset(y: offset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .highPriorityGesture(drag(travel: travel))
        .onTapGesture(count: 2) { onChange(0) }
        .animation(startValue != nil || reduceMotion ? nil : Motion.standard, value: value)
    }

    private func drag(travel: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .updating($startValue) { _, state, _ in
                if state == nil { state = value }
            }
            .onChanged { gesture in
                let range = EqualizerCurve.bandRange
                let change = Double(-gesture.translation.height / travel) * (range.upperBound - range.lowerBound)
                let steps = (((startValue ?? value) + change) / Self.step).rounded()
                // Adding 0 turns -0 into 0.
                let moved = (steps * Self.step + 0).clamped(to: range)
                if moved != value { onChange(moved) }
            }
    }

    private var shortFrequency: String {
        frequency >= 1_000 ? "\(Int(frequency / 1_000))k" : "\(Int(frequency))"
    }
}

/// Slider with its title and value above and an explanation below.
private struct ValueSlider: View {
    let title: String
    let valueText: String
    var hint: String? = nil
    let value: Double
    let range: ClosedRange<Double>
    let onChange: (Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(valueText)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)
            Slider(value: Binding(get: { value }, set: { onChange($0) }), in: range, step: 0.5) {
                Text(title)
            }
            .accessibilityValue(valueText)
            if let hint {
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct HintedToggle: View {
    let title: String
    let hint: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
