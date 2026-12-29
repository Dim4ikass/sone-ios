import SwiftUI

/// Shown only when crossfading is enabled.
struct CrossfadeCurvePicker: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var sound: SoundStore

    var body: some View {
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
            Text(localization[sound.crossfadeCurve.hintKey])
                .font(.footnote)
                .foregroundStyle(Color.primary.opacity(0.82))
        }
    }
}
