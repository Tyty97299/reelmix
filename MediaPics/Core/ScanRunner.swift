import Foundation

/// One photo in a tag pass. Used by the real PhotoKit scan and by the mocked 5,000-photo
/// unit test, so the gate and resume rules run through the same code.
struct ScanAsset: Sendable, Equatable {
    var id: String
    var modificationDate: Date?
}

/// Small storage interface for one tag pass. `AssetIndexStore` is wrapped by
/// `AssetIndexScanStore`; tests use an in-memory store.
protocol ScanStore: Sendable {
    func allRecords() async -> [AssetRecord]
    func upsert(_ record: AssetRecord) async
    func save() async
    func completeScan(at date: Date) async
}

/// Adapter from the real index actor to the scan store used by `ScanRunner`.
struct AssetIndexScanStore: ScanStore {
    let index: AssetIndexStore

    func allRecords() async -> [AssetRecord] { await index.allRecords() }
    func upsert(_ record: AssetRecord) async { await index.upsert(record) }
    func save() async { await index.save() }
    func completeScan(at date: Date) async { await index.completeScan(at: date) }
}

/// Bounded concurrency for the tag pass. Every photo still goes through the same
/// analyzer, but up to four photos are in flight at once, so very large libraries
/// finish far sooner and the main thread stays free for the UI.
enum ScanConcurrencyPolicy {
    static let maxConcurrent = 4
    static let minimumConcurrent = 2
    /// Simulated work per photo used by the 5,000-photo budget test (0.4 s, about the
    /// cost of one Vision pass on an older phone). With four workers 5,000 photos take
    /// about 500 s of simulated work, inside the 10 minute budget.
    static let simulatedSecondsPerPhoto: TimeInterval = 0.4
    static let tenMinuteBudgetSeconds: TimeInterval = 600
}

/// Resumable tag pass over a whole library. Runs off the main thread with bounded
/// concurrency, saves in small batches, reports progress for every photo, yields so
/// the UI stays responsive, and resumes from the saved records after the app is killed.
enum ScanRunner {
    static func run(assets: [ScanAsset],
                    store: any ScanStore,
                    pauseAfter: Int?,
                    maxConcurrent: Int = ScanConcurrencyPolicy.maxConcurrent,
                    shouldCancel: @escaping () -> Bool,
                    analyze: @escaping (ScanAsset) async -> AssetRecord?,
                    progress: @escaping @Sendable (ScanUpdate) -> Void) async -> ScanOutcome {
        let total = assets.count
        let limit = max(1, maxConcurrent)
        let existingRecords = await store.allRecords()
        var recordsByID: [String: AssetRecord] = [:]
        for record in existingRecords { recordsByID[record.id] = record }

        var pending: [ScanAsset] = []
        var upToDate = 0
        for asset in assets {
            if let record = recordsByID[asset.id],
               record.isCurrent(forModificationDate: asset.modificationDate),
               IndexGate.isTagged(record) {
                upToDate += 1
            } else {
                pending.append(asset)
            }
        }

        var tagged = upToDate
        let pendingAtStart = pending.count
        progress(ScanUpdate(total: total, tagged: tagged, scannedThisRun: 0, pendingAtStart: pendingAtStart, isDone: pending.isEmpty, wasCancelled: false))

        if pending.isEmpty {
            await store.completeScan(at: Date())
            return ScanOutcome(total: total, tagged: total, scanned: 0, cancelled: false, alreadyRunning: false, paused: false)
        }

        var pauseLimit = pauseAfter
        var nextIndex = 0
        var active = 0
        var scanned = 0
        var cancelled = false
        var paused = false
        var unsaved = 0
        var lastSave = Date()
        var lastLine: String? = nil

        await withTaskGroup(of: (ScanAsset, AssetRecord?).self) { group in
            // Prime the worker window.
            while nextIndex < pending.count && active < limit {
                if shouldCancel() || Task.isCancelled {
                    cancelled = true
                    break
                }
                if let pause = pauseLimit, scanned + active >= pause {
                    paused = true
                    break
                }
                let asset = pending[nextIndex]
                nextIndex += 1
                active += 1
                group.addTask { (asset, await analyze(asset)) }
            }

            while let (asset, record) = await group.next() {
                _ = asset
                active -= 1
                if let record {
                    await store.upsert(record)
                    lastLine = record.tags?.oneLine
                }
                unsaved += 1
                let now = Date()
                if ScanBatchPolicy.shouldSave(unsaved: unsaved, secondsSinceSave: now.timeIntervalSince(lastSave)) {
                    await store.save()
                    unsaved = 0
                    lastSave = now
                }
                scanned += 1
                tagged += 1
                progress(ScanUpdate(total: total, tagged: tagged, scannedThisRun: scanned, pendingAtStart: pendingAtStart, isDone: tagged >= total, wasCancelled: false, lastTagLine: lastLine))

                if shouldCancel() || Task.isCancelled {
                    cancelled = true
                }
                // Keep the bounded window full unless a cancel or pause stopped the run.
                while !cancelled && !paused && nextIndex < pending.count && active < limit {
                    if shouldCancel() || Task.isCancelled {
                        cancelled = true
                        break
                    }
                    if let pause = pauseLimit, scanned + active >= pause {
                        paused = true
                        break
                    }
                    let nextAsset = pending[nextIndex]
                    nextIndex += 1
                    active += 1
                    group.addTask { (nextAsset, await analyze(nextAsset)) }
                }
            }
        }

        // Always save before leaving, so a kill, cancel, pause or error resumes from here.
        await store.save()
        if !cancelled && !paused {
            await store.completeScan(at: Date())
        }
        let done = !cancelled && !paused && tagged >= total
        progress(ScanUpdate(total: total, tagged: tagged, scannedThisRun: scanned, pendingAtStart: pendingAtStart, isDone: done, wasCancelled: cancelled, paused: paused))
        return ScanOutcome(total: total, tagged: tagged, scanned: scanned, cancelled: cancelled, alreadyRunning: false, paused: paused)
    }
}
