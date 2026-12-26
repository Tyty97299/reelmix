import XCTest
import Foundation
@testable import MediaPics

/// v1.0.5 pass: Undo and Restore removed for every album edit, edit persistence across
/// relaunch / remix / fresh tag pass, and the human "why this photo" sentence rules.
final class AlbumV105Tests: XCTestCase {
    private let calendar = TestCalendar.utc()
    private let now = TestCalendar.date(2026, 12, 26)

    private func record(id: String,
                        date: Date? = nil,
                        aesthetics: Float = 0.2,
                        placeName: String? = nil,
                        sharpness: Double = 0.8,
                        fingerprint: String? = nil,
                        subject: SubjectKind = .beach,
                        timeOfDay: TimeOfDay = .midday,
                        tags customTags: PhotoTags? = nil) -> AssetRecord {
        var tags = customTags ?? TestFixtures.tags(subject: subject,
                                                   place: placeName,
                                                   sharpness: sharpness,
                                                   fingerprint: fingerprint)
        tags.timeOfDay = timeOfDay
        return TestFixtures.record(id: id,
                                   aesthetics: aesthetics,
                                   date: date,
                                   placeName: placeName,
                                   tags: tags)
    }

    private func album(id: String = "a1",
                       prompt: String = "3 photos",
                       lower: Int = 3,
                       upper: Int = 3,
                       ids: [String],
                       cover: String? = nil) -> Album {
        Album(id: id, name: "Test", prompt: prompt, quantityLower: lower, quantityUpper: upper,
              orientation: .any, assetIDs: ids, coverID: cover ?? ids.first, targetCount: ids.count,
              fallbackLine: nil, understoodLine: prompt, createdAt: now, updatedAt: now, remixCount: 0)
    }

    private func rules(_ prompt: String, lower: Int = 10, upper: Int = 10) -> AlbumRules {
        AlbumRules(parse: AlbumPromptParser.parse(prompt, now: now, calendar: calendar),
                   quantity: AlbumQuantity(lower: lower, upper: upper),
                   orientation: .any)
    }

    // MARK: - 2. Undo for every album edit

    func testUndoReversesRemoveAddCoverAndReorder() {
        let map = TestFixtures.snapshot([
            record(id: "p1", date: TestCalendar.date(2026, 5, 1)),
            record(id: "p2", date: TestCalendar.date(2026, 5, 2)),
            record(id: "p3", date: TestCalendar.date(2026, 5, 3)),
            record(id: "extra", date: TestCalendar.date(2026, 5, 4), subject: .indoor)
        ])
        let start = album(prompt: "3 photos", ids: ["p1", "p2", "p3"], cover: "p1")
        XCTAssertFalse(start.canUndoEdit)

        // Remove.
        let removed = AlbumEditor.removing(album: start, photoID: "p2", records: map, now: now)
        XCTAssertEqual(removed.assetIDs, ["p1", "p3"])
        XCTAssertTrue(removed.canUndoEdit)
        let undoRemove = AlbumEditor.undoing(album: removed, now: now)
        XCTAssertEqual(undoRemove.assetIDs, ["p1", "p2", "p3"])
        XCTAssertTrue(undoRemove.excludedPhotoIDs.isEmpty)
        XCTAssertFalse(undoRemove.canUndoEdit)

        // Add by hand.
        let added = AlbumEditor.adding(album: start, photoIDs: ["extra"], records: map, now: now)
        XCTAssertTrue(added.assetIDs.contains("extra"))
        XCTAssertTrue(added.pinnedPhotoIDs.contains("extra"))
        let undoAdd = AlbumEditor.undoing(album: added, now: now)
        XCTAssertEqual(undoAdd.assetIDs, ["p1", "p2", "p3"])
        XCTAssertFalse(undoAdd.assetIDs.contains("extra"))
        XCTAssertFalse(undoAdd.pinnedPhotoIDs.contains("extra"))

        // Cover.
        let reCovered = AlbumEditor.settingCover(album: start, photoID: "p3", records: map, now: now)
        XCTAssertEqual(reCovered.coverID, "p3")
        XCTAssertEqual(reCovered.manualCoverID, "p3")
        let undoCover = AlbumEditor.undoing(album: reCovered, now: now)
        XCTAssertEqual(undoCover.coverID, "p1")
        XCTAssertNil(undoCover.manualCoverID)

        // Reorder.
        let moved = AlbumEditor.moving(album: start, photoID: "p3", toIndex: 0, records: map, now: now)
        XCTAssertEqual(moved.assetIDs, ["p3", "p1", "p2"])
        let undoMove = AlbumEditor.undoing(album: moved, now: now)
        XCTAssertEqual(undoMove.assetIDs, ["p1", "p2", "p3"])
        XCTAssertNil(undoMove.manualOrder)
    }

