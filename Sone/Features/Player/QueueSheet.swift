import SwiftUI

/// Everything that plays, in the order in which it plays. A long press moves a song, a swipe to the left removes it.
struct QueueSheet: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    private typealias Entry = StudioQueuePlan.Entry
    @State private var layout: UUID?
    @State private var entries: [Entry] = []
    @State private var removing: (row: Entry, key: StudioQueueKey)?
    @State private var confirming = false
    @State private var activations = 0

    var body: some View {
        let key = StudioQueueKey(audio.queue)
        let index = key.current
        let current = entries.indices.contains(index) ? entries[index] : nil

        VStack(spacing: 0) {

            if audio.queue.list.isEmpty {
                header(count: 0)
                EmptyStateView(symbolName: "list.bullet", title: localization[.queue], text: localization[.queueEmpty])
                Spacer(minLength: 0)
            } else if entries.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    header(count: audio.queue.list.count)
                    LoadingRows().padding(.horizontal, 20)
                    Spacer(minLength: 0)
                }
            } else {
                ScrollViewReader { proxy in
                    List {
                        header(count: entries.count)
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        ForEach(entries) { entry in
                            row(entry.refreshed(in: audio.queue), key: key)
                                .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                        }
                        .onMove {
                            guard layout == key.layout, key == StudioQueueKey(audio.queue) else { return }
                            activations += 1
                            audio.moveInQueue(from: $0, to: $1)
                        }
                    }
                    .listStyle(.plain)
                    .sheetScrollEdges()
                    .scrollContentBackground(.hidden)
                    .disabled(layout != key.layout)
                    .onAppear {
                        if let current { proxy.scrollTo(current.id, anchor: UnitPoint(x: 0.5, y: 0.2)) }
                    }
                }
            }
        }
        .task(id: key.layout) {
            guard layout != key.layout else { return }
            let queue = audio.queue
            let work = Task.detached(priority: .userInitiated) { StudioQueuePlan.entries(in: queue, from: 0) }
            let rows = await withTaskCancellationHandler(operation: { await work.value }, onCancel: { work.cancel() })
            guard !Task.isCancelled, key.layout == audio.queue.layoutID else { return }
            entries = rows
            layout = key.layout
        }
        .playbackFeedback(trigger: activations)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .glassSheet()
        .alert(removing.map { removeTitle($0.row) } ?? localization[.removeFromQueue], isPresented: $confirming) {
            Button(localization[.cancel], role: .cancel) { removing = nil }
            Button(localization[.removeFromQueue], role: .destructive) {
                guard let pending = removing else { return }
                removing = nil
                if pending.row.canRemove(from: audio.queue, key: pending.key) {
                    activations += 1
                    audio.removeFromQueue(pending.row.track)
                }
            }
        }
    }

    private func removeTitle(_ entry: Entry) -> String {
        guard entry.copies > 1 else { return localization[.removeFromQueue] }
        return String(format: localization[.studioQueueAll], entry.copies)
    }

    private func remove(_ entry: Entry, key: StudioQueueKey) {
        guard entry.canRemove(from: audio.queue, key: key) else { return }
        if entry.copies > 1 {
            removing = (entry, key)
            confirming = true
        } else {
            activations += 1
            audio.removeFromQueue(entry.track)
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
                    Label(localization[.clear], systemImage: "trash")
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 36)
                        .foregroundStyle(Color.red)
                        .background(Color.red.opacity(0.12), in: ControlShape())
                        .contentShape(ControlShape())
                }
                .accessibilityLabel(localization[.clearQueue])
                .buttonStyle(.pressable(haptic: true))
                // The song that plays stays.
                .disabled(count < 2)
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

    // MARK: - Row

    private func row(_ entry: Entry, key: StudioQueueKey) -> some View {
        let isCurrent = entry.place == key.current
        return Button {
            guard key == StudioQueueKey(audio.queue) else { return }
            activations += 1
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
        .swipeActions(edge: .trailing, allowsFullSwipe: entry.copies == 1) {
            if entry.removable {
                Button(role: .destructive) { remove(entry, key: key) } label: {
                    Label(removeTitle(entry), systemImage: "trash")
                }
            }
        }
        .swipeActions(edge: .leading) {
            if !isCurrent, entry.place != key.current + 1 {
                action(.playNext(localization) {
                    guard key == StudioQueueKey(audio.queue) else { return }
                    activations += 1
                    audio.moveInQueue(from: IndexSet(integer: entry.place), to: key.current + 1)
                })
            }
            action(.like(isLiked: library.data.favorites.contains(entry.track.id), localization) {
                guard !library.isBusy else { return }
                activations += 1
                Task { await library.toggle(entry.track.id) }
            })
        }
    }

    private func action(_ action: RowAction) -> some View {
        Button(action: action.perform) { Label(action.title, systemImage: action.symbolName) }.tint(action.color)
    }
}
