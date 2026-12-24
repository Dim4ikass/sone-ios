import Combine

enum AppTab: Hashable {
    case home
    case search
    case library
}

@MainActor
final class AppRouter: ObservableObject {
    @Published var tab: AppTab = .home
    @Published var isPlayerPresented = false
}
