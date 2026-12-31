import SwiftUI

/// The details move underneath the fixed, clipped toolbar. Publish only a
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
    @State private var visible = false

    func body(content: Content) -> some View {
        content.onTapGesture { visible = audio.currentTrack != nil }
            .accessibilityAction { visible = audio.currentTrack != nil }
            .accessibilityHint(localization[.coverPreview])
            .fullScreenCover(isPresented: $visible) {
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
