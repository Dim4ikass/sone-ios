import SwiftUI

/// Everything that plays, in the order in which it plays. A long press moves a song, a swipe to the left removes it.
struct QueueSheet: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var playback: PlaybackPreferences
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
            header(count: entries.count)
            SleepTimerNote()
                .padding(.horizontal, 20)

            if entries.isEmpty {
                EmptyStateView(symbolName: "list.bullet", title: localization[.queue], text: localization[.queueEmpty])
                Spacer(minLength: 0)
            } else {
                ScrollViewReader { proxy in
                    List {
                        ForEach(entries) { entry in
                            row(entry, isCurrent: entry.id == current?.id)
                                .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                        }
                        .onMove { audio.moveInQueue(from: $0, to: $1) }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .onAppear {
                        if let current { proxy.scrollTo(current.id, anchor: UnitPoint(x: 0.5, y: 0.2)) }
                    }
                }
            }
        }
        .animation(Motion.smooth, value: sleepTimer.mode)
        .sensoryFeedback(.impact(weight: .light), trigger: entries.map(\.id))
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

    // MARK: - Header

    private func header(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: Metrics.gap) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(localization[.queue])
                        .font(.title2.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    if let radioTitle {
                        Label(radioTitle, systemImage: "dot.radiowaves.left.and.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Button { withAnimation(Motion.smooth) { audio.clearQueue() } } label: {
                    Label(localization[.clearQueue], systemImage: "trash")
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .insetSurface(in: ControlShape())
                        .contentShape(ControlShape())
                }
                .buttonStyle(.pressable(haptic: true))
                // The song that plays stays.
                .disabled(count < 2)
            }
            HStack(spacing: 0) {
                autoplaySwitch
                Spacer(minLength: 0)
                SleepTimerMenu()
                ShuffleButton()
                RepeatButton()
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 8)
    }

    private var radioTitle: String? {
        guard let source = audio.radioSource else { return nil }
        switch source {
        case .track(_, let title, _): return String(format: localization[.trackRadioTitle], title)
        case .artist(let name, _): return String(format: localization[.artistRadioTitle], name)
        }
    }

    private var autoplaySwitch: some View {
        let isOn = playback.autoplays
        return Button { playback.autoplays.toggle() } label: {
            Label(localization[.autoplay], systemImage: "infinity")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .insetSurface(in: ControlShape())
                .overlay { ControlShape().strokeBorder(.tint, lineWidth: 1.5).opacity(isOn ? 1 : 0) }
                .contentShape(ControlShape())
        }
        .buttonStyle(.pressable)
        .animation(Motion.snappy, value: isOn)
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint(localization[.autoplayHint])
    }

    // MARK: - Row

    private func row(_ entry: Entry, isCurrent: Bool) -> some View {
        Button {
            if isCurrent { audio.togglePlayPause() } else { audio.jump(to: entry.place) }
        } label: {
            HStack(spacing: Metrics.gap) {
                CoverView(track: entry.track, cornerRadius: Metrics.rowRadius, size: .row)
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
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .opacity(0.6)
                    .accessibilityHidden(true)
            }
            // What was played already steps back.
            .opacity(entry.place < audio.queue.index ? 0.5 : 1)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .swipeActions(edge: .trailing) {
            if !isCurrent {
                Button(role: .destructive) { audio.removeFromQueue(entry.track) } label: {
                    Label(localization[.removeFromQueue], systemImage: "trash")
                }
            }
        }
        .swipeActions(edge: .leading) {
            if !isCurrent { action(.playNext(localization) { audio.playNext(entry.track) }) }
            action(.like(isLiked: library.data.favorites.contains(entry.track.id), localization) {
                Task { await library.toggle(entry.track.id) }
            })
        }
    }

    private func action(_ action: RowAction) -> some View {
        Button(action: action.perform) { Label(action.title, systemImage: action.symbolName) }.tint(action.color)
    }
}
