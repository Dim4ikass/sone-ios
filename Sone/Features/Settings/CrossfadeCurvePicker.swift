import SwiftUI

/// The shape of the crossfade. Without a crossfade there is nothing to shape, so the choice is dimmed then.
struct CrossfadeCurvePicker: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var sound: SoundStore

    var body: some View {
        let isUsed = sound.crossfade > 0
        VStack(alignment: .leading, spacing: 8) {
            Text(localization[.fadeCurveTitle])
                .accessibilityHidden(true)
            LensPicker(
                title: localization[.fadeCurveTitle],
                selection: $sound.crossfadeCurve,
                items: Array(CrossfadeCurve.allCases)
            ) {
                localization[$0.titleKey]
            }
            Text(localization[isUsed ? sound.crossfadeCurve.hintKey : .fadeCurveOffHint])
                .font(.footnote)
                .foregroundStyle(Color.primary.opacity(0.82))
        }
        .disabled(!isUsed)
        // The bar also follows a finger, which `disabled` alone does not stop.
        .allowsHitTesting(isUsed)
        .opacity(isUsed ? 1 : 0.5)
    }
}
