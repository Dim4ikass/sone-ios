import SwiftUI

/// What is pinned, the categories in the order of the user, and below them computed playlists and the newest songs.
struct LibraryScreen: View {
    @Environment(\.appDesign) private var design
    @Environment(\.engine) private var audio
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter

    @State private var isEditing = false
    @State private var isDragging = false

    private static let recentLimit = 40

    var body: some View {
        TabScaffold(.library, title: localization[.library]) {
            actions
        } content: {
            if !isEditing { PinnedSection() }
            if design == .blockworld && !isEditing {
                BlockCategories()
            } else {
                CategoryList(isEditing: isEditing, isDragging: $isDragging)
            }
            if let problem = library.problem {
                Text(localization[problem]).font(.footnote).foregroundStyle(.secondary)
            }
            if !isEditing {
                SmartShelf().transition(.opacity)
                recentlyAdded.transition(.opacity)
            }
        }
        .scrollDisabled(isDragging)
        .refreshable { await library.reload() }
        .animation(Motion.smooth, value: isEditing)
        .sensoryFeedback(.selection, trigger: isEditing)
    }

    private var actions: some View {
        ZStack(alignment: .trailing) {
            if isEditing {
                Button { isEditing = false } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                        .background(.blue, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(localization[.done])
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                HStack(spacing: 8) {
                    HStack(spacing: 0) {
                        icon("text.badge.plus", .createPlaylist) { router.quickAdd = .create }
                        icon("checklist", .editCategories) { isEditing = true }
                    }
                    .padding(.horizontal, 4)
                    .glassSurface(in: ControlShape(), interactive: true)
                    ProfileButton()
                }
                .transition(.scale(scale: 0.9, anchor: .trailing).combined(with: .opacity))
            }
        }
        .animation(Motion.snappy, value: isEditing)
    }

    private func icon(_ symbolName: String, _ title: L10nKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbolName)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable(haptic: true))
        .accessibilityLabel(localization[title])
    }

    // MARK: - Recently added

    private var recentlyAdded: some View {
        SectionView(localization[.recentlyAdded]) {
            if library.tracks.isEmpty {
                if library.isBusy {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 140)
                } else {
                    VStack(spacing: 0) {
                        EmptyStateView(
                            symbolName: "music.note",
                            title: localization[.libraryEmptyTitle],
                            text: localization[.libraryEmptyText]
                        )
                        AccentButton(title: localization[.importMusic], symbolName: "plus") {
                            router.quickAdd = .load
                        }
                        .padding(.bottom, 24)
                    }
                    .frame(maxWidth: .infinity)
                    .glassPanel()
                }
            } else {
                let tracks = Array(library.tracks.prefix(Self.recentLimit))
                LazyVGrid(columns: CardGrid.columns, spacing: Metrics.margin) {
                    PaperForEach(tracks) { track in
                        Button { audio?.play(track, in: tracks) } label: {
                            CoverCard(
                                track: track,
                                title: localization.title(of: track),
                                subtitle: localization.artist(of: track),
                                width: nil
                            )
                        }
                        .buttonStyle(.pressable)
                        .contextMenu { TrackMenu(track: track) }
                    }
                }
            }
        }
    }
}

/// The rows can be hidden and moved while they are edited. Each row lies at a place that is computed from its
/// index, so a row under the finger and the rows that make way for it never fight over their position.
private struct CategoryList: View {
    @EnvironmentObject private var layout: LibraryLayoutStore
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var router: AppRouter

    let isEditing: Bool
    @Binding var isDragging: Bool

    private struct Drag: Equatable {
        let category: LibraryCategory
        let distance: CGFloat
    }

    /// Resets itself when the system cancels the gesture.
    @GestureState private var drag: Drag? = nil
    /// Where the row lay when the finger took it.
    @State private var origin: (start: CGPoint, index: Int)?
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 54

    private var shown: [LibraryLayoutStore.Entry] {
        isEditing ? layout.entries : layout.entries.filter(\.isVisible)
    }

