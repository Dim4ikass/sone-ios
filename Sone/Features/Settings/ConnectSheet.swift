import SwiftUI

/// The controller is opt-in. Opening ordinary settings never starts a presence poll.
struct ConnectSheet: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var sync: SyncService
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    let account: SyncAccount

    @State private var devices: [SyncClient.Receiver]?
    @State private var problem: L10nKey?
    @State private var order: SyncClient.Order?
    @State private var sending = false
    @State private var transferring = false
    @State private var sent = false
    @State private var revision = 0

    init(account: SyncAccount) { self.account = account }

    private struct Session: Equatable {
        let active: Bool
        let revision: Int
    }

    private var session: Session {
        let current = sync.account
        return Session(active: phase == .active && current?.profileID == account.profileID &&
                       current?.url == account.url && current?.isRevoked == false, revision: revision)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.margin) {
                    if let problem {
                        message(problem)
                        if problem != .syncTokenRefused {
                            AccentButton(title: localization[.refresh], symbolName: "arrow.clockwise") {
                                self.problem = nil
                                revision += 1
                            }
                        }
                    } else if let devices {
                        if devices.isEmpty { message(.remoteEmpty) }
                        ForEach(devices) { device in
                            VStack(spacing: Metrics.gap) {
                                RemoteControls(device: device) { action, volume in
                                    issue(.init(target: device.id, action: action, volume: volume))
                                }
                                ConnectQueue(device: device, issue: issue)
                            }
                            .disabled(sending || !session.active)
                        }
                        if transferring { message(.remoteBusy) }
                        else if sent { message(.remotePending) }
                    } else {
                        ProgressView()
                    }
                }
                .padding(Metrics.margin)
            }
            .navigationTopEdge()
            .navigationTitle(localization[.remoteTitle])
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(localization[.done]) { dismiss() }
                }
            }
        }
        .glassSheet()
        .task(id: session) { await observe(session) }
    }

    private func issue(_ command: SyncClient.Order) {
        guard !sending, session.active, problem == nil, devices?.contains(where: { $0.id == command.target }) == true else { return }
        sending = true
        transferring = command.action == .take || command.action == .handoff
        order = command
        sent = false
        revision += 1
    }

    private func message(_ key: L10nKey) -> some View {
        Text(localization[key])
            .font(.subheadline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func clearSessionState() {
        order = nil
        sending = false
        transferring = false
        sent = false
        devices = nil
    }

    /// One cancellable task owns both commands and reads. Never retry a command after suspension.
    private func observe(_ run: Session) async {
        guard session == run, !Task.isCancelled else { return }
        guard run.active else {
            clearSessionState()
            if problem == .syncServerFailed { problem = nil }
            return
        }
        guard problem == nil else { return }
        guard let token = SyncKeychain.token,
              let server = SyncServer(address: account.url.absoluteString, token: token) else {
            clearSessionState()
            problem = .syncTokenRefused
            return
        }
        let client = SyncClient(server: server, device: SyncAccount.device(in: .standard))
        do {
            try Task.checkCancellation()
            if let command = order {
                order = nil
                switch command.action {
                case .take:
                    try await ConnectTransfer.take(client: client, target: command.target, audio: audio) {
                        session == run && radio.station == nil
                    }
                case .handoff:
                    try await ConnectTransfer.send(client: client, target: command.target, audio: audio) {
                        session == run && radio.station == nil
                    }
                default:
                    try await client.control(command)
                    guard session == run, !Task.isCancelled else { return }
                    sent = true
                    try await Task.sleep(for: .seconds(2))
                }
                guard !Task.isCancelled, session == run else { return }
                transferring = false
            }
            var misses = 0
            while !Task.isCancelled && session == run {
                let roster: [SyncClient.Receiver]
                do {
                    roster = try await client.receivers()
                    misses = 0
                } catch {
                    guard session == run, !Task.isCancelled else { return }
                    guard misses < 2, SyncClient.canRetryRoster(error) else { throw error }
                    // Hide obsolete queue controls until we have a current snapshot.
                    devices = nil
                    misses += 1
                    try await Task.sleep(for: .seconds(misses * 2))
                    continue
                }
                guard !Task.isCancelled, session == run else { return }
                if devices != roster { devices = roster }
                if sending { sending = false }
                if sent { sent = false }
                // With no receivers there are no live controls to update.
                let idle = roster.isEmpty && ProcessInfo.processInfo.isLowPowerModeEnabled
                try await Task.sleep(for: .seconds(idle ? 8 : 4))
            }
        } catch {
            guard !Task.isCancelled, session == run else { return }
            switch error {
            case ConnectTransfer.Failure.unavailable: problem = .remoteMissing
            case ConnectTransfer.Failure.interrupted: problem = .remoteInterrupted
            case SyncFailure.unauthorized: problem = .syncTokenRefused
            case SyncFailure.status(404), SyncFailure.status(405): problem = .remoteUnsupported
            case SyncFailure.status(409): problem = sent || transferring ? .remoteLost : .remoteStale
            default: problem = sending ? .remoteFailed : .syncServerFailed
            }
            clearSessionState()
        }
    }
}

private struct RemoteControls: View {
    @EnvironmentObject private var localization: LocalizationManager
    let device: SyncClient.Receiver
    let send: (SyncClient.Control, Double?) -> Void
    @State private var value = 0.0
    @State private var editing = false

    init(device: SyncClient.Receiver, send: @escaping (SyncClient.Control, Double?) -> Void) {
        self.device = device
        self.send = send
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            HStack {
                Image(systemName: "desktopcomputer").foregroundStyle(.tint)
                Text(verbatim: device.device_name).font(.headline).lineLimit(1)
                Spacer(minLength: 0)
                Text(localization[device.playing ? .remotePlaying : .remotePaused])
                    .font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: device.title ?? localization[.nothingPlaying])
                    .font(.title3.weight(.semibold)).lineLimit(2)
                if let artist = device.artist {
                    Text(verbatim: artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            HStack(spacing: 20) {
                Spacer(minLength: 0)
                control(.previous, "backward.fill", .previousTrack)
                control(device.playing ? .pause : .play, device.playing ? "pause.fill" : "play.fill",
                        device.playing ? .pause : .play)
                control(.next, "forward.fill", .nextTrack)
                Spacer(minLength: 0)
            }
            HStack {
                Text(localization[.remoteVolume]).font(.footnote.weight(.medium))
                Spacer(minLength: 0)
                Text("\(Int(value.rounded()))%").font(.footnote).monospacedDigit()
            }
            Slider(value: $value, in: 0...100, step: 1) {
                Text(localization[.remoteVolume])
            } onEditingChanged: { active in
                editing = active
                if !active { send(.volume, value / 100) }
            }
            .onChange(of: device.volume, initial: true) { _, volume in
                if !editing { value = volume * 100 }
            }
        }
        .padding(Metrics.margin)
        .glassPanel()
    }

    private func control(_ action: SyncClient.Control, _ icon: String, _ key: L10nKey) -> some View {
        Button { send(action, nil) } label: {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold))
                .frame(width: 50, height: 50)
                .glassSurface(in: Circle(), interactive: true)
        }
        .buttonStyle(.pressable(haptic: true))
        .accessibilityLabel(localization[key])
    }
}
