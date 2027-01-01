import SwiftUI

/// A missing portrait has a stable, artist-specific fallback in both player shells.
struct ArtistMonogram: View {
    @Environment(\.colorScheme) private var scheme
    let name: String

    var body: some View {
        let initials = name.split(separator: " ").prefix(2).compactMap(\.first)
        ZStack {
            Circle().fill(scheme == .dark ? RGB(0x303644).color : RGB(0xE0E5EF).color)
            Text(String(initials).uppercased())
                .font(.title.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.5)
                .foregroundStyle(scheme == .dark ? Color.white : Color.black)
                .padding(8)
        }
        .accessibilityHidden(true)
    }
}

/// The caption grows independently of the visible portrait, including at large Dynamic Type sizes.
struct ArtistPortrait: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var index = 0
    @State private var drag: CGFloat = 0

    let name: String
    let slides: [Track?]
    let fans: Int64
    let height: CGFloat
    let scroll: ArtistScroll?
    let studio: Bool

    init(name: String, page: ArtistPage?, height: CGFloat, scroll: ArtistScroll? = nil, studio: Bool = false) {
        self.name = name
        self.slides = Self.images(page: page, name: name)
        self.fans = page?.artist?.fans ?? 0
        self.height = height
        self.scroll = scroll
        self.studio = studio
    }

    nonisolated static func clearHeight(in viewport: CGFloat) -> CGFloat {
        max(128, viewport / 3)
    }

    private static func images(page: ArtistPage?, name: String) -> [Track?] {
        let portrait = page?.portrait.map { Track.picture($0, seed: name) }
        var result: [Track?] = [portrait]
        guard let page, page.complete else { return result }
        var keys = Set([portrait?.coverKey].compactMap { $0 })
        func append(_ track: Track) {
            if let key = track.coverKey, keys.insert(key).inserted { result.append(track) }
        }
        for release in page.releases.prefix(12) {
            append(.picture(release.cover, seed: release.title))
            if result.count >= 5 { return result }
        }
        for track in page.library.prefix(20) {
            append(track)
            if result.count >= 5 { break }
        }
        return result
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: height).allowsHitTesting(false)
            caption(count: slides.count)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, studio ? Studio.margin : Metrics.margin)
                .padding(.top, 22)
                .padding(.bottom, 66)
        }
        .background {
            GeometryReader { frame in
                if let scroll {
                    picture(size: frame.size)
                        .modifier(ArtistParallax(scroll: scroll))
                        .modifier(ArtistStretch(scroll: scroll, height: height))
                } else {
                    picture(size: frame.size)
                }
            }
            .overlay { captionBlur.padding(.top, max(0, height - 48)) }
            // Only the image and the material taper away. The solid color below is
            // the actual page, and the name and fan count remain fully opaque.
            .mask {
                VStack(spacing: 0) {
                    Color.white
                    LinearGradient(colors: [.white, .white.opacity(0.97), .white.opacity(0.90),
                                            .white.opacity(0.78), .white.opacity(0.63), .white.opacity(0.43),
                                            .white.opacity(0.22), .white.opacity(0.06), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 148)
                }
            }
        }
        .clipped()
        .onChange(of: slides.count) { _, count in
            if index >= count { move(0, count: count) }
        }
    }

    /// Only sample pixels inside the lower band of the gallery. The mask travels with the caption.
    private var captionBlur: some View {
        Rectangle().fill(Material.ultraThin)
            .environment(\.colorScheme, .dark)
            .overlay { Color.black.opacity(0.54) }
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .white], startPoint: .top, endPoint: .bottom)
                        .frame(height: 88)
                    Color.white
                }
            }
            .allowsHitTesting(false)
    }

    @ViewBuilder private func picture(size: CGSize) -> some View {
        let width = max(1, size.width)
        let side = max(width, size.height)
        let gallery = ZStack {
            ForEach(slides.indices, id: \.self) { item in
                if abs(item - index) <= 1 {
                    slide(item, side: side)
                        .frame(width: width, height: size.height)
                        .clipped()
                        .offset(x: CGFloat(item - index) * width + drag)
                }
            }
        }
        .frame(width: width, height: size.height)
        .clipped()
        .contentShape(Rectangle())
        .gesture(paging(width: width, count: slides.count))
        if slides.indices.contains(index), let track = slides[index] {
            gallery.accessibilityElement(children: .ignore)
                .modifier(PreviewArtwork(art: CoverArt(track), title: name))
        } else {
            gallery.accessibilityHidden(true)
        }
    }

    @ViewBuilder private func slide(_ item: Int, side: CGFloat) -> some View {
        if let track = slides[item] {
            CoverView(track: track, cornerRadius: 0, size: .full, deferLoading: item != index && drag == 0,
                      portraitName: item == 0 ? name : nil)
                .frame(width: side, height: side)
        } else {
            RGB(0x303644).color.overlay {
                ArtistMonogram(name: name).frame(width: height * 0.6, height: height * 0.6)
            }
        }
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
            Text(name).font(.largeTitle.weight(studio ? .heavy : ActiveDesign.tokens.titleWeight))
                .tracking(ActiveDesign.tokens.titleTracking)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if fans > 0 {
                Text(String(format: localization[.artistFans], fans.formatted(.number.notation(.compactName).locale(localization.locale))))
                    .font(.subheadline.weight(.medium))
            }
        }
        .foregroundStyle(Color.white)
        .shadow(color: Color.black.opacity(0.86), radius: 2)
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
