import SwiftUI
import Combine

private struct CoverRefreshKey: EnvironmentKey {
    static let defaultValue = 0
}

/// Enlarge only the incoming pixels. The mask, vinyl rim and flight anchor stay fixed.
struct CoverEntrance: EnvironmentKey {
    static let defaultValue = CoverEntrance(entering: false, back: false)
    let entering: Bool
    let back: Bool

    var scale: CGFloat { entering ? 1.04 : 1 }
    var anchor: UnitPoint { back ? .trailing : .leading }
}

extension EnvironmentValues {
    var coverEntrance: CoverEntrance {
        get { self[CoverEntrance.self] }
        set { self[CoverEntrance.self] = newValue }
    }

    var coverRefresh: Int {
        get { self[CoverRefreshKey.self] }
        set { self[CoverRefreshKey.self] = newValue }
    }
}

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
    /// Prioritize artwork that is already in focus.
    var showsProgress = false
    var composition: CoverComposition? = nil
    /// Gets the address of a cover that did not load.
    var onFailure: ((String) -> Void)? = nil

    /// During an interactive transition, reuse decoded artwork until the player settles.
    var deferLoading = false
    var neonSize: CGSize?
    var portraitName: String?

    @State private var held = HeldImage()
    @State private var arrivals = 0
    @State private var failedKey: String?
    @State private var retry = 0
    @Environment(\.scenePhase) private var phase
    @Environment(\.coverRefresh) private var refresh
    @Environment(\.coverEntrance) private var entrance
    @Environment(\.libraryActions) private var library
    @Environment(\.playerArtworkSlots) private var playerSlots
    @Environment(\.miniArtworkSlots) private var miniSlots
    @Environment(\.engine) private var audio
    @Environment(\.tabPresence) private var tab

    private struct Request: Equatable {
        let trackID: String?
        let key: String?
        let address: String?
        let size: CoverImageCache.Size
        let retry: Int
        let refresh: Int
    }

    /// Somebody who races through a long list or the queue does not ask the network for every cover on the way.
    private static let pause = Duration.milliseconds(42)
    /// Waits before every attempt, in seconds. Without a connection the first one fails at once.
    private static let waits = [0, 4, 20]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        // The holder tells nobody about its changes, this number does.
        let _ = arrivals
        let current = playerSlots != nil && track?.id == audio?.currentTrack?.id &&
            track?.coverKey == audio?.currentTrack?.coverKey
        let miniature = miniSlots != nil && track?.id == audio?.currentTrack?.id
        let picture = picture ?? (current ? track.flatMap { playerSlots?.displayed(for: $0) } : nil)
        let active = !deferLoading && tab != .hidden && phase != .background
        Color.clear
            .aspectRatio(neonSize.map { $0.width / max(1, $0.height) } ?? 1, contentMode: .fit)
            .overlay {
                if let picture {
                    Image(uiImage: picture).resizable().scaledToFill()
                        .scaleEffect(entrance.scale, anchor: entrance.anchor)
                        .modifier(NeonCoverEdge(size: neonSize))
                        .transition(.opacity)
                } else if let portraitName {
                    ArtistMonogram(name: portraitName)
                } else {
                    CoverSkeleton().transition(.opacity)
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
            .onChange(of: miniature ? picture : nil, initial: true) { _, image in
                if miniature, let track { miniSlots?.rememberMini(image, for: track) }
            }
            .onChange(of: current ? picture : nil, initial: true) { _, image in
                if let image, let track { playerSlots?.accept(image, for: track) }
            }
            .onChange(of: phase) { _, value in
                if value == .active, failedKey != nil, failedKey == track?.coverKey { retry += 1 }
            }
            .task(id: active ? Request(trackID: track?.id, key: track?.coverKey, address: track?.coverURL,
                                       size: size, retry: retry, refresh: refresh) : nil) {
                if active { await load() }
            }
            .onDisappear { held.release() }
    }

    /// Nil while the cover is on its way. Asks only the memory: reading and decoding is left to `load`.
    private var picture: UIImage? {
        guard let track, let key = track.coverKey else {
            return portraitName == nil ? PlaceholderArtwork.image(for: track) : nil
        }
        if let cached = track.cachedArtwork(size) {
            // A sharp one is not given up for a small one.
            held.upgrade(cached, for: key)
        }
        let failed = key == failedKey && playerSlots == nil && miniSlots == nil && portraitName == nil
        return held.image(for: key) ?? (failed ? PlaceholderArtwork.image(for: track) : nil)
    }

    private func load() async {
        guard let track else { return }
        guard let key = track.coverKey else {
            guard track.site != nil else { return }
            do { try await Task.sleep(for: Self.pause) } catch { return }
            library?.prioritizeCover(track)
            return
        }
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
                let transient = size == .row && !showsProgress && composition == nil
                image = await track.loadArtwork(size, pause: transient ? Self.pause : .zero)
            }
            guard !Task.isCancelled else { return }
            if let image {
                if failedKey == key { failedKey = nil }
                if playerSlots != nil || miniSlots != nil {
                    audio?.acceptArtwork(image, for: track)
                }
                if held.upgrade(image, for: key) { arrivals += 1 }
                await composition?.storeIfComplete()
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

struct CoverReconnect: View {
    @ObservedObject private var network = CoverConnectivity.shared
    let restored: () -> Void

    init(restored: @escaping () -> Void) { self.restored = restored }

    var body: some View {
        Color.clear.allowsHitTesting(false)
            .onChange(of: network.generation) { _, _ in restored() }
    }
}

/// Keep the final artwork bounds without scheduling animation frames for every pending image.
struct CoverSkeleton: View {
    @Environment(\.appDesign) private var design

    var body: some View {
        Rectangle()
            .fill(design == .scrapbook ? RGB(0xD6C8AE).color : Color.primary.opacity(0.085))
            .accessibilityHidden(true)
    }
}

/// Only applied to the decoded image. The top and both screen edges are untouched.
/// The strip samples the same pixels as the original without another image request.
struct NeonCoverEdge: ViewModifier {
    let size: CGSize?
    var strength: CGFloat = 1

    nonisolated static func depth(_ height: CGFloat) -> CGFloat { min(56, max(0, height) / 9) }

    @ViewBuilder func body(content: Content) -> some View {
        if let size, strength > 0, size.height > 0 {
            let depth = Self.depth(size.height)
            let crop = content.frame(width: size.width, height: size.height, alignment: .top).clipped()
            crop
                .overlay(alignment: .bottom) {
                    crop.frame(height: depth, alignment: .bottom)
                        .clipped()
                        .blur(radius: depth * 0.14, opaque: true)
                        .mask {
                            LinearGradient(colors: [.clear, .white, .white], startPoint: .top, endPoint: .bottom)
                        }
                        .opacity(strength)
                        .allowsHitTesting(false)
                }
                .mask {
                    VStack(spacing: 0) {
                        Color.white
                        LinearGradient(colors: [.white, .white.opacity(1 - strength)],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: depth * 0.8)
                    }
                }
        } else {
            content
        }
    }
}
