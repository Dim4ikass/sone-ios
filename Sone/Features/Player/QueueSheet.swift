import SwiftUI

/// Everything that plays, in the order in which it plays. A long press moves a song, a swipe to the left removes it.
struct QueueSheet: View {
    @EnvironmentObject private var audio: AudioEngineManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    /// A list may contain a song twice.
    private struct Entry: Identifiable {
        let id: String
        let place: Int
        let track: Track
    }

    var body: some View {
        let entries = self.entries
        let index = audio.queue.index
        let current = entries.indices.contains(index) ? entries[index] : nil

        VStack(spacing: 0) {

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
        .modifier(QueueHeader(bar: header(count: entries.count)))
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

    private struct QueueHeader<Bar: View>: ViewModifier {
        let bar: Bar

        func body(content: Content) -> some View {
            #if compiler(>=6.2)
            if #available(iOS 26, *) {
                content.safeAreaBar(edge: .top, spacing: 0) { bar }
                    .scrollEdgeEffectStyle(.soft, for: .top)
            } else {
                legacy(content)
            }
            #else
            legacy(content)
            #endif
        }

        private func legacy(_ content: Content) -> some View {
            content.safeAreaInset(edge: .top, spacing: 0) {
                bar.background {
                    GeometryReader { proxy in
                        TopEdgeBlur(strength: 1, edge: proxy.size.height)
                    }
                    .allowsHitTesting(false)
                }
            }
        }
    }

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
