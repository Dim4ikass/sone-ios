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
        if design == .blockworld {
            blockCard(title: title, count: count)
        } else if design == .silk || design == .aero || design == .neon || design == .milk {
            studioCard(title: title, count: count)
        } else if let mark = GenreMark(mix.kind) {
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

    private func studioCard(title: String, count: String) -> some View {
        let isAero = design == .aero
        let isNeon = design == .neon
        let frame = RoundedRectangle(cornerRadius: Metrics.coverRadius, style: .continuous)
        let symbol = GenreMark(mix.kind)?.symbolName ?? (mix.kind == .daily ? "sun.max.fill" : "calendar")
        return VStack(alignment: .leading, spacing: 3) {
            ZStack(alignment: .bottomLeading) {
                if isNeon {
                    neonArt
                } else {
                    ArtCover(art: CoverArt(mix.tracks.first), cornerRadius: 0, size: .card)
                    LinearGradient(colors: [.white.opacity(isAero ? 0.32 : 0.06), .clear, .black.opacity(0.6)],
                                   startPoint: .top, endPoint: .bottom)
                }
                Image(systemName: symbol)
                    .font(.title2.weight(.bold)).foregroundStyle(.white).padding(13)
            }
            .frame(width: 138, height: isNeon ? 156 : 138)
            .clipShape(frame)
            .overlay { frame.strokeBorder(Color.white.opacity(isAero ? 0.84 : 0.38), lineWidth: isAero ? 3 : 1) }
            .accessibilityHidden(true)
            .padding(.bottom, 4)
            Text(title).font(.subheadline.weight(.semibold))
            Text(count).font(.caption).monospacedDigit().foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .frame(width: 138, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var neonArt: some View {
        let index = MixKind.genres.firstIndex(of: mix.kind)
        let hue = GenreMark(mix.kind)?.color ?? RGB(mix.kind == .daily ? 0xA60C55 : 0x097777).color
        return ZStack {
            LinearGradient(colors: [Color.black, hue, hue.opacity(0.65)], startPoint: .top, endPoint: .bottom)
            FlowRibbon().stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 1))
            if let index {
                LEDClock(text: String(format: "%02d", index + 1))
                    .foregroundStyle(.white)
                    .scaleEffect(2.4)
            }
        }
    }

    private var blockArtwork: String? {
        switch mix.kind {
        case .daily: return "blockCottage"
        case .weekly: return "blockBlossom"
        case .releases: return "blockIsland"
        default: return nil
        }
    }

    private func blockCard(title: String, count: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            ZStack(alignment: .bottomLeading) {
                if let blockArtwork {
                    Image(blockArtwork).resizable().scaledToFill()
                } else {
                    ArtCover(art: CoverArt(collageOf: mix.tracks), cornerRadius: 0, size: .row)
                }
                LinearGradient(colors: [.clear, .black.opacity(0.82)], startPoint: .center, endPoint: .bottom)
                BlockTitle(text: title, size: title.count > 10 ? 10 : 13).padding(10)
            }
            .frame(width: 138, height: 138)
            .clipped()
            .overlay { Rectangle().strokeBorder(.black.opacity(0.85), lineWidth: 3) }
            .accessibilityHidden(true)
            .padding(.bottom, 4)
            Text(title).font(.footnote.weight(.bold)).lineLimit(2)
                .shadow(color: .black, radius: 1, y: 1)
            Text(count).font(.caption).monospacedDigit()
                .shadow(color: .black, radius: 1, y: 1)
        }
        .multilineTextAlignment(.leading)
        .frame(width: 138, alignment: .leading)
        .contentShape(Rectangle())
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
