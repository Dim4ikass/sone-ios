import SwiftUI

/// Square cover. Shows the drawn placeholder when the track has no artwork.
struct CoverView: View {
    let track: Track?
    var cornerRadius: CGFloat = Metrics.coverRadius

    @State private var loaded: (address: String, image: UIImage)?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5) }
            .accessibilityHidden(true)
            .task(id: track?.coverURL) {
                guard let track, track.artwork == nil, let address = track.coverURL,
                      let image = await RemoteCovers.load(address), !Task.isCancelled else { return }
                loaded = (address, image)
            }
    }

    private var image: UIImage {
        if let loaded, loaded.address == track?.coverURL { return loaded.image }
        return PlaceholderArtwork.image(for: track)
    }
}