    func testRestoreRemovedBringsPhotosBackAndCanBeUndone() {
        let map = TestFixtures.snapshot([
            record(id: "p1", date: TestCalendar.date(2026, 5, 1)),
            record(id: "p2", date: TestCalendar.date(2026, 5, 2)),
            record(id: "p3", date: TestCalendar.date(2026, 5, 3))
        ])
        let start = album(prompt: "3 photos", ids: ["p1", "p2", "p3"], cover: "p1")
        let removed = AlbumEditor.removing(album: start, photoID: "p2", records: map, now: now)
        XCTAssertEqual(removed.removedCount, 1)

        let restored = AlbumEditor.restoringRemoved(album: removed, records: map, now: now)
        XCTAssertTrue(restored.assetIDs.contains("p2"))
        XCTAssertEqual(Set(restored.assetIDs), ["p1", "p2", "p3"])
        XCTAssertTrue(restored.excludedPhotoIDs.isEmpty)
        XCTAssertEqual(restored.removedCount, 0)
        XCTAssertTrue(restored.canUndoEdit)

        // Undo after Restore removed puts the photo back out.
        let undoRestore = AlbumEditor.undoing(album: restored, now: now)
        XCTAssertFalse(undoRestore.assetIDs.contains("p2"))
        XCTAssertTrue(undoRestore.excludedPhotoIDs.contains("p2"))
        XCTAssertEqual(undoRestore.removedCount, 1)
    }

    // MARK: - 2. Persistence across relaunch, remix and fresh tag pass

