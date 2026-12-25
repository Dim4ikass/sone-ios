import SwiftUI

/// Square cover. A picture in memory is there with the first frame, one that arrives later fades in over `CoverSkeleton`. A track
/// without artwork shows the drawn one.
struct CoverView: View {
    let track: Track?
    var cornerRadius: CGFloat = Metrics.coverRadius
    /// Rows of a list get by with a small picture.
    var size = CoverImageCache.Size.full
    /// For large covers. In lists many spinners would only flicker.
    var showsProgress = false
    /// Gets the address of a cover that did not load.
    var onFailure: ((String) -> Void)? = nil

    @State private var loaded: (address: String, image: UIImage)?
    @State private var failedAddress: String?

    /// Waits before every attempt, in seconds. Without a connection the first one fails at once.
    private static let waits = [0, 4, 20]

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
                        CoverSkeleton()
                        if showsProgress { ProgressView() }
                    }
                    .transition(.opacity)
                }
            }
            .animation(Motion.cover, value: picture == nil)
            .clipShape(shape)
            .overlay {
                if cornerRadius > 0 { shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5) }
            }
            .accessibilityHidden(true)
            .task(id: track?.coverURL) { await load() }
    }

    /// Nil while the cover is on its way.
    private var picture: UIImage? {
        if let loaded, loaded.address == track?.coverURL { return loaded.image }
        // Mostly the picture is in memory. Then it is there with the first frame, and nothing blinks.
        if size == .row, let cached = track?.cachedArtwork(.row) { return cached }
        if let artwork = track?.artwork(size) { return artwork }
        if let address = track?.coverURL {
            // The small one is better than nothing until this one arrives.
            if size == .full, let small = RemoteCovers.stored(address, .row) { return small }
            if address != failedAddress { return nil }
        }
        return PlaceholderArtwork.image(for: track)
    }

    private func load() async {
        guard let track, track.artwork(size) == nil, let address = track.coverURL else { return }
        for wait in Self.waits {
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled else { return }
            let image = await RemoteCovers.load(address, size)
            guard !Task.isCancelled else { return }
            if let image {
                loaded = (address, image)
                return
            }
            failedAddress = address
            onFailure?(address)
            guard RemoteCovers.isAllowed(address) else { return }
        }
    }
}

/// Takes the place of a cover that is on its way: a soft light wanders over it.
struct CoverSkeleton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .overlay {
                if !reduceMotion {
                    GeometryReader { geometry in
                        let width = geometry.size.width
                        LinearGradient(
                            colors: [.clear, Color.primary.opacity(0.1), .clear], startPoint: .leading, endPoint: .trailing
                        )
                        .frame(width: width)
                        .phaseAnimator([-1.0, 1.0]) { content, place in
                            content.offset(x: width * place)
                        } animation: { place in
                            // Back to the start at once, where it cannot be seen.
                            place > 0 ? .easeInOut(duration: 1.2) : .easeInOut(duration: 0.01)
                        }
                    }
                }
            }
            .clipped()
    }
}
