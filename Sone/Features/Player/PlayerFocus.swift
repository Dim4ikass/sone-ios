import SwiftUI

/// Two views of the same queue and lyrics model. Rotating never starts a second request.
struct PlayerFocus<Artwork: View, Services: View>: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.appDesign) private var design
    @ObservedObject var model: LyricsModel
    let size: CGSize
    let bottom: CGFloat
    let coverOnly: Bool
    let artwork: (CGFloat) -> Artwork
    let services: () -> Services

    init(model: LyricsModel, size: CGSize, bottom: CGFloat, coverOnly: Bool,
         artwork: @escaping (CGFloat) -> Artwork, services: @escaping () -> Services) {
        self.model = model
        self.size = size
        self.bottom = bottom
        self.coverOnly = coverOnly
        self.artwork = artwork
        self.services = services
    }

    var body: some View {
        let height = max(0, size.height - bottom)
        if size.width > size.height + 80 {
            let width = size.width * 0.46
            HStack(spacing: 0) {
                carousel(width: width, height: height)
                VStack(spacing: 3) {
                    if coverOnly {
                        services()
                            .padding(.horizontal, 12)
                    } else {
                        LyricsScreen(model: model, inline: true)
                    }
                    controls
                }
                .frame(maxWidth: .infinity)
            }
            .frame(height: height)
        } else {
            VStack(spacing: 8) {
                carousel(width: size.width, height: max(100, height - 180))
                controls
            }
            .frame(height: height)
        }
    }

    private var controls: some View {
        VStack(spacing: 4) {
            if let track = audio.currentTrack {
                Text(localization.title(of: track))
                    .font(.headline)
                    .lineLimit(1)
                    .playerPaperLabel(design == .scrapbook)
                Text(localization.artist(of: track))
                    .font(.subheadline)
                    .lineLimit(1)
                    .foregroundStyle(design == .scrapbook ? RGB(0x38291E).color : Color.secondary)
                    .playerPaperLabel(design == .scrapbook)
            }
            SeekBar()
            HStack(spacing: 20) {
                SkipButton(direction: .back, iconSize: 22, targetSize: 48)
                PlayPauseButton(iconSize: 28, targetSize: 56)
                SkipButton(direction: .forward, iconSize: 22, targetSize: 48)
            }
        }
        .padding(.horizontal, 24)
    }

    /// Fetch at most two adjacent tracks, regardless of queue length.
    private func carousel(width: CGFloat, height: CGFloat) -> some View {
        let side = max(1, min(height - 16, width * (coverOnly ? 0.78 : 0.92)))
        return artwork(side)
            .frame(width: width, height: height)
            .clipped()
    }
}
