import SwiftUI

/// Keep drag updates local so the wallpaper strip and controls do not rebuild on every frame.
struct GalleryCarousel: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Binding var index: Int
    let page: L10nKey
    let dark: Bool
    private let designs = GalleryBounds.choices
    @State private var drag: CGFloat = 0
    @State private var live = LiveValue()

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
            .reports(CGFloat(index) - drag / stride, to: live)
            .onChange(of: reduced) { _, _ in drag = 0 }
            .onChange(of: page) { _, _ in drag = 0 }
            .gesture(DirectionalPan(axis: .horizontal, isExclusive: true, canBegin: { _, _ in
                live.grab()
                return true
            }, onChange: { value in
                guard !reduced else { return }
                let x = (CGFloat(index) - live.grabbed) * stride + value.translation.x
                drag = GalleryBounds.drag(x, stride: stride, index: index)
            }, onEnd: { value in
                guard let value else { move(0); return }
                let x = reduced ? value.translation.x : drag
                let step = GalleryBounds.step(x, velocity: value.velocity.x, stride: stride)
                move(step, stride: stride, velocity: value.velocity.x)
            }))
        }
        .aspectRatio(244 / (374 * 0.74), contentMode: .fit)
        .frame(maxHeight: 462)
        .accessibilityHidden(true)
    }

    private func move(_ step: Int, stride: CGFloat = 0, velocity: CGFloat = 0) {
        let next = GalleryBounds.destination(index, step: step)
        let distance = CGFloat(index - next) * stride - drag
        let snap = Motion.release(velocity: velocity, distance: distance, duration: 0.24)
        withAnimation(reduced ? nil : snap) {
            drag = 0
            index = next
        }
    }
}
