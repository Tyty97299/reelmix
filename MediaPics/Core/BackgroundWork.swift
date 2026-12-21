import Foundation
import BackgroundTasks

/// Registers and schedules the resumable scan as a BGProcessingTask. No network is required.
enum BackgroundWork {
    static let scanIdentifier = "com.tyty97299.reelmix.scan"

    private final class CompletionBox: @unchecked Sendable {
        private let lock = NSLock()
        private var isDone = false
        private var task: Task<Void, Never>?

        func setTask(_ task: Task<Void, Never>) {
            lock.lock()
            self.task = task
            lock.unlock()
        }

        func cancel() {
            lock.lock()
            let current = task
            lock.unlock()
            current?.cancel()
        }

        /// Calls setTaskCompleted exactly once, whether the worker finishes or time runs out.
        func complete(_ bgTask: BGTask, success: Bool) {
            lock.lock()
            if isDone {
                lock.unlock()
                return
            }
            isDone = true
            lock.unlock()
            bgTask.setTaskCompleted(success: success)
        }
    }

    static func register(store: AssetIndexStore, onFinish: (@Sendable () -> Void)? = nil) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: scanIdentifier, using: nil) { task in
            guard let processing = task as? BGProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            let box = CompletionBox()
            processing.expirationHandler = {
                box.cancel()
            }
            let worker = Task {
                let outcome = await ScanEngine.shared.scan(store: store) { _ in }
                box.complete(processing, success: !outcome.cancelled)
                onFinish?()
                if !outcome.cancelled {
                    scheduleIfNeeded(store: store)
                }
            }
            box.setTask(worker)
        }
    }

    static func schedule() {
        let request = BGProcessingTaskRequest(identifier: scanIdentifier)
        request.requiresNetworkConnectivity = false
        request.requiresExternalPower = false
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Schedules another pass only when some library assets still lack a current record.
    static func scheduleIfNeeded(store: AssetIndexStore) {
        Task {
            let assets = PhotoLibraryService.fetchPhotoAssets()
            let records = await store.allRecords()
            var byID: [String: AssetRecord] = [:]
            for record in records { byID[record.id] = record }
            let pending = assets.contains { asset in
                guard let record = byID[asset.localIdentifier] else { return true }
                if !IndexGate.isTagged(record) { return true }
                return !record.isCurrent(forModificationDate: asset.modificationDate)
            }
            if pending { schedule() }
        }
    }
}
