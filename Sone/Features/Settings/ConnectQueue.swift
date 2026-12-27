import SwiftUI

/// The snapshot revision travels with the control, even while the next poll is in flight.
struct ConnectQueue: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var radio: LiveRadioPlayer
    @State private var expanded = false
    let device: SyncClient.Receiver
    let issue: (SyncClient.Order) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if device.supports_handoff == true && radio.station == nil {
                if audio.isPlaying, ConnectTrack.key(audio.currentTrack) != nil {
                    transfer(.handoff, .remoteThere, "desktopcomputer")
                } else if !audio.isActive && device.playing, let queue = device.queue,
                          ConnectTrack.valid(queue.items[queue.index].id) {
                    transfer(.take, .remoteHere, "iphone")
                }
            }
            if let queue = device.queue {
                Button { expanded.toggle() } label: {
                    HStack {
                        Label(localization[.queue], systemImage: "list.bullet")
                        Spacer(minLength: 0)
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable(haptic: true))
                if expanded {
                    if queue.items.count == 50 {
                        Text(localization[.remoteQueueHint]).font(.caption).foregroundStyle(.secondary)
                    }
                    LazyVStack(spacing: 4) {
                        ForEach(queue.items.indices, id: \.self) { i in
                            row(queue, i)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, Metrics.margin)
    }

    private func transfer(_ action: SyncClient.Control, _ key: L10nKey, _ symbol: String) -> some View {
        Button { issue(.init(target: device.id, action: action)) } label: {
            Label(localization[key], systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 46)
                .glassSurface(in: ControlShape(), interactive: true)
        }
        .buttonStyle(.pressable(haptic: true))
    }

    private func row(_ queue: SyncClient.RemoteQueue, _ index: Int) -> some View {
        let item = queue.items[index]
        let active = queue.index == index
        return HStack(spacing: 8) {
            if active { Image(systemName: "speaker.wave.2.fill").foregroundStyle(.tint) }
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: item.title).font(.subheadline.weight(.medium)).lineLimit(1)
                if let artist = item.artist {
                    Text(verbatim: artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Menu {
                if !active {
                    action(queue, index, .jump, .play, "play.fill")
                }
                if index > 0 {
                    action(queue, index, .move, .moveUp, "arrow.up", to: index - 1)
                }
                if index + 1 < queue.items.count {
                    action(queue, index, .move, .moveDown, "arrow.down", to: index + 1)
                }
                if !active {
                    action(queue, index, .remove, .removeFromQueue, "minus.circle")
                }
            } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(localization[.queue] + ", " + item.title)
            .disabled(queue.items.count == 1)
        }
    }

    private func action(_ queue: SyncClient.RemoteQueue, _ index: Int, _ action: SyncClient.Control,
                        _ label: L10nKey, _ symbol: String, to: Int? = nil) -> some View {
        Button {
            issue(.init(target: device.id, action: action, revision: queue.revision, index: index, to: to))
        } label: {
            Label(localization[label], systemImage: symbol)
        }
    }
}
