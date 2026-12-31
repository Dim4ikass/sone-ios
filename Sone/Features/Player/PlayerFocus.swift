import SwiftUI

/// Two views of the same queue and lyrics model. Rotating never starts a second request.
struct PlayerFocus<Artwork: View, Services: View>: View {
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
                PlayerColumn {
                    if coverOnly {
                        services()
                            .padding(.horizontal, 12)
                    } else {
                        InlinePlayerLyrics(model: model)
                    }
                } controls: { controls }
                .frame(maxWidth: .infinity)
            }
            .frame(height: height)
        } else {
            VStack(spacing: 8) {
                carousel(width: size.width, height: max(100, height - 222))
                PlayerControlRows { controls }
            }
            .frame(height: height)
        }
    }

    private var controls: some View {
        VStack(spacing: 4) {
            PlayerCredits(compact: true)
            SeekBar()
            PlayerTransport()
        }
        .padding(.horizontal, 14)
    }

    /// Fetch at most two adjacent tracks, regardless of queue length.
    private func carousel(width: CGFloat, height: CGFloat) -> some View {
        let side = max(1, min(height - 16, width * (coverOnly ? 0.78 : 0.92)))
        return artwork(side)
            .frame(width: width, height: height)
            .clipped()
    }
}

/// Keep the artwork in place when larger text needs more room than a short phone offers.
struct PlayerControlRows<Rows: View>: View {
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        ViewThatFits(in: .vertical) {
            rows().fixedSize(horizontal: false, vertical: true)
            ScrollView { rows() }.sheetScrollEdges()
        }
    }
}

/// Only the control rows scroll in the compact fallback, never a scroll view inside the lyrics.
struct PlayerColumn<Top: View, Controls: View>: View {
    @ViewBuilder let top: () -> Top
    @ViewBuilder let controls: () -> Controls

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 4) {
                top().frame(minHeight: 64, idealHeight: 64, maxHeight: .infinity)
                controls().fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 4) {
                top().frame(height: 64)
                ScrollView { controls() }.sheetScrollEdges()
            }
        }
    }
}

struct InlinePlayerLyrics: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @ObservedObject var model: LyricsModel

    var body: some View {
        let content = model.content(for: audio.currentTrack?.id)
        if case .lines(let lines) = content, !lines.isEmpty {
            LyricsScreen(model: model, inline: true)
        } else {
            // The standalone empty state includes an illustration and a long explanation.
            ScrollView {
                if content == .loading {
                    Text(localization[.lyricsLoading]).font(.subheadline)
                        .modifier(PlayerTextContrast())
                } else {
                    Button { model.retry() } label: {
                        Label(localization[content == .lines([]) ? .lyricsMissing : .lyricsFailed],
                              systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minHeight: Metrics.touchTarget)
                            .modifier(PlayerTextContrast())
                    }
                    .accessibilityHint(localization[.tryAgain])
                    .buttonStyle(.pressable)
                }
            }
            .sheetScrollEdges()
        }
    }
}
