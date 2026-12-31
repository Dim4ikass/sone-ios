import SwiftUI

extension MixKind {
    @MainActor func displayName(_ localization: LocalizationManager, in mixes: [Mix]) -> String {
        if let number = number(in: mixes) {
            return String(format: localization[.numberedMix], number)
        }
        return localization[titleKey]
    }

    var titleKey: L10nKey {
        switch self {
        case .flow: return .myFlow
        case .forYou: return .studioForYou
        case .forgotten: return .mixForgotten
        case .daily: return .mixDaily
        case .weekly: return .mixWeekly
        case .releases: return .mixReleases
        case .hipHop: return .mixHipHop
        case .electronic: return .mixElectronic
        case .pop: return .mixPop
        case .rock: return .mixRock
        case .chill: return .mixChill
        case .energy: return .mixEnergy
        }
    }
}

/// Same explanation on the classic and Studio detail pages.
struct MixExplanation: View {
    @EnvironmentObject private var localization: LocalizationManager
    @State private var expanded = false
    let mix: Mix

    var reason: String { mix.explanation(localization) }
}

extension Mix {
    @MainActor func explanation(_ localization: LocalizationManager) -> String {
        switch kind {
        case .flow: return localization[.mixWhyFlow]
        case .daily: return localization[.mixWhyDaily]
        case .weekly: return localization[.mixWhyDiscover]
        case .forYou:
            guard let title = inspiration else { return localization[.mixHint] }
            return String(format: localization[.mixWhyFavorites], title)
        case .forgotten: return localization[.mixWhyForgotten]
        case .releases: return localization[.mixWhyReleases]
        default: return localization[.mixWhyGenres]
        }
    }
}

extension MixExplanation {
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Button { expanded.toggle() } label: {
                Label(localization[.mixWhy], systemImage: expanded ? "chevron.up" : "info.circle")
                    .frame(minHeight: 44)
            }
            .buttonStyle(.pressable)
            if expanded { Text(reason).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
        .font(.footnote)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The tracks of one mix. "−" removes a track and keeps it out of later mixes.
struct MixScreen: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore

    let kind: MixKind

    private func credits(_ tracks: [Track]) -> String {
        var names: [String] = []
        for track in tracks {
            guard let name = track.artist.flatMap(Credits.primary), !names.contains(name) else { continue }
            names.append(name)
            if names.count == 3 { break }
        }
        return names.joined(separator: ", ")
    }

    private func summary(_ tracks: [Track]) -> String {
        let count = String(format: localization[.trackCount], tracks.count)
        guard tracks.allSatisfy({ $0.duration > 0 }) else { return count }
        return count + " · " + tracks.reduce(0.0) { $0 + $1.duration }.playbackText
    }

    var body: some View {
        let mix = recommendations.mixes.first { $0.kind == kind }
        let tracks = mix?.tracks ?? []
        ScreenScaffold(title: kind.displayName(localization, in: recommendations.mixes)) {
            if !tracks.isEmpty {
                HStack(spacing: Metrics.margin) {
                    MixPrint(kind: kind, number: kind.number(in: recommendations.mixes))
                        .frame(width: 106, height: 106)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(kind.displayName(localization, in: recommendations.mixes))
                            .font(.title3.weight(.bold)).lineLimit(2)
                        Text(credits(tracks))
                            .font(.subheadline).lineLimit(2)
                        Text(summary(tracks))
                            .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                if let mix { MixExplanation(mix: mix) }
                ListPlaybackActions(isMix: true) { tracks }
                LazyVStack(spacing: 0) {
                    ForEach(tracks) { track in
                        HStack(spacing: 0) {
                            TrackRow(track: track, queue: tracks, isMix: true)
                            DislikeButton(track: track)
                        }
                    }
                }
                .listCard()
            } else {
                EmptyStateView(
                    symbolName: "square.stack",
                    title: localization[.emptyList],
                    text: localization[.mixHint]
                )
            }

            NavigationLink(value: AppRoute.dislikes) {
                HStack(spacing: Metrics.gap) {
                    Label(localization[.dislikes], systemImage: "minus.circle")
                    Spacer(minLength: 0)
                    Text(String(recommendations.dislikes.count)).monospacedDigit().foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .padding(Metrics.margin)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .glassPanel()
        }
    }
}
