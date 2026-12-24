import Foundation

/// A sound of its own for every output: AirPods, the car, the speaker of the iPhone.
///
/// The library keeps one common sound, because it is shared with Windows. These belong to the devices around this
/// iPhone and stay here.
struct DeviceEqualizers {
    private static let switchKey = "sound.deviceEqualizers.isOn"
    private static let storageKey = "sound.deviceEqualizers"

    private let defaults: UserDefaults
    private var settings: [String: EqualizerSettings]

    var isOn: Bool { didSet { defaults.set(isOn, forKey: Self.switchKey) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isOn = defaults.bool(forKey: Self.switchKey)
        let stored = defaults.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode([String: EqualizerSettings].self, from: $0) } ?? [:]
        settings = stored.filter { $0.value.custom.bands.count == EqualizerCurve.frequencies.count }
    }

    /// The system names the speaker in the language of the iPhone, so its name is no key.
    static func key(of output: OutputInfo) -> String {
        output.kind == .speaker ? "speaker" : "device:" + (output.name ?? "")
    }

    /// Nil for a device that still sounds like the common equalizer.
    subscript(key: String) -> EqualizerSettings? {
        get { settings[key] }
        set { settings[key] = newValue }
    }

    /// Not a part of every change, because a dragged slider changes many times a second.
    func save() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }

    mutating func clear() {
        isOn = false
        settings = [:]
        defaults.removeObject(forKey: Self.switchKey)
        defaults.removeObject(forKey: Self.storageKey)
    }
}
