import SwiftUI

/// How much was heard over the time. A touch shows the numbers of one day, week or month.
struct ActivityChart: View {
    @EnvironmentObject private var localization: LocalizationManager

    let stats: ListeningStats

    /// Nil shows the best one.
    @State private var selected: Int?

    private static let height: CGFloat = 150

    init(stats: ListeningStats) {
        self.stats = stats
    }

    var body: some View {
        let top = ChartScale.top(for: buckets.map(\.minutes).max() ?? 0)
        SectionView(localization[.statsActivity]) {
            VStack(alignment: .leading, spacing: Metrics.gap) {
                ChartValue(title: title, value: value)
                HStack(alignment: .top, spacing: 8) {
                    VStack(spacing: 6) {
                        plot(top: top).frame(height: Self.height)
                        dates
                    }
                    ChartScale(top: top, height: Self.height)
                }
            }
            .padding(Metrics.margin)
            .glassPanel()
            .chartAccessibility(title: localization[.statsActivity], value: "\(title), \(value)", count: buckets.count, shown: shown) {
                selected = $0
            }
        }
        .onChange(of: stats) { _, _ in selected = nil }
    }

    private var buckets: [ListeningStats.Bucket] { stats.buckets }

    private var shown: Int {
        if let selected, buckets.indices.contains(selected) { return selected }
        return buckets.indices.max { buckets[$0].minutes < buckets[$1].minutes } ?? 0
    }

    // MARK: - Texts

    private var title: String {
        guard buckets.indices.contains(shown) else { return "" }
        let name = name(of: buckets[shown])
        return selected == nil ? "\(localization[.statsPeak]) · \(name)" : name
    }

    private var value: String {
        guard buckets.indices.contains(shown) else { return "" }
        let bucket = buckets[shown]
        let time = bucket.plays == 0 ? "–" : localization.listeningTime(bucket.minutes)
        return "\(time) · \(String(format: localization[.trackCount], bucket.plays))"
    }

    private func name(of bucket: ListeningStats.Bucket) -> String {
        switch stats.step {
        case .day: return localization.day(bucket.first)
        case .week: return "\(localization.day(bucket.first)) – \(localization.day(bucket.last))"
        case .month: return localization.day(bucket.first, .init().month(.wide).year())
        }
    }

    // MARK: - Drawing

    private func plot(top: Int) -> some View {
        let values = buckets.map { Double($0.minutes) / Double(top) }
        return ZStack {
            ChartGrid()
            // The accent color runs out towards the baseline.
            ActivityCurve(values: values, isFilled: true)
                .fill(.tint)
                .mask {
                    LinearGradient(colors: [.black.opacity(0.5), .black.opacity(0.03)], startPoint: .top, endPoint: .bottom)
                }
            ActivityCurve(values: values, isFilled: false)
                .stroke(.tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            GeometryReader { geometry in
                if values.indices.contains(shown) {
                    let point = ActivityCurve.point(shown, of: values, in: geometry.size)
                    Rectangle()
                        .fill(Color.primary.opacity(selected == nil ? 0 : 0.35))
                        .frame(width: 1, height: geometry.size.height)
                        .position(x: point.x, y: geometry.size.height / 2)
                    Circle()
                        .fill(.tint)
                        .frame(width: 10, height: 10)
                        .overlay { Circle().strokeBorder(Color.primary, lineWidth: 2) }
                        .position(x: point.x, y: point.y)
                }
            }
        }
        .chartTouch(count: buckets.count, selected: $selected)
    }

    @ViewBuilder
    private var dates: some View {
        Group {
            if stats.period == .week {
                HStack(spacing: 0) {
                    ForEach(buckets) { bucket in
                        Text(localization.day(bucket.first, .init().weekday(.abbreviated)))
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                    }
                }
            } else if let first = buckets.first, let last = buckets.last {
                HStack(spacing: 4) {
                    Text(mark(first.first))
                    Spacer(minLength: 0)
                    if buckets.count > 4 {
                        Text(mark(buckets[(buckets.count - 1) / 2].first))
                        Spacer(minLength: 0)
                    }
                    Text(mark(last.last))
                }
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    /// Short text below the axis.
    private func mark(_ date: String) -> String {
        localization.day(date, stats.step == .month ? .init().month(.abbreviated).year() : .init().day().month(.abbreviated))
    }
}

/// A smooth line through all values that never swings beyond them: no time below zero, no peak that did not exist.
struct ActivityCurve: Shape {
    /// From 0 to 1.
    let values: [Double]
    /// Down to the baseline, for the area below the line.
    let isFilled: Bool

    static func point(_ index: Int, of values: [Double], in size: CGSize) -> CGPoint {
        CGPoint(
            x: size.width * (CGFloat(index) + 0.5) / CGFloat(max(1, values.count)),
            y: size.height * (1 - CGFloat(values[index]))
        )
    }

    /// Rise per step at every value, after Fritsch and Carlson.
    static func slopes(_ values: [Double]) -> [Double] {
        guard values.count > 1 else { return values.map { _ in 0 } }
        let rises = zip(values.dropFirst(), values).map { $0 - $1 }
        return values.indices.map { index in
            if index == 0 { return rises[0] }
            if index == rises.count { return rises[index - 1] }
            let (before, after) = (rises[index - 1], rises[index])
            // Flat at every peak and valley. Otherwise the harmonic mean, which stays below three times the smaller rise.
            return before * after <= 0 ? 0 : 2 * before * after / (before + after)
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        let points = values.indices.map { Self.point($0, of: values, in: rect.size) }
        let slopes = Self.slopes(values).map { -CGFloat($0) * rect.height }
        let third = (points[1].x - points[0].x) / 3
        path.move(to: points[0])
        for index in 1..<points.count {
            let (from, to) = (points[index - 1], points[index])
            path.addCurve(
                to: to,
                control1: CGPoint(x: from.x + third, y: from.y + slopes[index - 1] / 3),
                control2: CGPoint(x: to.x - third, y: to.y - slopes[index] / 3)
            )
        }
        if isFilled {
            path.addLine(to: CGPoint(x: points[points.count - 1].x, y: rect.height))
            path.addLine(to: CGPoint(x: points[0].x, y: rect.height))
            path.closeSubpath()
        }
        return path
    }
}
