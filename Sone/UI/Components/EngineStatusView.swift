import SwiftUI

extension PlaybackError {
    var messageKey: L10nKey {
        switch self {
        case .session: return .errorSession
        case .engine: return .errorEngine
        case .unreadableSource: return .errorSource
        case .offline: return .errorOffline
        case .notFound: return .errorNotFound
        }
    }
}

extension PlaybackState {
    var titleKey: L10nKey {
        switch self {
        case .idle: return .stateIdle
        case .preparing: return .statePreparing
        case .playing: return .statePlaying
        case .paused: return .statePaused
        case .interrupted: return .stateInterrupted
        case .failed(let error): return error.messageKey
        }
    }

    var indicatorColor: Color {
        switch self {
        case .playing: return .green
        case .preparing, .interrupted: return .orange
        case .failed: return .red
        case .idle, .paused: return .secondary
        }
    }
}

/// What the audio engine is doing: state, source format and hardware output.
struct EngineStatusView: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var localization: LocalizationManager

    var body: some View {
        VStack(spacing: 10) {
            row(title: localization[.audioEngine]) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(audio.state.indicatorColor)
                        .frame(width: 8, height: 8)
                    Text(localization[audio.state.titleKey])
                }
            }
            row(title: localization[.source]) { Text(sourceText) }
            row(title: localization[.output]) { Text(outputText) }
        }
        .font(.footnote)
        .monospacedDigit()
    }

    private func row<Value: View>(title: String, @ViewBuilder value: () -> Value) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.gap) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            value()
                .fontWeight(.medium)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private var sourceText: String {
        let info = audio.sourceInfo
        let parts = [
            info.platform.map { localization.title(of: $0) },
            info.fileKind,
            info.sampleRate > 0 ? localization.sampleRate(info.sampleRate) : nil,
            info.channelCount > 0 ? localization.channels(info.channelCount) : nil
        ].compactMap { $0 }
        return parts.isEmpty ? "–" : parts.joined(separator: " · ")
    }

    private var outputText: String {
        let info = audio.outputInfo
        let rate = info.sampleRate > 0 ? localization.sampleRate(info.sampleRate) : nil
        let parts = [info.name, rate].compactMap { $0 }
        return parts.isEmpty ? "–" : parts.joined(separator: " · ")
    }
}
