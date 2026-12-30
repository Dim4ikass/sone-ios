import SwiftUI
import Combine

/// One subscription per process. Only failed, visible artwork listens for a new route.
@MainActor
private final class CoverConnectivity: ObservableObject {
    static let shared = CoverConnectivity()
    @Published private(set) var generation = 0

    private init() {
        NetworkStatus.shared.onChange { [weak self] in
            if NetworkStatus.shared.isOnline { self?.generation += 1 }
        }
    }
}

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

    var edgeFocus: ArtworkFocus? = nil
    /// During an interactive transition, reuse decoded artwork until the player settles.
    var deferLoading = false

    @State private var held = HeldImage()
    @State private var arrivals = 0
    @State private var failedKey: String?
    @State private var retry = 0
    @Environment(\.scenePhase) private var phase

    private struct Request: Equatable {
        let key: String?
        let address: String?
        let size: CoverImageCache.Size
        let retry: Int
    }

    /// Somebody who races through a long list or the queue does not ask the network for every cover on the way.
    private static let pause = Duration.milliseconds(80)
    /// Waits before every attempt, in seconds. Without a connection the first one fails at once.
    private static let waits = [0, 4, 20]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        // The holder tells nobody about its changes, this number does.
        let _ = arrivals
        let picture = picture
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let picture {
                    let artwork = Image(uiImage: picture).resizable().scaledToFill()
                    artwork.overlay {
                        if let edgeFocus {
                            // Reuse the same decoded UIImage. No second loader, backdrop tint or snapshot.
                            artwork.blur(radius: 21, opaque: true)
                                .mask { edgeFocus.ramp }
                                .allowsHitTesting(false)
                        }
                    }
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
            .overlay {
                if failedKey != nil, failedKey == track?.coverKey, track?.coverURL != nil, !deferLoading {
                    CoverReconnect { retry += 1 }
                }
            }
            .onChange(of: phase) { _, value in
                if value == .active, failedKey != nil, failedKey == track?.coverKey { retry += 1 }
            }
            .task(id: deferLoading ? nil : Request(key: track?.coverKey, address: track?.coverURL, size: size, retry: retry)) {
                if !deferLoading { await load() }
            }
            .onDisappear { held.release() }
    }

    /// Nil while the cover is on its way. Asks only the memory: reading and decoding is left to `load`.
    private var picture: UIImage? {
        guard let track, let key = track.coverKey else { return PlaceholderArtwork.image(for: track) }
        if let cached = track.cachedArtwork(size) {
            // A sharp one is not given up for a small one.
            if held.image(for: key) == nil || track.hasCachedArtwork(size) { held.hold(cached, for: key) }
        }
        return held.image(for: key) ?? (key == failedKey ? PlaceholderArtwork.image(for: track) : nil)
    }

    private func load() async {
        guard let track, let key = track.coverKey else { return }
        for wait in Self.waits {
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled else { return }
            // A sibling may have finished the same album between body and this task.
            // A memory hit must still replace an already rendered skeleton.
            let image: UIImage?
            if track.hasCachedArtwork(size), let cached = track.cachedArtwork(size) {
                image = cached
            } else if wait == 0, size != .row, track.coverName == nil, let address = track.coverURL,
                      held.image(for: key) == nil {
                async let sharp = track.loadArtwork(size)
                if let preview = await CoverImageCache.preview(address, for: size), !Task.isCancelled,
                   held.image(for: key) == nil {
                    held.hold(preview, for: key)
                    arrivals += 1
                }
                image = await sharp
            } else {
                image = await track.loadArtwork(size, pause: size == .row && !showsProgress ? Self.pause : .zero)
            }
            guard !Task.isCancelled else { return }
            if let image {
                if failedKey == key { failedKey = nil }
                if held.image(for: key) !== image {
                    held.hold(image, for: key)
                    arrivals += 1
                }
                return
            }
            failedKey = key
            // Without an address there is nothing to try again.
            guard let address = track.coverURL else { return }
            onFailure?(address)
            guard RemoteCovers.isAllowed(address) else { return }
        }
    }
}

private struct CoverReconnect: View {
    @ObservedObject private var network = CoverConnectivity.shared
    let restored: () -> Void
    var body: some View {
        Color.clear.allowsHitTesting(false)
            .onChange(of: network.generation) { _, _ in restored() }
    }
}

/// Takes the place of a cover that is on its way: a soft light wanders over it.
struct CoverSkeleton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .overlay {
                if !reduceMotion, scenePhase != .background {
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

/// Coordinates are relative to the cropped portrait, converted back into its square source.
/// Apply the mask after the filter so the center stays crisp and the edges sample real pixels.
struct ArtworkFocus {
    let side: CGFloat
    let height: CGFloat
    let header: CGFloat
    let caption: CGFloat

    var ramp: LinearGradient {
        let inset = (side - height) / 2
        let top = min(header, height * 0.30)
        let bottom = max(height * 0.65, caption)
        let width = min(112, (bottom - top) * 0.46)
        func pos(_ y: CGFloat) -> CGFloat { (inset + y) / max(1, side) }
        return LinearGradient(stops: [
            .init(color: .white, location: pos(top)),
            .init(color: .white.opacity(0.9), location: pos(top + width * 0.2)),
            .init(color: .white.opacity(0.5), location: pos(top + width * 0.5)),
            .init(color: .white.opacity(0.1), location: pos(top + width * 0.8)),
            .init(color: .clear, location: pos(top + width)),
            .init(color: .clear, location: pos(bottom - width)),
            .init(color: .white.opacity(0.1), location: pos(bottom - width * 0.8)),
            .init(color: .white.opacity(0.5), location: pos(bottom - width * 0.5)),
            .init(color: .white.opacity(0.9), location: pos(bottom - width * 0.2)),
            .init(color: .white, location: pos(bottom))
        ], startPoint: .top, endPoint: .bottom)
    }
}
