import Combine
import Foundation

/// The sound settings as the interface shows them. A change is audible at once and reaches the
/// database a moment later, because a dragged slider changes many times a second.
@MainActor
final class SoundStore: ObservableObject {
    @Published private(set) var equalizer = EqualizerSettings()
    @Published private(set) var enhancements = PlaybackEnhancements()
    @Published private(set) var hasSaveFailed = false

    var onChange: ((EqualizerSettings, PlaybackEnhancements) -> Void)?

    private let database = LibraryDatabase.shared
    private var saveTask: Task<Void, Never>?

    /// Call at launch and after a backup import. Unreadable settings leave the current ones in place.
    func load() async {
        guard let (equalizer, enhancements) = try? await database.soundSettings() else { return }
        self.equalizer = equalizer
        self.enhancements = enhancements
        onChange?(equalizer, enhancements)
    }

    // MARK: - Bindings for controls

    var isEqualizerOn: Bool {
        get { equalizer.isEnabled }
        set { setEqualizerEnabled(newValue) }
    }

    var preamp: Double {
        get { equalizer.curve.preamp }
        set { setPreamp(newValue) }
    }

    var isNormalizationOn: Bool {
        get { enhancements.normalization }
        set { setNormalization(newValue) }
    }

    var crossfade: Double {
        get { enhancements.crossfade }
        set { setCrossfade(newValue) }
    }

    var isGaplessOn: Bool {
        get { enhancements.gapless }
        set { setGapless(newValue) }
    }

    // MARK: - Equalizer

    func setEqualizerEnabled(_ isEnabled: Bool) {
        equalizer.isEnabled = isEnabled
        changed()
    }

    /// Someone who picks a sound wants to hear it, so this also switches the equalizer on.
    func select(_ preset: EqualizerPreset) {
        equalizer.preset = preset
        equalizer.isEnabled = true
        changed()
    }

    func setPreamp(_ value: Double) {
        editCurve { $0.preamp = value.clamped(to: EqualizerCurve.preampRange) }
    }

    func setBand(_ index: Int, to value: Double) {
        editCurve { $0.bands[index] = value.clamped(to: EqualizerCurve.bandRange) }
    }

    func resetCurve() {
        editCurve { $0 = .flat }
    }

    /// Any change by hand starts from the curve on screen and belongs to the user from then on.
    private func editCurve(_ change: (inout EqualizerCurve) -> Void) {
        var curve = equalizer.curve
        change(&curve)
        equalizer = EqualizerSettings(isEnabled: true, preset: .custom, custom: curve)
        changed()
    }

    // MARK: - Transitions

    func setNormalization(_ isOn: Bool) {
        enhancements.normalization = isOn
        changed()
    }

    func setCrossfade(_ seconds: TimeInterval) {
        enhancements.crossfade = seconds.clamped(to: PlaybackEnhancements.crossfadeRange)
        changed()
    }

    func setGapless(_ isOn: Bool) {
        enhancements.gapless = isOn
        changed()
    }

    private func changed() {
        onChange?(equalizer, enhancements)
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await self?.save()
        }
    }

    private func save() async {
        do {
            try await database.saveSound(equalizer, enhancements)
            hasSaveFailed = false
        } catch {
            hasSaveFailed = true
        }
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
