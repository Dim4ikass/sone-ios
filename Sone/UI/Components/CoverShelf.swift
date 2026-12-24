import SwiftUI

/// Horizontal row of covers with two lines of text.
struct CoverShelf<Item: Identifiable, Card: View>: View {
    let items: [Item]
    @ViewBuilder let card: (Item) -> Card

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: Metrics.gap) {
                ForEach(items) { item in card(item) }
            }
        }
        .scrollClipDisabled()
    }
}

struct CoverCard: View {
    let track: Track
    let title: String
    let subtitle: String
    var isRound = false
    /// Dot for something that was not opened yet.
    var isNew = false

    var body: some View {
        VStack(alignment: isRound ? .center : .leading, spacing: 2) {
            CoverView(track: track, cornerRadius: isRound ? 70 : Metrics.coverRadius)
                .padding(.bottom, 6)
            HStack(spacing: 5) {
                if isNew { Circle().fill(.tint).frame(width: 7, height: 7) }
                Text(title).font(.subheadline.weight(.medium))
            }
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .frame(width: 140)
    }
}

extension Track {
    /// Only a picture for `CoverView`: a release or an artist.
    static func picture(_ address: String?, seed: String) -> Track {
        Track(id: seed, source: .online(OnlineReference(site: .deezer, id: "")), title: "", artist: nil, duration: 0,
              coverName: nil, coverURL: address)
    }
}
