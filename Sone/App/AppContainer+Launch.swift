import SwiftUI

/// The order in which the app wakes up. The first screen gets what is stored on the device. Whatever reads every file or
/// asks the internet waits until this screen stands still.
extension AppContainer {
    private static let pause = Duration.milliseconds(1500)

    /// Not a part of the task of a view, which may be cancelled halfway.
    func launch() {
        guard !isLaunched else { return }
        isLaunched = true
        Task { await wakeUp() }
    }

    private func wakeUp() async {
        async let photo: Void = appearance.loadPhoto()
        async let avatar: Void = profile.loadAvatar()
        await library.loadStored()
        await recommendations.loadStored()
        _ = await (photo, avatar)

        try? await Task.sleep(for: Self.pause)
        await library.reload()
        await downloads.synchronize()
        await sync.wake()
        await recommendations.refresh()
        await updates.checkVersion()
        isAwake = true
        autoCache.wake()
        await Task.detached(priority: .background) { CoverImageCache.trim() }.value
    }

    /// The app is back on the screen. At the launch `launch` does the same in its own order.
    func didBecomeActive() async {
        guard isAwake else { return }
        sync.didBecomeActive()
        await recommendations.refresh()
        await updates.checkVersion()
    }
}