    var body: some View {
        let entries = shown
        ZStack(alignment: .top) {
            ForEach(entries) { entry in
                let index = entries.firstIndex { $0.id == entry.id } ?? 0
                let isHeld = drag?.category == entry.category
                row(entry, isHeld: isHeld, isLast: index == entries.count - 1)
                    .frame(height: rowHeight)
                    .offset(y: isHeld ? heldPosition(index, count: entries.count) : CGFloat(index) * rowHeight)
                    .animation(isHeld ? nil : Motion.snappy, value: index)
                    .animation(isHeld ? nil : Motion.bouncy, value: isHeld)
                    .zIndex(isHeld ? 1 : 0)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .frame(height: CGFloat(entries.count) * rowHeight, alignment: .top)
        .glassPanel()
        // With all categories hidden only the edge of the glass would be left.
        .opacity(entries.isEmpty ? 0 : 1)
        .animation(Motion.smooth, value: isEditing)
        .onChange(of: drag != nil) { _, isActive in isDragging = isActive }
        .sensoryFeedback(.impact(weight: .light), trigger: layout.entries.map(\.id)) { _, _ in drag != nil }
    }

    private func heldPosition(_ index: Int, count: Int) -> CGFloat {
        let start = CGFloat(origin?.index ?? index) * rowHeight
        return min(CGFloat(count - 1) * rowHeight, max(0, start + (drag?.distance ?? 0)))
    }

    // MARK: - Row

    private func row(_ entry: LibraryLayoutStore.Entry, isHeld: Bool, isLast: Bool) -> some View {
        HStack(spacing: 0) {
            Button {
                if isEditing {
                    withAnimation(Motion.snappy) { layout.setVisible(!entry.isVisible, entry.category) }
                } else {
                    router.open(.category(entry.category))
                }
            } label: {
                HStack(spacing: Metrics.gap) {
                    if isEditing {
                        Image(systemName: entry.isVisible ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 22))
                            .foregroundStyle(entry.isVisible ? AnyShapeStyle(.blue) : AnyShapeStyle(.secondary))
                            .contentTransition(.symbolEffect(.replace))
                            .transition(.move(edge: .leading).combined(with: .opacity))
                    }
                    Image(systemName: entry.category.symbolName)
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.tint)
                        .frame(width: 30)
                    Text(localization[entry.category.titleKey])
                        .font(.title3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    if !isEditing {
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, Metrics.margin)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityAddTraits(isEditing && entry.isVisible ? .isSelected : [])
            // An empty menu does not open.
            .contextMenu { if entry.category == .favorites, !isEditing { StartPinButton(.favorites) } }

            if isEditing {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 56)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .highPriorityGesture(reordering(entry.category))
                    .accessibilityHidden(true)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .background {
            if isHeld {
                // As round as the panel, whose first or last row it may be.
                RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous)
                    .fill(.regularMaterial)
                    .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
            }
        }
        .overlay(alignment: .bottom) {
            if !isLast, !isHeld { Divider().padding(.leading, 58) }
        }
        .accessibilityActions {
            if isEditing {
                Button(localization[.moveUp]) { move(entry.category, by: -1) }
                Button(localization[.moveDown]) { move(entry.category, by: 1) }
            }
        }
    }

    // MARK: - Order

    private func reordering(_ category: LibraryCategory) -> some Gesture {
        // Measured on the screen: the handle itself moves along with the finger.
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($drag) { value, state, _ in
                state = Drag(category: category, distance: value.translation.height)
            }
            .onChanged { value in
                guard let index = place(of: category) else { return }
                if origin?.start != value.startLocation { origin = (value.startLocation, index) }
                let start = origin?.index ?? index
                let target = start + Int((value.translation.height / rowHeight).rounded())
                move(category, by: min(layout.entries.count - 1, max(0, target)) - index)
            }
    }

    private func place(of category: LibraryCategory) -> Int? {
        layout.entries.firstIndex { $0.category == category }
    }

    private func move(_ category: LibraryCategory, by distance: Int) {
        guard distance != 0, let index = place(of: category), layout.entries.indices.contains(index + distance) else { return }
        // The destination counts the places before the row is taken out.
        layout.move(from: IndexSet(integer: index), to: index + distance + (distance > 0 ? 1 : 0))
    }
}
