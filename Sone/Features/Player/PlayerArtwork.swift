import SwiftUI

/// TrackTurn owns transitions; only the vinyl label needs a playback clock.
struct PlayerArtwork: View {
    let track: Track?
    let design: AppDesignStyle
    let side: CGFloat
    var crop: CGFloat?

    var body: some View {
        Group {
            switch design {
            case .silk:
                let label = SilkArc.focusLabel(side)
                ZStack {
                    SilkPortraitVinyl.record(diameter: max(1, side - 16))
                    CoverView(track: track, cornerRadius: 0, showsProgress: true)
                        .frame(width: label, height: label)
                        .clipShape(Circle())
                        .modifier(VinylRotation(track: track))
                    Circle().fill(.black).frame(width: 12, height: 12)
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
                    .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(Color.white.opacity(0.8), lineWidth: 1) }
            case .neon, .milk:
                CoverView(track: track, cornerRadius: 0, showsProgress: true,
                          neonSize: crop.map { CGSize(width: side, height: $0) })
            default:
                CoverView(track: track, cornerRadius: 27, showsProgress: true)
                    .overlay { ArtworkLight(design: design) }
                    .overlay { RoundedRectangle(cornerRadius: 27).strokeBorder(Color.white.opacity(0.16), lineWidth: 1) }
            }
        }
        .contentShape(Rectangle())
        .accessibilityHidden(true)
    }

}

/// The clock redraws only the reflection. The decoded cover and its shadow stay still.
struct ArtworkLight: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.visualsPaused) private var visualsPaused
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    let design: AppDesignStyle

    var body: some View {
        if audio.isPlaying && !visualsPaused && phase == .active && !reduced && !ProcessInfo.processInfo.isLowPowerModeEnabled {
            TimelineView(.animation(minimumInterval: 1.0 / 15)) { context in
                let time = context.date.timeIntervalSinceReferenceDate
                let wave = 0.5 + 0.5 * sin(time * 0.8)
                if design == .liquidGlass {
                    let x = CGFloat(wave * 1.4 - 0.2)
                    RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.clear, .white.opacity(0.44), .clear],
                                                     startPoint: UnitPoint(x: x - 0.22, y: 0),
                                                     endPoint: UnitPoint(x: x + 0.22, y: 1)), lineWidth: 1)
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

struct VinylRotation: ViewModifier {
    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.playbackCovered) private var covered
    @Environment(\.artworkTravelling) private var travelling
    @Environment(\.playerArtworkSlots) private var slots
    @Environment(\.scenePhase) private var phase
    let track: Track?
    var flight: CGFloat? = nil
    @State private var origin: Double?

    func body(content: Content) -> some View {
        let current = track?.id == audio.currentTrack?.id
        let enabled = current && !covered && !travelling && phase == .active && !reduced && !ProcessInfo.processInfo.isLowPowerModeEnabled
        let unwound = (flight ?? 0) >= 0.5
        let moving = audio.isPlaying && enabled && !unwound
        // At 6 degrees per second a step is 0.4 degrees, more frames would only cost power.
        TimelineView(.animation(minimumInterval: 1.0 / 15, paused: !moving)) { _ in
            let time = reduced || !current || unwound ? 0 : audio.currentTime
            let degrees = flight.map { ArtworkPath.angle(time: time, origin: origin ?? time, closure: $0) } ?? time * 6
            content.rotationEffect(.degrees(degrees))
                .onChange(of: flight != nil && !unwound, initial: true) { _, turning in
                    origin = turning ? time : nil
                }
                .onChange(of: PlayerStatus.turn(degrees), initial: true) { _, step in
                    if current && flight == nil { slots?.status.vinylStep = step }
                }
        }
    }
}

struct PlayerTransport: View {
    @Environment(\.appDesign) private var design

    var body: some View {
        HStack(spacing: 0) {
            ShuffleButton(iconSize: 20)
                .modifier(PlayerIconContrast(hasAeroDisc: true))
                .background { AeroTransportGlass() }
            Spacer(minLength: 0)
            skip(.back)
            Spacer(minLength: 0)
            if design.isStudio {
                StudioPlayButton(design: design)
            } else if design == .scrapbook {
                ScrapbookPlay()
            } else {
                PlayPauseButton(iconSize: isGlass ? 27 : 24, targetSize: isGlass ? 66 : 58)
                    .foregroundStyle(Color.primary)
                    .glassSurface(in: ControlShape(), interactive: true, isDense: true)
                    // The larger glass reaches over its place, so that no button of the row moves.
                    .frame(width: 58, height: 58)
            }
            Spacer(minLength: 0)
            skip(.forward)
            Spacer(minLength: 0)
            RepeatButton(iconSize: 20)
                .modifier(PlayerIconContrast(hasAeroDisc: true))
                .background { AeroTransportGlass() }
        }
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
    }

    private var isGlass: Bool { design == .liquidGlass }

    private func skip(_ direction: SkipButton.Direction) -> some View {
        SkipButton(direction: direction, iconSize: design == .aero ? 20 : (isGlass ? 25 : 22), targetSize: isGlass ? 54 : 48)
            .frame(width: 48, height: 48)
            .modifier(PlayerIconContrast(hasAeroDisc: true))
            .background { if design == .aero { AeroDisc().frame(width: 42, height: 42) } }
    }
}

private struct StudioPlayButton: View {
    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.colorScheme) private var scheme
    let design: AppDesignStyle

    var body: some View {
        PlayPauseButton(iconSize: design == .aero ? 22 : 24, targetSize: design == .aero ? 56 : 58)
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
                .fill(LinearGradient(colors: [.white, RGB(0xC4E7F7).color, .white.opacity(0.92)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay { Circle().strokeBorder(Color.white.opacity(0.68), lineWidth: 1) }
                .frame(width: 40, height: 40)
                .allowsHitTesting(false)
        }
    }
}
