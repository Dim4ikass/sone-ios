import Combine
import SwiftUI

struct LibraryLetter: Identifiable, Equatable {
    let title: String
    let id: String

    static func sections<Item>(_ items: [Item], key: (Item) -> String, name: (Item) -> String?) -> [Self] {
        guard items.count >= 16 else { return [] }
        var seen = Set<String>(), result = [Self]()
        for (index, item) in items.enumerated() {
            if index.isMultiple(of: 256), Task.isCancelled { return [] }
            guard let text = name(item) else { continue }
            let first = text.first(where: { !$0.isWhitespace })
            let title = first.map { $0.isLetter ? SongText.fold(String($0)).uppercased() : "#" } ?? "#"
            if seen.insert(title).inserted { result.append(Self(title: title, id: key(item))) }
        }
        return result.count > 1 ? result : []
    }
}

struct SongIndex: ViewModifier {
    @EnvironmentObject private var library: LibraryStore
    @StateObject private var display = LibraryDisplay()
    let order: ListOrder
    let ids: [String]

    func body(content: Content) -> some View {
        let key = ArrangeKey(revision: library.revision, order: order, text: "", ids: ids)
        content.modifier(LibraryIndex(display: display))
            .task(id: key) {
                guard key.order == .title || key.order == .artist else { display.letters = []; return }
                let items = library.data.items
                let task = Task.detached(priority: .userInitiated) {
                    LibraryLetter.sections(key.ids, key: { $0 }) { id in
                        key.order == .title ? items[id]?.title : items[id]?.artist
                    }
                }
                let letters = await withTaskCancellationHandler(operation: { await task.value }, onCancel: { task.cancel() })
                if !Task.isCancelled { display.letters = letters }
            }
    }
}

/// The first visible item's stable ID survives switching between a row and
/// a grid cell. Crossing the reference line doesn't invalidate the parent.
@MainActor
final class LibraryDisplay: ObservableObject {
    @Published private(set) var grid: Bool
    @Published var letters = [LibraryLetter]()
    private var visible = Set<String>()
    private(set) var target: String?

    init(grid: Bool = false) { self.grid = grid }

    func mark(_ id: String, visible: Bool) {
        if visible { self.visible.insert(id) } else { self.visible.remove(id) }
    }

    func toggle() {
        target = visible.sorted().first
        visible.removeAll()
        grid.toggle()
    }
}

struct LibraryDisplayButton: View {
    @EnvironmentObject private var localization: LocalizationManager
    @ObservedObject var display: LibraryDisplay

    var body: some View {
        Button { display.toggle() } label: {
            Image(systemName: display.grid ? "list.bullet" : "square.grid.2x2")
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(localization[display.grid ? .studioList : .studioGrid])
    }
}

struct LibraryAnchor: ViewModifier {
    let display: LibraryDisplay
    let id: String

    func body(content: Content) -> some View {
        content.id(id)
            .onGeometryChange(for: Bool.self) { proxy in
                let frame = proxy.frame(in: .named("library.viewport"))
                return frame.minY <= 86 && frame.maxY > 66
            } action: { value in display.mark(id, visible: value) }
            .onDisappear { display.mark(id, visible: false) }
    }
}

struct LibraryIndex: ViewModifier {
    @ObservedObject var display: LibraryDisplay

    func body(content: Content) -> some View {
        ScrollViewReader { reader in
            content.coordinateSpace(.named("library.viewport"))
                .overlay(alignment: .trailing) {
                    if !display.letters.isEmpty {
                        AlphabetRail(letters: display.letters) { reader.scrollTo($0, anchor: UnitPoint(x: 0.5, y: 0.12)) }
                            .padding(.vertical, 56)
                    }
                }
                .onChange(of: display.grid) { _, _ in
                    if let target = display.target {
                        reader.scrollTo(target, anchor: UnitPoint(x: 0.5, y: 0.12))
                    }
                }
        }
    }
}

private struct AlphabetRail: View {
    @EnvironmentObject private var localization: LocalizationManager
    @State private var active: Int?
    @State private var spoken = 0
    let letters: [LibraryLetter]
    let move: (String) -> Void

    var body: some View {
        GeometryReader { proxy in
            let count = max(1, letters.count)
            let height = max(1, min(proxy.size.height, CGFloat(count) * 18))
            let step = max(1, Int(ceil(CGFloat(count) * 12 / height)))
            VStack(spacing: 0) {
                ForEach(Array(stride(from: 0, to: letters.count, by: step)), id: \.self) { i in
                    Text(letters[i].title).font(.system(size: 10, weight: .bold)).lineLimit(1)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: 23, height: height)
            .foregroundStyle(.tint)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                let index = min(count - 1, max(0, Int(value.location.y / height * CGFloat(count))))
                guard index != active, letters.indices.contains(index) else { return }
                active = index
                spoken = index
                move(letters[index].id)
            }.onEnded { _ in active = nil })
            .overlay(alignment: .leading) {
                if let active, letters.indices.contains(active) {
                    Text(letters[active].title).font(.headline)
                        .frame(width: 44, height: 44).glassSurface(in: Circle())
                        .offset(x: -48).allowsHitTesting(false)
                }
            }
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .frame(width: 23)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(localization[.alphabeticalIndex])
        .accessibilityValue(letters.indices.contains(spoken) ? letters[spoken].title : "")
        .accessibilityAdjustableAction { direction in
            let index = min(letters.count - 1, max(0, spoken + (direction == .increment ? 1 : -1)))
            if letters.indices.contains(index) {
                spoken = index
                move(letters[index].id)
            }
        }
    }
}

struct CatalogItems<Item: Identifiable & Equatable & Sendable, Cell: View>: View where Item.ID == String {
    private struct Request: Equatable {
        let items: [Item]
        let order: ListOrder
    }

    @ObservedObject var display: LibraryDisplay
    let items: [Item]
    let order: ListOrder
    let name: @Sendable (Item) -> String
    @ViewBuilder let cell: (Item) -> Cell

    var body: some View {
        Group {
            if display.grid {
                LazyVGrid(columns: CardGrid.columns, alignment: .center, spacing: Metrics.margin) {
                    ForEach(items) { item in cell(item).modifier(LibraryAnchor(display: display, id: item.id)) }
                }
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in cell(item).modifier(LibraryAnchor(display: display, id: item.id)) }
                }
                .listCard(isShown: !items.isEmpty)
            }
        }
        .padding(.trailing, display.letters.isEmpty ? 0 : 10)
        .task(id: Request(items: items, order: order)) {
            guard order == .title || order == .artist else { display.letters = []; return }
            let task = Task.detached(priority: .userInitiated) { [items, name] in
                LibraryLetter.sections(items, key: { $0.id }, name: { name($0) })
            }
            let result = await withTaskCancellationHandler(operation: { await task.value }, onCancel: { task.cancel() })
            if !Task.isCancelled { display.letters = result }
        }
    }
}

struct PreviewArtwork: ViewModifier {
    @EnvironmentObject private var localization: LocalizationManager
    @State private var open = false
    let art: CoverArt
    let title: String

    func body(content: Content) -> some View {
        content.contentShape(Rectangle())
            .onTapGesture { open = true }
            .accessibilityLabel(localization[.coverPreview])
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { open = true }
            .fullScreenCover(isPresented: $open) { ArtworkPreview(art: art, title: title) }
    }
}
