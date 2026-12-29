import AVFoundation
import Combine

/// A car, a speaker or headphones on the other side of a Bluetooth connection.
struct BluetoothDevice: Equatable, Codable {
    /// Address of the device. It stays the same when the user gives the device another name.
    let id: String
    let name: String
}

/// Owns `AVAudioSession` and turns its notifications into a few events for the engine.
@MainActor
final class AudioSessionController {
    enum Event {
        case interruptionBegan
        case interruptionEnded(shouldResume: Bool)
        /// Headphones, car or speaker went away. Playback must not jump to the iPhone speaker.
        case outputLost
        case outputChanged
        /// `AVAudioEngine` stopped itself because the hardware format changed.
        case engineConfigurationChanged
        /// The system audio daemon restarted, all audio objects are invalid.
        case servicesReset
    }

    var onEvent: ((Event) -> Void)?

    private let session = AVAudioSession.sharedInstance()
    private var hadExternalOutput = false
    private var cancellables = Set<AnyCancellable>()

    init() {
        try? session.setCategory(.playback, mode: .default)
        hadExternalOutput = hasExternalOutput
        observeNotifications()
    }

    /// Called right before playback, so that opening the app does not stop music in other apps.
    func activate() throws {
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        hadExternalOutput = hasExternalOutput
    }

    func deactivate() {
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    var outputInfo: OutputInfo {
        OutputInfo(
            kind: outputKind,
            name: session.currentRoute.outputs.first?.portName,
            sampleRate: session.sampleRate
        )
    }

    private var outputKind: OutputInfo.Kind {
        switch session.currentRoute.outputs.first?.portType {
        case nil, .builtInSpeaker, .builtInReceiver: return .speaker
        case .airPlay, .HDMI, .carAudio: return .wireless
        default: return .headphones
        }
    }

    /// Bluetooth speakers and headphones share port types. Only a user-selected UID can trigger Connect.
    var selectableOutput: BluetoothDevice? {
        guard session.currentRoute.outputs.count == 1, let port = session.currentRoute.outputs.first,
              !port.uid.isEmpty else { return nil }
        if port.portType == .bluetoothA2DP || port.portType == .bluetoothLE { return bluetoothDevice }
        #if os(iOS)
        if port.portType == .headphones { return BluetoothDevice(id: port.uid, name: port.portName) }
        #endif
        return nil
    }

    /// Nil without a Bluetooth output.
    var bluetoothDevice: BluetoothDevice? {
        let types: [AVAudioSession.Port] = [.bluetoothA2DP, .bluetoothLE, .bluetoothHFP]
        guard let output = session.currentRoute.outputs.first(where: { types.contains($0.portType) }) else { return nil }
        // The ending names the profile: music and calls come from the same device.
        let ending = ["-tacl", "-tsco"].first(where: output.uid.hasSuffix) ?? ""
        return BluetoothDevice(id: String(output.uid.dropLast(ending.count)), name: output.portName)
    }

    /// True while the external output is already gone but the route notification has not arrived yet.
    /// The engine notification can come first.
    var hasJustLostExternalOutput: Bool {
        hadExternalOutput && !hasExternalOutput
    }

    private var hasExternalOutput: Bool {
        session.currentRoute.outputs.contains { output in
            output.portType != .builtInSpeaker && output.portType != .builtInReceiver
        }
    }

    // MARK: - Notifications

    private func observeNotifications() {
        observe(AVAudioSession.interruptionNotification) { controller, notification in
            controller.handleInterruption(notification)
        }
        observe(AVAudioSession.routeChangeNotification) { controller, notification in
            controller.handleRouteChange(notification)
        }
        observe(AVAudioSession.mediaServicesWereResetNotification) { controller, _ in
            controller.onEvent?(.servicesReset)
        }
        observe(.AVAudioEngineConfigurationChange) { controller, _ in
            controller.onEvent?(.engineConfigurationChanged)
        }
    }

    /// These notifications arrive on background threads, the engine lives on the main one.
    private func observe(
        _ name: Notification.Name,
        handler: @escaping @MainActor (AudioSessionController, Notification) -> Void
    ) {
        NotificationCenter.default.publisher(for: name)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let self else { return }
                handler(self, notification)
            }
            .store(in: &cancellables)
    }

    private func handleInterruption(_ notification: Notification) {
        guard
            let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
            let type = AVAudioSession.InterruptionType(rawValue: rawType)
        else { return }

        switch type {
        case .began:
            onEvent?(.interruptionBegan)
        case .ended:
            let rawOptions = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
            onEvent?(.interruptionEnded(shouldResume: options.contains(.shouldResume)))
        @unknown default:
            break
        }
    }

    private func handleRouteChange(_ notification: Notification) {
        let rawReason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
        let reason = AVAudioSession.RouteChangeReason(rawValue: rawReason)
        hadExternalOutput = hasExternalOutput
        onEvent?(reason == .oldDeviceUnavailable ? .outputLost : .outputChanged)
    }
}
