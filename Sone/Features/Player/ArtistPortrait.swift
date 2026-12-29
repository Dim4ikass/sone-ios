import SwiftUI

/// The first image is the artist's catalog photo. Subsequent slides show actual releases.
struct ArtistPortrait: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var index = 0
    @State private var drag: CGFloat = 0

    let name: String
    let slides: [Track]
    let fans: Int64
    /// Height below the bars of the system.
    let height: CGFloat
    /// The picture goes on by this much behind the status bar and the navigation bar.
    let topInset: CGFloat
    let scroll: ArtistScroll

    init(name: String, page: ArtistPage?, height: CGFloat, topInset: CGFloat, scroll: ArtistScroll) {
        self.name = name
        self.slides = Self.images(page: page, name: name)
        self.fans = page?.artist?.fans ?? 0
        self.height = height
        self.topInset = topInset
        self.scroll = scroll
    }

    private var fullHeight: CGFloat { height + topInset }

    /// A place in the part below the bars, as a place in the whole picture.
    private func stop(_ location: CGFloat) -> CGFloat { (topInset + location * height) / fullHeight }

    private static func images(page: ArtistPage?, name: String) -> [Track] {
        guard let page else { return [] }
        var result: [Track] = []
        var keys = Set<String>()
        func append(_ track: Track) {
            if let key = track.coverKey, keys.insert(key).inserted { result.append(track) }
        }
        if let artist = page.artist { append(.picture(artist.photo, seed: name)) }
        for release in page.releases.prefix(12) {
            append(.picture(release.cover, seed: release.title))
            if result.count >= 5 { return result }
        }
        for track in page.library.prefix(20) {
            append(track)
            if result.count >= 5 { break }
        }
        return result.isEmpty ? [.picture(nil, seed: name)] : result
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            GeometryReader { geo in
                let width = geo.size.width
                let side = max(width, fullHeight)
                let focus = ArtworkFocus(side: side, height: fullHeight, header: topInset, caption: topInset + height * 0.72)
                ZStack {
                    if slides.isEmpty { CoverSkeleton() }
                    ForEach(slides.indices, id: \.self) { item in
                        if abs(item - index) <= 1 {
                            CoverView(track: slides[item], cornerRadius: 0, edgeFocus: focus)
                                .frame(width: side, height: side)
                                .frame(width: width, height: fullHeight)
                                .clipped()
                                .offset(x: CGFloat(item - index) * width + drag)
                        }
                    }
                }
                // Only the pictures move, the shade and the fade stay with the text.
                .modifier(ArtistParallax(scroll: scroll))
                .frame(width: width, height: fullHeight)
                .clipped()
                .overlay {
                    LinearGradient(stops: [
                        .init(color: .black.opacity(0.38), location: 0),
                        .init(color: .black.opacity(0.24), location: stop(0)),
                        .init(color: .clear, location: stop(0.21)),
                        .init(color: .clear, location: stop(0.43)),
                        .init(color: .black.opacity(0.17), location: stop(0.60)),
                        .init(color: .black.opacity(0.68), location: stop(0.84)),
                        .init(color: .black.opacity(0.76), location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
                // Opaque up to the edge of the display, the picture only fades out below.
                .mask {
                    LinearGradient(stops: [
                        .init(color: .white, location: 0),
                        .init(color: .white, location: stop(0.59)),
                        .init(color: .white.opacity(0.86), location: stop(0.72)),
                        .init(color: .white.opacity(0.42), location: stop(0.87)),
                        .init(color: .white.opacity(0.06), location: stop(0.96)),
                        .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
                .modifier(ArtistStretch(scroll: scroll, height: fullHeight))
                .contentShape(Rectangle())
                .gesture(paging(width: width, count: slides.count))
                .accessibilityHidden(true)
            }
            caption(count: slides.count)
                .allowsHitTesting(false)
        }
        .frame(height: fullHeight)
    }

    private func caption(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<count, id: \.self) { item in
                        Capsule().fill(Color.white.opacity(item == index ? 1 : 0.46))
                            .frame(width: item == index ? 22 : 6, height: 6)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(name)
                .accessibilityValue("\(index + 1) / \(count)")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: move(1, count: count)
                    case .decrement: move(-1, count: count)
                    @unknown default: break
                    }
                }
            }
            Text(name).font(.largeTitle.weight(.bold)).lineLimit(2)
                .minimumScaleFactor(0.65)
                .accessibilityAddTraits(.isHeader)
            if fans > 0 {
                Text(String(format: localization[.artistFans], fans.formatted(.number.notation(.compactName).locale(localization.locale))))
                    .font(.subheadline)
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.85), radius: 4, y: 1)
        .padding(.horizontal, Metrics.margin)
        .padding(.bottom, height * 0.075)
    }

    private func paging(width: CGFloat, count: Int) -> DirectionalPan {
        DirectionalPan(axis: .horizontal, isExclusive: true, canBegin: { value, _ in
            count > 1 && value.screenStart.x > 32
        }, onChange: { value in
            guard !reduced else { return }
            let x = value.translation.x
            let edge = (index == 0 && x > 0) || (index == count - 1 && x < 0)
            drag = max(-width, min(width, x)) * (edge ? 0.15 : 1)
        }, onEnd: { value in
            guard let value else { move(0, count: count); return }
            let x = value.translation.x + value.velocity.x * 0.12
            move(abs(x) > width * 0.24 ? (x < 0 ? 1 : -1) : 0, count: count)
        })
    }

    private func move(_ step: Int, count: Int) {
        withAnimation(reduced ? nil : Motion.smooth) {
            drag = 0
            index = max(0, min(count - 1, index + step))
        }
    }
}
