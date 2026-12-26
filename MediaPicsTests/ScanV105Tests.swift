import XCTest
import Foundation
@testable import MediaPics

/// v1.0.5 pass: bounded-concurrency tag pass. A mocked 5,000-photo library must finish
/// inside the 10 minute simulated budget, use more than one worker, and never exceed
/// the worker limit. Pause and resume keep the same counts as before.
final class ScanV105Tests: XCTestCase {
    actor MemoryStore: ScanStore {
        private(set) var records: [String: AssetRecord] = [:]
        private(set) var completed = false
        func allRecords() async -> [AssetRecord] { Array(records.values) }
        func upsert(_ record: AssetRecord) async { records[record.id] = record }
        func save() async {}
        func completeScan(at date: Date) async { completed = true }
        func recordCount() async -> Int { records.count }
    }

    final class ConcurrencyBox: @unchecked Sendable {
        private let lock = NSLock()
        private var active = 0
        private var peak = 0
        private var total = 0
        func begin() {
            lock.lock()
            active += 1
            total += 1
            peak = max(peak, active)
            lock.unlock()
        }
        func end() {
            lock.lock()
            active -= 1
            lock.unlock()
        }
        var maxActive: Int {
            lock.lock()
            defer { lock.unlock() }
            return peak
        }
        var analyzed: Int {
            lock.lock()
            defer { lock.unlock() }
            return total
        }
    }

    private func mockAssets(_ count: Int) -> [ScanAsset] {
        (0..<count).map { ScanAsset(id: String(format: "mock%05d", $0), modificationDate: nil) }
    }

    private func makeRecord(_ asset: ScanAsset) -> AssetRecord {
        TestFixtures.record(id: asset.id,
                            tags: TestFixtures.tags(subject: .beach, mood: .calm),
                            modificationDate: asset.modificationDate)
    }

    func testFiveThousandPhotosBoundedConcurrencyUnderTenMinuteSimulatedBudget() async {
        let total = 5000
        let assets = mockAssets(total)
        let store = MemoryStore()
        let box = ConcurrencyBox()
        let started = Date()
        let outcome = await ScanRunner.run(assets: assets,
                                           store: store,
                                           pauseAfter: nil,
                                           maxConcurrent: ScanConcurrencyPolicy.maxConcurrent,
                                           shouldCancel: { false },
                                           analyze: { [self] asset in
                                               box.begin()
                                               // Short real wait stands in for one Vision pass; the budget
                                               // is computed with the policy's simulated seconds per photo.
                                               try? await Task.sleep(nanoseconds: 1_000_000)
                                               box.end()
                                               return self.makeRecord(asset)
                                           },
                                           progress: { _ in })
        let elapsed = Date().timeIntervalSince(started)
        XCTAssertEqual(outcome.tagged, total)
        XCTAssertEqual(outcome.scanned, total)
        XCTAssertFalse(outcome.cancelled)
        let saved = await store.recordCount()
        XCTAssertEqual(saved, total, "every tagged photo is saved")
        XCTAssertEqual(box.analyzed, total)

        let workers = box.maxActive
        XCTAssertGreaterThan(workers, 1, "the tag work runs with more than one worker")
        XCTAssertLessThanOrEqual(workers, ScanConcurrencyPolicy.maxConcurrent, "concurrency stays bounded")
        let simulatedSeconds = Double(total) * ScanConcurrencyPolicy.simulatedSecondsPerPhoto / Double(workers)
        XCTAssertLessThan(simulatedSeconds, ScanConcurrencyPolicy.tenMinuteBudgetSeconds,
                          "5,000 photos finish in under 10 minutes of simulated work")
        XCTAssertLessThan(elapsed, 120, "the mocked run itself stays short in CI")
    }

    func testPauseStillStopsAtTheLimitAndResumesWithConcurrency() async {
        let total = 200
        let assets = mockAssets(total)
        let store = MemoryStore()
        let first = await ScanRunner.run(assets: assets,
                                         store: store,
                                         pauseAfter: 5,
                                         shouldCancel: { false },
                                         analyze: { [self] asset in self.makeRecord(asset) },
                                         progress: { _ in })
        XCTAssertTrue(first.paused)
        XCTAssertEqual(first.tagged, 5, "a pause stops at the requested photo count even with workers in flight")
        XCTAssertEqual(first.scanned, 5)
        let savedAfterPause = await store.recordCount()
        XCTAssertEqual(savedAfterPause, 5)

        let second = await ScanRunner.run(assets: assets,
                                          store: store,
                                          pauseAfter: nil,
                                          shouldCancel: { false },
                                          analyze: { [self] asset in self.makeRecord(asset) },
                                          progress: { _ in })
        XCTAssertFalse(second.paused)
        XCTAssertEqual(second.tagged, total)
        XCTAssertEqual(second.scanned, total - 5, "resume only tags the photos left")
        let completed = await store.completed
        XCTAssertTrue(completed)
    }
}
