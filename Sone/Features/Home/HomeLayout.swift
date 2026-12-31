import SwiftUI

protocol FeedShelf: CaseIterable, Hashable, RawRepresentable where RawValue == String {
    var title: L10nKey { get }
    static var key: String { get }
    static func migrate(_ order: inout [Self], saved: [String])
}

enum ClassicShelf: String, FeedShelf {
    case pins, resume, artists, mixes, finds, releases, recent, charts
    static let key = "home."

    var title: L10nKey {
        switch self {
        case .pins: return .pinned
        case .resume: return .resumeRowTitle
        case .artists: return .artistRadio
        case .mixes: return .mixes
        case .finds: return .mixReleases
        case .releases: return .newReleases
        case .recent: return .recents
        case .charts: return .trends
        }
    }

    static func migrate(_ order: inout [Self], saved: [String]) {
        if !saved.contains(Self.resume.rawValue) {
            order.removeAll { $0 == .resume }
            order.insert(.resume, at: (order.firstIndex(of: .pins) ?? -1) + 1)
        }
        if !saved.contains(Self.artists.rawValue), let resume = order.firstIndex(of: .resume) {
            order.removeAll { $0 == .artists }
            order.insert(.artists, at: resume + 1)
        }
    }
}

enum StudioShelfKind: String, FeedShelf {
    case pins, live, artists, mixes, recent, playlists, favorites, radio, albums, following
    static let key = "home.studio."
    static func migrate(_ order: inout [Self], saved: [String]) {}

    var title: L10nKey {
        switch self {
        case .pins: return .pinned
        case .live: return .studioLive
        case .artists: return .artistRadio
        case .mixes: return .mixes
        case .recent: return .recents
        case .playlists: return .playlists
        case .favorites: return .studioForYou
        case .radio: return .radio
        case .albums: return .studioAlbums
        case .following: return .following
        }
    }
}

typealias HomeLayout = FeedOrder<ClassicShelf>

struct FeedOrder<Section: FeedShelf>: Equatable {
    typealias Shelf = Section
    private(set) var order = Array(Shelf.allCases)
    private(set) var hidden = Set<Shelf>()
    var visible: [Shelf] { order.filter { !hidden.contains($0) } }

    static func load(_ defaults: UserDefaults = .standard) -> Self {
        var result = Self()
        var seen = Set<Shelf>()
        let saved = defaults.stringArray(forKey: Shelf.key + "order") ?? []
        result.order = (saved.compactMap(Shelf.init(rawValue:)) + Array(Shelf.allCases)).filter { seen.insert($0).inserted }
        Shelf.migrate(&result.order, saved: saved)
        result.hidden = Set((defaults.stringArray(forKey: Shelf.key + "hidden") ?? []).compactMap(Shelf.init(rawValue:)))
        return result
    }

    func save(_ defaults: UserDefaults = .standard) {
        defaults.set(order.map(\.rawValue), forKey: Shelf.key + "order")
        defaults.set(hidden.map(\.rawValue), forKey: Shelf.key + "hidden")
    }

    mutating func reorder(_ source: IndexSet, _ destination: Int) {
        order = PinStore.moving(order, from: source, to: destination)
    }

    subscript(shows shelf: Shelf) -> Bool {
        get { !hidden.contains(shelf) }
        set {
            if newValue { hidden.remove(shelf) } else { hidden.insert(shelf) }
        }
    }
}

struct HomeLayoutEditor<Section: FeedShelf>: View {
    @EnvironmentObject private var localization: LocalizationManager
    @Environment(\.dismiss) private var dismiss
    @Binding var layout: FeedOrder<Section>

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
            Button { layout = FeedOrder() } label: {
                Label(localization[.reset], systemImage: "arrow.counterclockwise")
                    .font(.subheadline).frame(minHeight: 44)
            }
            .disabled(layout == FeedOrder())
        }
        .fontDesign(.default)
        .presentationDetents([.height(550), .large])
        .presentationDragIndicator(.visible)
        .glassSheet()
        .onChange(of: layout) { _, value in value.save() }
    }
}


struct PinOrder: View {
    @EnvironmentObject private var localization: LocalizationManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var pins: PinStore
    @EnvironmentObject private var start: StartPinStore
    @Environment(\.dismiss) private var dismiss
    let home: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(localization[home ? .home : .library]).font(.headline)
                Spacer()
                Button(localization[.done]) { dismiss() }.frame(minHeight: 44)
            }
            .padding(.horizontal, 20).padding(.top, 16)
            List {
                if home {
                    ForEach(start.pins) { pin in
                        Label(title(pin), systemImage: "pin.fill").lineLimit(1)
                    }
                    .onMove { start.move($0, to: $1) }
                } else {
                    ForEach(pins.pins) { pin in
                        let list = pin.kind == .playlist ? library.playlist(pin.key) : nil
                        Label(list?.title ?? pin.title, systemImage: "pin.fill").lineLimit(1)
                    }
                    .onMove { pins.move($0, to: $1) }
                }
            }
            .listStyle(.plain)
            .sheetScrollEdges()
            .environment(\.editMode, .constant(.active))
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func title(_ pin: StartPin) -> String {
        switch pin.target {
        case .favorites: return localization[.favorites]
        case .playlist(let id): return library.playlist(id)?.title ?? localization[.unavailable]
        case .station(let station): return station.name
        }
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
