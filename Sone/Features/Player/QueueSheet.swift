import SwiftUI

/// Everything that plays, in the order in which it plays.
struct QueueSheet: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var sleepTimer: SleepTimer

    /// A list may contain a song twice.
    private struct Entry: Identifiable {
        let id: String
        let place: Int
        let track: Track
    }

    var body: some View {
        let entries = self.entries
        let current = entries.first { $0.place == audio.queue.index }

        VStack(spacing: 0) {
            HStack {
                Text(localization[.queue])
                    .font(.title2.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                SleepTimerMenu()
                ShuffleButton()
                RepeatButton()
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 8)
            SleepTimerNote()
                .padding(.horizontal, 20)

            if entries.isEmpty {
                EmptyStateView(symbolName: "list.bullet", title: localization[.queue], text: localization[.queueEmpty])
                Spacer(minLength: 0)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(entries) { entry in row(entry, isCurrent: entry.id == current?.id) }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 24)
                    }
                    .onAppear {
                        if let current { proxy.scrollTo(current.id, anchor: UnitPoint(x: 0.5, y: 0.2)) }
                    }
                }
            }
        }
        .animation(Motion.smooth, value: entries.map(\.id))
        .animation(Motion.smooth, value: sleepTimer.mode)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .glassSheet()
    }

    private var entries: [Entry] {
        var seen: [String: Int] = [:]
        return audio.queue.playingOrder.enumerated().map { place, track in
            let count = seen[track.id, default: 0]
            seen[track.id] = count + 1
            return Entry(id: "\(track.id)#\(count)", place: place, track: track)
        }
    }

    private func row(_ entry: Entry, isCurrent: Bool) -> some View {
        HStack(spacing: 0) {
            Button {
                if isCurrent { audio.togglePlayPause() } else { audio.jump(to: entry.place) }
            } label: {
                HStack(spacing: Metrics.gap) {
                    CoverView(track: entry.track, cornerRadius: 10, size: .row)
                        .frame(width: 46, height: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(localization.title(of: entry.track))
                            .font(.body.weight(.medium))
                            .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                        Text(localization.artist(of: entry.track))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    if isCurrent {
                        Image(systemName: "waveform")
                            .symbolEffect(.variableColor.iterative, isActive: audio.isPlaying)
                            .foregroundStyle(.tint)
                            .accessibilityHidden(true)
                    }
                }
                // What was played already steps back.
                .opacity(entry.place < audio.queue.index ? 0.5 : 1)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityAddTraits(isCurrent ? .isSelected : [])

            if !isCurrent {
                Button { audio.remove(entry.track) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(localization[.removeFromQueue])
            }
        }
        .rowSwipe(
            right: isCurrent ? nil : .playNext(entry.track, audio, localization),
            farRight: isCurrent ? nil : .enqueue(entry.track, audio, localization),
            left: .like(entry.track, library, localization)
        )
        .transition(.opacity)
    }
}
