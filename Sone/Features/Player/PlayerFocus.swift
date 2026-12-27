import SwiftUI

/// Two views of the same queue and lyrics model. Rotating never starts a second request.
struct PlayerFocus<Artwork: View, Services: View>: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject var model: LyricsModel
    let size: CGSize
    let bottom: CGFloat
    let coverOnly: Bool
    let artwork: (CGFloat) -> Artwork
    let services: () -> Services

    @State private var offset: CGFloat = 0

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
                Text(localization.artist(of: track))
                    .font(.subheadline)
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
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
        let index = audio.queue.index
        let order = audio.queue.positions
        return ZStack {
            if coverOnly {
                ForEach([-1, 1], id: \.self) { direction in
                    let position = index + direction
                    if order.indices.contains(position) {
                        CoverView(track: audio.queue[position], cornerRadius: Metrics.coverRadius, size: .row)
                            .frame(width: side * 0.7, height: side * 0.7)
                            .opacity(0.55)
                            .offset(x: CGFloat(direction) * side * 0.9)
                            .accessibilityHidden(true)
                    }
                }
            }
            artwork(side)
        }
        .offset(x: reduced ? 0 : offset)
        .frame(width: width, height: height)
        .clipped()
        .contentShape(Rectangle())
        .gesture(DirectionalPan(axis: .horizontal, isExclusive: true, onChange: { value in
            let x = value.translation.x
            let canMove = order.indices.contains(index + (x < 0 ? 1 : -1))
            offset = min(side, max(-side, x)) * (canMove ? 0.6 : 0.12)
        }, onEnd: { value in
            withAnimation(reduced ? nil : Motion.smooth) { offset = 0 }
            guard let value else { return }
            let projected = value.translation.x + value.velocity.x * 0.12
            let next = index + (projected < 0 ? 1 : -1)
            guard abs(projected) > side * 0.27, index == audio.queue.index,
                  audio.queue.positions.indices.contains(next) else { return }
            audio.jump(to: next)
        }))
    }
}
