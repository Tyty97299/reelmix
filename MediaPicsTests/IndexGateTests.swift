import XCTest
import Foundation
@testable import MediaPics

final class IndexGateTests: XCTestCase {
    private let calendar = TestCalendar.utc()
    private let now = TestCalendar.date(2026, 12, 21)

    func testGateOpensOnlyWhenEveryPhotoIsTagged() {
        XCTAssertFalse(IndexGate.allowsAlbumCreation(total: 3500, tagged: 1204))
        XCTAssertFalse(IndexGate.allowsAlbumCreation(total: 3500, tagged: 3499))
        XCTAssertFalse(IndexGate.allowsAlbumCreation(total: 3500, tagged: 0))
        XCTAssertFalse(IndexGate.allowsAlbumCreation(total: 0, tagged: 0), "an empty library cannot make an album")
        XCTAssertTrue(IndexGate.allowsAlbumCreation(total: 3500, tagged: 3500))
        XCTAssertTrue(IndexGate.allowsAlbumCreation(total: 1, tagged: 1))
    }

    func testBlockReasonTellsTheRealCounts() {
        XCTAssertNil(IndexGate.blockReason(total: 3500, tagged: 3500))
        let partial = IndexGate.blockReason(total: 3500, tagged: 1204)
        XCTAssertNotNil(partial)
        XCTAssertTrue(partial?.contains("1,204 of 3,500 photos tagged") == true)
        XCTAssertTrue(partial?.contains("2,296 photos still need tags") == true)
        let empty = IndexGate.blockReason(total: 0, tagged: 0)
        XCTAssertNotNil(empty)
        XCTAssertTrue(empty?.contains("No photos") == true)
    }

    func testProgressLineUsesGroupedCounts() {
        let progress = TaggingProgress(total: 3500, tagged: 1204, isScanning: true, photosPerSecond: 2.0, etaSeconds: 1148)
        XCTAssertEqual(progress.progressLine, "1,204 of 3,500 photos tagged")
        XCTAssertEqual(progress.etaLine, "About 20 min left")
        XCTAssertFalse(progress.isComplete)
        XCTAssertEqual(progress.fraction, 1204.0 / 3500.0, accuracy: 0.0001)

        let complete = TaggingProgress(total: 3500, tagged: 3500, isScanning: false, photosPerSecond: 2.0, etaSeconds: nil)
        XCTAssertTrue(complete.isComplete)
        XCTAssertEqual(complete.fraction, 1.0)
        XCTAssertEqual(complete.progressLine, "3,500 of 3,500 photos tagged")
        XCTAssertNil(complete.etaLine)
    }

    func testTaggedRecordsNeedACurrentTagSet() {
        var oldTags = PhotoTags()
        oldTags.tagVersion = PhotoTagger.version - 1
        let old = TestFixtures.record(id: "old", tags: oldTags)
        let untagged = TestFixtures.record(id: "none", tags: nil)
        let fresh = TestFixtures.record(id: "fresh", tags: PhotoTagger.tags(from: TagEvidence()))
        XCTAssertFalse(IndexGate.isTagged(old))
        XCTAssertFalse(IndexGate.isTagged(untagged))
        XCTAssertTrue(IndexGate.isTagged(fresh))
        let count = IndexGate.taggedCount(records: TestFixtures.snapshot([old, untagged, fresh]), photoIDs: ["old", "none", "fresh", "missing"])
        XCTAssertEqual(count, 1)
    }

    func testChangedPhotoIsNotCountedAsTaggedUntilItIsTaggedAgain() {
        let oldDate = TestCalendar.date(2026, 1, 1)
        let newDate = TestCalendar.date(2026, 2, 1)
        let fresh = TestFixtures.record(id: "fresh", tags: PhotoTagger.tags(from: TagEvidence()), modificationDate: oldDate)
        let snapshot = TestFixtures.snapshot([fresh])
        XCTAssertEqual(IndexGate.taggedCount(records: snapshot, photoIDs: ["fresh"], modificationDates: ["fresh": oldDate]), 1)
        XCTAssertEqual(IndexGate.taggedCount(records: snapshot, photoIDs: ["fresh"], modificationDates: ["fresh": newDate]), 0)
        XCTAssertTrue(IndexGate.isCurrentTagged(fresh, modified: oldDate))
        XCTAssertFalse(IndexGate.isCurrentTagged(fresh, modified: newDate))
        XCTAssertFalse(IndexGate.isCurrentTagged(nil, modified: oldDate))
    }

