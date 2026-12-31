import Combine
import UIKit
#if canImport(BackgroundTasks)
import BackgroundTasks
#endif

/// One import queue, with at most one system grant. The SQLite job is authoritative across launches.
@MainActor
final class ImportExecution {
    private let library: LibraryStore
    private let strings: LocalizationManager
    private let display: ImportDisplay
    private let scheduler = BGTaskScheduler.shared
    private let requests = DispatchQueue(label: "sone.import.requests", qos: .utility)
    private let wakeID: String
    private let transferID: String
    private var registered = false
    private var canContinue = false
    private var foreground = false
    private var opening: Task<Void, Never>?
    private var ready = false
    private var restoring = false
    private var wakePending = false
    private var run: UUID?
    private var grant: BGTask?
    private var requestID: UUID?
    private var short = UIBackgroundTaskIdentifier.invalid
    private var observingBattery = false
    private var observation: AnyCancellable?
    private var lastUpdate = -Double.infinity

    init(library: LibraryStore, strings: LocalizationManager) {
        self.library = library
        self.strings = strings
        display = ImportDisplay(strings: strings)
        let prefix = (Bundle.main.bundleIdentifier ?? "com.dim4ikass.sone") + ".import."
        wakeID = prefix + "resume"
        // The serialized queue uses one concrete wildcard suffix per process, registered only once.
        transferID = prefix + "active." + UUID().uuidString
    }

