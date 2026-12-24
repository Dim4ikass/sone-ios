import SwiftUI

/// Square cover. Shows the drawn placeholder when the track has no artwork.
struct CoverView: View {
    let track: Track?
    var cornerRadius: CGFloat = Metrics.coverRadius

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Image(uiImage: PlaceholderArtwork.image(for: track))
                    .resizable()
                    .scaledToFill()
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5) }
            .accessibilityHidden(true)
    }
}
