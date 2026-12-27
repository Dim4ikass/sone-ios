import SwiftUI

struct HomeLayout: Equatable {
    enum Shelf: String, CaseIterable {
        case pins, mixes, finds, releases, recent, charts

        var title: L10nKey {
            switch self {
            case .pins: return .pinned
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
        result.hidden = Set((defaults.stringArray(forKey: "home.hidden") ?? []).compactMap(Shelf.init(rawValue:)))
        return result
    }

    func save(_ defaults: UserDefaults = .standard) {
        defaults.set(order.map(\.rawValue), forKey: "home.order")
        defaults.set(hidden.map(\.rawValue), forKey: "home.hidden")
    }

    mutating func move(_ shelf: Shelf, by step: Int) {
        guard let i = order.firstIndex(of: shelf), order.indices.contains(i + step) else { return }
        order.swapAt(i, i + step)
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
        NavigationStack {
            List {
                ForEach(layout.order, id: \.self) { shelf in
                    HStack {
                        Toggle(localization[shelf.title], isOn: $layout[shows: shelf])
                        arrow(shelf, -1)
                        arrow(shelf, 1)
                    }
                }
                Button(localization[.reset]) { layout = HomeLayout() }
            }
            .navigationTitle(localization[.editHome])
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(localization[.done]) { dismiss() }
                }
            }
        }
        .onChange(of: layout) { _, value in value.save() }
    }

    private func arrow(_ shelf: HomeLayout.Shelf, _ step: Int) -> some View {
        Button { layout.move(shelf, by: step) } label: {
            Image(systemName: step < 0 ? "chevron.up" : "chevron.down")
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.pressable)
        .disabled(shelf == (step < 0 ? layout.order.first : layout.order.last))
        .accessibilityLabel(localization[shelf.title] + ", " + localization[step < 0 ? .moveUp : .moveDown])
    }
}
