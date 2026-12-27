import SwiftUI

/// Shows the driving mode above the player, and tells it when the app comes to the screen or leaves it.
struct CarModeLayer: View {
    @EnvironmentObject private var car: CarModeController
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // The stack is there even without a screen in it, so the changes of the phase always arrive.
        ZStack {
            if car.isPresented { CarModeScreen().transition(.opacity) }
        }
        .animation(Motion.smooth, value: car.isPresented)
        .onChange(of: scenePhase, initial: true) { _, phase in
            // The control center only makes the app inactive, the display stays awake under it.
            if phase != .inactive { car.setActive(phase == .active) }
        }
    }
}

/// The driving mode: one screen with little on it, and everything on it is large. It covers the whole app.
struct CarModeScreen: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var car: CarModeController
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var stations: RadioStore
    @EnvironmentObject private var theme: ThemeManager

    /// Nil for the player.
    @State private var list: CarList?
    @State private var night = UserDefaults.standard.bool(forKey: "car.night")

    init() {}

    var body: some View {
        GeometryReader { screen in
            let isWide = screen.size.width > screen.size.height
            VStack(spacing: isWide ? 8 : 14) {
                header
                Group {
                    if let list {
                        CarListView(list: list) { self.list = nil }.id(list)
                    } else if isWide {
                        widePlayer
                    } else {
                        player
                    }
                }
                .transition(.opacity)
                tabs
            }
            .padding(.horizontal, CarStyle.margin)
            .padding(.top, 2)
            .padding(.bottom, 8)
            // A tall phone is used to its full height, the limits are for the tablet.
            .frame(maxWidth: isWide ? 900 : 500, maxHeight: 940)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background {
            if night {
                Color.black.ignoresSafeArea()
            } else {
                MilkCoverGradient().overlay { Color.black.opacity(0.62) }.ignoresSafeArea()
            }
        }
        .environment(\.colorScheme, .dark)
        .tint(theme.accent(for: .dark))
        .onChange(of: night) { _, value in UserDefaults.standard.set(value, forKey: "car.night") }
        .animation(Motion.smooth, value: list)
        // The buttons go through the stations, so the list has to be there.
        .task(id: radio.station == nil) { if radio.station != nil { await stations.loadForCar() } }
        .accessibilityAddTraits(.isModal)
    }

    // MARK: - Parts

    private var header: some View {
        HStack(spacing: 9) {
            Button { car.close() } label: {
                Label(localization[.carExit], systemImage: "xmark")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 15)
                    .frame(height: 48)
                    .background(CarStyle.surface, in: ControlShape())
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable(haptic: true))
            Spacer(minLength: 0)
            Button { night.toggle() } label: {
                Image(systemName: night ? "moon.fill" : "moon")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .foregroundStyle(.white)
            .accessibilityLabel(localization[.driveNight])
            .accessibilityAddTraits(night ? .isSelected : [])
            OutputPill()
        }
    }

    private var player: some View {
        VStack(spacing: 18) {
            cover
            titleRow
            transport
        }
        .padding(.bottom, 6)
    }

    /// The cover beside the controls, when there is no height to stack them.
    private var widePlayer: some View {
        HStack(spacing: 24) {
            cover
            VStack(spacing: 16) {
                titleRow
                transport
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// Takes the space that the controls leave.
    private var cover: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height, 420)
            Group {
                if let station = radio.station {
                    StationLogo(station: station, cornerRadius: Metrics.panelRadius)
                } else {
                    CoverView(track: audio.currentTrack, cornerRadius: Metrics.panelRadius, showsProgress: true)
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minHeight: 80)
    }

    /// The opinion about the song stands at both sides of its name, far from the transport.
    private var titleRow: some View {
        HStack(spacing: 8) {
            Group {
                if radio.station == nil, let track = audio.currentTrack {
                    DislikeButton(track: track, skips: true, driving: true)
                } else {
                    // Keeps the name in the middle.
                    Color.clear.frame(height: 64)
                }
            }
            .frame(width: 60)
            titles
            likeButton.frame(width: 60)
        }
    }

    private var titles: some View {
        VStack(spacing: 4) {
            MarqueeText(title)
                .font(.system(size: 24, weight: .heavy))
                .foregroundStyle(.white)
            MarqueeText(subtitle)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(CarStyle.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var title: String {
        if let station = radio.station { return station.name }
        return audio.currentTrack.map { localization.title(of: $0) } ?? localization[.nothingPlaying]
    }

    private var subtitle: String {
        if let station = radio.station {
            if let key = radio.state.messageKey { return localization[key] }
            return station.summary.isEmpty ? localization[.radio] : station.summary
        }
        return audio.currentTrack.map { localization.artist(of: $0) } ?? " "
    }

    private var transport: some View {
        HStack(spacing: 8) {
            CarButton(
                symbolName: "backward.fill", title: localization[.previousTrack],
                iconSize: 38, height: 104, isEnabled: canSkip(-1)
            ) { skip(-1) }
            CarButton(
                symbolName: isActive ? "pause.fill" : "play.fill", title: localization[isActive ? .pause : .play],
                iconSize: 44, height: 104, isProminent: true,
                isEnabled: radio.station != nil || audio.currentTrack != nil
            ) {
                if radio.station != nil { radio.togglePlayPause() } else { audio.togglePlayPause() }
            }
            CarButton(
                symbolName: "forward.fill", title: localization[.nextTrack],
                iconSize: 38, height: 104, isEnabled: canSkip(1)
            ) { skip(1) }
        }
    }

    private var likeButton: some View {
        CarButton(
            symbolName: isLiked ? "heart.fill" : "heart", title: localization[isLiked ? .unlike : .like],
            iconSize: 29, height: 64, tint: isLiked ? theme.accent(for: .dark) : nil,
            isEnabled: radio.station != nil || audio.currentTrack != nil
        ) {
            if let station = radio.station {
                stations.toggleFavorite(station)
            } else if let track = audio.currentTrack {
                Task { await library.toggle(track.id) }
            }
        }
        .allowsHitTesting(!library.isBusy)
        .sensoryFeedback(.success, trigger: isLiked)
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(CarList.allCases, id: \.self) { item in
                CarTab(title: localization[item.titleKey], symbolName: item.symbolName, isSelected: list == item) {
                    list = list == item ? nil : item
                }
            }
        }
        .padding(4)
        .background(CarStyle.surface, in: ControlShape())
    }

    // MARK: - Track or station

    private var isActive: Bool { radio.station != nil ? radio.isActive : audio.isActive }

    private var isLiked: Bool {
        if let station = radio.station { return stations.isFavorite(station) }
        return audio.currentTrack.map { library.data.favorites.contains($0.id) } ?? false
    }

    private func canSkip(_ step: Int) -> Bool {
        if radio.station != nil { return stations.carStations.count > 1 }
        return step < 0 ? audio.currentTrack != nil : audio.canSkipForward
    }

    /// The radio has no next song, but a next station.
    private func skip(_ step: Int) {
        guard let station = radio.station else {
            if step < 0 { audio.skipBack() } else { audio.skipForward() }
            return
        }
        let all = stations.carStations
        guard all.count > 1 else { return }
        let place = all.firstIndex { $0.id == station.id } ?? (step < 0 ? 0 : -1)
        radio.play(all[(place + step + all.count) % all.count])
    }
}
