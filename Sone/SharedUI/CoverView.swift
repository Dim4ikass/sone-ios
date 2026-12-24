import SwiftUI

/// Square cover. A cover from the internet fades in, a track without artwork shows the drawn one.
struct CoverView: View {
    let track: Track?
    var cornerRadius: CGFloat = Metrics.coverRadius
    /// Rows of a list get by with a small picture.
    var size = CoverImageCache.Size.full
    /// For large covers. In lists many spinners would only flicker.
    var showsProgress = false

    @State private var loaded: (address: String, image: UIImage)?
    @State private var failedAddress: String?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let picture = picture
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let picture {
                    Image(uiImage: picture)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                } else {
                    ZStack {
                        Rectangle().fill(Color.primary.opacity(0.08))
                        if showsProgress { ProgressView() }
                    }
                    .transition(.opacity)
                }
            }
            .animation(Motion.reveal, value: picture == nil)
            .clipShape(shape)
            .overlay {
                if cornerRadius > 0 { shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5) }
            }
            .accessibilityHidden(true)
            .task(id: track?.coverURL) {
                guard let track, track.artwork(size) == nil, let address = track.coverURL else { return }
                let image = await RemoteCovers.load(address, size)
                guard !Task.isCancelled else { return }
                if let image {
                    loaded = (address, image)
                } else {
                    failedAddress = address
                }
            }
    }

    /// Nil while the cover is on its way.
    private var picture: UIImage? {
        if let loaded, loaded.address == track?.coverURL { return loaded.image }
        if let artwork = track?.artwork(size) { return artwork }
        if let address = track?.coverURL {
            // The other size is better than nothing until this one arrives.
            if let other = RemoteCovers.stored(address, size == .row ? .full : .row) { return other }
            if address != failedAddress { return nil }
        }
        return PlaceholderArtwork.image(for: track)
    }
}
