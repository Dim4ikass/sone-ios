import SwiftUI

/// A one-color pixel sprite. All cells share one path, including the outline of an unliked heart.
struct BlockSprite: Shape {
    let rows: [Int]
    let columns: Int

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width / CGFloat(columns)
        let h = rect.height / CGFloat(rows.count)
        for (y, row) in rows.enumerated() {
            for x in 0..<columns where row & (1 << (columns - 1 - x)) != 0 {
                path.addRect(CGRect(x: rect.minX + CGFloat(x) * w, y: rect.minY + CGFloat(y) * h, width: w, height: h))
            }
        }
        return path
    }
}

struct BlockHeart: View {
    let liked: Bool
    let size: CGFloat

    var body: some View {
        let solid = [0x318, 0x7bc, 0xffe, 0xffe, 0x7fc, 0x3f8, 0x1f0, 0x0e0, 0x040]
        let rim = [0x318, 0x4a4, 0x802, 0x802, 0x404, 0x208, 0x110, 0x0a0, 0x040]
        BlockSprite(rows: liked ? solid : rim, columns: 12)
            .fill(liked ? Color(red: 1, green: 0.26, blue: 0.29) : .primary)
            .overlay {
                if liked {
                    BlockSprite(rows: [0, 0x300, 0x400, 0x400, 0, 0, 0, 0, 0], columns: 12)
                        .fill(Color.white.opacity(0.82))
                    BlockSprite(rows: [0, 0, 0x002, 0x006, 0x00c, 0x018, 0x030, 0x060, 0x040], columns: 12)
                        .fill(RGB(0xAA142E).color)
                }
            }
            .frame(width: size, height: size * 0.82)
            .shadow(color: .black.opacity(0.8), radius: 0, y: 2)
    }
}

/// Beveled inventory slot. Its contents retain their original gestures and accessibility.
struct BlockSlot: View {
    @Environment(\.blockNightPalette) private var night
    var selected = false

    var body: some View {
        ZStack {
            if selected {
                Rectangle().fill(.tint)
            } else {
                Rectangle().fill(RGB(night ? 0x45495F : 0x535553).color)
            }
            BlockBevel(depth: 5)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Keep the actual album art visible underneath the small animated record.
struct BlockJukebox: ViewModifier {
    @EnvironmentObject private var theme: ThemeManager
    let side: CGFloat

    private var wood: Color {
        switch theme.wallpaperAccent {
        case Wallpaper.blockCave.accent: return RGB(0x503E75).color
        case Wallpaper.blockCherry.accent: return RGB(0x994B71).color
        case Wallpaper.blockSnow.accent: return RGB(0x557597).color
        case Wallpaper.blockLava.accent: return RGB(0x8B3824).color
        default: return RGB(0x83502E).color
        }
    }

    func body(content: Content) -> some View {
        content
            .overlay { Rectangle().strokeBorder(Color.black.opacity(0.9), lineWidth: 2) }
            .padding(13)
            .background {
                ZStack {
                    Rectangle().fill(wood)
                    PlankLines().fill(Color.black.opacity(0.31))
                    BlockBevel(depth: 6)
                    CornerBolts().fill(RGB(0xD4D5C9).color)
                        .shadow(color: .black.opacity(0.72), radius: 0, y: 2)
                }
                .background { Rectangle().fill(.black).offset(y: 4) }
            }
            .overlay(alignment: .bottomTrailing) {
                BlockDisc()
                    .frame(width: side * 0.22, height: side * 0.22)
                    .padding(5)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

private struct CornerBolts: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        for x in [CGFloat(6), rect.width - 11] {
            for y in [CGFloat(6), rect.height - 11] {
                path.addRect(CGRect(x: x, y: y, width: 5, height: 5))
            }
        }
        return path
    }
}

private struct PlankLines: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        for row in 1..<10 {
            let y = CGFloat(row) * rect.height / 10
            let x = CGFloat(row) * rect.width / 10
            for edge in [CGFloat(0), rect.width - 13] {
                path.addRect(CGRect(x: edge, y: y, width: 13, height: 2))
            }
            for edge in [CGFloat(0), rect.height - 13] {
                path.addRect(CGRect(x: x, y: edge, width: 2, height: 13))
            }
        }
        return path
    }
}

private struct BlockDisc: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @Environment(\.visualsPaused) private var visualsPaused
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let enabled = !visualsPaused && phase == .active && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
        TimelineView(.animation(minimumInterval: 1.0 / 12, paused: !enabled || !audio.isPlaying)) { _ in
            let time = enabled ? audio.currentTime : 0
            let turn = time.truncatingRemainder(dividingBy: 6) * 60
            ZStack {
                BlockSprite(rows: [0x0f0, 0x3fc, 0x7fe, 0x7fe, 0xfff, 0xfff, 0xfff, 0xfff, 0x7fe, 0x7fe, 0x3fc, 0x0f0], columns: 12)
                    .fill(.black)
                BlockSprite(rows: [0, 0x0c0, 0x100, 0x200, 0x200, 0, 0, 0x004, 0x004, 0x008, 0x030, 0], columns: 12)
                    .fill(Color.white.opacity(0.65))
                Rectangle().fill(.tint).scaleEffect(0.36)
                Rectangle().fill(.black).scaleEffect(0.12)
            }
            .rotationEffect(.degrees(turn))
            .overlay {
                if enabled, audio.isPlaying {
                    note(time: time, x: -12)
                    note(time: time + 1, x: 10)
                }
            }
        }
    }

