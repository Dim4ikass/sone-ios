import SwiftUI

/// What was heard in the last week or month.
struct StatsScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var service: ListeningStatsService

    var body: some View {
        ScreenScaffold(title: localization[.stats]) {
            Picker(localization[.statsPeriod], selection: period) {
                ForEach(StatsPeriod.allCases) { period in
                    Text(localization[period.titleKey]).tag(period)
                }
            }
            .pickerStyle(.segmented)

            if let problem = service.problem {
                EmptyStateView(
                    symbolName: "exclamationmark.triangle",
                    title: localization[problem],
                    text: localization[.statsLocal],
                    retry: { Task { await service.load() } }
                )
            } else if let stats = service.stats {
                if stats.isEmpty {
                    EmptyStateView(
                        symbolName: "chart.bar",
                        title: localization[.statsEmpty],
                        text: localization[.statsEmptyHint]
                    )
                } else {
                    totals(stats)
                    DayChart(stats: stats)
                    topTracks(stats)
                    topArtists(stats)
                }
                Text(localization[.statsLocal])
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            } else {
                LoadingRows()
            }
        }
        .animation(Motion.smooth, value: service.stats)
        .task(id: library.historyRevision) { await service.load() }
    }

    private var period: Binding<StatsPeriod> {
        let period = service.period
        return Binding { period } set: { period in Task { await service.choose(period) } }
    }

    // MARK: - Totals

    private func totals(_ stats: ListeningStats) -> some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            tile(.statsTotal, value: localization.listeningTime(stats.totalMinutes), note: change(stats), isLarge: true)
            HStack(alignment: .top, spacing: Metrics.gap) {
                tile(
                    .statsPlays,
                    value: String(stats.playCount),
                    note: stats.playsPerDay > 0
                        ? String(format: localization[.statsPlaysPerDay], stats.playsPerDay)
                        : localization[.statsPlaysFew]
                )
                tile(.statsAverage, value: localization.listeningTime(stats.averageMinutes), note: nil)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tile(_ title: L10nKey, value: String, note: String?, isLarge: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(localization[title])
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(isLarge ? .largeTitle.weight(.bold) : .title2.weight(.bold))
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let note {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(Metrics.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassPanel()
        .accessibilityElement(children: .combine)
    }

    private func change(_ stats: ListeningStats) -> String {
        if stats.change == 0 { return localization[.statsSame] }
        return String(
            format: localization[stats.change > 0 ? .statsMore : .statsLess],
            localization.listeningTime(abs(stats.change))
        )
    }

    // MARK: - Top

    private func topTracks(_ stats: ListeningStats) -> some View {
        let queue = stats.topTracks.compactMap(\.playable)
        return SectionView(localization[.statsTopTracks]) {
            if stats.topTracks.isEmpty {
                Text(localization[.statsEmptyTop]).font(.subheadline).foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                ForEach(stats.topTracks) { item in
                    Button {
                        if let track = item.playable { audio.play(track, in: queue) }
                    } label: {
                        TopRow(
                            cover: item.playable ?? .picture(nil, seed: item.title),
                            title: item.title,
                            subtitle: item.artist,
                            value: String(item.plays),
                            share: stats.share(of: item)
                        )
                    }
                    .buttonStyle(.pressable)
                    .disabled(item.playable == nil)
                }
            }
        }
    }

    private func topArtists(_ stats: ListeningStats) -> some View {
        SectionView(localization[.statsTopArtists]) {
            if stats.topArtists.isEmpty {
                Text(localization[.statsEmptyTop]).font(.subheadline).foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                ForEach(stats.topArtists) { item in
                    NavigationLink(value: AppRoute.artist(ArtistLink(name: item.name))) {
                        TopRow(
                            cover: item.track,
                            title: item.name,
                            subtitle: nil,
                            value: localization.listeningTime(item.minutes),
                            share: stats.share(of: item),
                            isRound: true
                        )
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
    }
}

/// Place in a top list. The line below shows the part of the whole.
private struct TopRow: View {
    @EnvironmentObject private var localization: LocalizationManager

    let cover: Track?
    let title: String
    let subtitle: String?
    let value: String
    let share: Double
    var isRound = false

    var body: some View {
        HStack(spacing: Metrics.gap) {
            CoverView(track: cover, cornerRadius: isRound ? 25 : 10)
                .frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.body.weight(.medium))
                    Spacer(minLength: Metrics.gap)
                    Text(value).font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                }
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                Capsule()
                    .fill(Color.primary.opacity(0.12))
                    .overlay {
                        Capsule().fill(.tint).scaleEffect(x: min(1, max(0, share)), anchor: .leading)
                    }
                    .clipShape(Capsule())
                    .frame(height: 4)
            }
            .lineLimit(1)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, subtitle, value].compactMap { $0 }.joined(separator: ", "))
        .accessibilityValue("\(localization[.statsShare]) \(Int((share * 100).rounded())) %")
    }
}

/// One bar for every day. The longest one fills the height.
private struct DayChart: View {
    @EnvironmentObject private var localization: LocalizationManager

    let stats: ListeningStats

    private static let height: CGFloat = 120

    var body: some View {
        let longest = max(1, stats.days.map(\.minutes).max() ?? 1)
        SectionView(localization[.statsPerDay]) {
            VStack(alignment: .leading, spacing: Metrics.gap) {
                HStack(alignment: .bottom, spacing: stats.period == .week ? 10 : 3) {
                    ForEach(stats.days) { day in
                        VStack(spacing: 6) {
                            UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
                                .fill(day.minutes > 0 ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.15)))
                                .frame(height: day.minutes > 0 ? max(4, Self.height * CGFloat(day.minutes) / CGFloat(longest)) : 2)
                                .frame(height: Self.height, alignment: .bottom)
                            if stats.period == .week {
                                Text(localization.day(day.date, .init().weekday(.abbreviated)))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(localization.day(day.date))
                        .accessibilityValue(localization.listeningTime(day.minutes))
                    }
                }
                if stats.period == .month, let first = stats.days.first, let last = stats.days.last {
                    HStack {
                        Text(localization.day(first.date))
                        Spacer(minLength: Metrics.gap)
                        Text(localization.day(last.date))
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                }
                if let best = stats.bestDay {
                    Text(String(
                        format: localization[.statsPeak],
                        localization.listeningTime(best.minutes),
                        localization.day(best.date)
                    ))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(Metrics.margin)
            .glassPanel()
        }
    }
}

extension LocalizationManager {
    /// "2 hr, 5 min".
    func listeningTime(_ minutes: Int) -> String {
        guard minutes > 0 else { return self[.statsUnderMinute] }
        return Duration.seconds(minutes * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(locale))
    }
}
