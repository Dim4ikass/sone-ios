import SwiftUI

/// What the touched point of a chart stands for. Always there, so that nothing below moves.
struct ChartValue: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

/// Lines at the top, in the middle and at the bottom.
struct ChartGrid: View {
    var body: some View {
        VStack(spacing: 0) {
            line(0.1)
            Spacer(minLength: 0)
            line(0.1)
            Spacer(minLength: 0)
            line(0.25)
        }
        .accessibilityHidden(true)
    }

    private func line(_ opacity: Double) -> some View {
        Rectangle().fill(Color.primary.opacity(opacity)).frame(height: 1)
    }
}

/// The numbers beside `ChartGrid`.
struct ChartScale: View {
    @EnvironmentObject private var localization: LocalizationManager

    /// Minutes at the upper line.
    let top: Int
    let height: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(text(top))
            Spacer(minLength: 0)
            Text(text(top / 2))
            Spacer(minLength: 0)
            Text(verbatim: "0")
        }
        .font(.caption2)
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        // The texts are centered on their lines.
        .frame(height: height + 14)
        .padding(.vertical, -7)
        .accessibilityHidden(true)
    }

    private func text(_ minutes: Int) -> String {
        Duration.seconds(minutes * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: .narrow).locale(localization.locale))
    }

    /// The next round number of minutes whose half is round as well.
    static func top(for minutes: Int) -> Int {
        if let top = [10, 20, 30, 60, 120, 240, 360, 480].first(where: { $0 >= minutes }) { return top }
        var unit = 600
        while true {
            if let factor = [1, 2, 4, 6].first(where: { $0 * unit >= minutes }) { return factor * unit }
            unit *= 10
        }
    }
}

extension View {
    /// A tap or a sideways drag chooses a point. The page still scrolls up and down.
    /// - Parameter count: Points of the same width, side by side.
    func chartTouch(count: Int, selected: Binding<Int?>) -> some View {
        modifier(ChartTouch(count: count, selected: selected))
    }

    /// The whole chart as one element whose value goes from point to point.
    func chartAccessibility(
        title: String, value: String, count: Int, shown: Int, select: @escaping (Int) -> Void
    ) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(value)
            .accessibilityAdjustableAction { direction in
                let next = direction == .increment ? shown + 1 : shown - 1
                if (0..<count).contains(next) { select(next) }
            }
    }
}

private struct ChartTouch: ViewModifier {
    let count: Int
    @Binding var selected: Int?

    @State private var width: CGFloat = 0

    init(count: Int, selected: Binding<Int?>) {
        self.count = count
        _selected = selected
    }

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onTapGesture { location in
                let point = point(at: location.x)
                // A second tap leads back to the best one.
                selected = point == selected ? nil : point
            }
            .gesture(DirectionalPan(
                axis: .horizontal, isExclusive: true,
                onChange: { selected = point(at: $0.location.x) }, onEnd: { _ in }
            ))
            .sensoryFeedback(.selection, trigger: selected)
    }

    private func point(at x: CGFloat) -> Int? {
        guard width > 0, count > 0 else { return nil }
        return min(count - 1, max(0, Int(x / width * CGFloat(count))))
    }
}
