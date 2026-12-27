import Foundation

/// How the loudness of two tracks changes during a crossfade, see `TransitionTiming.levels`. A choice of this
/// device: it is not a part of the database, of the backup or of the sync.
enum CrossfadeCurve: String, CaseIterable, Identifiable {
    /// The sum of both stays equally loud. The default.
    case equalPower = "equal_power"
    /// Both change evenly, so the middle is a little quieter.
    case linear
    /// Both stay close to their level for longer and change over faster in the middle.
    case smooth

    private static let key = "playback.crossfadeCurve"

    var id: String { rawValue }

    var titleKey: L10nKey {
        switch self {
        case .equalPower: return .fadeCurveEqualPower
        case .linear: return .fadeCurveLinear
        case .smooth: return .fadeCurveSmooth
        }
    }

    var hintKey: L10nKey {
        switch self {
        case .equalPower: return .fadeCurveEqualPowerHint
        case .linear: return .fadeCurveLinearHint
        case .smooth: return .fadeCurveSmoothHint
        }
    }

    /// Snapshot at the start of each transition to prevent a mid-fade jump.
    static func saved(in defaults: UserDefaults = .standard) -> CrossfadeCurve {
        defaults.string(forKey: key).flatMap(CrossfadeCurve.init(rawValue:)) ?? .equalPower
    }

    func save(in defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.key)
    }
}
