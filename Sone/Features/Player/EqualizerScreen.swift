import SwiftUI

/// Equalizer and everything else that shapes the sound. Changes are audible at once.
struct EqualizerScreen: View {
    @Environment(\.appDesign) private var design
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
        .scrollDisabled(isFaderMoving)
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
}

/// Vertical slider of one band. The knob moves along with the finger from where it stands, so a
/// touch never makes the sound jump. A double tap returns to 0 dB.
private struct BandFader: View {
    @Environment(\.appDesign) private var design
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
                .fontWeight(.bold)
            GeometryReader { geometry in
                track(height: geometry.size.height)
            }
            Text(shortFrequency)
                .foregroundStyle(Color.primary.opacity(0.8))
        }
        .font(.caption.weight(.semibold))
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

        let tokens = ActiveDesign.tokens
        let thickness: CGFloat = tokens.hasScales ? 1.5 : tokens.hasSquareBars ? 2 : 4

        return ZStack {
            if design == .blockworld {
                Rectangle().fill(Color.black.opacity(0.35)).padding(.horizontal, 1)
                ScaleTicks(.vertical, steps: 12, longEvery: 1)
                    .fill(Color.gray.opacity(0.45))
                    .frame(width: 14, height: travel)
            } else if tokens.hasScales {
                // One mark for each decibel, long ones at 0, 6 and 12.
                ScaleTicks(.vertical, steps: Int(range.upperBound - range.lowerBound), longEvery: 6)
                    .fill(Color.primary.opacity(0.3))
                    .frame(width: 18, height: travel)
            }
            Capsule()
                .fill(Color.primary.opacity(0.16))
                .frame(width: thickness)
            Capsule()
                .fill(.tint)
                .frame(width: thickness, height: abs(offset))
                .offset(y: offset / 2)
            knob(tokens).offset(y: offset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .highPriorityGesture(drag(travel: travel))
        .onTapGesture(count: 2) { onChange(0) }
        .animation(startValue != nil || reduceMotion ? nil : Motion.smooth, value: value)
    }

    /// Round, a flat block, or a needle across the scale.
    private func knob(_ tokens: DesignTokens) -> some View {
        let height: CGFloat = tokens.hasScales ? 5 : tokens.hasSquareBars ? 10 : Self.knobSize
        return RoundedRectangle(cornerRadius: tokens.hasSquareBars ? 1 : height / 2, style: .circular)
            .fill(.tint)
            .frame(width: tokens.hasScales ? 24 : Self.knobSize, height: height)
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
