import SwiftUI

extension StatsPeriod {
    var studioLabel: L10nKey {
        switch self {
        case .week: return .studioWeek
        case .month: return .studioMonth
        case .all: return .statsAll
        case .previousMonth, .lastYear: return titleKey
        }
    }
}

struct StudioStats: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var service: ListeningStatsService
    private struct ShareDraft: Identifiable {
        let text: String
        let id = UUID()
    }
    @State private var share: ShareDraft?

    var body: some View {
        StudioProfilePage(title: .stats) {
            if let stats = service.stats, !stats.isEmpty && stats.period == service.period && service.problem == nil {
                StudioButton(symbol: "square.and.arrow.up", title: .share) {
                    share = ShareDraft(text: shareText(stats))
                }
                .background(Studio.surface, in: Circle())
            }
        } content: {
            VStack(alignment: .leading, spacing: 16) {
                periods
                if let problem = service.problem {
                    Text(localization[problem]).font(.subheadline)
                    Button(localization[.tryAgain]) { Task { await service.load() } }.frame(minHeight: 44)
                } else if let stats = service.stats, stats.period == service.period {
                    if stats.isEmpty {
                        Text(localization[.statsEmpty]).font(.title2.weight(.bold))
                        Text(localization[.statsEmptyHint]).foregroundStyle(Studio.secondary)
                    } else {
                        StudioSummary(stats: stats)
                    }
                } else {
                    Text(localization[.loading]).font(.footnote).foregroundStyle(Studio.secondary)
                }
                Text(localization[.statsLocal]).font(.footnote).foregroundStyle(Studio.secondary)
            }
            .padding(.horizontal, 16)
        }
        .historyTask(id: 0) { await service.load() }
        .sheet(item: $share) { draft in
            Group {
                StudioScroll {
                    StudioButton(symbol: "chevron.down", title: .done) { share = nil }.padding(.top, 16)
                } content: {
                    VStack(spacing: 24) {
                        Text(draft.text).font(.headline).multilineTextAlignment(.center)
                        ShareLink(item: draft.text) {
                            Label(localization[.share], systemImage: "square.and.arrow.up")
                                .font(.headline).padding(.horizontal, 24).frame(minHeight: 48)
                                .foregroundStyle(Color.black).background(Studio.green, in: Capsule())
                        }
                    }
                    .padding(22)
                }
                .studioPanel()
            }
        }
    }

    private var periods: some View {
        Menu {
            ForEach(StatsPeriod.allCases) { period in
                Button {
                    if service.period != period { Task { await service.choose(period) } }
                } label: {
                    Label(localization[period.studioLabel], systemImage: service.period == period ? "checkmark" : "calendar")
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(localization[service.period.studioLabel]).font(.title3.weight(.bold))
                Image(systemName: "chevron.down.circle").font(.footnote).foregroundStyle(Studio.secondary)
            }
            .foregroundStyle(Color.white).frame(minHeight: 44)
        }
        .accessibilityLabel(localization[.statsPeriod])
        .accessibilityValue(localization[service.period.studioLabel])
    }

    private func shareText(_ value: ListeningStats) -> String {
        var lines = ["Sone · " + localization[value.period.studioLabel],
                     localization[.studioMinutes] + " · " + String(value.totalMinutes)]
        if let artist = value.topArtists.first { lines.append(localization[.studioTopArtist] + " · " + artist.name) }
        if let track = value.topTracks.first { lines.append(localization[.studioTopTrack] + " · " + track.title) }
        return lines.joined(separator: "\n")
    }
}

