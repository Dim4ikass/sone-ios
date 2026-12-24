import Foundation

/// Gains of the ten bands and the level in front of them, all in decibels.
struct EqualizerCurve: Equatable, Codable {
    /// The first band is a low shelf, the last one a high shelf, the others are one octave wide.
    static let frequencies: [Double] = [32, 64, 125, 250, 500, 1_000, 2_000, 4_000, 8_000, 16_000]
    static let bandRange: ClosedRange<Double> = -12...12
    static let preampRange: ClosedRange<Double> = -24...6
    static let flat = EqualizerCurve(preamp: 0, bands: Array(repeating: 0, count: frequencies.count))

    var preamp: Double
    var bands: [Double]
}

/// The presets of Sone for Windows 1.0.0 with the same IDs and values, see `audio/eq.rs` there.
enum EqualizerPreset: String, CaseIterable, Identifiable, Codable {
    case music
    case bassBoosted = "bass_boosted"
    case club
    case vocal
    case electronic
    case rock
    case lateNight = "late_night"
    /// The user's own curve.
    case custom

    var id: String { rawValue }

    /// Nil for `custom`.
    var curve: EqualizerCurve? {
        switch self {
        case .music:
            return .flat
        case .bassBoosted:
            return EqualizerCurve(preamp: -7.5, bands: [10, 9, 6, 2, -1, 0, 0, 1, 2, 1.5])
        case .club:
            return EqualizerCurve(preamp: -5, bands: [7, 6, 3.5, 1, -1.5, 0, 1.5, 3, 4, 2.5])
        case .vocal:
            return EqualizerCurve(preamp: -2.5, bands: [-2, -1.5, 0, 1.5, 3, 4, 3.5, 2, 1, 0])
        case .electronic:
            return EqualizerCurve(preamp: -4.5, bands: [6, 5, 2, -1, -2, 0, 1.5, 3.5, 4.5, 4])
        case .rock:
            return EqualizerCurve(preamp: -3, bands: [4, 3, 1.5, -1, -1.5, 0.5, 2.5, 3.5, 3, 2])
        case .lateNight:
            return EqualizerCurve(preamp: -1, bands: [3, 2, 1, 0, 0, -0.5, -1, -2, -3, -3.5])
        case .custom:
            return nil
        }
    }

    var titleKey: L10nKey {
        switch self {
        case .music: return .presetMusic
        case .bassBoosted: return .presetBassBoosted
        case .club: return .presetClub
        case .vocal: return .presetVocal
        case .electronic: return .presetElectronic
        case .rock: return .presetRock
        case .lateNight: return .presetLateNight
        case .custom: return .presetCustom
        }
    }
}

struct EqualizerSettings: Equatable, Codable {
    var isEnabled = false
    var preset = EqualizerPreset.music
    /// Kept while a preset is active, so that switching back restores it.
    var custom = EqualizerCurve.flat

    /// What the sliders show.
    var curve: EqualizerCurve { preset.curve ?? custom }

    /// What the audio engine runs.
    var active: EqualizerCurve { isEnabled ? curve : .flat }
}

/// How tracks follow each other.
struct PlaybackEnhancements: Equatable {
    /// Seconds a crossfade can last. 0 stands for none and is not part of the slider.
    static let crossfadeRange: ClosedRange<Double> = 0.5...5
    static let crossfadeStep = 0.1

    /// A length that the slider can show, or 0.
    static func crossfade(_ seconds: Double) -> Double {
        guard seconds > 0 else { return 0 }
        return ((seconds * 10).rounded() / 10).clamped(to: crossfadeRange)
    }

    var normalization = false
    var crossfade: TimeInterval = 0
    /// Applies while the crossfade is off.
    var gapless = true

    /// The next track is opened and lined up before the current one ends.
    var joinsTracks: Bool { gapless || crossfade > 0 }

    /// Length of the crossfade between two tracks. Short tracks keep at least half of their time
    /// for themselves, and a fade that starts late ends with the track.
    func fade(from current: TimeInterval, to next: TimeInterval, left: TimeInterval) -> TimeInterval {
        min(crossfade, current / 2, next / 2, max(left, 0.05))
    }
}
