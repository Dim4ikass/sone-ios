import Combine
import SwiftUI

/// Only the transform reads these values. The queue equality check, title formatting
/// and artwork lookups stay out of the continuous scroll path.
@MainActor final class StudioFraction: ObservableObject {
    @Published private(set) var value: CGFloat = 0

    func set(_ next: CGFloat) {
        if value != next { value = next }
    }
}

struct StudioArtworkTransform: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject var progress: StudioFraction
    var shrink: CGFloat = 0.22
    var fade: Double = 0.92

    func body(content: Content) -> some View {
        content
            .scaleEffect(reduced ? 1 : 1 - shrink * progress.value)
            .opacity(1 - fade * Double(progress.value))
    }
}

@MainActor
final class StudioCollectionMotion: ObservableObject {
    let progress = StudioFraction()
    @Published private(set) var compact = false
    private var pull = StudioCollectionPull()
    private var edge: CGFloat?
    private var playY: CGFloat?

    func offset(_ y: CGFloat) {
        progress.set(StudioCollectionPull.collapse(y, height: 250))
        pull.update(y)
    }

    func beginPull() { pull.begin() }
    func finishPull() -> Bool { pull.finish() }

    func header(_ y: CGFloat) { edge = y; update() }
    func action(_ y: CGFloat) { playY = y; update() }

    private func update() {
        guard let edge, let playY else { return }
        let needed = playY < edge
        if compact != needed { compact = needed }
    }
}

struct StudioCollectionTitle: View {
    @ObservedObject var motion: StudioCollectionMotion
    let title: String
    let queue: [Track]
    let searching: Bool
    var radioSource: RadioSource? = nil
    var isMix = false

    var body: some View {
        let compact = searching || motion.compact
        HStack(spacing: 8) {
            if searching {
                Text(title).font(.headline.weight(.bold)).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .scrollingTitle()
            } else {
                Spacer(minLength: 0)
            }
            if compact && !queue.isEmpty {
                StudioCollectionPlay(queue: queue, side: 44, radioSource: radioSource, isMix: isMix)
            }
        }
        .frame(minHeight: 48)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { motion.header($0) }
    }
}

struct StudioCollectionPlay: View {
    @Environment(\.engine) private var audio
    @EnvironmentObject private var focus: PlaybackFocus
    @EnvironmentObject private var localization: LocalizationManager
    let queue: [Track]
    let side: CGFloat
    let radioSource: RadioSource?
    let isMix: Bool

    var body: some View {
        let current = focus.trackID != nil && audio?.radioSource == radioSource &&
            (radioSource != nil || audio?.queue.list == queue)
        let playing = current && focus.isPlaying
        PlaybackButton {
            if current { audio?.togglePlayPause() }
            else if let first = queue.first {
                StudioCollectionPlayback.play(first, in: queue, using: audio, source: radioSource, isMix: isMix)
            }
        } label: {
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.system(size: 20, weight: .bold)).foregroundStyle(Color.black)
                .frame(width: side, height: side)
                .background(Studio.green, in: Circle())
        }
        .accessibilityLabel(localization[playing ? .pause : .play])
    }
}

/// Keep the placeholder's size when the button moves into the top bar.
struct StudioCollectionPlaySlot: View {
    @ObservedObject var motion: StudioCollectionMotion
    let queue: [Track]
    let radioSource: RadioSource?
    var isMix = false

    var body: some View {
        ZStack {
            if !motion.compact && !queue.isEmpty {
                StudioCollectionPlay(queue: queue, side: 48, radioSource: radioSource, isMix: isMix)
            }
        }
        .frame(width: 48, height: 48)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { motion.action($0) }
    }
}

