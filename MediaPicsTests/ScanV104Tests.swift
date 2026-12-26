import XCTest
import Foundation
@testable import MediaPics

/// v1.0.4 pass: a mocked 5,000-photo library runs the real scan loop through the gate
/// to done, keeps progress, and resumes where it stopped after a mid-pass stop.
final class ScanV104Tests: XCTestCase {
    actor MemoryScanStore: ScanStore {
        private(set) var records: [String: AssetRecord] = [:]
        private(set) var saveCount = 0
        private(set) var completed = false

        func allRecords() async -> [AssetRecord] { Array(records.values) }
        func upsert(_ record: AssetRecord) async { records[record.id] = record }
        func save() async { saveCount += 1 }
        func completeScan(at date: Date) async {
            saveCount += 1
            completed = true
        }

        func recordCount() async -> Int { records.count }
    }

    final class ProgressBox: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [ScanUpdate] = []
        func add(_ update: ScanUpdate) {
            lock.lock()
            values.append(update)
            lock.unlock()
        }
        var all: [ScanUpdate] {
            lock.lock()
            defer { lock.unlock() }
            return values
        }
    }

    final class FlagBox: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        func set() {
            lock.lock()
            value = true
            lock.unlock()
        }
        var isSet: Bool {
            lock.lock()
            defer { lock.unlock() }
            return value
        }
    }

    private func mockAssets(_ count: Int) -> [ScanAsset] {
        (0..<count).map { index in
            ScanAsset(id: String(format: "mock%05d", index), modificationDate: nil)
        }
    }

    private func makeRecord(_ asset: ScanAsset) -> AssetRecord {
        TestFixtures.record(id: asset.id,
                            tags: TestFixtures.tags(subject: .beach, mood: .calm),
                            modificationDate: asset.modificationDate)
    }

    func testMockedFiveThousandPhotoLibraryRunsGateThroughToDone() async {
        let total = 5000
        let assets = mockAssets(total)
        let store = MemoryScanStore()
        let box = ProgressBox()
        let outcome = await ScanRunner.run(assets: assets,
                                           store: store,
                                           pauseAfter: nil,
                                           shouldCancel: { false },
                                           analyze: { [self] asset in self.makeRecord(asset) },
                                           progress: { update in box.add(update) })
        XCTAssertFalse(outcome.cancelled)
        XCTAssertEqual(outcome.total, total)
        XCTAssertEqual(outcome.tagged, total)
        XCTAssertEqual(outcome.scanned, total)
        let savedCount = await store.recordCount()
        XCTAssertEqual(savedCount, total)

        let updates = box.all
        XCTAssertEqual(updates.first?.tagged, 0)
        XCTAssertEqual(updates.last?.tagged, total)
        XCTAssertEqual(updates.last?.isDone, true)
        XCTAssertTrue(updates.contains { $0.tagged > 0 && $0.tagged < total }, "progress is reported during the pass")
        XCTAssertEqual(updates.last?.total, total)

        let progress = TaggingProgress(total: total, tagged: outcome.tagged, isScanning: false, photosPerSecond: 2.0, etaSeconds: nil)
        XCTAssertEqual(progress.progressLine, "5,000 of 5,000 photos tagged")
        XCTAssertTrue(progress.isComplete)
        XCTAssertNil(IndexGate.blockReason(total: total, tagged: outcome.tagged), "the gate is open when the mocked pass is done")
        XCTAssertTrue(IndexGate.allowsAlbumCreation(total: total, tagged: outcome.tagged))

        let estimator = TaggingSpeedEstimator(defaults: UserDefaults(suiteName: "mediapics.scan5000.\(UUID().uuidString)")!)
        estimator.record(tagged: 1000, at: Date(timeIntervalSince1970: 1_000))
        estimator.record(tagged: 2000, at: Date(timeIntervalSince1970: 1_500))
        let eta = estimator.etaSeconds(remaining: total - outcome.tagged + 1000)
        XCTAssertNotNil(eta, "estimated time stays available from the measured speed")
        XCTAssertGreaterThan(eta ?? 0, 0)
    }

    func testMockedScanResumesWhereItStoppedAfterMidPassStop() async {
        let total = 5000
        let assets = mockAssets(total)
        let store = MemoryScanStore()
        let cancelFlag = FlagBox()

        final class CounterBox: @unchecked Sendable {
            private let lock = NSLock()
            private var value = 0
            func increment() -> Int {
                lock.lock()
                defer { lock.unlock() }
                value += 1
                return value
            }
        }
        let counter = CounterBox()
        let first = await ScanRunner.run(assets: assets,
                                         store: store,
                                         pauseAfter: nil,
                                         shouldCancel: { cancelFlag.isSet },
                                         analyze: { [self] asset in
                                             if counter.increment() >= 120 { cancelFlag.set() }
                                             return self.makeRecord(asset)
                                         },
                                         progress: { _ in })
        XCTAssertTrue(first.cancelled)
        XCTAssertGreaterThanOrEqual(first.tagged, 100)
        XCTAssertLessThan(first.tagged, total)
        let savedAfterStop = await store.recordCount()
        XCTAssertEqual(savedAfterStop, first.tagged, "every finished photo is saved before the stop")

        // A second run (as after the app is killed and reopened) starts from saved records.
        let resumeBox = ProgressBox()
        let second = await ScanRunner.run(assets: assets,
                                          store: store,
                                          pauseAfter: nil,
                                          shouldCancel: { false },
                                          analyze: { [self] asset in self.makeRecord(asset) },
                                          progress: { update in resumeBox.add(update) })
        XCTAssertFalse(second.cancelled)
        XCTAssertEqual(second.total, total)
        XCTAssertEqual(second.tagged, total)
        XCTAssertEqual(second.scanned, total - first.tagged, "the resumed pass only tags the photos left")
        let finalRecords = await store.recordCount()
        XCTAssertEqual(finalRecords, total)
        let completed = await store.completed
        XCTAssertTrue(completed)
        XCTAssertTrue(IndexGate.allowsAlbumCreation(total: total, tagged: second.tagged))

        let updates = resumeBox.all
        XCTAssertEqual(updates.first?.tagged, first.tagged)
        XCTAssertEqual(updates.first?.pendingAtStart, total - first.tagged)
        XCTAssertEqual(updates.last?.tagged, total)
    }
}
