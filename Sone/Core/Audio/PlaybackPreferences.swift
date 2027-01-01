import Combine
import Foundation

/// How fast the music plays. 1 is the original.
struct PlaybackSpeed: Equatable {
    static let range: ClosedRange<Double> = 0.5...2
    static let step = 0.05

    /// A value that the slider can show.
    static func rate(_ value: Double) -> Double {
        ((value * 20).rounded() / 20).clamped(to: range)
    }

    var rate = 1.0
    /// Like a record that turns slower or faster: the voices get deeper or higher.
    var changesPitch = false
}

/// How much data a song from the internet may need.
enum StreamQuality: String, CaseIterable, Identifiable, Comparable {
    case saver, standard, max

    var id: String { rawValue }

    var titleKey: L10nKey {
        switch self {
        case .saver: return .qualitySaver
        case .standard: return .qualityStandard
        case .max: return .qualityMax
        }
    }

    static func < (left: StreamQuality, right: StreamQuality) -> Bool {
        allCases.firstIndex(of: left) ?? 0 < allCases.firstIndex(of: right) ?? 0
    }
}

/// Settings of the playback that the Windows version does not have. They stay on this device and are not a part of
/// the backup.
@MainActor
final class PlaybackPreferences: ObservableObject {
    private enum Key: String, CaseIterable {
        case rate = "playback.rate"
        case changesPitch = "playback.changesPitch"
        case wifiQuality = "playback.quality.wifi"
        case cellularQuality = "playback.quality.cellular"
        case downloadsOnlyOnWiFi = "downloads.onlyWiFi"
        case cellularPrefetch = "playback.cellularPrefetch"
    }

    /// Similar songs follow when the queue ends. The setting lasts for this session.
    @Published var autoplays = true
    @Published var speed: PlaybackSpeed {
        didSet {
            save(speed.rate, .rate)
            save(speed.changesPitch, .changesPitch)
        }
    }
    @Published var wifiQuality: StreamQuality { didSet { save(wifiQuality.rawValue, .wifiQuality) } }
    @Published var cellularQuality: StreamQuality { didSet { save(cellularQuality.rawValue, .cellularQuality) } }
    @Published var downloadsOnlyOnWiFi: Bool { didSet { save(downloadsOnlyOnWiFi, .downloadsOnlyOnWiFi) } }
    @Published var cellularPrefetch: Bool { didSet { save(cellularPrefetch, .cellularPrefetch) } }

    nonisolated static var allowsCellularPrefetch: Bool {
        UserDefaults.standard.bool(forKey: Key.cellularPrefetch.rawValue)
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        func quality(_ key: Key) -> StreamQuality? {
            defaults.string(forKey: key.rawValue).flatMap(StreamQuality.init(rawValue:))
        }
        self.defaults = defaults
        speed = PlaybackSpeed(
            rate: PlaybackSpeed.rate(defaults.object(forKey: Key.rate.rawValue) as? Double ?? 1),
            changesPitch: defaults.bool(forKey: Key.changesPitch.rawValue)
        )
        wifiQuality = quality(.wifiQuality) ?? .max
        cellularQuality = quality(.cellularQuality) ?? .standard
        downloadsOnlyOnWiFi = defaults.bool(forKey: Key.downloadsOnlyOnWiFi.rawValue)
        cellularPrefetch = defaults.bool(forKey: Key.cellularPrefetch.rawValue)
    }

    /// For the slider.
    var rate: Double {
        get { speed.rate }
        set { speed.rate = PlaybackSpeed.rate(newValue) }
    }

    var changesPitch: Bool {
        get { speed.changesPitch }
        set { speed.changesPitch = newValue }
    }

    func reset() {
        autoplays = true
        speed = PlaybackSpeed()
        wifiQuality = .max
        cellularQuality = .standard
        downloadsOnlyOnWiFi = false
        cellularPrefetch = false
        for key in Key.allCases { defaults.removeObject(forKey: key.rawValue) }
    }

    private func save(_ value: Any, _ key: Key) {
        defaults.set(value, forKey: key.rawValue)
    }
}
