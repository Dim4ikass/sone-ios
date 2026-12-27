import SwiftUI

/// Horizontal row of covers with two lines of text.
struct CoverShelf<Item: Identifiable, Card: View>: View {
    @Environment(\.isInCard) private var isInCard

    let items: [Item]
    private let card: (Item) -> Card

    init(items: [Item], @ViewBuilder card: @escaping (Item) -> Card) {
        self.items = items
        self.card = card
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: Metrics.gap) {
                PaperForEach(items) { item in card(item) }
            }
        }
        .scrollClipDisabled()
        // On a card the covers fade out at its edge instead of the edge of the display.
        .fadesAtSides(margin: isInCard ? Metrics.cardPadding : Metrics.margin)
    }
}

struct CoverCard: View {
    @Environment(\.appDesign) private var design

    let art: CoverArt
    let title: String
    let subtitle: String
    let isRound: Bool
    /// Dot for something that was not opened yet.
    let isNew: Bool
    /// Width of the picture. Nil in a grid, where the column decides.
    let width: CGFloat?

    init(
        art: CoverArt, title: String, subtitle: String, isRound: Bool = false, isNew: Bool = false, width: CGFloat? = 140
    ) {
        self.art = art
        self.title = title
        self.subtitle = subtitle
        self.isRound = isRound
        self.isNew = isNew
        self.width = width
    }

    var body: some View {
        let radius = design == .scrapbook ? Paper.pictureRadius : Metrics.coverRadius
        VStack(alignment: isRound ? .center : .leading, spacing: 2) {
            ArtCover(art: art, cornerRadius: isRound ? 400 : radius, size: .card)
                .overlay {
                    if design == .blockworld && !isRound {
                        Rectangle().strokeBorder(.black.opacity(0.85), lineWidth: 3)
                    }
                }
                .padding(.bottom, 6)
            HStack(spacing: 5) {
                if isNew { Circle().fill(.tint).frame(width: 7, height: 7) }
                Text(title).font(.subheadline.weight(.medium))
                    .shadow(color: .black.opacity(design == .blockworld ? 1 : 0), radius: 1, y: 1)
            }
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(design == .blockworld ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .shadow(color: .black.opacity(design == .blockworld ? 1 : 0), radius: 1, y: 1)
            }
        }
        .lineLimit(1)
        .frame(width: width)
        .paperCard()
        .contentShape(Rectangle())
    }
}

extension CoverCard {
    init(
        track: Track?, title: String, subtitle: String, isRound: Bool = false, isNew: Bool = false, width: CGFloat? = 140
    ) {
        self.init(art: CoverArt(track), title: title, subtitle: subtitle, isRound: isRound, isNew: isNew, width: width)
    }
}

/// Two equal columns.
enum CardGrid {
    static let columns = [GridItem(.flexible(), spacing: Metrics.gap), GridItem(.flexible(), spacing: Metrics.gap)]
}

/// Low, wide card with the cover at its edge, for a grid of two columns.
struct CompactCard<Picture: View>: View {
    @Environment(\.appDesign) private var design

    private let title: String
    /// Glass is for a handful of cards. In a long grid it would cost too much while scrolling.
    private let isGlass: Bool
    /// It is playing now.
    private let isCurrent: Bool
    private let picture: Picture

    init(title: String, isGlass: Bool = true, isCurrent: Bool = false, @ViewBuilder picture: () -> Picture) {
        self.title = title
        self.isGlass = isGlass
        self.isCurrent = isCurrent
        self.picture = picture()
    }

    private static var height: CGFloat { 58 }
    private static var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: min(12, Metrics.cardRadius), style: .continuous)
    }

    var body: some View {
        if design == .scrapbook {
            // The paper is the surface here.
            card.paperCard().contentShape(Rectangle())
        } else if design == .blockworld {
            card.background { BlockPanel() }
        } else if isGlass {
            card.glassSurface(in: Self.shape)
        } else {
            card.insetSurface(in: Self.shape)
        }
    }

    private var card: some View {
        let inset = design == .silk || design == .milk || design == .aero || design == .neon
        let edge: CGFloat = design == .blockworld ? 42 : (design == .scrapbook ? 46 : (inset ? 46 : Self.height))
        let radius: CGFloat = design == .scrapbook ? Paper.pictureRadius : (inset ? min(9, Metrics.coverRadius) : 0)
        return HStack(spacing: design == .blockworld ? 7 : 10) {
            picture.frame(width: edge, height: edge)
                .clipShape(RoundedRectangle(cornerRadius: radius))
                .overlay {
                    if design == .blockworld { Rectangle().strokeBorder(.black.opacity(0.8), lineWidth: 2) }
                }
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
        }
        .frame(height: design == .blockworld ? 56 : (design == .scrapbook ? 46 : Self.height))
        .padding(.leading, design == .blockworld ? 7 : (inset ? 6 : 0))
        .padding(.trailing, 6)
        .clipShape(RoundedRectangle(
            cornerRadius: design == .scrapbook ? Paper.pictureRadius : min(12, Metrics.cardRadius), style: .continuous
        ))
        .contentShape(Self.shape)
    }
}

extension CompactCard where Picture == ArtCover {
    init(art: CoverArt, title: String, isGlass: Bool = true) {
        self.init(title: title, isGlass: isGlass) { ArtCover(art: art, cornerRadius: 0, size: .row) }
    }
}

extension Track {
    /// Only a picture for `CoverView`: a release or an artist.
    static func picture(_ address: String?, seed: String) -> Track {
        Track(id: seed, source: .online(OnlineReference(site: .deezer, id: "")), title: "", artist: nil, duration: 0,
              coverName: nil, coverURL: address)
    }
}
