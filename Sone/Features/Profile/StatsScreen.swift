import SwiftUI

/// What was heard in the last week, in the last month and in all the time.
struct StatsScreen: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var service: ListeningStatsService

    var body: some View {
        ScreenScaffold(title: localization[.stats]) {
            Menu {
                ForEach(StatsPeriod.allCases) { choice in
                    Button { period.wrappedValue = choice } label: {
                        Label(localization[choice.titleKey], systemImage: service.period == choice ? "checkmark" : "calendar")
                    }
                }
            } label: {
                Label(localization[service.period.titleKey], systemImage: "calendar")
                    .font(.headline).frame(minHeight: 48)
            }
            .accessibilityLabel(localization[.statsPeriod])
            .accessibilityValue(localization[service.period.titleKey])

            if let problem = service.problem {
                EmptyStateView(
                    symbolName: "exclamationmark.triangle",
                    title: localization[problem],
                    text: localization[.statsLocal],
                    retry: { Task { await service.load() } }
                )
            } else if let stats = service.stats, stats.period == service.period {
                if stats.isEmpty {
                    EmptyStateView(
                        symbolName: "chart.bar",
                        title: localization[.statsEmpty],
                        text: localization[.statsEmptyHint]
                    )
                } else {
                    totals(stats)
                    ActivityChart(stats: stats)
                    topArtists(stats)
                    topTracks(stats)
                    HoursChart(stats: stats)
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
        .historyTask(id: 0) { await service.load() }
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
            HStack(alignment: .top, spacing: Metrics.gap) {
                tile(.statsStreak, value: days(stats.streak.current), note: nil)
                tile(.statsStreakBest, value: days(stats.streak.longest), note: nil)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "5 days" with the right plural.
    private func days(_ count: Int) -> String {
        Duration.seconds(count * 86400).formatted(.units(allowed: [.days], width: .wide).locale(localization.locale))
    }

    private func tile(_ title: L10nKey, value: String, note: String?, isLarge: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(localization[title])
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(isLarge ? .largeTitle.weight(.bold) : .title2.weight(.bold))
                .monospacedDigit()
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

    private func change(_ stats: ListeningStats) -> String? {
        guard let change = stats.change else { return nil }
        if change == 0 { return localization[.statsSame] }
        return String(
            format: localization[change > 0 ? .statsMore : .statsLess],
            localization.listeningTime(abs(change))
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
                        if let track = item.playable { audio?.play(track, in: queue) }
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
                            value: "\(localization.listeningTime(item.minutes)) · \(Int((stats.share(of: item) * 100).rounded())) %",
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
            CoverView(track: cover, cornerRadius: isRound ? 25 : 10, size: .row)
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

extension LocalizationManager {
    /// "2 hr, 5 min".
    func listeningTime(_ minutes: Int) -> String {
        guard minutes > 0 else { return self[.statsUnderMinute] }
        return Duration.seconds(minutes * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(locale))
    }
}
