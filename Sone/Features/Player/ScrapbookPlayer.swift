import SwiftUI

/// Keep the photo, title and controls in the first viewport on typical portrait screens.
/// Larger text can still expand vertically in the player's existing scroll view.
struct ScrapbookLayout {
    let side: CGFloat
    let top: CGFloat
    let captionGap: CGFloat
    let transportGap: CGFloat
    var tapeWidth: CGFloat { min(88, side * 0.25) }

    init(width: CGFloat, height: CGFloat, bodySize: CGFloat) {
        let controls = 336 + min(88, max(0, bodySize - 17) * 3)
        side = max(1, min(width * 0.84, width - 48, 414, max(164, height - controls)))
        let slack = min(84, max(0, height - side - controls))
        top = 11 + slack * 0.18
        captionGap = 14 + slack * 0.22
        transportGap = 12 + slack * 0.12
    }
}

struct ScrapbookPlayer: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 17
    let width: CGFloat
    let height: CGFloat

    let artRoom: CGFloat

    init(width: CGFloat, height: CGFloat, artRoom: CGFloat = 0) {
        self.artRoom = artRoom
        self.width = width
        self.height = height
    }

    var body: some View {
        let layout = ScrapbookLayout(width: width, height: height, bodySize: bodySize)
        VStack(spacing: 0) {
            InteractiveCover(side: layout.side) { track in
                photo(track, layout: layout)
            }
            .modifier(ArtworkEndpoint())
            .scaleEffect(audio.isActive ? 1 : PlayerScreen.pausedScale)
            .animation(reduced ? nil : Motion.smooth, value: audio.isActive)
            .padding(.top, layout.top)
            .padding(.bottom, layout.captionGap)
            .frame(minHeight: artRoom + 16, alignment: .top)
            credits.modifier(LiftControls()).frame(minHeight: 52)
            SeekBar().padding(.top, 4).padding(.bottom, layout.transportGap)
        }
    }

    private func photo(_ track: Track?, layout: ScrapbookLayout) -> some View {
        let frame = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return CoverView(track: track, cornerRadius: 13, showsProgress: true)
            .frame(width: layout.side, height: layout.side)
            .overlay { frame.strokeBorder(RGB(0xFFF3D8).color.opacity(0.94), lineWidth: 1.3) }
            .shadow(color: RGB(0x24150D).color.opacity(0.29), radius: 3, y: 3)
            .overlay(alignment: .top) {
                PaperTape(width: layout.tapeWidth, height: layout.tapeWidth * 0.19, angle: -4)
            }
    }

    private var credits: some View {
        HStack(spacing: 4) {
            TrackTurn(track: audio.currentTrack, style: .text(duration: 0.16)) { track in
                ScrapbookCaption(track: track)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let track = audio.currentTrack {
                HStack(spacing: 0) {
                    DislikeButton(track: track)
                        .frame(width: Metrics.touchTarget)
                        .modifier(PlayerIconContrast())
                    LikeButton(trackID: track.id, isLiked: library.data.favorites.contains(track.id), iconSize: 21)
                        .modifier(PlayerIconContrast())
                }
                .fixedSize()
            }
        }
    }
}

private struct ScrapbookCaption: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    let track: Track?

    var body: some View {
        let title = track.map { localization.title(of: $0) } ?? localization[.nothingPlaying]
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.title2.weight(.bold))
                .fontDesign(.serif)
                .foregroundStyle(.primary)
                .lineLimit(3)
                .minimumScaleFactor(0.88)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(title)
            if let name = track?.artist.flatMap(Credits.primary) {
                Button { router.open(.artist(ArtistLink(name: name))) } label: { artist }
                    .buttonStyle(.pressable)
                    .accessibilityHint(localization[.goToArtist])
            } else {
                artist
            }
        }
        .modifier(PlayerTextContrast())
    }

    private var artist: some View {
        Text(track.map { localization.artist(of: $0) } ?? " ")
            .font(.body.weight(.medium))
            .foregroundStyle(Color.primary.opacity(0.9))
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: Metrics.touchTarget, alignment: .leading)
            .contentShape(Rectangle())
    }
}

struct ScrapbookPlay: View {
    var body: some View {
        PlayPauseButton(iconSize: 34, targetSize: 64)
            .foregroundStyle(Color.white)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(RGB(0x403631).color)
                    .shadow(color: Color.black.opacity(0.24), radius: 2, y: 2)
            }
            .overlay(alignment: .top) {
                PaperTape(width: 34, height: 8, angle: -6, overhang: 0.20)
            }
    }
}

/// A fixed paper tear on each short edge. No texture, timer or random redraw.
private struct PaperTape: View {
    let width: CGFloat
    let height: CGFloat
    let angle: Double
    var overhang: CGFloat = 0.48

    var body: some View {
        Strip().fill(RGB(0xE2BD70).color.opacity(0.82))
            .frame(width: width, height: height)
            .shadow(color: RGB(0x50371B).color.opacity(0.19), radius: 0.6, y: 0.8)
            .rotationEffect(.degrees(angle))
            .offset(y: -height * overhang)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private struct Strip: Shape {
        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            let bite = min(1.6, rect.height * 0.11)
            let step = rect.height / 6
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            for (i, inset) in [0.8, 0.1, 1, 0.3, 0.7, 0].enumerated() {
                path.addLine(to: CGPoint(x: rect.maxX - CGFloat(inset) * bite, y: rect.minY + CGFloat(i + 1) * step))
            }
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            for (i, inset) in [0.5, 0.1, 0.7, 0.2, 1].enumerated() {
                path.addLine(to: CGPoint(x: rect.minX + CGFloat(inset) * bite, y: rect.maxY - CGFloat(i + 1) * step))
            }
            path.closeSubpath()
            return path
        }
    }
}
