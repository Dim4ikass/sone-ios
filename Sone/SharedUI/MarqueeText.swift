import SwiftUI

/// One line of text. If it is too long it waits a moment, runs through once and begins again, with soft edges.
/// A short text is as wide as it needs to be and stands still. Font and color come from outside.
struct MarqueeText: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.scenePhase) private var phase
    @Environment(\.visualsPaused) private var covered
    @State private var ticking = false

    private var running: Bool { isRunning && !covered && phase == .active }

    private let text: String
    private let isRunning: Bool

    @State private var room: CGFloat = 0
    @State private var length: CGFloat = 0
    @State private var start = Date()
    @State private var presented = LiveValue()
    @State private var measuredText: String?


    /// Points per second, slow enough to read along.
    private static let speed: Double = 32
    private static let pause: TimeInterval = 2.4
    /// Between the end of the text and its next beginning.
    private static let gap: CGFloat = 44
    private static let fade: CGFloat = 18

    /// - Parameter isRunning: False while nobody can see the text, so that it costs nothing.
    init(_ text: String, isRunning: Bool = true) {
        self.text = text
        self.isRunning = isRunning
    }

    var body: some View {
        let isLong = room > 0 && length > room + 1
        let isMoving = isLong && !reduceMotion
        Text(text)
            .lineLimit(1)
            .opacity(isMoving ? 0 : 1)
            .frame(maxWidth: isLong ? .infinity : nil, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { geometry in
                geometry.size.width
            } action: { width in
                room = width
            }
            .background(alignment: .leading) { ruler }
            .overlay(alignment: .leading) { if isMoving { strip } }
            .task(id: running && isMoving ? text : nil) {
                ticking = false
                if measuredText != text {
                    measuredText = text
                    presented.value = 0
                }
                guard running && isMoving else { return }
                let elapsed = Double(presented.value)
                start = Date().addingTimeInterval(-elapsed)
                if elapsed < Self.pause {
                    try? await Task.sleep(for: .seconds(Self.pause - elapsed))
                }
                guard !Task.isCancelled else { return }
                ticking = true
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
    }

    /// Never seen, only measured: the width without an end.
    private var ruler: some View {
        Text(text)
            .lineLimit(1)
            .fixedSize()
            .opacity(0)
            .onGeometryChange(for: CGFloat.self) { geometry in
                geometry.size.width
            } action: { width in
                length = width
            }
    }

    private var strip: some View {
        let distance = length + Self.gap
        return TimelineView(.animation(minimumInterval: ProcessInfo.processInfo.isLowPowerModeEnabled ? 1.0 / 30 : 1.0 / 60, paused: !running || !ticking)) { context in
            // The first paused frame reuses the actual last offset, even before a task resumes.
            let time = ticking && running ? context.date.timeIntervalSince(start) : Double(presented.value)
            let _ = presented.value = CGFloat(time)
            let place = Self.place(at: measuredText == text ? time : 0, distance: distance)
            HStack(spacing: Self.gap) {
                Text(text)
                Text(text)
            }
            .lineLimit(1)
            .fixedSize()
            .offset(x: -place)
            .frame(width: room, alignment: .leading)
            // At rest the first letter is not faded. The second copy arrives exactly where the first one began.
            .mask { edges(left: min(1, min(place, distance - place) / Self.fade)) }
        }
    }

    private func edges(left: CGFloat) -> some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(1 - left), .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.fade)
            Rectangle()
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.fade)
        }
    }

    private static func place(at time: TimeInterval, distance: CGFloat) -> CGFloat {
        let round = pause + Double(distance) / speed
        let moment = max(0, time).truncatingRemainder(dividingBy: round)
        return CGFloat(max(0, moment - pause) * speed)
    }
}
