import SwiftUI

struct SilkPlayer: View {
    let size: CGSize
    let available: CGFloat

    var body: some View {
        let side = min(560, size.width, max(200, available - 292))
        ZStack(alignment: .top) {
            SilkPortraitVinyl(side: side)
            SilkTonearm(side: side, landscape: false)
            SeekBar(diameter: side).modifier(LiftControls())
        }
        .frame(width: max(1, min(560, size.width) - 2 * PlayerSpacing.sideMargin))
    }
}

private struct SilkCredits: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        TrackTurn(track: audio.currentTrack, style: .text(duration: 0.16)) { track in
            VStack(alignment: .leading, spacing: 3) {
                MarqueeText(track.map { localization.title(of: $0) } ?? localization[.nothingPlaying])
                    .font(.title3.weight(.bold))
                let name = track.map { localization.artist(of: $0) } ?? " "
                if let artist = track?.artist.flatMap(Credits.primary) {
                    Button { router.open(.artist(ArtistLink(name: artist))) } label: {
                        MarqueeText(name).font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(.pressable)
                    .accessibilityHint(localization[.goToArtist])
                } else {
                    MarqueeText(name).font(.subheadline)
                }
            }
            .modifier(PlayerTextContrast())
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct SilkActions: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager
    let queue: () -> Void
    let add: (Track) -> Void
    var body: some View {
        Button(action: queue) {
            Image(systemName: "music.note.list").frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.control)
        .accessibilityLabel(localization[.queue])
        Button {
            if let track = audio.currentTrack { add(track) }
        } label: {
            Image(systemName: "text.badge.plus").frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.control)
        .disabled(audio.currentTrack == nil)
        .accessibilityLabel(localization[.addToPlaylist])
        ShuffleButton()
        RepeatButton()
    }
}

private struct SilkFavorites: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    var body: some View {
        HStack(spacing: 3) {
            if let id = audio.currentTrack?.id {
                LikeButton(trackID: id, isLiked: library.data.favorites.contains(id))
                Rectangle().fill(Color.primary.opacity(0.15)).frame(width: 1, height: 18)
            }
            OutputPill(iconOnly: true)
        }
        .padding(.horizontal, 6)
        .background(Color.primary.opacity(0.09), in: Capsule())
    }
}

private struct SilkTransport: View {
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 16) {
            SkipButton(direction: .back, iconSize: 21, targetSize: 48)
            PlayPauseButton(iconSize: 23, targetSize: 54)
                .foregroundStyle(theme.onAccent(for: scheme))
                .background(theme.accent(for: scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            SkipButton(direction: .forward, iconSize: 21, targetSize: 48)
        }
    }
}

struct SilkLandscape: View {
    @ObservedObject var model: LyricsModel
    let size: CGSize
    let insets: EdgeInsets
    let queue: () -> Void
    let add: (Track) -> Void

    var body: some View {
        // PlayerFrame already excludes the side insets and the header.
        let height = max(1, size.height - insets.bottom)
        let side = max(1, min(size.width * 0.46, height - 44))
        HStack(spacing: 12) {
            ZStack(alignment: .top) {
                SilkPortraitVinyl(side: side, landscape: true)
                SilkTonearm(side: side, landscape: true)
                SeekBar(diameter: side, landscape: true).modifier(LiftControls())
            }
            PlayerColumn {
                InlinePlayerLyrics(model: model)
            } controls: {
                VStack(spacing: 6) {
                    SilkCredits()
                    HStack(spacing: 0) {
                        SilkActions(queue: queue, add: add)
                        Spacer(minLength: 0)
                        SilkFavorites()
                    }
                    .frame(maxWidth: 350)
                    SilkTransport()
                }
            }
            .padding(.trailing, 16)
        }
        .frame(width: size.width, height: height)
        .padding(.bottom, insets.bottom)
    }

}

/// The stylus meets the grooves just above the short seek rail. Only the record turns.
private struct SilkTonearm: View {
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var scheme
    let side: CGFloat
    let landscape: Bool
    private let graphite = RGB(0x17191F).color
    private let steel = RGB(0xC7CAD4).color
    private var accent: Color { theme.accent(for: scheme) }

