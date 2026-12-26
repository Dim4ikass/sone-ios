import SwiftUI

/// Color and symbol that tell the mix of a genre from the others.
private struct GenreMark {
    let color: Color
    let symbolName: String

    /// Nil for the mixes that belong to no genre.
    init?(_ kind: MixKind) {
        switch kind {
        case .daily, .weekly, .releases: return nil
        case .hipHop: (color, symbolName) = (RGB(0xA8471A).color, "music.mic")
        case .electronic: (color, symbolName) = (RGB(0x5637B8).color, "waveform")
        case .pop: (color, symbolName) = (RGB(0xB3265F).color, "star.fill")
        case .rock: (color, symbolName) = (RGB(0x8C1F1F).color, "guitars.fill")
        case .chill: (color, symbolName) = (RGB(0x17697C).color, "moon.stars.fill")
        case .energy: (color, symbolName) = (RGB(0x8A6100).color, "bolt.fill")
        }
    }
}

/// A mix on the start page. The mix of a genre shows four of its covers, tinted in the color of the genre.
struct MixCard: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.appDesign) private var design

    let mix: Mix

    private static let width: CGFloat = 156

    var body: some View {
        let title = localization[mix.kind.titleKey]
        let count = String(format: localization[.trackCount], mix.tracks.count)
        if let mark = GenreMark(mix.kind) {
            VStack(alignment: .leading, spacing: 2) {
                cover(mark).padding(.bottom, 6)
                Text(title).font(.subheadline.weight(.medium))
                Text(count).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(width: Self.width)
            .paperCard()
            .contentShape(Rectangle())
        } else if design == .scrapbook {
            CoverCard(art: CoverArt(collageOf: mix.tracks), title: title, subtitle: count, width: Self.width)
        } else {
            CoverCard(track: mix.tracks.first, title: title, subtitle: count, width: Self.width)
        }
    }

    private func cover(_ mark: GenreMark) -> some View {
        // Small pictures are enough for a quarter of the card.
        let radius = design == .scrapbook ? Paper.pictureRadius : Metrics.coverRadius
        return ArtCover(art: CoverArt(collageOf: mix.tracks), cornerRadius: radius, size: .row)
            .overlay(alignment: .bottomLeading) {
                ZStack(alignment: .bottomLeading) {
                    LinearGradient(
                        stops: [
                            Gradient.Stop(color: mark.color.opacity(0.12), location: 0),
                            Gradient.Stop(color: mark.color.opacity(0.35), location: 0.45),
                            Gradient.Stop(color: mark.color.opacity(0.92), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    Image(systemName: mark.symbolName)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(12)
                }
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .accessibilityHidden(true)
            }
    }
}