struct StudioCollectionHero: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var recommendations: RecommendationStore
    @EnvironmentObject private var router: AppRouter
    let motion: StudioCollectionMotion
    let model: StudioCollectionData
    let total: TimeInterval?
    let loading: Bool
    let portraitHeight: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let profile = model.profile {
                ArtistPortrait(name: model.title, page: profile, height: portraitHeight, studio: true)
                    .padding(.horizontal, -Studio.margin)
            } else {
                artwork
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: 250, maxHeight: 250)
                    .modifier(StudioArtworkTransform(progress: motion.progress))
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(model.list == nil && model.picture == nil)
                    .padding(.bottom, 12)
                Text(model.title)
                    .font(model.isMix || model.radioSource != nil ? .largeTitle.weight(.heavy) : .title2.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let artist = model.artist, !model.artistPage {
                Button(artist.name) { router.open(.artist(artist)) }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.pressable)
                    .frame(minHeight: 44)
            }
            if !model.description.isEmpty {
                Text(model.description).font(.subheadline).foregroundStyle(Studio.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !model.artistPage {
                Text(String(format: localization[.trackCount], model.count) + (total.map { " · " + $0.playbackText } ?? ""))
                    .font(.footnote).monospacedDigit().foregroundStyle(Studio.secondary)
                    .opacity(loading ? 0 : 1)
            }
        }
        .padding(.top, model.artistPage ? 0 : 4)
    }

    @ViewBuilder private var artwork: some View {
        if let smart = model.smart {
            SmartArtwork(list: smart)
        } else if let list = model.list {
            StudioPlaylistArt(list: list, radius: Studio.radius, size: .full)
                .modifier(PreviewArtwork(art: library.art(of: list), title: list.title))
        } else if model.favorites {
            StudioFavoriteArt()
        } else if case .artist(let name, let id)? = model.radioSource {
            let key = Credits.key(name)
            let address = recommendations.subscriptions.first { $0.key == key }?.portraitURL
            StudioHomePortrait(link: ArtistLink(name: name, deezerID: id), address: address)
        } else if loading {
            CoverSkeleton().clipShape(RoundedRectangle(cornerRadius: Studio.radius))
        } else if (model.isMix || model.radioSource != nil) && model.tracks.count >= 3 {
            GeometryReader { frame in
                let side = frame.size.width * 0.65
                ZStack {
                    ForEach([1, 2, 0], id: \.self) { i in
                        let width = i == 0 ? side : side * 0.84
                        let shift: CGFloat = i == 0 ? 0 : (i == 1 ? -1 : 1)
                        StudioCover(track: model.tracks[i], size: .card)
                            .frame(width: width, height: width).clipShape(Circle())
                            .offset(x: shift * side * 0.52, y: i == 0 ? -side * 0.2 : side * 0.12)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else if let track = model.picture {
            StudioCover(track: track, size: .full)
                .clipShape(RoundedRectangle(cornerRadius: Studio.radius))
                .modifier(PreviewArtwork(art: CoverArt(track), title: model.title))
        } else {
            ZStack {
                Studio.surface
                Image(systemName: "music.note.list").font(.largeTitle).foregroundStyle(Studio.secondary)
            }
            .clipShape(RoundedRectangle(cornerRadius: Studio.radius))
        }
    }
}

/// Sample the existing artwork without mutating the currently playing track's palette.
struct StudioCollectionWash: View {
    @Environment(\.visualsPaused) private var paused
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @EnvironmentObject private var tints: StudioTints
    let track: Track?
    var custom: String? = nil
    @State private var tones: CoverTones?

    var body: some View {
        let key = StudioTints.Key.artwork(custom: custom, cover: track?.coverKey)
        LinearGradient(colors: [StudioPalette.color(tones, at: 0.57), Studio.background],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: 560)
            .offset(y: -104)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: !paused && phase == .active ? key : nil) {
                guard !paused, phase == .active else { return }
                if let existing = tints.lookup(key) {
                    if tones != existing { tones = existing }
                    return
                }
                guard custom != nil || track?.coverKey != nil else { tones = nil; return }
                let sample = await Self.sample(track: track, custom: custom)
                guard !Task.isCancelled else { return }
                if let sample { tints.keep(sample, for: key) }
                if tones != sample {
                    withAnimation(reduced ? nil : Motion.cover) { tones = sample }
                }
            }
    }

    private nonisolated static func sample(track: Track?, custom: String?) async -> CoverTones? {
        if let custom, let image = PlaylistCoverStore.image(custom, .full) {
            return ColorSampler.sample(image)?.tones
        }
        guard let track else { return nil }
        if let image = track.cachedArtwork(.card) { return ColorSampler.sample(image)?.tones }
        guard let image = await track.loadArtwork(.full, pause: .milliseconds(120)), !Task.isCancelled else { return nil }
        return ColorSampler.sample(image)?.tones
    }
}