    func testEditsAndUndoSurviveRelaunch() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("mediapics-v105-undo-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let map = TestFixtures.snapshot([
            record(id: "p1", date: TestCalendar.date(2026, 5, 1)),
            record(id: "p2", date: TestCalendar.date(2026, 5, 2)),
            record(id: "p3", date: TestCalendar.date(2026, 5, 3)),
            record(id: "extra", date: TestCalendar.date(2026, 5, 4), subject: .indoor)
        ])
        var edited = album(prompt: "3 photos", ids: ["p1", "p2", "p3"], cover: "p1")
        edited = AlbumEditor.removing(album: edited, photoID: "p2", records: map, now: now)
        edited = AlbumEditor.adding(album: edited, photoIDs: ["extra"], records: map, now: now)
        edited = AlbumEditor.settingCover(album: edited, photoID: "p3", records: map, now: now)
        edited = AlbumEditor.moving(album: edited, photoID: "extra", toIndex: 0, records: map, now: now)

        let store = AlbumStore(directoryURL: directory)
        await store.save([edited])
        let reloaded = await AlbumStore(directoryURL: directory).albums()
        let loaded = try XCTUnwrap(reloaded.first)
        XCTAssertEqual(loaded.assetIDs.first, "extra", "drag order sticks after relaunch")
        XCTAssertFalse(loaded.assetIDs.contains("p2"), "removed photo stays out after relaunch")
        XCTAssertTrue(loaded.pinnedPhotoIDs.contains("extra"), "hand-added photo stays in after relaunch")
        XCTAssertEqual(loaded.manualCoverID, "p3", "cover sticks after relaunch")
        XCTAssertTrue(loaded.canUndoEdit, "Undo history is saved with the album")

        // Undo still works after relaunch: the last edit was moving extra to the front.
        let undone = AlbumEditor.undoing(album: loaded, now: now)
        XCTAssertNotEqual(undone.assetIDs.first, "extra")
        XCTAssertTrue(undone.assetIDs.contains("extra"))
        XCTAssertEqual(undone.coverID, "p3")
    }

    func testEditsSurviveRemixWithNewPrompt() {
        let map = TestFixtures.snapshot([
            record(id: "p1", date: TestCalendar.date(2026, 5, 1)),
            record(id: "p2", date: TestCalendar.date(2026, 5, 2)),
            record(id: "p3", date: TestCalendar.date(2026, 5, 3)),
            record(id: "extra", date: TestCalendar.date(2026, 5, 4), subject: .indoor),
            record(id: "new", date: TestCalendar.date(2026, 5, 5))
        ])
        var edited = album(prompt: "3 beach photos", ids: ["p1", "p2", "p3"], cover: "p1")
        edited = AlbumEditor.removing(album: edited, photoID: "p2", records: map, now: now)
        edited = AlbumEditor.adding(album: edited, photoIDs: ["extra"], records: map, now: now)
        edited = AlbumEditor.settingCover(album: edited, photoID: "p3", records: map, now: now)
        edited = AlbumEditor.moving(album: edited, photoID: "extra", toIndex: 0, records: map, now: now)

        let remixed = AlbumBuilder.remix(album: edited,
                                         prompt: "10 beach photos",
                                         quantity: AlbumQuantity(lower: 10, upper: 10),
                                         orientation: .any,
                                         records: map,
                                         progress: TestFixtures.progress(total: 5, tagged: 5),
                                         now: now,
                                         calendar: calendar)
        guard case .built(let after, _) = remixed else { return XCTFail("remix was blocked") }
        XCTAssertFalse(after.assetIDs.contains("p2"), "a removed photo stays out after a remix with a new prompt")
        XCTAssertTrue(after.assetIDs.contains("extra"), "a hand-added photo stays in after a remix with a new prompt")
        XCTAssertTrue(after.pinnedPhotoIDs.contains("extra"))
        XCTAssertEqual(after.manualCoverID, "p3")
        XCTAssertEqual(after.coverID, "p3")
        XCTAssertTrue(after.assetIDs.contains("new"), "the new prompt can add new matching photos")
        XCTAssertLessThan(after.assetIDs.firstIndex(of: "extra") ?? 99, after.assetIDs.firstIndex(of: "new") ?? 0, "the saved order keeps hand-added photos where they were")
        XCTAssertTrue(after.canUndoEdit, "edit history survives a remix")
    }

    func testEditsSurviveFreshTagPass() async throws {
        actor FreshStore: ScanStore {
            var records: [String: AssetRecord] = [:]
            init(_ records: [AssetRecord]) { for r in records { self.records[r.id] = r } }
            func allRecords() async -> [AssetRecord] { Array(records.values) }
            func upsert(_ record: AssetRecord) async { records[record.id] = record }
            func save() async {}
            func completeScan(at date: Date) async {}
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("mediapics-v105-scan-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let before = [
            record(id: "p1", date: TestCalendar.date(2026, 5, 1)),
            record(id: "p2", date: TestCalendar.date(2026, 5, 2)),
            record(id: "p3", date: TestCalendar.date(2026, 5, 3)),
            record(id: "extra", date: TestCalendar.date(2026, 5, 4), subject: .indoor)
        ]
        let map = TestFixtures.snapshot(before)
        var edited = album(prompt: "3 photos", ids: ["p1", "p2", "p3"], cover: "p1")
        edited = AlbumEditor.removing(album: edited, photoID: "p2", records: map, now: now)
        edited = AlbumEditor.adding(album: edited, photoIDs: ["extra"], records: map, now: now)
        edited = AlbumEditor.settingCover(album: edited, photoID: "p3", records: map, now: now)
        edited = AlbumEditor.moving(album: edited, photoID: "extra", toIndex: 0, records: map, now: now)
        let store = AlbumStore(directoryURL: directory)
        await store.save([edited])

        // Fresh tag pass: every photo is re-tagged with a new modification date.
        let assets = before.map { ScanAsset(id: $0.id, modificationDate: TestCalendar.date(2026, 12, 26)) }
        let scanStore = FreshStore([])
        let outcome = await ScanRunner.run(assets: assets,
                                           store: scanStore,
                                           pauseAfter: nil,
                                           shouldCancel: { false },
                                           analyze: { asset in
                                               var r = TestFixtures.record(id: asset.id,
                                                                           date: TestCalendar.date(2026, 5, 1),
                                                                           tags: TestFixtures.tags(subject: .beach, fingerprint: "fresh" + asset.id),
                                                                           modificationDate: asset.modificationDate)
                                               r.tags?.tagVersion = PhotoTagger.version
                                               return r
                                           },
                                           progress: { _ in })
        XCTAssertEqual(outcome.tagged, before.count, "the fresh tag pass completes")

        let reloaded = await AlbumStore(directoryURL: directory).albums()
        let loaded = try XCTUnwrap(reloaded.first)
        XCTAssertEqual(loaded.assetIDs.first, "extra", "drag order survives a fresh tag pass")
        XCTAssertFalse(loaded.assetIDs.contains("p2"), "removed photo stays out after a fresh tag pass")
        XCTAssertTrue(loaded.pinnedPhotoIDs.contains("extra"), "hand-added photo stays in after a fresh tag pass")
        XCTAssertEqual(loaded.manualCoverID, "p3", "cover survives a fresh tag pass")
        XCTAssertTrue(loaded.canUndoEdit, "Undo history survives a fresh tag pass")
    }

    // MARK: - 3. Human "why this photo" sentence

    func testCaptionIsOneHumanSentenceNotATagDump() {
        let beachAugust = record(id: "aug", date: TestCalendar.date(2026, 8, 15), subject: .beach)
        let parse = AlbumPromptParser.parse("10 beach photos", now: now, calendar: calendar)
        XCTAssertEqual(AlbumSelector.captionLine(for: beachAugust, parse: parse, calendar: calendar),
                       "Beach photo from August 2026")
        let line = AlbumSelector.captionLine(for: beachAugust, parse: parse, calendar: calendar) ?? ""
        XCTAssertFalse(line.contains("·"), "no tag dump separators")
        XCTAssertLessThan(line.count, 140, "the line stays short")
        var emptyTags = PhotoTags()
        emptyTags.subject = .unknown
        emptyTags.subjects = []
        let unknown = TestFixtures.record(id: "unknown", date: nil, tags: emptyTags)
        XCTAssertNil(AlbumSelector.captionLine(for: unknown, parse: AlbumPromptParser.parse("10 photos", now: now, calendar: calendar), calendar: calendar),
                     "no honest reason means no line")
    }

    func testCaptionNamesSharpestOfNearIdenticalShotsAtThisPosition() {
        let day = TestCalendar.date(2026, 8, 4, hour: 18)
        let sharp = record(id: "sharp", date: day, placeName: "Nice", sharpness: 0.95, fingerprint: "aabbccdd00112233")
        let mid = record(id: "mid", date: day.addingTimeInterval(1), placeName: "Nice", sharpness: 0.45, fingerprint: "aabbccdd00112234")
        let soft = record(id: "soft", date: day.addingTimeInterval(2), placeName: "Nice", sharpness: 0.20, fingerprint: "aabbccdd00112235")
        let group = [sharp, mid, soft]
        let parse = AlbumPromptParser.parse("3 photos from Nice", now: now, calendar: calendar)
        let sharpLine = AlbumSelector.captionLine(for: sharp, parse: parse, albumRecords: group, index: 0, calendar: calendar)
        XCTAssertEqual(sharpLine, "Beach photo from Nice, August 2026, and it is the sharpest of the three near-identical shots")
        let softLine = AlbumSelector.captionLine(for: soft, parse: parse, albumRecords: group, index: 2, calendar: calendar)
        XCTAssertEqual(softLine, "Beach photo from Nice, August 2026, and it is shot 3 of the three near-identical shots")
    }

    func testCaptionTwoNearIdenticalAndSunsetOverWater() {
        let day = TestCalendar.date(2026, 8, 4, hour: 18)
        let sharp = record(id: "sharp", date: day, placeName: "Nice", sharpness: 0.95, fingerprint: "aabbccdd00112233")
        let soft = record(id: "soft", date: day.addingTimeInterval(1), placeName: "Nice", sharpness: 0.20, fingerprint: "aabbccdd00112234")
        let parse = AlbumPromptParser.parse("2 photos from Nice", now: now, calendar: calendar)
        XCTAssertEqual(AlbumSelector.captionLine(for: sharp, parse: parse, albumRecords: [sharp, soft], index: 0, calendar: calendar),
                       "Beach photo from Nice, August 2026, and it is the sharper of the two near-identical shots")
        XCTAssertEqual(AlbumSelector.captionLine(for: soft, parse: parse, albumRecords: [sharp, soft], index: 1, calendar: calendar),
                       "Beach photo from Nice, August 2026, and it is the softer of the two near-identical shots")

        let sunset = record(id: "sunset", date: TestCalendar.date(2026, 7, 10), subject: .beach, timeOfDay: .sunset)
        let sunsetParse = AlbumPromptParser.parse("10 sunset photos", now: now, calendar: calendar)
        let line = AlbumSelector.captionLine(for: sunset, parse: sunsetParse, calendar: calendar)
        XCTAssertEqual(line, "Sunset over the water from July 2026")
        XCTAssertTrue(AlbumSelector.matchesGroup(sunset, group: "sunset"))
    }

    func testSelectedAlbumPhotosUseTheNewCaption() {
        let beach = record(id: "beach", date: TestCalendar.date(2026, 8, 15), subject: .beach)
        let result = AlbumSelector.select(records: [beach], rules: rules("10 beach photos"))
        XCTAssertEqual(result.photos.first?.caption, "Beach photo from August 2026")
    }
}
