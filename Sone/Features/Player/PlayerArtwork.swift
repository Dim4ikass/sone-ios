import SwiftUI

/// TrackTurn owns transitions; only the vinyl label needs a playback clock.
struct PlayerArtwork: View {
    @EnvironmentObject private var audio: AudioEngineManager
    let track: Track?
    let design: AppDesignStyle
    let side: CGFloat

    var body: some View {
        Group {
            switch design {
            case .silk:
                ZStack {
                    Circle().fill(LinearGradient(
                        colors: [.black, RGB(0x333640).color, .black, RGB(0x42454F).color, .black],
                        startPoint: UnitPoint(x: 0.1, y: 0), endPoint: UnitPoint(x: 0.9, y: 1)
                    ))
                    Grooves().stroke(Color.white.opacity(0.11), style: StrokeStyle(lineWidth: 0.6))
                    Circle().strokeBorder(.black, lineWidth: 4)
                    CoverView(track: track, cornerRadius: side / 5, showsProgress: true)
                        .frame(width: side * 0.4, height: side * 0.4)
                        .clipShape(Circle())
                        .modifier(VinylRotation())
                        .padding(6)
                        .background { Circle().fill(.black) }
                        .overlay { Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1) }
                    Circle().fill(.black).frame(width: 14, height: 14)
                        .overlay { Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1) }
                }
                .padding(8)
            case .aero:
                CoverView(track: track, cornerRadius: 20, showsProgress: true)
                    .padding(8)
                    .background { RoundedRectangle(cornerRadius: 28).fill(Color.white.opacity(0.24)) }
                    .overlay { RoundedRectangle(cornerRadius: 28).fill(Self.shine) }
                    .overlay { ArtworkLight(design: design) }
                    .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(Color.white.opacity(0.8), lineWidth: 1) }
            case .milk:
                CoverView(track: track, cornerRadius: 0, showsProgress: true)
                    .overlay { ArtworkLight(design: design) }
                    .mask {
                        LinearGradient(stops: [
                            .init(color: .white, location: 0.62), .init(color: .clear, location: 1)
                        ], startPoint: .top, endPoint: .bottom)
                    }
            default:
                CoverView(track: track, cornerRadius: 27, showsProgress: true)
                    .overlay { ArtworkLight(design: design) }
                    .overlay { RoundedRectangle(cornerRadius: 27).strokeBorder(Color.white.opacity(0.16), lineWidth: 1) }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if track != nil { audio.togglePlayPause() } }
        .accessibilityHidden(true)
    }

    private static let shine = LinearGradient(stops: [
        .init(color: .white.opacity(0.63), location: 0),
        .init(color: .clear, location: 0.3),
        .init(color: .white.opacity(0.16), location: 0.43),
        .init(color: .clear, location: 0.434)
    ], startPoint: UnitPoint(x: 0.2, y: 0), endPoint: UnitPoint(x: 0.8, y: 1))
}

/// The clock redraws only the reflection. The decoded cover and its shadow stay still.
private struct ArtworkLight: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    let design: AppDesignStyle

    var body: some View {
        if audio.isPlaying && phase == .active && !reduced && !ProcessInfo.processInfo.isLowPowerModeEnabled {
            TimelineView(.animation(minimumInterval: 1.0 / 15)) { context in
                let time = context.date.timeIntervalSinceReferenceDate
                let wave = 0.5 + 0.5 * sin(time * 0.8)
                if design == .neon {
                    RoundedRectangle(cornerRadius: 27)
                        .strokeBorder(Color.white.opacity(0.1 + wave * 0.36), lineWidth: 1.5)
                } else if design == .milk {
                    LinearGradient(colors: [.clear, Color.white.opacity(0.04 + wave * 0.13)],
                                   startPoint: .center, endPoint: .bottom)
                } else {
                    let x = CGFloat(wave * 1.6 - 0.3)
                    RoundedRectangle(cornerRadius: 28).fill(LinearGradient(
                        colors: [.clear, .white.opacity(0.14), .clear],
                        startPoint: UnitPoint(x: x - 0.26, y: 0.38),
                        endPoint: UnitPoint(x: x + 0.26, y: 0.62)
                    ))
                }
            }
            .allowsHitTesting(false)
        }
    }
}

private struct Grooves: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        for i in stride(from: 6, to: rect.width * 0.26, by: 3) {
            path.addEllipse(in: rect.insetBy(dx: i, dy: i))
        }
        return path
    }
}

private struct VinylRotation: ViewModifier {
    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        let moving = audio.isPlaying && phase == .active && !reduced && !ProcessInfo.processInfo.isLowPowerModeEnabled
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !moving)) { _ in
            content.rotationEffect(.degrees(reduced ? 0 : audio.currentTime * 15))
        }
    }
}

struct PlayerTransport: View {
    @Environment(\.appDesign) private var design

    var body: some View {
        HStack(spacing: 0) {
            ShuffleButton()
                .background { AeroTransportGlass() }
            Spacer(minLength: 0)
            SkipButton(direction: .back, iconSize: 26, targetSize: 60)
                .background { AeroTransportGlass() }
            Spacer(minLength: 0)
            if design.isStudio {
                StudioPlayButton(design: design)
            } else {
                PlayPauseButton(iconSize: 32, targetSize: 78)
                    .glassSurface(in: ControlShape(), interactive: true)
            }
            Spacer(minLength: 0)
            SkipButton(direction: .forward, iconSize: 26, targetSize: 60)
                .background { AeroTransportGlass() }
            Spacer(minLength: 0)
            RepeatButton()
                .background { AeroTransportGlass() }
        }
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
    }
}

private struct StudioPlayButton: View {
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var scheme
    let design: AppDesignStyle

    var body: some View {
        PlayPauseButton(iconSize: 28, targetSize: 64)
            .foregroundStyle(ink)
            .background {
                if design == .aero {
                    Circle().fill(LinearGradient(
                        colors: [RGB(0xDCFF92).color, RGB(0x8AD810).color, RGB(0x4FA800).color, RGB(0xBAFF60).color],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .overlay { Circle().strokeBorder(.white, lineWidth: 1) }
                    .shadow(color: .black.opacity(0.28), radius: 4, y: 3)
                } else if design == .neon {
                    Circle().fill(theme.accent(for: scheme))
                        .shadow(color: theme.accent(for: scheme).opacity(0.4), radius: 12)
                } else {
                    Circle().fill(Color.white.opacity(0.94))
                        .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
                }
            }
    }

    private var ink: Color {
        switch design {
        case .neon: return theme.onAccent(for: scheme)
        case .aero: return RGB(0x163D00).color
        case .milk: return RGB(0x332C42).color
        default: return .black
        }
    }
}

/// Keep the glass around side controls separate from the lime play button.
private struct AeroTransportGlass: View {
    @Environment(\.appDesign) private var design

    var body: some View {
        if design == .aero {
            Circle()
                .fill(LinearGradient(colors: [.white.opacity(0.44), .clear, .white.opacity(0.21)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay { Circle().strokeBorder(Color.white.opacity(0.68), lineWidth: 1) }
                .frame(width: 44, height: 44)
                .allowsHitTesting(false)
        }
    }
}
