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
                CoverView(track: track, cornerRadius: 22, showsProgress: true)
                    .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(RGB(0x063B6B).color.opacity(0.65), lineWidth: 1.5) }
                    .padding(6)
                    .background {
                        RoundedRectangle(cornerRadius: 28).fill(LinearGradient(
                            colors: [.white, RGB(0x84E2FF).color, RGB(0x127BC2).color, RGB(0xDAFBFF).color],
                            startPoint: UnitPoint(x: 0, y: 0), endPoint: UnitPoint(x: 1, y: 1)
                        ))
                    }
                    .overlay { RoundedRectangle(cornerRadius: 28).fill(Self.shine) }
                    .overlay { ArtworkLight(design: design) }
                    .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(Color.white.opacity(0.8), lineWidth: 1) }
            case .milk:
                CoverView(track: track, cornerRadius: 0, showsProgress: true)
                    .overlay { ArtworkLight(design: design) }
                    .overlay {
                        Rectangle().fill(.ultraThinMaterial)
                            .mask {
                                LinearGradient(stops: [
                                    .init(color: .clear, location: 0.48),
                                    .init(color: .white.opacity(0.18), location: 0.61),
                                    .init(color: .white, location: 0.76)
                                ], startPoint: .top, endPoint: .bottom)
                            }
                            .allowsHitTesting(false)
                    }
                    .mask {
                        LinearGradient(stops: [
                            .init(color: .white, location: 0.43),
                            .init(color: .white.opacity(0.93), location: 0.54),
                            .init(color: .white.opacity(0.50), location: 0.70),
                            .init(color: .white.opacity(0.09), location: 0.88),
                            .init(color: .clear, location: 1)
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
            SkipButton(direction: .back, iconSize: design == .aero ? 21 : 26, targetSize: 60)
                .foregroundStyle(design == .aero ? RGB(0x084C86).color : Color.primary)
                .background { if design == .aero { AeroDisc().frame(width: 46, height: 46) } }
            Spacer(minLength: 0)
            if design.isStudio {
                StudioPlayButton(design: design)
            } else {
                PlayPauseButton(iconSize: 32, targetSize: 78)
                    .glassSurface(in: ControlShape(), interactive: true)
            }
            Spacer(minLength: 0)
            SkipButton(direction: .forward, iconSize: design == .aero ? 21 : 26, targetSize: 60)
                .foregroundStyle(design == .aero ? RGB(0x084C86).color : Color.primary)
                .background { if design == .aero { AeroDisc().frame(width: 46, height: 46) } }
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
                    AeroDisc()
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
        case .aero: return RGB(0x084C86).color
        case .milk: return RGB(0x332C42).color
        default: return .black
        }
    }
}

/// A white lens with a recessed blue rim, shared by the three playback controls.
private struct AeroDisc: View {
    var body: some View {
        Circle().fill(LinearGradient(
            colors: [.white, RGB(0xF5FCFF).color, RGB(0xAED9F6).color, RGB(0xE2FFFF).color],
            startPoint: .top, endPoint: .bottom
        ))
        .overlay {
            Circle().strokeBorder(LinearGradient(
                colors: [RGB(0xA8CAEF).color, RGB(0x15548C).color, RGB(0x042C4B).color],
                startPoint: .top, endPoint: .bottom
            ), lineWidth: 2)
        }
        .overlay { Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1).padding(2) }
        .shadow(color: .black.opacity(0.26), radius: 2, y: 2)
        .allowsHitTesting(false)
    }
}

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
