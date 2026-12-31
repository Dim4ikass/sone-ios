import SwiftUI

/// The details move underneath the floating controls. Publish only a
/// threshold crossing, never each individual pixel of a scroll.
struct DetailPosition: ViewModifier {
    @Binding var compact: Bool
    let top: CGFloat
    static let space = "player.details"

    func body(content: Content) -> some View {
        let threshold = top + PlayerHeader.barHeight + 112
        content.onGeometryChange(for: Bool.self) { proxy in
            proxy.frame(in: .named("player.details")).minY < threshold
        } action: { value in compact = value }
        .onDisappear { compact = false }
    }
}

struct ReadingHeader: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.closePlayer) private var closePlayer
    let showQueue: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            RoundGlassButton(symbolName: "chevron.down", title: localization[.closePlayer]) { closePlayer?() }
            Spacer(minLength: 0)
            ReadingControls()
            Spacer(minLength: 0)
            RoundGlassButton(symbolName: "list.bullet", title: localization[.queue], action: showQueue)
        }
        .padding(.horizontal, Metrics.margin)
        .frame(height: PlayerHeader.barHeight)
    }
}

struct ReadingControls: View {
    var body: some View {
        HStack(spacing: 0) {
            SkipButton(direction: .back, iconSize: 17, targetSize: 44)
            PlayPauseButton(iconSize: 21, targetSize: 46)
            SkipButton(direction: .forward, iconSize: 17, targetSize: 44)
        }
        .foregroundStyle(Color.white)
        .background(Color.black.opacity(0.65), in: Capsule())
    }
}

/// A fresh player image follows the engine even if a remote skip occurs
/// while the full-screen presentation is open.
struct OpenArtwork: ViewModifier {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter

    func body(content: Content) -> some View {
        content.onTapGesture { router.playerArtworkPresented = audio.currentTrack != nil }
            .accessibilityAction { router.playerArtworkPresented = audio.currentTrack != nil }
            .accessibilityHint(localization[.coverPreview])
    }
}

/// Keep presentation above the layout branch that changes on rotation.
struct PlayerArtworkPreview: ViewModifier {
    @EnvironmentObject private var router: AppRouter

    func body(content: Content) -> some View {
        content
            .onChange(of: router.isPlayerPresented) { _, open in
                if !open { router.playerArtworkPresented = false }
            }
            .fullScreenCover(isPresented: $router.playerArtworkPresented) {
                ArtworkPreview(art: nil, title: "")
            }
    }
}

struct ArtworkPreview: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss
    let art: CoverArt?
    let title: String

    var body: some View {
        let name = art == nil ? (audio.currentTrack.map { localization.title(of: $0) } ?? "") : title
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                Color.black.ignoresSafeArea()
                if let art {
                    ArtCover(art: art, cornerRadius: 0)
                        .frame(width: side, height: side)
                } else {
                    CoverView(track: audio.currentTrack, cornerRadius: 0, size: .full)
                        .id(audio.currentTrack?.id).frame(width: side, height: side)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(Rectangle())
            .onTapGesture { dismiss() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
            .overlay(alignment: .topTrailing) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.headline)
                        .frame(width: 44, height: 44).foregroundStyle(Color.white)
                        .background(Color.black.opacity(0.64), in: Circle())
                }
                .accessibilityLabel(localization[.done])
                .buttonStyle(.pressable)
                .padding(12)
            }
        }
        .onChange(of: audio.currentTrack?.id) { _, value in
            if value == nil && art == nil { dismiss() }
        }
    }
}

struct PlayerCredits: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    var compact = false

    private var titleFont: Font {
        compact ? .headline : (design == .neon ? .title : .title2)
    }

    var body: some View {
        HStack(spacing: 0) {
            TrackTurn(track: audio.currentTrack, style: .text(duration: 0.16)) { track in
                VStack(alignment: .leading, spacing: design == .neon ? 5 : 4) {
                    let text = track.map { localization.title(of: $0) } ?? localization[.nothingPlaying]
                    if design == .blockworld && text.count <= 14 {
                        BlockTitle(text: text, size: 20)
                    } else {
                        MarqueeText(text).font(titleFont.weight(.bold))
                    }
                    artistName(of: track)
                }
                .modifier(PlayerTextContrast())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
            if let track = audio.currentTrack {
                DislikeButton(track: track)
                    .modifier(PlayerIconContrast())
                LikeButton(trackID: track.id, isLiked: library.data.favorites.contains(track.id), iconSize: 21)
                    .modifier(PlayerIconContrast())
            }
        }
    }

    @ViewBuilder
    private func artistName(of track: Track?) -> some View {
        let label = MarqueeText(track.map { localization.artist(of: $0) } ?? " ")
            .font(compact ? .subheadline : (design == .neon ? .body.weight(.medium) : .title3))
            .foregroundStyle(Color.primary.opacity(0.86))
        if let name = track?.artist.flatMap(Credits.primary) {
            Button { router.open(.artist(ArtistLink(name: name))) } label: { label.contentShape(Rectangle()) }
                .buttonStyle(.pressable)
                .accessibilityHint(localization[.goToArtist])
        } else {
            label
        }
    }
}

/// A compact backing for text on unadapted photos, kept off the rest of the player.
struct PlayerTextContrast: ViewModifier {
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var appearance: AppearanceStore

    @ViewBuilder func body(content: Content) -> some View {
        if design == .scrapbook {
            content.shadow(color: (scheme == .dark ? Color.black : Color.white).opacity(0.9), radius: 2, y: 1)
        } else if design == .aero || design == .blockworld || (!appearance.isAdaptive && design != .neon) {
            content
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background((scheme == .dark ? Color.black : Color.white).opacity(0.78),
                            in: RoundedRectangle(cornerRadius: design == .blockworld ? 0 : 7))
        } else {
            content
        }
    }
}

/// Keep contrast inside each control, also over a user-selected photo.
struct PlayerIconContrast: ViewModifier {
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var appearance: AppearanceStore
    var hasAeroDisc = false

    @ViewBuilder func body(content: Content) -> some View {
        if design == .scrapbook {
            content.foregroundStyle(RGB(0x38291E).color)
                .tint(RGB(0x983722).color)
                .background(RGB(0xFFF3D8).color, in: RoundedRectangle(cornerRadius: 8))
        } else if design == .aero && hasAeroDisc {
            content.foregroundStyle(RGB(0x084C86).color).tint(RGB(0x084C86).color)
        } else if design == .aero || design == .blockworld || (!appearance.isAdaptive && design != .neon) {
            content.background((scheme == .dark ? Color.black : Color.white).opacity(0.8), in: ControlShape())
        } else {
            content
        }
    }
}
