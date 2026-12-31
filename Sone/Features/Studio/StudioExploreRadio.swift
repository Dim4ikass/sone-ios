import SwiftUI

struct StudioExploreRadio: View {
    @EnvironmentObject private var store: RadioStore
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.isActiveTab) private var active
    @State private var attempt = 0
    @State private var options: RadioStation?

    private struct Request: Equatable {
        let section: RadioSection
        let query: String
        let attempt: Int
    }

    var body: some View {
        let request = Request(section: store.section, query: store.query, attempt: attempt)
        let stations = store.stations
        return StudioExplorePage(title: localization[.radio]) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(RadioSection.allCases, id: \.self) { section in
                        StudioPill(title: section.titleKey, selected: store.section == section) {
                            store.section = section
                        }
                    }
                }
            }
            StudioField(text: $store.query, prompt: .radioSearchPrompt)
            if !stations.isEmpty {
                LazyVStack(spacing: 0) {
                    ForEach(stations) { station in
                        HStack(spacing: 0) {
                            NavigationLink(value: AppRoute.studioStation(station)) {
                                StudioRow(title: station.name, subtitle: station.summary, current: station.id == radio.station?.id) {
                                    StationLogo(station: station, cornerRadius: Studio.radius, size: .row)
                                }
                            }
                            .buttonStyle(.pressable)
                            StudioStationPlay(station: station, large: false)
                        }
                        .onLongPressGesture(minimumDuration: 0.45) { options = station }
                        .accessibilityActions { Button(localization[.more]) { options = station } }
                    }
                }
            } else if store.isLoading {
                ProgressView()
            } else if store.hasFailed && store.section != .favorites {
                Text(localization[.radioFailed]).foregroundStyle(Studio.secondary)
                Button(localization[.tryAgain]) { attempt += 1 }.frame(minHeight: 44)
            } else if store.section == .favorites && store.favorites.isEmpty {
                Text(localization[.radioFavoritesEmptyText]).foregroundStyle(Studio.secondary)
            } else {
                Text(localization[.searchEmptyTitle]).foregroundStyle(Studio.secondary)
                if !store.query.isEmpty {
                    Button(localization[.clearSearch]) { store.query = "" }
                        .frame(minHeight: 44).foregroundStyle(Studio.green)
                }
            }
        }
        .sheet(item: $options) { StudioStationPanel(station: $0) }
        .task(id: active ? request : nil) {
            if active { await store.load() }
        }
    }
}

struct StudioExploreStation: View {
    @EnvironmentObject private var tints: StudioTints
    @Environment(\.visualsPaused) private var paused
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var store: RadioStore
    @EnvironmentObject private var radio: LiveRadioPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var motion = StudioCollectionMotion()
    @State private var sample: CoverTones?
    @State private var artwork: UIImage?
    @State private var options = false
    let station: RadioStation

    var body: some View {
        let others = Array(store.stations.lazy.filter { $0.id != station.id && $0.country == station.country }.prefix(2))
        return StudioScroll(placement: .navigation, onOffset: { motion.offset($0) }) {
            HStack(spacing: 8) {
                StudioButton(symbol: "chevron.left", title: .back) { dismiss() }
                    .background(Studio.surface, in: Circle())
                StudioCollectionTitle(motion: motion, title: station.name, queue: [], searching: false)
                StationStar(station: station)
            }
            .padding(.horizontal, 10)
        } content: {
            VStack(alignment: .leading, spacing: 12) {
                StudioStationArtwork(station: station, others: others, image: artwork, motion: motion)
                Text(station.name).font(.largeTitle.weight(.heavy)).accessibilityAddTraits(.isHeader)
                if !station.summary.isEmpty { Text(station.summary).foregroundStyle(Studio.secondary) }
                HStack(spacing: 12) {
                    if station.id == radio.station?.id, let key = radio.state.messageKey {
                        Text(localization[key]).font(.subheadline)
                    } else {
                        Text(localization[.radioLive]).font(.subheadline.weight(.semibold))
                    }
                    StudioButton(symbol: "ellipsis", title: .more) { options = true }
                    Spacer(minLength: 0)
                    StudioStationPlay(station: station, large: true)
                }
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { motion.action($0) }
                if !others.isEmpty {
                    Text(localization[.radio]).font(.headline.weight(.bold)).padding(.top, 20)
                    ForEach(others) { other in
                        HStack(spacing: 12) {
                            NavigationLink(value: AppRoute.studioStation(other)) {
                                HStack(spacing: 12) {
                                    StationLogo(station: other, cornerRadius: Studio.radius, size: .row)
                                        .frame(width: 48, height: 48)
                                    Text(other.name).lineLimit(2)
                                    Spacer(minLength: 0)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.pressable)
                            StudioStationPlay(station: other, large: false)
                        }
                        .frame(minHeight: 64)
                    }
                }
            }
            .padding(.horizontal, Studio.margin)
            .padding(.bottom, 20)
            .background(alignment: .top) {
                LinearGradient(colors: [StudioPalette.color(sample, at: 0.57), Studio.background],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 560).offset(y: -104)
            }
        }
        .background { Studio.background.ignoresSafeArea() }
        .sheet(isPresented: $options) { StudioStationPanel(station: station) }
        .task(id: !paused && phase == .active ? station.logo : nil) {
            guard !paused, phase == .active, let url = station.logo else { return }
            let key = StudioTints.Key.station(url)
            if let cached = tints.lookup(key), sample != cached { sample = cached }
            if artwork == nil {
                guard let image = await StationLogos.load(station, .full), !Task.isCancelled else { return }
                artwork = image
            }
            guard sample == nil, let image = artwork else { return }
            let value = await Task.detached(priority: .utility) { ColorSampler.sample(image)?.tones }.value
            guard let value, !Task.isCancelled else { return }
            tints.keep(value, for: key)
            sample = value
        }
    }
}

private struct StudioStationArtwork: View {
    let station: RadioStation
    let others: [RadioStation]
    let image: UIImage?
    let motion: StudioCollectionMotion

    var body: some View {
        GeometryReader { frame in
            let side = min(222, frame.size.width * 0.61)
            ZStack {
                ForEach(others) { other in
                    StationLogo(station: other, cornerRadius: 0, size: .card)
                        .frame(width: side * 0.72, height: side * 0.72)
                        .clipShape(Circle())
                        .offset(x: other.id == others.first?.id ? -side * 0.61 : side * 0.61, y: 16)
                }
                Image(uiImage: image ?? StationLogos.cached(station, .row) ?? PlaceholderArtwork.image(for: station))
                    .resizable().scaledToFill().frame(width: side, height: side).clipShape(Circle())
            }
            .frame(width: frame.size.width, height: frame.size.height)
            .modifier(StudioArtworkTransform(progress: motion.progress, shrink: 0.2, fade: 1))
        }
        .frame(height: 250)
        .accessibilityHidden(true)
    }
}

private struct StudioStationPlay: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    let station: RadioStation
    let large: Bool

    var body: some View {
        let playing = radio.station?.id == station.id && radio.isActive
        return Button { radio.play(station) } label: {
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.system(size: 20, weight: .bold)).foregroundStyle(large ? Color.black : Color.white)
                .frame(width: 48, height: 48).background(large ? Studio.green : Studio.surface, in: Circle())
        }
        .buttonStyle(.pressable(haptic: true))
        .accessibilityLabel(localization[playing ? .pause : .play])
    }
}
