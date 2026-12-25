import SwiftUI

/// Explains why there is nothing to see and offers the next step.
struct EmptyStateView: View {
    @EnvironmentObject private var localization: LocalizationManager

    let symbolName: String
    let title: String
    let text: String
    /// Shows a button to try again.
    var retry: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbolName)
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(.secondary)
                .frame(height: 44)
                .accessibilityHidden(true)
            Text(title).font(.headline)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let retry {
                Button(action: retry) {
                    Label(localization[.tryAgain], systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18)
                        .frame(minHeight: Metrics.touchTarget)
                        .insetSurface(in: ControlShape())
                        .contentShape(ControlShape())
                }
                .buttonStyle(.pressable)
                .padding(.top, 8)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, Metrics.margin)
    }
}

/// Outlines of track rows while the list is loading, so that nothing jumps when it arrives.
struct LoadingRows: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var count = 6

    private static let titleWidths: [CGFloat] = [170, 120, 200, 145]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                HStack(spacing: Metrics.gap) {
                    RoundedRectangle(cornerRadius: Metrics.rowRadius, style: .continuous)
                        .fill(Color.primary.opacity(0.1))
                        .frame(width: 50, height: 50)
                    VStack(alignment: .leading, spacing: 8) {
                        Capsule()
                            .fill(Color.primary.opacity(0.1))
                            .frame(width: Self.titleWidths[index % Self.titleWidths.count], height: 12)
                        Capsule()
                            .fill(Color.primary.opacity(0.07))
                            .frame(width: 90, height: 10)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 6)
            }
        }
        .listCard()
        .phaseAnimator(reduceMotion ? [1.0] : [1.0, 0.5]) { content, opacity in
            content.opacity(opacity)
        } animation: { _ in
            .easeInOut(duration: 0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(localization[.loading])
    }
}
