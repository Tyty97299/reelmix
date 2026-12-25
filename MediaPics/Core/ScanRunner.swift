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

/// Resumable tag pass over a whole library. Runs off the main thread, saves in small
/// batches, reports progress for every photo, yields between photos so the UI stays
/// responsive, and resumes from the saved records after the app is killed.
enum ScanRunner {
    static func run(assets: [ScanAsset],
                    store: any ScanStore,
                    pauseAfter: Int?,
                    shouldCancel: @escaping () -> Bool,
                    analyze: (ScanAsset) async -> AssetRecord?,
                    progress: @escaping @Sendable (ScanUpdate) -> Void) async -> ScanOutcome {
        let total = assets.count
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
        var scanned = 0
        var cancelled = false
        var paused = false
        var unsaved = 0
        var lastSave = Date()
        var lastLine: String? = nil

        for asset in pending {
            if shouldCancel() || Task.isCancelled {
                cancelled = true
                break
            }
            if let limit = pauseLimit, scanned >= limit {
                paused = true
                pauseLimit = nil
                break
            }
            // Give the main thread and other tasks a turn between photos.
            await Task.yield()
            if let record = await analyze(asset) {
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
