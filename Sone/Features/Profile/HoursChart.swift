import SwiftUI

/// At which time of the day the music plays. One bar for every hour.
struct HoursChart: View {
    @EnvironmentObject private var localization: LocalizationManager

    let stats: ListeningStats

    /// Nil shows the strongest hour.
    @State private var selected: Int?

    private static let height: CGFloat = 96

    init(stats: ListeningStats) {
        self.stats = stats
    }

    var body: some View {
        let top = ChartScale.top(for: stats.hours.max() ?? 0)
        SectionView(localization[.statsHours]) {
            VStack(alignment: .leading, spacing: Metrics.gap) {
                ChartValue(title: title, value: value)
                HStack(alignment: .top, spacing: 8) {
                    VStack(spacing: 6) {
                        plot(top: top).frame(height: Self.height)
                        marks
                    }
                    ChartScale(top: top, height: Self.height)
                }
            }
            .padding(Metrics.margin)
            .glassPanel()
            .chartAccessibility(title: localization[.statsHours], value: "\(title), \(value)", count: stats.hours.count, shown: shown) {
                selected = $0
            }
        }
        .onChange(of: stats) { _, _ in selected = nil }
    }

    private var shown: Int { selected ?? stats.hours.indices.max { stats.hours[$0] < stats.hours[$1] } ?? 0 }

    private var title: String {
        let style = Date.FormatStyle(date: .omitted, time: .shortened)
        let name = "\(localization.hour(shown, style)) – \(localization.hour((shown + 1) % 24, style))"
        return selected == nil ? "\(localization[.statsPeak]) · \(name)" : name
    }

    private var value: String { stats.hours[shown] == 0 ? "–" : localization.listeningTime(stats.hours[shown]) }

    private func plot(top: Int) -> some View {
        ZStack {
            ChartGrid()
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(stats.hours.indices, id: \.self) { hour in
                    let minutes = stats.hours[hour]
                    UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                        .fill(.tint)
                        .opacity(hour == shown ? 1 : 0.5)
                        .frame(height: minutes > 0 ? max(3, Self.height * CGFloat(minutes) / CGFloat(top)) : 0)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
            }
        }
        .chartTouch(count: stats.hours.count, selected: $selected)
    }

    /// Each one stands at the beginning of its quarter of the day.
    private var marks: some View {
        HStack(spacing: 0) {
            ForEach([0, 6, 12, 18], id: \.self) { hour in
                Text(localization.hour(hour, .init().hour()))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
}

extension LocalizationManager {
    /// - Parameter style: What to show of the time. Language and time zone are set here.
    func hour(_ hour: Int, _ style: Date.FormatStyle) -> String {
        var style = style.locale(locale)
        style.timeZone = .gmt
        return Date(timeIntervalSince1970: TimeInterval(hour * 3600)).formatted(style)
    }
}
