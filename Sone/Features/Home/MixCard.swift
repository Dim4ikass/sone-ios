import SwiftUI

extension Mix {
    /// Prefers a catalog song: only those get an artist photo without sending tags of local files.
    var coverTrack: Track? { tracks.first { $0.site == .deezer } ?? tracks.first }
}

/// The Flow control and ordinary mixes share the same baseline, crop and caption.
struct MixCard: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var localization: LocalizationManager
    let mix: Mix?
    let number: Int?
    var playing = false

    private var title: String {
        if let number { return String(format: localization[.numberedMix], number) }
        return localization[mix?.kind.titleKey ?? .myFlow]
    }

    private var subtitle: String {
        guard let mix else { return localization[playing ? .pause : .play] }
        var names: [String] = []
        for track in mix.tracks {
            guard let name = track.artist.flatMap(Credits.primary), !names.contains(name) else { continue }
            names.append(name)
            if names.count == 3 { break }
        }
        return names.isEmpty ? String(format: localization[.trackCount], mix.tracks.count) : names.joined(separator: ", ")
    }

    var body: some View {
        let aero = design.available == .aero
        VStack(alignment: .leading, spacing: 3) {
            MixPrint(kind: mix?.kind, number: number, track: mix?.coverTrack, playing: playing)
                .frame(width: 142, height: 142)
                .accessibilityHidden(true)
                .padding(.bottom, 4)
            Text(title).font(.subheadline.weight(.semibold))
            Text(subtitle).font(.caption).foregroundStyle(aero ? RGB(0x294562).color : Color.secondary)
        }
        .lineLimit(1)
        .frame(width: 142, alignment: .leading)
        .foregroundStyle(aero ? RGB(0x0C2542).color : Color.primary)
        .padding(aero ? 7 : 0)
        .padding(.top, aero ? 6 : 0)
        .background { if aero { AeroMixFolder() } }
        .paperCard()
        .contentShape(Rectangle())
    }
}
