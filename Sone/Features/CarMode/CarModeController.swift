import Combine
import UIKit

/// Decides when the driving mode is open, and keeps the display awake for exactly that time.
///
/// iOS wakes no app when a Bluetooth device connects. The mode therefore opens at once when Sone is on the screen, and
/// otherwise as soon as it gets there.
@MainActor
final class CarModeController: ObservableObject {
    private enum Key: String, CaseIterable {
        case isAutomatic = "car.isAutomatic"
        case resumes = "car.resumes"
        case device = "car.device"
    }

    @Published private(set) var isPresented = false { didSet { updateIdleTimer() } }
    /// The Bluetooth device that sounds now.
    @Published private(set) var connected: BluetoothDevice?
    /// The one that belongs to the car.
    @Published private(set) var device: BluetoothDevice?
    @Published var isAutomatic: Bool {
        didSet {
            defaults.set(isAutomatic, forKey: Key.isAutomatic.rawValue)
            // The switch is in the settings, nobody wants to be thrown out of them.
            isGreeted = true
            if isAutomatic, device == nil { chooseConnected() }
        }
    }
    /// The music goes on when the car connects.
    @Published var resumes: Bool { didSet { defaults.set(resumes, forKey: Key.resumes.rawValue) } }

    /// Reads the current output.
    var currentDevice: (() -> BluetoothDevice?)?
    /// Called before the mode opens by itself.
    var onOpen: (() -> Void)?
    var onResume: (() -> Void)?

    private let defaults: UserDefaults
    private var isActive = false { didSet { updateIdleTimer() } }
    /// False from the loss of the Bluetooth device until the next one, or until the mode is opened again.
    private var keepsAwake = true { didSet { updateIdleTimer() } }
    private var isOpenedByCar = false
    /// The car was noticed. Whoever then closes the mode does not get it back before the next drive.
    private var isGreeted = false
    private var resumeTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isAutomatic = defaults.bool(forKey: Key.isAutomatic.rawValue)
        resumes = defaults.bool(forKey: Key.resumes.rawValue)
        device = defaults.data(forKey: Key.device.rawValue).flatMap { try? JSONDecoder().decode(BluetoothDevice.self, from: $0) }
    }

    // MARK: - By hand

    func open() {
        isOpenedByCar = false
        keepsAwake = true
        isPresented = true
    }

    func close() {
        resumeTask?.cancel()
        isPresented = false
    }

    /// Makes the device that is connected now the one of the car.
    func chooseConnected() {
        guard let connected else { return }
        device = connected
        isGreeted = true
        defaults.set(try? JSONEncoder().encode(connected), forKey: Key.device.rawValue)
    }

    func reset() {
        close()
        isAutomatic = false
        resumes = false
        device = nil
        for key in Key.allCases { defaults.removeObject(forKey: key.rawValue) }
    }

    // MARK: - By itself

    /// Call when the app comes to the screen or leaves it.
    func setActive(_ isActive: Bool) {
        self.isActive = isActive
        guard isActive else { return }
        // Nothing arrives while the app sleeps.
        outputDidChange()
        greet()
    }

    /// Call after every change of the output.
    func outputDidChange() {
        let current = currentDevice?()
        guard current?.id != connected?.id else { return }
        let hasLeftCar = connected != nil && connected?.id == device?.id
        connected = current
        isGreeted = false
        keepsAwake = current != nil
        if hasLeftCar {
            resumeTask?.cancel()
            if isOpenedByCar { isPresented = false }
        }
        greet()
    }

    private func greet() {
        guard isActive, isAutomatic, !isGreeted, let connected, connected.id == device?.id else { return }
        isGreeted = true
        if !isPresented {
            onOpen?()
            open()
            isOpenedByCar = true
        }
        guard resumes else { return }
        resumeTask?.cancel()
        // The hardware changes its format first, and the engine follows.
        resumeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { self?.onResume?() }
        }
    }

    private func updateIdleTimer() {
        let isDisabled = isPresented && isActive && keepsAwake
        if UIApplication.shared.isIdleTimerDisabled != isDisabled { UIApplication.shared.isIdleTimerDisabled = isDisabled }
    }
}
