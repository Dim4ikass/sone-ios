import Combine
import Foundation

/// The sound settings as the interface shows them. A change is audible at once and reaches the
/// database a moment later, because a dragged slider changes many times a second.
@MainActor
final class SoundStore: ObservableObject {
    @Published private(set) var equalizer = EqualizerSettings()
    @Published private(set) var enhancements = PlaybackEnhancements()
    @Published private(set) var hasSaveFailed = false
    /// Kept on this device only. The running engine reads it by itself, the prepared track stays as it is.
    @Published var crossfadeCurve = CrossfadeCurve.saved() {
        didSet { crossfadeCurve.save() }
    }
    @Published private var devices = DeviceEqualizers()

    var onChange: ((EqualizerSettings, PlaybackEnhancements) -> Void)?

    private let database = LibraryDatabase.shared
    private var saveTask: Task<Void, Never>?
    /// The equalizer of the library. It plays on every device that has none of its own.
    private var common = EqualizerSettings()
    private var device = DeviceEqualizers.key(of: OutputInfo())

    /// Call at launch and after a backup import. Unreadable settings leave the current ones in place.
    func load() async {
        guard let (equalizer, enhancements) = try? await database.soundSettings() else { return }
        common = equalizer
        self.enhancements = enhancements
        showEqualizer()
    }

    /// A change that is still waiting must not reach a library that was just made new.
    func stopSaving() {
        saveTask?.cancel()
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

    /// For a reset of the app: forgets what only this device knows about the sound.
    func resetDevices() {
        devices.clear()
        crossfadeCurve = .equalPower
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

    /// Seconds, 0 switches it off.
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

    subscript(gain group: Range<Int>) -> Double {
        get { equalizer.curve.gain(in: group) }
        set { editCurve { $0.setGain(newValue, in: group) } }
    }

    // Use the shared custom format. A local preset must not introduce a new sync ID.
    func applyProfile(_ profile: EqualizerCurve) {
        guard profile.isValidProfile else { return }
        editCurve { $0 = profile }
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
