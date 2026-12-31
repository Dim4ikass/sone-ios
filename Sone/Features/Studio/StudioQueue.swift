import SwiftUI

struct StudioQueue: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var plan: StudioQueuePlan?
    @State private var removing: StudioQueuePlan.Entry?
    @State private var pending: StudioQueueKey?
    @State private var confirming = false
    @State private var activations = 0

    var body: some View {
        let key = StudioQueueKey(audio.queue)
        List {
            header
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            if let current = audio.currentTrack {
                nowPlaying(current)
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
            }
            if let plan {
                ForEach(plan.upcoming) { entry in
                    row(entry.refreshed(in: audio.queue), plan)
                        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 12))
                        .listRowSeparator(.hidden).listRowBackground(Color.clear)
                }
                .onMove { from, to in move(from, to: to, plan) }
                if plan.upcoming.isEmpty {
                    Text(localization[audio.currentTrack == nil ? .queueEmpty : .studioQueueEnd])
                        .font(.subheadline).foregroundStyle(Studio.secondary)
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .sheetScrollEdges()
        .playbackFeedback(trigger: activations)
        .studioPanel()
        .task(id: key) {
            let queue = audio.queue
            let work = Task.detached(priority: .userInitiated) { StudioQueuePlan(queue) }
            let value = await withTaskCancellationHandler(operation: { await work.value }, onCancel: { work.cancel() })
            if !Task.isCancelled { plan = value }
        }
        .alert(removing.map(removeTitle) ?? localization[.studioQueueClear], isPresented: $confirming) {
            Button(localization[.cancel], role: .cancel) { pending = nil }
            Button(localization[removing == nil ? .clearQueue : .removeFromQueue], role: .destructive) {
                guard pending == StudioQueueKey(audio.queue) else { return }
                if let removing {
                    if plan?.canRemove(removing, from: audio.queue) == true { audio.removeFromQueue(removing.track) }
                } else {
                    audio.clearQueue()
                }
                pending = nil
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(localization[.queue]).font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if audio.queue.list.count > 1 {
                Button {
                    pending = StudioQueueKey(audio.queue)
                    removing = nil
                    confirming = true
                } label: {
                    Text(localization[.clear]).font(.footnote.weight(.bold)).foregroundStyle(Color.red)
                        .padding(.horizontal, 12).frame(minHeight: 34)
                        .background(Color.red.opacity(0.13), in: Capsule())
                        .frame(minHeight: 44)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(localization[.clearQueue])
            }
            StudioButton(symbol: "chevron.down", title: .done) { dismiss() }
        }
        .padding(.leading, 16).padding(.trailing, 8).padding(.top, 14).padding(.bottom, 6)
    }

    private func nowPlaying(_ track: Track) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(localization[.nowPlaying]).font(.headline.weight(.bold)).accessibilityAddTraits(.isHeader)
            Button { activations += 1; audio.togglePlayPause() } label: {
                HStack(spacing: 12) {
                    song(track, active: true)
                    StudioIcon(symbol: audio.isPlaying ? "pause.fill" : "play.fill").frame(width: 44, height: 44)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityHint(localization[audio.isPlaying ? .pause : .play])
            Text(localization[.studioNext]).font(.headline.weight(.bold)).padding(.top, 10)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.vertical, 12)
    }

    private func song(_ track: Track, active: Bool) -> some View {
        HStack(spacing: 12) {
            StudioCover(track: track).frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(localization.title(of: track)).font(.body.weight(.medium))
                    .foregroundStyle(active ? Studio.green : Color.white)
                Text(localization.artist(of: track)).font(.subheadline).foregroundStyle(Studio.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 64)
        .contentShape(Rectangle())
    }

    private func row(_ entry: StudioQueuePlan.Entry, _ plan: StudioQueuePlan) -> some View {
        HStack(spacing: 4) {
            Button {
                guard plan.key == StudioQueueKey(audio.queue) else { return }
                activations += 1
                audio.jump(to: entry.place)
            } label: { song(entry.track, active: false) }
            .buttonStyle(.pressable)
            Menu {
                actions(entry, plan)
            } label: {
                Image(systemName: "line.3.horizontal").foregroundStyle(Studio.secondary)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(localization[.more])
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if entry.removable {
                Button(removeTitle(entry), role: .destructive) { remove(entry, plan) }
            }
        }
        .swipeActions(edge: .leading) {
            if entry.place > plan.key.current + 1 {
                Button(localization[.playNext]) { moveToFront(entry, plan) }.tint(Studio.green)
            }
            Button(localization[library.data.favorites.contains(entry.track.id) ? .unlike : .like]) {
                guard !library.isBusy else { return }
                activations += 1
                Task { await library.toggle(entry.track.id) }
            }
        }
    }

    @ViewBuilder private func actions(_ entry: StudioQueuePlan.Entry, _ plan: StudioQueuePlan) -> some View {
        let index = entry.place - plan.key.current - 1
        Button(localization[.play]) {
            if plan.key == StudioQueueKey(audio.queue) { audio.jump(to: entry.place) }
        }
        if index > 0 {
            Button(localization[.playNext]) { moveToFront(entry, plan) }
            Button(localization[.moveUp]) { move(IndexSet(integer: index), to: index - 1, plan) }
        }
        if index + 1 < plan.upcoming.count {
            Button(localization[.moveDown]) { move(IndexSet(integer: index), to: index + 2, plan) }
        }
        if entry.removable {
            Button(removeTitle(entry), role: .destructive) { remove(entry, plan) }
        }
    }

    private func moveToFront(_ entry: StudioQueuePlan.Entry, _ plan: StudioQueuePlan) {
        move(IndexSet(integer: entry.place - plan.key.current - 1), to: 0, plan)
    }

    private func move(_ source: IndexSet, to target: Int, _ plan: StudioQueuePlan) {
        guard let (places, destination) = plan.move(source, to: target, in: audio.queue) else { return }
        withAnimation(reduced ? nil : Motion.smooth) {
            audio.moveInQueue(from: places, to: destination)
        }
    }

    private func removeTitle(_ entry: StudioQueuePlan.Entry) -> String {
        if entry.copies == 1 { return localization[.removeFromQueue] }
        return String(format: localization[.studioQueueAll], entry.copies)
    }

    private func remove(_ entry: StudioQueuePlan.Entry, _ plan: StudioQueuePlan) {
        guard plan.canRemove(entry, from: audio.queue) else { return }
        if entry.copies == 1 {
            audio.removeFromQueue(entry.track)
        } else {
            pending = plan.key
            removing = entry
            confirming = true
        }
    }
}
