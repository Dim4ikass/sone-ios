import Combine
import Foundation

/// Pauses the music after some minutes or at the end of the track.
@MainActor
final class SleepTimer: ObservableObject {
    enum Mode: Hashable {
        case off, countdown(minutes: Int), endOfTrack

        /// What the menu offers. The ruler of `SleepTimerSheet` can set any number of minutes.
        static let common: [Mode] = [
            .off, .countdown(minutes: 15), .countdown(minutes: 30), .countdown(minutes: 60), .endOfTrack
        ]

        /// Nil unless the mode counts minutes.
        var minutes: Int? {
            if case .countdown(let minutes) = self { return minutes }
            return nil
        }
    }

    @Published private(set) var mode = Mode.off
    /// When the music stops. Nil while no minutes are counted.
    @Published private(set) var end: Date?

    /// The minutes are over.
    var onEnd: (() -> Void)?
    /// Tells the audio engine whether it has to stop after the current track.
    var onEndOfTrack: ((Bool) -> Void)?

    private var task: Task<Void, Never>?

    /// For the menu.
    var choice: Mode {
        get { mode }
        set { set(newValue) }
    }

    func set(_ mode: Mode) {
        task?.cancel()
        self.mode = mode
        end = mode.minutes.map { Date().addingTimeInterval(TimeInterval($0) * 60) }
        onEndOfTrack?(mode == .endOfTrack)
        guard let end else { return }
        task = Task { [weak self] in
            // The clock goes on while the device sleeps.
            try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow), clock: .continuous)
            guard !Task.isCancelled else { return }
            self?.finish(end)
        }
    }

    /// The audio engine has stopped at the end of the track.
    func trackDidEnd() {
        if mode == .endOfTrack { set(.off) }
    }

    private func finish(_ end: Date) {
        // Without music the system stops the app. Who comes back later wants to hear something, not a late pause.
        if Date().timeIntervalSince(end) < 30 { onEnd?() }
        set(.off)
    }
}
