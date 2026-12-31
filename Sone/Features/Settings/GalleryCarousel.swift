import SwiftUI

/// A new finger may catch a spring, but only its own translation can commit a page.
@MainActor
final class GalleryMotion {
    let live = LiveValue()
    private var generation = 0
    private var landing: Int?
    private var origin: Int?
    private var grip: CGFloat = 0

    func begin(at index: Int) {
        generation += 1
        grip = landing == index ? min(1, max(-1, CGFloat(index) - live.value)) : 0
        landing = nil
        origin = index
    }

    func shift(_ translation: CGFloat, stride: CGFloat) -> CGFloat {
        guard let origin else { return 0 }
        return GalleryBounds.drag(translation, stride: stride, index: origin, held: grip * stride)
    }

    func finish(_ value: PanValue?, stride: CGFloat) -> Int? {
        guard let start = origin else { return nil }
        origin = nil
        guard let value else { return start }
        let step = GalleryBounds.step(value.translation.x, velocity: value.velocity.x, stride: stride)
        return GalleryBounds.destination(start, step: step)
    }

    func settle(at index: Int, animation: Animation?, update: () -> Void) {
        generation += 1
        let ticket = generation
        origin = nil
        landing = animation == nil ? nil : index
        withAnimation(animation, completionCriteria: .removed) {
            update()
        } completion: {
            if self.generation == ticket { self.landing = nil }
        }
    }
}

/// Keep drag updates local so the wallpaper strip and controls do not rebuild on every frame.
struct GalleryCarousel: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Binding var index: Int
    let motion: GalleryMotion
    let page: L10nKey
    let dark: Bool
    private let designs = GalleryBounds.choices
    @State private var drag: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let scale = max(0.1, min(1.22, proxy.size.width * 0.74 / 244))
            let stride = scale * 244 + 12
            ZStack {
                ForEach(designs.indices, id: \.self) { item in
                    let step = item - index
                    // The far neighbour peeks in before release. Keep its identity through the snap.
                    if abs(step) <= 2 {
                        let shift = CGFloat(step) * stride + drag
                        let distance = min(1, abs(shift) / max(1, stride))
                        Group {
                            if let style = designs[item] { DesignSample(design: style, page: page, dark: dark) }
                            else { StudioDesignSample(page: page) }
                        }
                            .scaleEffect(scale * (reduced ? 1 : 1 - distance * 0.065))
                            .opacity(1 - Double(distance) * 0.45)
                            .offset(x: shift)
                            .transition(.identity)
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .contentShape(Rectangle())
            .reports(CGFloat(index) - drag / stride, to: motion.live)
            .onChange(of: index) { _, _ in drag = 0 }
            .onChange(of: reduced) { _, _ in drag = 0 }
            .onChange(of: page) { _, _ in drag = 0 }
            .gesture(DirectionalPan(axis: .horizontal, isExclusive: true, canBegin: { _, _ in
                motion.begin(at: index)
                return true
            }, onChange: { value in
                guard !reduced else { return }
                drag = motion.shift(value.translation.x, stride: stride)
            }, onEnd: { value in
                guard let next = motion.finish(value, stride: stride) else { return }
                move(to: next, stride: stride, velocity: value?.velocity.x ?? 0)
            }))
        }
        .aspectRatio(244 / (374 * 0.74), contentMode: .fit)
        .frame(maxHeight: 462)
        .accessibilityHidden(true)
    }

    private func move(to next: Int, stride: CGFloat, velocity: CGFloat) {
        let distance = CGFloat(index - next) * stride - drag
        let snap = Motion.release(velocity: velocity, distance: distance, duration: 0.24)
        motion.settle(at: next, animation: reduced ? nil : snap) {
            drag = 0
            index = next
        }
    }
}
