import SwiftUI

struct HomeLayout: Equatable {
    enum Shelf: String, CaseIterable {
        case pins, resume, mixes, finds, releases, recent, charts

        var title: L10nKey {
            switch self {
            case .pins: return .pinned
            case .resume: return .resumeRowTitle
            case .mixes: return .mixes
            case .finds: return .newFinds
            case .releases: return .newReleases
            case .recent: return .recents
            case .charts: return .trends
            }
        }
    }

    private(set) var order = Shelf.allCases
    private(set) var hidden = Set<Shelf>()
    var visible: [Shelf] { order.filter { !hidden.contains($0) } }

    static func load(_ defaults: UserDefaults = .standard) -> Self {
        var result = Self()
        var seen = Set<Shelf>()
        let saved = defaults.stringArray(forKey: "home.order") ?? []
        result.order = (saved.compactMap(Shelf.init(rawValue:)) + Shelf.allCases).filter { seen.insert($0).inserted }
        // An order from before "continue listening" gets it below the pins and not at the very end.
        if !saved.contains(Shelf.resume.rawValue) {
            result.order.removeAll { $0 == .resume }
            let pins = result.order.firstIndex(of: .pins) ?? -1
            result.order.insert(.resume, at: pins + 1)
        }
        result.hidden = Set((defaults.stringArray(forKey: "home.hidden") ?? []).compactMap(Shelf.init(rawValue:)))
        return result
    }

    func save(_ defaults: UserDefaults = .standard) {
        defaults.set(order.map(\.rawValue), forKey: "home.order")
        defaults.set(hidden.map(\.rawValue), forKey: "home.hidden")
    }

    mutating func reorder(_ source: IndexSet, _ destination: Int) {
        let indices = source.filter(order.indices.contains)
        let moving = indices.map { order[$0] }
        let target = destination - indices.filter { $0 < destination }.count
        order.removeAll { moving.contains($0) }
        order.insert(contentsOf: moving, at: max(0, min(target, order.count)))
    }

    subscript(shows shelf: Shelf) -> Bool {
        get { !hidden.contains(shelf) }
        set {
            if newValue { hidden.remove(shelf) } else { hidden.insert(shelf) }
        }
    }
}

struct HomeLayoutEditor: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss
    @Binding var layout: HomeLayout

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(localization[.editHome]).font(.headline)
                Spacer(minLength: 4)
                Button { dismiss() } label: {
                    Image(systemName: "checkmark").font(.body.weight(.bold))
                        .frame(width: 44, height: 44)
                        .glassSurface(in: Circle(), interactive: true)
                }
                .accessibilityLabel(localization[.done])
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            List {
                ForEach(layout.order, id: \.self) { shelf in
                    let visible = layout[shows: shelf]
                    Button {
                        layout[shows: shelf] = !visible
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: visible ? "eye" : "eye.slash")
                                .frame(width: 26).foregroundStyle(.tint)
                            Text(localization[shelf.title]).font(.subheadline.weight(.medium))
                                .foregroundStyle(visible ? Color.primary : Color.secondary)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressable(haptic: true))
                    .accessibilityLabel(localization[shelf.title])
                    .accessibilityAddTraits(visible ? .isSelected : [])
                    .listRowBackground(Color.clear)
                }
                .onMove { from, to in layout.reorder(from, to) }
            }
            .listStyle(.plain)
            .sheetScrollEdges()
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(.active))
            Button { layout = HomeLayout() } label: {
                Label(localization[.reset], systemImage: "arrow.counterclockwise")
                    .font(.subheadline).frame(minHeight: 44)
            }
            .disabled(layout == HomeLayout())
        }
        .fontDesign(.default)
        .presentationDetents([.height(550), .large])
        .presentationDragIndicator(.visible)
        .glassSheet()
        .onChange(of: layout) { _, value in value.save() }
    }
}


/// A pull can cross the threshold repeatedly, but should feel like a single gesture.
struct HomePull {
    static let threshold = 12
    private(set) var stage = 0
    private(set) var ticks = 0
    private var tracking = false
    private var signalled = false

    mutating func begin() {
        tracking = true
        signalled = false
        stage = 0
    }

    mutating func update(_ step: Int) {
        guard tracking else { return }
        stage = min(Self.threshold, max(0, step))
        if stage == Self.threshold && !signalled {
            signalled = true
            ticks += 1
        }
    }

    mutating func finish() -> Bool {
        defer { tracking = false; stage = 0 }
        return tracking && stage == Self.threshold
    }
}
