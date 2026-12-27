import SwiftUI

extension MixKind {
    @MainActor func displayName(_ localization: LocalizationManager, in mixes: [Mix]) -> String {
        if self == .releases { return localization[.newFinds] }
        if let number = number(in: mixes) {
            return String(format: localization[.numberedMix], number)
        }
        return localization[titleKey]
    }

    var titleKey: L10nKey {
        switch self {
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

/// The tracks of one mix. "−" removes a track and keeps it out of later mixes.
struct MixScreen: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var recommendations: RecommendationStore

    let kind: MixKind

    var body: some View {
        let tracks = recommendations.mixes.first { $0.kind == kind }?.tracks ?? []
        ScreenScaffold(title: kind.displayName(localization, in: recommendations.mixes)) {
            if let first = tracks.first {
                AccentButton(title: localization[.play], symbolName: "play.fill") { audio?.play(first, in: tracks) }
                LazyVStack(spacing: 0) {
                    ForEach(tracks) { track in
                        HStack(spacing: 0) {
                            TrackRow(track: track, queue: tracks)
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