private struct StudioSummary: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.engine) private var engine
    let stats: ListeningStats

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 8) {
                VStack(spacing: 8) {
                    tile(.studioMinutes) {
                        Text(String(stats.totalMinutes)).font(.system(size: 44, weight: .heavy))
                            .lineLimit(1).minimumScaleFactor(0.55)
                        if let trend { Text(trend).font(.caption) }
                    }
                    if let artist = stats.topArtists.first {
                        tile(.statsTopArtists) {
                            collage(stats.topArtists.prefix(3).map { $0.track ?? .picture(nil, seed: $0.name) }, round: true)
                            Text(artist.name).font(.footnote.weight(.bold))
                        }
                    }
                    if let track = stats.topTracks.first {
                        tile(.studioTopTrack) {
                            Text(track.title).font(.body.weight(.bold))
                            photo(track.playable ?? .picture(nil, seed: track.title))
                        }
                    }
                    metric(.statsAverage, localization.listeningTime(stats.averageMinutes))
                    metric(.statsStreak, days(stats.streak.current))
                }
                .frame(maxWidth: .infinity)
                VStack(spacing: 8) {
                    if let track = stats.topTracks.first {
                        tile(.statsTopTracks) {
                            collage(stats.topTracks.prefix(3).map { $0.playable ?? .picture(nil, seed: $0.title) }, round: false)
                            Text(track.title).font(.footnote.weight(.bold))
                        }
                    }
                    if let artist = stats.topArtists.first {
                        tile(.studioTopArtist) {
                            Text(artist.name).font(.body.weight(.bold))
                            photo(artist.track ?? .picture(nil, seed: artist.name)).clipShape(Circle())
                        }
                    }
                    metric(.statsPlays, String(stats.playCount))
                    metric(.statsStreakBest, days(stats.streak.longest))
                }
                .frame(maxWidth: .infinity)
            }
            rankings
            ActivityChart(stats: stats)
            HoursChart(stats: stats)
        }
    }

    private var trend: String? {
        guard let change = stats.change else { return nil }
        if change == 0 { return localization[.statsSame] }
        return String(format: localization[change > 0 ? .statsMore : .statsLess], localization.listeningTime(abs(change)))
    }

    private func days(_ value: Int) -> String {
        Duration.seconds(value * 86400).formatted(.units(allowed: [.days], width: .wide).locale(localization.locale))
    }

    private func metric(_ key: L10nKey, _ value: String) -> some View {
        tile(key) { Text(value).font(.title3.weight(.bold)) }
    }

    private func tile<Content: View>(_ key: L10nKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(localization[key]).font(.caption.weight(.medium)).foregroundStyle(Studio.secondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Studio.panel, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }

    private func photo(_ track: Track) -> some View {
        StudioCover(track: track, size: .card).aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }

    private func collage(_ tracks: [Track], round: Bool) -> some View {
        Color.clear.aspectRatio(1.3, contentMode: .fit).overlay {
            GeometryReader { proxy in
                let size = proxy.size.height * 0.80
                ZStack {
                    ForEach(tracks.indices.reversed(), id: \.self) { i in
                        let step = i == 0 ? 0.0 : (i == 1 ? -1.0 : 1.0)
                        photo(tracks[i]).frame(width: size, height: size)
                            .clipShape(RoundedRectangle(cornerRadius: round ? size / 2 : 4))
                            .rotationEffect(.degrees(round ? 0 : step * 12))
                            .offset(x: CGFloat(step) * proxy.size.width * 0.17, y: i == 0 ? 5 : -5)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
    }

    @ViewBuilder private var rankings: some View {
        let queue = stats.topTracks.compactMap(\.playable)
        if !stats.topTracks.isEmpty {
            Text(localization[.statsTopTracks]).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(stats.topTracks) { item in
                Button {
                    if let track = item.playable { engine?.play(track, in: queue) }
                } label: {
                    ranking(item.playable, item.title, item.artist, String(item.plays), round: false)
                }
                .buttonStyle(.pressable).disabled(item.playable == nil)
            }
        }
        if !stats.topArtists.isEmpty {
            Text(localization[.statsTopArtists]).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(stats.topArtists) { item in
                NavigationLink(value: AppRoute.artist(ArtistLink(name: item.name))) {
                    ranking(item.track, item.name, "", localization.listeningTime(item.minutes), round: true)
                }
                .buttonStyle(.pressable)
            }
        }
    }

    private func ranking(_ track: Track?, _ title: String, _ detail: String, _ count: String, round: Bool) -> some View {
        HStack(spacing: 12) {
            StudioCover(track: track ?? .picture(nil, seed: title))
                .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: round ? 24 : 4))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(Studio.secondary) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Text(count).font(.footnote).foregroundStyle(Studio.secondary)
        }
        .padding(8).background(Studio.panel, in: RoundedRectangle(cornerRadius: 8)).contentShape(Rectangle())
    }
}
