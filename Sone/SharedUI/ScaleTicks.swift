import SwiftUI

/// The marks of a ruler, for the designs with scales. Long marks reach across the frame, short ones half of the way.
struct ScaleTicks: Shape {
    let axis: Axis
    /// Spaces between the marks. There is one mark more than that.
    let steps: Int
    /// Every so many steps the mark is long, beginning with the first one.
    let longEvery: Int

    init(_ axis: Axis = .horizontal, steps: Int, longEvery: Int) {
        self.axis = axis
        self.steps = max(1, steps)
        self.longEvery = max(1, longEvery)
    }

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        let isHorizontal = axis == .horizontal
        // The first and the last mark lie completely inside.
        let way = (isHorizontal ? rect.width : rect.height) - 1
        let reach = isHorizontal ? rect.height : rect.width
        guard way > 0 else { return path }
        for step in 0...steps {
            let place = way * CGFloat(step) / CGFloat(steps)
            let length = step % longEvery == 0 ? reach : reach * 0.5
            path.addRect(
                isHorizontal
                    ? CGRect(x: rect.minX + place, y: rect.minY, width: 1, height: length)
                    : CGRect(x: rect.midX - length / 2, y: rect.minY + place, width: length, height: 1)
            )
        }
        return path
    }
}

/// A ruler that is filled up to a needle.
struct ScaleBar: View {
    /// From 0 to 1.
    let fraction: Double
    let steps: Int
    let longEvery: Int
    var height: CGFloat = 14
    /// The needle grows under a finger.
    var isHeld = false

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let place = (width - 2) * min(1, max(0, fraction))
            ZStack(alignment: .topLeading) {
                ticks.fill(Color.primary.opacity(0.3))
                ticks.fill(.tint).mask(alignment: .leading) { Rectangle().frame(width: place + 1) }
                Capsule()
                    .fill(.tint)
                    .frame(width: 2, height: height + (isHeld ? 14 : 8))
                    .offset(x: place, y: isHeld ? -7 : -4)
            }
        }
        .frame(height: height)
    }

    private var ticks: ScaleTicks { ScaleTicks(steps: steps, longEvery: longEvery) }
}
