import SwiftUI

/// Square picture of a station. Without a logo it shows the drawn one.
struct StationLogo: View {
    let station: RadioStation
    var cornerRadius: CGFloat = Metrics.coverRadius
    var size = CoverImageCache.Size.full

    @State private var held = HeldImage()
    @State private var arrivals = 0

    var body: some View {
        // The holder tells nobody about its changes, this number does.
        let _ = arrivals
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Image(uiImage: picture)
                    .resizable()
                    .scaledToFill()
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5) }
            .accessibilityHidden(true)
            .task(id: station.id) {
                guard let logo = station.logo, !size.sharp.contains(where: { ImageMemory.image(logo, $0) != nil }),
                      let image = await StationLogos.load(station, size), !Task.isCancelled else { return }
                held.hold(image, for: station.id)
                withAnimation(Motion.cover) { arrivals += 1 }
            }
            .onDisappear { held.release() }
    }

    private var picture: UIImage {
        if held.image(for: station.id) == nil, let cached = StationLogos.cached(station, size) {
            held.hold(cached, for: station.id)
        }
        return held.image(for: station.id) ?? PlaceholderArtwork.image(for: station)
    }
}

/// Red while the station is on the air, gray while it rests.
struct LiveBadge: View {
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var localization: LocalizationManager

    var body: some View {
        let isOnAir = radio.state == .playing
        HStack(spacing: 5) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .symbolEffect(.variableColor.iterative, isActive: isOnAir)
            Text(localization[.radioLive])
        }
        .font(.caption2.weight(.heavy))
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(isOnAir ? Color.red : Color.gray, in: Capsule())
        .animation(Motion.snappy, value: isOnAir)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// Starts and pauses the station. Looks like `PlayPauseButton`.
struct RadioPlayButton: View {
    @EnvironmentObject private var radio: LiveRadioPlayer
    @EnvironmentObject private var localization: LocalizationManager

    private let iconSize: CGFloat
    private let targetSize: CGFloat

    init(iconSize: CGFloat = 22, targetSize: CGFloat = Metrics.touchTarget) {
        self.iconSize = iconSize
        self.targetSize = targetSize
    }

    var body: some View {
        Button {
            radio.togglePlayPause()
        } label: {
            Image(systemName: radio.isActive ? "pause.fill" : "play.fill")
                .font(.system(size: iconSize, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .offset(x: radio.isActive ? 0 : Metrics.playShift(iconSize))
                .frame(width: targetSize, height: targetSize)
                .contentShape(Circle())
        }
        .buttonStyle(.control)
        .accessibilityLabel(localization[radio.isActive ? .pause : .play])
    }
}

/// Star that keeps a station among the favorites.
struct StationStar: View {
    @EnvironmentObject private var stations: RadioStore
    @EnvironmentObject private var localization: LocalizationManager

    let station: RadioStation

    var body: some View {
        let isFavorite = stations.isFavorite(station)
        Button { withAnimation(Motion.smooth) { stations.toggleFavorite(station) } } label: {
            Image(systemName: isFavorite ? "star.fill" : "star")
                .font(.system(size: 18, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isFavorite ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.pressable)
        .sensoryFeedback(.impact(weight: .medium), trigger: isFavorite)
        .accessibilityLabel(localization[isFavorite ? .radioRemoveFavorite : .radioAddFavorite])
    }
}

/// The way to the radio from the search page.
struct RadioTile: View {
    @EnvironmentObject private var localization: LocalizationManager

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
        NavigationLink(value: AppRoute.category(.radio)) {
            HStack(spacing: Metrics.gap) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(localization[.radio]).font(.headline)
                    Text(localization[.radioHint]).font(.caption).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(Metrics.gap)
            .frame(minHeight: 64)
            .contentShape(shape)
            .glassSurface(in: shape)
        }
        .buttonStyle(.pressable(haptic: true))
    }
}

extension LiveRadioPlayer.State {
    /// Nil while there is nothing to explain.
    var messageKey: L10nKey? {
        switch self {
        case .connecting: return .radioConnecting
        case .failed: return .radioStationFailed
        case .paused: return .statePaused
        case .interrupted: return .stateInterrupted
        case .idle, .playing: return nil
        }
    }
}
