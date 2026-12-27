import SwiftUI

/// The Flow control and ordinary mixes share the same baseline, crop and caption.
struct MixCard: View {
    @EnvironmentObject private var localization: LocalizationManager
    let mix: Mix?
    let number: Int?
    var playing = false

    private var title: String {
        if let number { return String(format: localization[.numberedMix], number) }
        return localization[mix?.kind.titleKey ?? .myFlow]
    }

    private var subtitle: String {
        guard let mix else { return localization[playing ? .pause : .play] }
        var names: [String] = []
        for track in mix.tracks {
            guard let name = track.artist.flatMap(Credits.primary), !names.contains(name) else { continue }
            names.append(name)
            if names.count == 3 { break }
        }
        return names.isEmpty ? String(format: localization[.trackCount], mix.tracks.count) : names.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            MixPrint(kind: mix?.kind, number: number, track: mix?.tracks.first, playing: playing)
                .frame(width: 142, height: 142)
                .accessibilityHidden(true)
                .padding(.bottom, 4)
            Text(title).font(.subheadline.weight(.semibold)).minimumScaleFactor(0.75)
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .frame(width: 142, alignment: .leading)
        .paperCard()
        .contentShape(Rectangle())
    }
}

/// Duotone halftone print, using the current mix's real artwork. Labels stay crisp at any scale.
struct MixPrint: View {
    @Environment(\.appDesign) private var design
    @EnvironmentObject private var localization: LocalizationManager
    let kind: MixKind?
    let number: Int?
    let track: Track?
    var playing = false

    private var ink: Color {
        let colors: [UInt32] = [0xAFE960, 0x426EFF, 0xB55DEF, 0x00C9B0, 0xFF344C, 0xFF875A, 0xEFCB39]
        if kind == .daily { return RGB(0xFF8052).color }
        if kind == .weekly { return RGB(0x52C9D7).color }
        return RGB(colors[(number ?? 0) % colors.count]).color
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: design.tokens.coverRadius, style: .continuous)
        GeometryReader { geo in
            let side = geo.size.width
            ZStack {
                Color.black
                LinearGradient(colors: [ink.opacity(0.22), ink.opacity(0.68)],
                               startPoint: .top, endPoint: .bottom)
                if let track {
                    CoverView(track: track, cornerRadius: 0, size: .card)
                        #if os(iOS)
                        .saturation(0)
                        #endif
                        .contrast(1.35)
                        .overlay { ink.opacity(0.32) }
                        .mask { PrintDots(square: design == .blockworld).fill(.white) }
                } else {
                    PrintDots(square: design == .blockworld).fill(ink.opacity(0.36))
                }
                finish(side: side)
                LinearGradient(colors: [.clear, .black.opacity(0.68)], startPoint: .center, endPoint: .bottom)
                if kind == nil {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.system(size: side * 0.30, weight: .heavy))
                        .foregroundStyle(ink)
                        .shadow(color: .black.opacity(0.35), radius: 5)
                }
                label(side: side)
            }
            .clipShape(shape)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    @ViewBuilder private func finish(side: CGFloat) -> some View {
        switch design {
        case .silk:
            FlowRibbon().stroke(Color.white.opacity(0.19), style: StrokeStyle(lineWidth: 0.6))
        case .blockworld:
            if kind != nil { BlockCube().frame(width: side * 0.42, height: side * 0.45).offset(y: -side * 0.09) }
        case .aero:
            Circle().strokeBorder(.white.opacity(0.48), lineWidth: 2)
                .frame(width: side * 0.79, height: side * 0.79).offset(x: side * 0.2, y: -side * 0.18)
        case .milk:
            LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center)
        case .liquidGlass:
            RoundedRectangle(cornerRadius: design.tokens.coverRadius).strokeBorder(.white.opacity(0.26), lineWidth: 1)
        default: EmptyView()
        }
    }

    private var stamp: L10nKey {
        switch kind {
        case nil: return .myFlow
        case .daily: return .mixDaily
        case .weekly: return .mixWeekly
        default: return .mixStamp
        }
    }

    private func label(side: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: kind == .daily ? "sun.max.fill" : kind == .weekly ? "calendar" : "waveform")
                .font(.system(size: side * 0.11, weight: .heavy))
            Spacer(minLength: 0)
            HStack(spacing: 3) {
                Text(localization[stamp].uppercased())
                Spacer(minLength: 0)
                if let number { Text(String(number)) }
            }
            .font(.system(size: side * (number == nil ? 0.155 : 0.23), weight: .heavy))
            .tracking(-side * 0.007)
            .lineLimit(1).minimumScaleFactor(0.65)
        }
        .foregroundStyle(.white)
        .padding(side * 0.065)
    }
}

private struct PrintDots: Shape {
    let square: Bool
    // The same 1,024 dots occur on every card. Cache only the six fixed layouts.
    private nonisolated static let masks: [Int: Path] = {
        var result = [Int: Path]()
        for side in [90, 106, 142] {
            for blocks in [true, false] {
                result[blocks ? -side : side] = make(width: CGFloat(side), square: blocks)
            }
        }
        return result
    }()

    nonisolated func path(in rect: CGRect) -> Path {
        let side = rect.width
        if side > 0, let key = Int(exactly: side), let cached = Self.masks[square ? -key : key] {
            return cached
        }
        return Self.make(width: side, square: square)
    }

    private nonisolated static func make(width: CGFloat, square: Bool) -> Path {
        var path = Path()
        let unit = width / 32
        for row in 0..<32 {
            for column in 0..<32 {
                let box = CGRect(x: CGFloat(column) * unit, y: CGFloat(row) * unit,
                                 width: unit * 0.70, height: unit * 0.70)
                if square { path.addRect(box) } else { path.addEllipse(in: box) }
            }
        }
        return path
    }
}