    var body: some View {
        let unit = min(1.25, side / 245)
        let pivot = CGPoint(x: side * (landscape ? 0.924 : 0.934), y: side * (landscape ? 0.102 : 0.108))
        let elbow = CGPoint(x: side * (landscape ? 0.875 : 0.908), y: side * (landscape ? 0.276 : 0.263))
        let tip = SilkArc(side: side, landscape: landscape).stylus
        let socket = CGPoint(x: tip.x + (elbow.x - tip.x) * 0.42, y: tip.y + (elbow.y - tip.y) * 0.42)
        let stem = ArmLine(points: [pivot, elbow, socket])
        ZStack {
            stem.stroke(graphite, style: StrokeStyle(lineWidth: 6 * unit, lineCap: .round))
            stem.stroke(steel, style: StrokeStyle(lineWidth: 4 * unit, lineCap: .round))
            stem.stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 0.85 * unit))
            bearing(at: pivot, elbow: elbow, unit: unit)
            cartridge(at: socket, tip: tip, unit: unit)
        }
        .frame(width: side, height: side)
        .modifier(LiftControls())
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func bearing(at pivot: CGPoint, elbow: CGPoint, unit: CGFloat) -> some View {
        let end = CGPoint(x: pivot.x + (pivot.x - elbow.x) * 0.45, y: pivot.y + (pivot.y - elbow.y) * 0.45)
        let weight = ArmLine(points: [pivot, end])
        let rim = LinearGradient(colors: [steel, Color.white, graphite, steel],
                                 startPoint: UnitPoint(x: 0, y: 0), endPoint: UnitPoint(x: 1, y: 1))
        return ZStack {
            weight.stroke(graphite, style: StrokeStyle(lineWidth: 11 * unit, lineCap: .round))
            weight.stroke(steel, style: StrokeStyle(lineWidth: 6.5 * unit, lineCap: .round))
            ZStack {
                Circle().fill(rim)
                Circle().fill(graphite).padding(2.5 * unit)
                Circle().strokeBorder(steel, lineWidth: 0.7 * unit).padding(4.5 * unit)
                Circle().trim(from: 0.606, to: 0.892)
                    .stroke(accent, style: StrokeStyle(lineWidth: 1.8 * unit, lineCap: .round))
                    .padding(4.6 * unit)
                Circle().fill(rim).padding(7 * unit)
                Circle().fill(graphite).padding(9.3 * unit)
                Circle().fill(accent).padding(12.6 * unit)
                Circle().fill(steel).padding(13.8 * unit).offset(x: 8 * unit, y: 4 * unit)
                Circle().fill(steel).padding(13.8 * unit).offset(x: -8 * unit, y: -4 * unit)
            }
            .frame(width: 30 * unit, height: 30 * unit)
            .position(x: pivot.x, y: pivot.y)
        }
    }

    private func cartridge(at socket: CGPoint, tip: CGPoint, unit: CGFloat) -> some View {
        let pin = CGPoint(x: tip.x + (socket.x - tip.x) * 0.23, y: tip.y + (socket.y - tip.y) * 0.23)
        let grip = CGPoint(x: socket.x + 10 * unit, y: socket.y + 3 * unit)
        let head = ArmLine(points: [socket, pin])
        return ZStack {
            ArmLine(points: [pin, tip]).stroke(RGB(0xD8B77B).color, style: StrokeStyle(lineWidth: 2.5 * unit))
            head.stroke(graphite, style: StrokeStyle(lineWidth: 10 * unit, lineCap: .round))
            head.stroke(RGB(0x626573).color, style: StrokeStyle(lineWidth: 7 * unit, lineCap: .round))
            head.stroke(steel, style: StrokeStyle(lineWidth: 2.5 * unit, lineCap: .round))
            ArmLine(points: [socket, grip]).stroke(steel, style: StrokeStyle(lineWidth: 2 * unit, lineCap: .round))
            Circle().fill(RGB(0xEF4743).color).frame(width: 5.6 * unit, height: 5.6 * unit)
                .position(x: tip.x, y: tip.y)
        }
    }

    private struct ArmLine: Shape {
        let points: [CGPoint]

        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            if let first = points.first { path.move(to: first) }
            for point in points.dropFirst() { path.addLine(to: point) }
            return path
        }
    }
}