    /// Called in App.init, before the launch delegate returns, including headless launches.
    func register() {
        registered = scheduler.register(forTaskWithIdentifier: wakeID, using: .main) { [weak self] task in
            MainActor.assumeIsolated {
                guard let self, task is BGProcessingTask else { task.setTaskCompleted(success: false); return }
                self.accept(task, continued: false)
            }
        }
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            canContinue = scheduler.register(forTaskWithIdentifier: transferID, using: .main) { [weak self] task in
                MainActor.assumeIsolated {
                    guard let self, task is BGContinuedProcessingTask else { task.setTaskCompleted(success: false); return }
                    self.accept(task, continued: true)
                }
            }
        }
        #endif
        library.onImportStart = { [weak self] id, user in self?.begin(id, user: user) }
        library.onImportEnd = { [weak self] id in self?.finish(id) }
        library.onImportWake = { [weak self] in self?.resume() }
        observation = library.meter.$progress.compactMap { $0 }.sink { [weak self] in self?.publish($0) }
        NetworkStatus.shared.onChange { [weak self] in
            guard NetworkStatus.shared.isOnline, self?.library.meter.progress?.phase == .offline else { return }
            self?.resume()
        }
    }

    /// Share the initial read between SwiftUI and a scheduled wake with no scene.
    func loadLibrary() async {
        if opening == nil { opening = Task { [library] in await library.loadStored() } }
        await opening?.value
        ready = true
        resume()
    }

    func setForeground(_ active: Bool) {
        foreground = active
        if active {
            resume()
            if let progress = library.meter.progress { publish(progress, force: true) }
        } else if run != nil, grant == nil {
            acquireShortTime()
        }
    }

    private func resume() {
        guard ready, foreground || grant != nil else { return }
        guard run == nil, !restoring else {
            // Foreground can return while the old worker is checkpointing an interruption.
            // A retry timer can also fire while restoreImport is reloading the library.
            if library.importRequest == .interrupted || run == nil { wakePending = true }
            return
        }
        wakePending = false
        restoring = true
        Task {
            await library.restoreImport()
            restoring = false
            if consumeWake() { return }
            // A stale request may find a paused, cancelled or already completed job.
            if run == nil, let grant {
                if shouldResume { schedule() } else { cancel(wakeID) }
                complete(grant, success: !shouldResume)
            }
        }
    }

    @discardableResult
    private func consumeWake() -> Bool {
        guard wakePending, run == nil, !restoring else { return false }
        wakePending = false
        guard shouldResume, foreground || grant != nil else { return false }
        resume()
        return true
    }

    private var shouldResume: Bool {
        switch library.meter.progress?.phase {
        case .offline?, .rateLimited?, .interrupted?: return true
        default: return false
        }
    }

    private func begin(_ id: UUID, user: Bool) {
        run = id
        lastUpdate = -.infinity
        observingBattery = !UIDevice.current.isBatteryMonitoringEnabled
        if observingBattery { UIDevice.current.isBatteryMonitoringEnabled = true }
        checkPower()
        schedule()
        if grant == nil { acquireShortTime() }
        #if compiler(>=6.2)
        if #available(iOS 26, *), user, foreground, canContinue, grant == nil {
            let ticket = UUID()
            requestID = ticket
            let title = strings[.importMusic]
            let status = strings[.importPreparing]
            requests.async { [weak self, transferID] in
                let request = BGContinuedProcessingTaskRequest(identifier: transferID, title: title, subtitle: status)
                // A rejected grant leaves the existing worker and its checkpoint intact.
                request.strategy = .fail
                do { try BGTaskScheduler.shared.submit(request) } catch {
                    Task { @MainActor in
                        guard let self, self.requestID == ticket else { return }
                        self.requestID = nil
                        if let value = self.library.meter.progress { self.publish(value, force: true) }
                    }
                }
            }
        }
        #endif
        if let value = library.meter.progress { publish(value, force: true) }
    }

    private func accept(_ task: BGTask, continued: Bool) {
        guard grant == nil, continued ? (requestID != nil && run != nil) : requestID == nil else {
            task.setTaskCompleted(success: false)
            return
        }
        grant = task
        task.expirationHandler = { [weak self, weak task] in
            Task { @MainActor in
                guard let self, let task, self.grant === task else { return }
                if continued || !self.foreground { self.library.interruptImport() }
                self.complete(task, success: false)
            }
        }
        endShortTime()
        if continued {
            if let progress = library.meter.progress { publish(progress, force: true) }
        } else {
            schedule()
            Task { await loadLibrary() }
        }
    }

    private func complete(_ task: BGTask, success: Bool) {
        guard grant === task else { return }
        grant = nil
        task.expirationHandler = nil
        task.setTaskCompleted(success: success)
    }

    private func acquireShortTime() {
        guard short == .invalid, let id = run else { return }
        short = UIApplication.shared.beginBackgroundTask(withName: "Import checkpoint") { [weak self] in
            guard let self, self.run == id else { return }
            if self.grant == nil, !self.foreground { self.library.interruptImport() }
            self.endShortTime()
        }
    }

    private func endShortTime() {
        guard short != .invalid else { return }
        UIApplication.shared.endBackgroundTask(short)
        short = .invalid
    }

    /// Keep a backup request throughout the job so an abrupt process death needs no final callback.
    private func schedule() {
        guard registered else { return }
        requests.async { [wakeID] in
            let request = BGProcessingTaskRequest(identifier: wakeID)
            request.requiresNetworkConnectivity = true
            request.earliestBeginDate = Date().addingTimeInterval(60)
            try? BGTaskScheduler.shared.submit(request)
        }
    }

    private func cancel(_ id: String) {
        requests.async { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: id) }
    }

    private func checkPower() {
        let power = ProcessInfo.processInfo
        let device = UIDevice.current
        let low = device.batteryState == .unplugged && (0...0.2).contains(device.batteryLevel)
        library.importConstrained = low || power.isLowPowerModeEnabled ||
            power.thermalState == .serious || power.thermalState == .critical
    }

    private func publish(_ value: ImportProgress, force: Bool = false) {
        guard run != nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard force || value.phase == .completed || now - lastUpdate >= 2 else { return }
        lastUpdate = now
        checkPower()
        #if compiler(>=6.2)
        if #available(iOS 26, *), let task = grant as? BGContinuedProcessingTask {
            task.progress.totalUnitCount = Int64(max(value.total, 1))
            task.progress.completedUnitCount = Int64(value.done)
            task.updateTitle(strings[.importMusic], subtitle: strings.text(of: value))
            return
        }
        #endif
        if requestID == nil { display.show(value, foreground: foreground) }
    }

    private func finish(_ id: UUID) {
        guard run == id else { return }
        run = nil
        if observingBattery { UIDevice.current.isBatteryMonitoringEnabled = false }
        let value = library.meter.progress
        let completed = value?.phase == .completed
        if shouldResume { schedule() } else { cancel(wakeID) }
        if requestID != nil, grant == nil { cancel(transferID) }
        requestID = nil
        // Keep the grant through the final ActivityKit update and scheduling the local notification.
        let task = grant
        grant = nil
        task?.expirationHandler = nil
        let token = short
        short = .invalid
        let cleanup = display.finish(completed: completed ? value : nil)
        consumeWake()
        Task {
            await cleanup.value
            task?.setTaskCompleted(success: completed)
            if token != .invalid { UIApplication.shared.endBackgroundTask(token) }
        }
    }
}
