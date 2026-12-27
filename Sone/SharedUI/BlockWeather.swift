import SwiftUI

/// Only animate a few pixel highlights on the visible home tab. The decoded scene stays static.
struct BlockWeather: View {
    @EnvironmentObject private var appearance: AppearanceStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.scenePhase) private var phase
    @Environment(\.isActiveTab) private var active
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let world = appearance.resolvedWallpaper
        if world.design == .blockworld && active && phase == .active && !reduced
            && !router.isPlayerPresented && !router.isDrawerOpen && router.menuRoot == nil
            && !ProcessInfo.processInfo.isLowPowerModeEnabled {
            TimelineView(.animation(minimumInterval: 0.125)) { tick in
                let t = tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 120)
                if world == .blockValley {
                    ZStack {
                        CloudShelf(time: t, base: true).fill(RGB(0x9CCBDF).color.opacity(0.5))
                        CloudShelf(time: t, base: false).fill(Color.white.opacity(0.55))
                        ValleyLight(time: t).fill(Color.white.opacity(0.35))
                        GrassTips(time: t).fill(Color(red: 0.73, green: 0.95, blue: 0.22).opacity(0.65))
                    }
                } else {
                    Sparks(time: t, falling: world == .blockSnow || world == .blockCherry)
                        .fill(world.accent.color.opacity(0.72))
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Long stepped banks seen from underneath. Their lower planes recede toward the horizon.
private struct CloudShelf: Shape {
    let time: Double
    let base: Bool

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width, h = rect.height
        let travel = CGFloat(time.truncatingRemainder(dividingBy: 60) / 60)
        for i in 0..<3 {
            let x = (travel + CGFloat(i) / 3).truncatingRemainder(dividingBy: 1) * (w + 142) - 142
            let y = h * (0.11 + CGFloat(i) * 0.06)
            let span = CGFloat(116 - i * 19)
            let height = CGFloat(7 - i)
            if base {
                path.move(to: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: x + span, y: y))
                path.addLine(to: CGPoint(x: x + span - 18, y: y + height))
                path.addLine(to: CGPoint(x: x + 9, y: y + height))
                path.addLine(to: CGPoint(x: x, y: y))
            } else {
                path.addRect(CGRect(x: x, y: y - height, width: span, height: height))
                path.addRect(CGRect(x: x + 16, y: y - height * 2, width: span * 0.46, height: height))
            }
        }
        return path
    }

}

private struct ValleyLight: Shape {
    let time: Double

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width, h = rect.height
        for i in 0..<12 {
            let phase = CGFloat((time / 3 + Double(i) * 0.385).truncatingRemainder(dividingBy: 1))
            let x = w * (0.32 + CGFloat(i % 5) * 0.08)
            let y = h * (0.58 + CGFloat(i) * 0.018)
            path.addRect(CGRect(x: x + phase * 14, y: y, width: 12 * sin(phase * .pi), height: 2))
        }
        return path
    }
}

private struct GrassTips: Shape {
    let time: Double

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        for i in 0..<18 {
            let x = i < 9 ? CGFloat(i) * 5 : rect.width - CGFloat(i - 8) * 5
            let y = rect.height * 0.95 - CGFloat(i * 7 % 13)
            let sway = CGFloat(sin(time * .pi / 2 + Double(i) * 0.4)).rounded() * 2
            path.addRect(CGRect(x: x, y: y, width: 3, height: 7))
            path.addRect(CGRect(x: x + sway, y: y - 5, width: 3, height: 5))
        }
        return path
    }
}

private struct Sparks: Shape {
    let time: Double
    let falling: Bool

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        for i in 0..<24 {
            let cycle = 12.0 + Double(i % 3) * 4
            let progress = (time / cycle + Double(i) * 0.382).truncatingRemainder(dividingBy: 1)
            let y = rect.height * CGFloat(falling ? progress : 1 - progress)
            let x = rect.width * CGFloat(i * 37 % 101) / 100 + CGFloat(sin(progress * 12)) * 11
            let size = CGFloat(2 + i % 3)
            path.addRect(CGRect(x: x, y: y, width: size, height: size))
        }
        return path
    }
}