    private func note(time: Double, x: CGFloat) -> some View {
        let fraction = time.truncatingRemainder(dividingBy: 2) / 2
        return BlockSprite(rows: [7, 7, 4, 4, 28, 28], columns: 5)
            .fill(.tint)
            .frame(width: 12, height: 15)
            .shadow(color: .black, radius: 1, y: 1)
            .offset(x: x, y: -34 - CGFloat(fraction) * 48)
            .opacity(1 - fraction)
    }
}

struct BlockMeter: View {
    let fraction: Double
    var compact = false

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let amount = min(max(CGFloat(fraction), 0), 1)
            ZStack(alignment: .leading) {
                Rectangle().fill(RGB(0x1A211E).color)
                Rectangle().fill(.tint).frame(width: width * amount)
                if !compact {
                    Rectangle().fill(Color.white.opacity(0.33)).frame(height: 2).offset(y: -4)
                    Rectangle().fill(Color.black.opacity(0.34)).frame(height: 2).offset(y: 4)
                }
                Dividers().fill(Color.black.opacity(0.94))
                if !compact {
                    Rectangle().fill(Color.white).frame(width: 5)
                        .offset(x: max(0, width - 5) * amount)
                }
            }
            .overlay { Rectangle().strokeBorder(.black, lineWidth: 1) }
        }
        .frame(height: compact ? 4 : 12)
    }

    private struct Dividers: Shape {
        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path()
            for column in 1..<20 {
                path.addRect(CGRect(x: rect.width * CGFloat(column) / 20 - 1, y: 0, width: 2, height: rect.height))
            }
            return path
        }
    }
}

/// A responsive inventory grid exposes all presets without horizontal scrolling.
struct BlockInventory: View {
    let select: (SoundChoice) -> Void
    @EnvironmentObject private var sound: SoundStore
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 125), spacing: 5)], spacing: 5) {
            ForEach(SoundChoice.all) { preset in
                let selected = preset.matches(sound.equalizer)
                Button {
                    select(preset)
                } label: {
                    HStack(spacing: 4) {
                        if selected {
                            BlockCube().frame(width: 20, height: 20)
                                .shadow(color: .black.opacity(0.55), radius: 0, y: 1)
                        }
                        Text(localization[preset.titleKey])
                            .font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(selected ? theme.onAccent(for: scheme) : Color.primary)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget)
                    .background { BlockSlot(selected: selected) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(6)
        .glassPanel()
        .sensoryFeedback(.selection, trigger: sound.equalizer.preset)
    }
}
