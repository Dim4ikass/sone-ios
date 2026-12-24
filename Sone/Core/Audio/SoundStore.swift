import Combine
import Foundation

/// The sound settings as the interface shows them. A change is audible at once and reaches the
/// database a moment later, because a dragged slider changes many times a second.
@MainActor
final class SoundStore: ObservableObject {
    @Published private(set) var equalizer = EqualizerSettings()
    @Published private(set) var enhancements = PlaybackEnhancements()
    @Published private(set) var hasSaveFailed = false
    @Published private var devices = DeviceEqualizers()

    var onChange: ((EqualizerSettings, PlaybackEnhancements) -> Void)?

    private let database = LibraryDatabase.shared
    private var saveTask: Task<Void, Never>?
    /// The equalizer of the library. It plays on every device that has none of its own.
    private var common = EqualizerSettings()
    private var device = DeviceEqualizers.key(of: OutputInfo())
    /// Comes back when the crossfade is switched on again.
    private var lastCrossfade = 2.0

    /// Call at launch and after a backup import. Unreadable settings leave the current ones in place.
    func load() async {
        guard let (equalizer, enhancements) = try? await database.soundSettings() else { return }
        common = equalizer
        self.enhancements = enhancements
        if enhancements.crossfade > 0 { lastCrossfade = enhancements.crossfade }
        showEqualizer()
    }

    /// A change that is still waiting must not reach a library that was just made new.
    func stopSaving() {
        saveTask?.cancel()
        lastCrossfade = 2
    }

    // MARK: - Devices

    var usesDeviceEqualizers: Bool {
        get { devices.isOn }
        set {
            devices.isOn = newValue
            showEqualizer()
        }
    }

    /// The sound now comes out of something else.
    func show(_ output: OutputInfo) {
        let key = DeviceEqualizers.key(of: output)
        guard key != device else { return }
        device = key
        showEqualizer()
    }

    func resetDevices() {
        devices.clear()
    }

    private func showEqualizer() {
        let wanted = (devices.isOn ? devices[device] : nil) ?? common
        if equalizer != wanted { equalizer = wanted }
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

    /// Length of the crossfade, also while it is off.
    var crossfade: Double {
        get { enhancements.crossfade > 0 ? enhancements.crossfade : lastCrossfade }
        set { setCrossfade(newValue) }
    }

    var isCrossfadeOn: Bool {
        get { enhancements.crossfade > 0 }
        set { setCrossfade(newValue ? lastCrossfade : 0) }
    }

    /// Tracks either follow each other without a gap or blend into each other.
    var isGaplessOn: Bool {
        get { enhancements.gapless && !isCrossfadeOn }
        set { setGapless(newValue) }
    }

    // MARK: - Equalizer

    func setEqualizerEnabled(_ isEnabled: Bool) {
        equalizer.isEnabled = isEnabled
        equalizerChanged()
    }

    /// Someone who picks a sound wants to hear it, so this also switches the equalizer on.
    func select(_ preset: EqualizerPreset) {
        equalizer.preset = preset
        equalizer.isEnabled = true
        equalizerChanged()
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
        equalizerChanged()
    }

    private func equalizerChanged() {
        if devices.isOn { devices[device] = equalizer } else { common = equalizer }
        changed()
    }

    // MARK: - Transitions

    func setNormalization(_ isOn: Bool) {
        enhancements.normalization = isOn
        changed()
    }

    func setCrossfade(_ seconds: TimeInterval) {
        enhancements.crossfade = PlaybackEnhancements.crossfade(seconds)
        if enhancements.crossfade > 0 { lastCrossfade = enhancements.crossfade }
        changed()
    }

    func setGapless(_ isOn: Bool) {
        enhancements.gapless = isOn
        if isOn { enhancements.crossfade = 0 }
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
        devices.save()
        do {
            try await database.saveSound(common, enhancements)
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
