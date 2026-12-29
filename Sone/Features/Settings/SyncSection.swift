import SwiftUI

/// Connects this device to a profile on the sync server, and shows how the sync goes.
struct SyncSection: View {
    @EnvironmentObject private var sync: SyncService

    var body: some View {
        Group {
            if let account = sync.account {
                SyncProfile(account: account).transition(.opacity)
            } else {
                SyncForm().settingsCard().transition(.opacity)
            }
        }
        .animation(Motion.smooth, value: sync.account == nil)
    }
}

/// One field for everything that somebody may have copied: the whole link, or only the token.
private struct SyncForm: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var sync: SyncService

    @State private var input = ""
    @State private var address = ""
    @State private var isAddressOpen = false
    @State private var isRunning = false
    @State private var problem: L10nKey?

    init() {}

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            Text(localization[.syncHint])
                .font(.footnote)
                .foregroundStyle(Color.primary.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
            field(.syncInput, text: $input).submitLabel(.go).onSubmit(connect)
            // A link brings its own address.
            if !input.contains("://") {
                Button { isAddressOpen.toggle() } label: {
                    HStack(spacing: 6) {
                        Text(localization[.syncAddress])
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .bold))
                            .rotationEffect(.degrees(isAddressOpen ? 180 : 0))
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityValue(localization[isAddressOpen ? .expanded : .collapsed])
                if isAddressOpen {
                    field(verbatim: SyncServer.defaultAddress, text: $address).keyboardType(.URL).transition(.opacity)
                }
            }
            HStack(spacing: Metrics.gap) {
                AccentButton(title: localization[.syncConnect], symbolName: "icloud.and.arrow.up", action: connect)
                    .disabled(isRunning || isEmpty)
                    .opacity(isRunning || isEmpty ? 0.5 : 1)
                if isRunning { ProgressView() }
            }
            if let problem {
                Text(localization[problem]).font(.footnote).transition(.opacity)
            }
        }
        .animation(Motion.smooth, value: isAddressOpen)
        .animation(Motion.smooth, value: isRunning)
        .animation(Motion.smooth, value: problem)
        .onChange(of: input) { _, _ in problem = nil }
    }

    private var isEmpty: Bool { input.allSatisfy(\.isWhitespace) }

    private func field(_ title: L10nKey, text: Binding<String>) -> some View {
        field(verbatim: localization[title], text: text)
    }

    private func field(verbatim title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.horizontal, Metrics.margin)
            .frame(minHeight: Metrics.touchTarget)
            .insetSurface(in: ControlShape())
    }

    private func connect() {
        guard !isEmpty, !isRunning else { return }
        guard let server = SyncServer(input: input, address: address) else {
            problem = .syncInputInvalid
            return
        }
        problem = nil
        isRunning = true
        Task {
            problem = await sync.connect(to: server)
            isRunning = false
        }
    }
}

private struct SyncProfile: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var sync: SyncService

    let account: SyncAccount

    @State private var isQuestionPresented = false
    @State private var showingRemote = false

    init(account: SyncAccount) { self.account = account }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.gap) {
            VStack(alignment: .leading, spacing: Metrics.gap) {
                HStack(spacing: Metrics.gap) {
                    Image(systemName: symbolName)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.tint)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 32)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: account.name).font(.headline).lineLimit(1)
                        Text(localization[status]).font(.footnote).foregroundStyle(Color.primary.opacity(0.82)).contentTransition(.opacity)
                    }
                    Spacer(minLength: 0)
                    if sync.status == .syncing { ProgressView() }
                }
                .accessibilityElement(children: .combine)
                if let date = account.lastSync {
                    Text(String(format: localization[.syncLast], text(date)))
                        .font(.footnote)
                        .foregroundStyle(Color.primary.opacity(0.82))
                        .monospacedDigit()
                }
            }
            .settingsCard()
            if !account.isRevoked {
                Button { showingRemote = true } label: { row(.remoteTitle, symbolName: "desktopcomputer") }
                    .settingsCard()
                HeadphoneSettings().settingsCard()
            }
            Button { Task { await sync.syncNow() } } label: { row(.syncNow, symbolName: "arrow.triangle.2.circlepath") }
                .disabled(sync.status == .syncing)
                .settingsCard()
            Button { isQuestionPresented = true } label: { row(.syncDisconnect, symbolName: "icloud.slash") }
                .settingsCard()
        }
        .buttonStyle(.pressable(haptic: true))
        .animation(Motion.smooth, value: sync.status)
        .sheet(isPresented: $showingRemote) { ConnectSheet(account: account) }
        .alert(localization[.syncDisconnectQuestion], isPresented: $isQuestionPresented) {
            Button(localization[.cancel], role: .cancel) {}
            Button(localization[.syncDisconnect], role: .destructive) { Task { await sync.disconnect() } }
        } message: {
            Text(localization[.syncDisconnectText])
        }
    }

    private func row(_ title: L10nKey, symbolName: String) -> some View {
        HStack(spacing: Metrics.gap) {
            Image(systemName: symbolName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 26)
                .accessibilityHidden(true)
            Text(localization[title]).font(.subheadline.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 50)
        .contentShape(Rectangle())
    }

    private func text(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(localization.locale))
    }

    private var status: L10nKey {
        switch sync.status {
        case .idle: return account.lastSync == nil ? .syncWaiting : .syncDone
        case .syncing: return .syncRunning
        case .offline: return .syncOffline
        case .failed: return .syncFailed
        case .revoked: return .syncTokenRefused
        }
    }

    private var symbolName: String {
        switch sync.status {
        case .idle: return "checkmark.icloud"
        case .syncing: return "arrow.triangle.2.circlepath.icloud"
        case .offline: return "icloud.slash"
        case .failed, .revoked: return "exclamationmark.icloud"
        }
    }
}

/// Asks before a link that was opened from outside connects this device: anybody can send one.
struct SyncLinkQuestion: ViewModifier {
    @EnvironmentObject private var localization: LocalizationManager

    @Binding var isPresented: Bool
    let server: SyncServer?
    let connect: (SyncServer) -> Void

    func body(content: Content) -> some View {
        content.alert(String(format: localization[.syncLinkQuestion], server?.host ?? ""), isPresented: $isPresented) {
            Button(localization[.cancel], role: .cancel) {}
            Button(localization[.syncConnect]) { if let server { connect(server) } }
        } message: {
            Text(localization[.syncLinkText])
        }
    }
}

private struct HeadphoneSettings: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var headphones: HeadphoneTransfer
    @EnvironmentObject private var car: CarModeController

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            let device = headphones.current
            let eligible = device != nil && device?.id != car.device?.id
            if let selected = headphones.chosen {
                HStack {
                    Label(selected.name, systemImage: "headphones").lineLimit(1)
                    Spacer(minLength: 4)
                    Button { headphones.forget() } label: {
                        Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(localization[.remoteForget])
                }
            }
            if headphones.chosen == nil || (eligible && headphones.chosen?.id != device?.id) {
                Button { headphones.chooseCurrent() } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Label(localization[.remoteHeadphones], systemImage: "headphones")
                        if let device, eligible { Text(verbatim: device.name).foregroundStyle(.secondary) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .disabled(!eligible)
                .opacity(eligible ? 1 : 0.6)
            }
            Text(localization[.remoteHeadphonesHint]).font(.footnote).foregroundStyle(Color.primary.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline)
        .padding(.bottom, 12)
    }
}
