import Combine
import Foundation

/// A route is armed only by a real transition while Sone is in front.
/// Opening the app, enabling the option or repeating a notification never pulls music.
struct HeadphoneRoute {
    private(set) var current: BluetoothDevice?

    mutating func update(_ output: BluetoothDevice?, selected: String?, active: Bool) -> Bool {
        let changed = output?.id != current?.id
        current = output
        return active && changed && output != nil && selected == output?.id
    }
}

@MainActor
final class HeadphoneTransfer: ObservableObject {
    private static let key = "connect.headphones.v1"

    private struct Choice: Codable {
        let profile: String
        let server: URL
        let output: BluetoothDevice
    }

    @Published private(set) var chosen: BluetoothDevice?
    @Published private(set) var current: BluetoothDevice?
    private var account: SyncAccount?
    private var route = HeadphoneRoute()
    private var active = false
    private var pending: Task<Void, Never>?
    var output: () -> BluetoothDevice? = { nil }
    var available: () -> Bool = { false }
    var transfer: (@MainActor (@escaping @MainActor () -> Bool) async -> Void)?

    func accountChanged(_ next: SyncAccount?) {
        guard let next, !next.isRevoked else {
            account = nil
            forget()
            return
        }
        guard account?.profileID != next.profileID || account?.url != next.url else { return }
        account = next
        pending?.cancel()
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(Choice.self, from: data),
           saved.profile == next.profileID && saved.server == next.url {
            chosen = saved.output
        } else {
            forget()
        }
    }

    func chooseCurrent() {
        guard let account, let current, output()?.id == current.id else { return }
        let choice = Choice(profile: account.profileID, server: account.url, output: current)
        guard let data = try? JSONEncoder().encode(choice) else { return }
        pending?.cancel()
        UserDefaults.standard.set(data, forKey: Self.key)
        chosen = current
    }

    func forget() {
        pending?.cancel()
        chosen = nil
        UserDefaults.standard.removeObject(forKey: Self.key)
    }

    func setActive(_ value: Bool) {
        pending?.cancel()
        active = value
        current = output()
        _ = route.update(current, selected: nil, active: false)
    }

    func handle(_ event: AudioSessionController.Event) {
        switch event {
        case .outputChanged, .outputLost:
            let next = output()
            if current?.id != next?.id { pending?.cancel() }
            if current != next { current = next }
            guard route.update(next, selected: chosen?.id, active: active),
                  let id = next?.id, available() else { return }
            pending = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
                guard let self, self.accepts(id) else { return }
                await self.transfer? { [weak self] in self?.accepts(id) == true }
            }
        case .interruptionBegan, .servicesReset:
            pending?.cancel()
        default: break
        }
    }

    private func accepts(_ id: String) -> Bool {
        !Task.isCancelled && active && chosen?.id == id && output()?.id == id && available()
    }
}

extension AppContainer {
    func connectHeadphones() {
        headphones.output = { [audio] in audio.session.selectableOutput }
        headphones.available = { [weak self] in
            guard let self, isAwake, !car.isPresented, !radio.isActive, let account = sync.account,
                  !account.isRevoked, let output = audio.session.selectableOutput else { return false }
            return car.device?.id != output.id
        }
        headphones.transfer = { [weak self] allowed in
            guard let self, !audio.isActive, allowed() else { return }
            _ = await ConnectTransfer.automatic(sync: sync, audio: audio, allowed: allowed)
        }
        sync.$account.sink { [headphones] account in
            headphones.accountChanged(account)
        }.store(in: &cancellables)
    }
}