    func testScanBatchPolicySavesInSmallBatches() {
        XCTAssertFalse(ScanBatchPolicy.shouldSave(unsaved: 1, secondsSinceSave: 0.5))
        XCTAssertFalse(ScanBatchPolicy.shouldSave(unsaved: ScanBatchPolicy.maxUnsaved - 1, secondsSinceSave: 0.1))
        XCTAssertTrue(ScanBatchPolicy.shouldSave(unsaved: ScanBatchPolicy.maxUnsaved, secondsSinceSave: 0.1))
        XCTAssertTrue(ScanBatchPolicy.shouldSave(unsaved: 1, secondsSinceSave: ScanBatchPolicy.maxSeconds))
    }

    func testBusyScanReportsTheRealTaggedCount() {
        let outcome = ScanEngine.busyOutcome(total: 3500, tagged: 1204)
        XCTAssertTrue(outcome.alreadyRunning)
        XCTAssertTrue(outcome.cancelled)
        XCTAssertEqual(outcome.total, 3500)
        XCTAssertEqual(outcome.tagged, 1204)
        let clamped = ScanEngine.busyOutcome(total: 10, tagged: 99)
        XCTAssertEqual(clamped.tagged, 10)
    }

    func testAlbumBuilderBlocksAtTheModelLevelUntilTaggingIsDone() {
        let pool = (0..<10).map { index in
            TestFixtures.record(id: "p\(index)", aesthetics: 0.5, date: TestCalendar.date(2026, 3, 1 + index), tags: TestFixtures.tags(subject: .landscape))
        }
        let snapshot = TestFixtures.snapshot(pool)
        let partial = AlbumBuilder.build(prompt: "5 photos",
                                         quantity: AlbumQuantity(lower: 5, upper: 5),
                                         orientation: .any,
                                         records: snapshot,
                                         progress: TestFixtures.progress(total: 10, tagged: 9),
                                         now: now,
                                         calendar: calendar)
        guard case .blocked(let reason) = partial else { return XCTFail("the builder must block while tagging is unfinished") }
        XCTAssertTrue(reason.contains("9 of 10 photos tagged"))

        let remixBlocked = AlbumBuilder.remix(album: Album(id: "a", name: "Old", prompt: "5 photos", quantityLower: 5, quantityUpper: 5, orientation: .any, assetIDs: [], coverID: nil, targetCount: 0, fallbackLine: nil, understoodLine: "", createdAt: now, updatedAt: now, remixCount: 0),
                                             prompt: "5 photos",
                                             quantity: AlbumQuantity(lower: 5, upper: 5),
                                             orientation: .any,
                                             records: snapshot,
                                             progress: TestFixtures.progress(total: 10, tagged: 2),
                                             now: now,
                                             calendar: calendar)
        guard case .blocked = remixBlocked else { return XCTFail("remix must also respect the gate") }

        let ready = AlbumBuilder.build(prompt: "5 photos",
                                       quantity: AlbumQuantity(lower: 5, upper: 5),
                                       orientation: .any,
                                       records: snapshot,
                                       progress: TestFixtures.progress(total: 10, tagged: 10),
                                       now: now,
                                       calendar: calendar)
        guard case .built(let album, let photos) = ready else { return XCTFail("the builder must work when every photo is tagged") }
        XCTAssertEqual(photos.count, 5)
        XCTAssertEqual(album.assetIDs.count, 5)
        XCTAssertEqual(album.quantity, AlbumQuantity(lower: 5, upper: 5))
        XCTAssertFalse(album.id.isEmpty)
    }

    func testEmptyPromptIsRejectedByTheBuilder() {
        let pool = [TestFixtures.record(id: "p0", tags: TestFixtures.tags())]
        let result = AlbumBuilder.build(prompt: "   ",
                                        quantity: .defaultValue,
                                        orientation: .any,
                                        records: TestFixtures.snapshot(pool),
                                        progress: TestFixtures.progress(total: 1, tagged: 1),
                                        now: now,
                                        calendar: calendar)
        guard case .blocked(let reason) = result else { return XCTFail("an empty prompt must be rejected") }
        XCTAssertTrue(reason.contains("Type what kind of album"))
    }

    func testAlbumStoreKeepsAlbumsAsReferencesOnly() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("mediapics-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AlbumStore(directoryURL: directory)
        let album = Album(id: "a1", name: "2026 in Photos", prompt: "30 photos of my 2026 year", quantityLower: 30, quantityUpper: 50, orientation: .portrait, assetIDs: ["p1", "p2"], coverID: "p1", targetCount: 2, fallbackLine: nil, understoodLine: "30-50 photos · 2026 · Portrait orientation", createdAt: now, updatedAt: now, remixCount: 0)
        await store.save([album])
        let reloaded = await AlbumStore(directoryURL: directory).albums()
        XCTAssertEqual(reloaded, [album])
        XCTAssertEqual(reloaded.first?.assetIDs, ["p1", "p2"])
    }
}
