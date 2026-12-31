import SwiftUI

/// Start the first screenful before the lazy vertical stack creates the discovery row.
struct HomeArt: ViewModifier {
    @EnvironmentObject private var recommendations: RecommendationStore
    @Environment(\.isActiveTab) private var active
    @Environment(\.scenePhase) private var phase
    let enabled: Bool

    func body(content: Content) -> some View {
        let tracks = enabled && active && phase == .active ? recommendations.mixes.first { $0.kind == .releases }?.tracks : nil
        let first = Array((tracks ?? []).prefix(4))
        return content.task(id: first, priority: .utility) {
            var seen = Set<String>()
            let missing = first.filter { track in
                guard let key = track.coverKey, !track.hasCachedArtwork(.card) else { return false }
                return seen.insert(key).inserted
            }
            _ = try? await missing.concurrentMap(limit: 2) { track in
                if NetworkStatus.shared.isUnmeteredWiFi { return await track.loadArtwork(.card) != nil }
                return await track.localArtwork(.card) != nil
            }
        }
    }
}

/// The Flow control and ordinary mixes share the same baseline, crop and caption.
struct MixCard: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var localization: LocalizationManager
    let mix: Mix?
    let number: Int?
    var playing = false
    var flowTracks: [Track] = []

    private var title: String {
        if let number { return String(format: localization[.numberedMix], number) }
        return localization[mix?.kind.titleKey ?? .myFlow]
    }

    private var subtitle: String {
        var names: [String] = []
        for track in mix?.tracks ?? flowTracks {
            guard let name = track.artist.flatMap(Credits.primary), !names.contains(name) else { continue }
            names.append(name)
            if names.count == 3 { break }
        }
        return names.joined(separator: ", ")
    }

    var body: some View {
        let aero = design.available == .aero
        VStack(alignment: .leading, spacing: 3) {
            MixPrint(kind: mix?.kind, number: number, playing: playing)
                .frame(width: 142, height: 142)
                .accessibilityHidden(true)
                .padding(.bottom, 4)
            Text(subtitle)
                .font(.caption)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
                .foregroundStyle(aero ? RGB(0x294562).color : Color.primary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 142, alignment: .topLeading)
        .foregroundStyle(aero ? RGB(0x0C2542).color : Color.primary)
        .padding(aero ? 7 : 0)
        .padding(.top, aero ? 6 : 0)
        .background { if aero { AeroMixFolder() } }
        .paperCard(aligned: true)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityValue(subtitle)
    }
}
