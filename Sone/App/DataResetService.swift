import Combine

/// Lets the settings delete everything. `AppContainer` knows how.
@MainActor
final class DataResetService: ObservableObject {
    @Published private(set) var isRunning = false
    var work: (() async -> Void)?

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        await work?()
        isRunning = false
    }
}
