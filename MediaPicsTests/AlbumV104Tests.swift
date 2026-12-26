import XCTest
import Foundation
@testable import MediaPics

/// v1.0.4 pass: whole album editing (persistent exclusions, hand-picked photos, cover,
/// drag order), the one-line photo caption, and wider quality ranking with fixtures.
final class AlbumV104Tests: XCTestCase {
    private let calendar = TestCalendar.utc()
    private let now = TestCalendar.date(2026, 12, 25)

    private func record(id: String,
                        date: Date? = nil,
                        aesthetics: Float = 0.2,
                        placeName: String? = nil,
                        country: String? = nil,
                        latitude: Double? = nil,
                        longitude: Double? = nil,
                        width: Int = 4032,
                        height: Int = 3024,
                        sharpness: Double = 0.8,
                        exposure: Double = 0.5,
                        motionBlur: Bool? = false,
                        textOverlayShare: Double? = 0.0,
                        fingerprint: String? = nil,
                        subject: SubjectKind = .beach,
                        subjectWord: String? = nil,
                        isScreenshot: Bool = false,
                        labels: [String] = [],
                        tags customTags: PhotoTags? = nil) -> AssetRecord {
        var tags = customTags ?? TestFixtures.tags(subject: subject,
                                                   subjects: subjectWord == "places" ? [.beach, .landscape, .city] : nil,
                                                   place: placeName,
                                                   sharpness: sharpness,
                                                   exposure: exposure,
                                                   motionBlur: motionBlur,
                                                   textOverlayShare: textOverlayShare,
                                                   fingerprint: fingerprint)
        if let subjectWord {
            tags.subjects = [subject, .beach, .landscape, .city, .nature, .night]
            _ = subjectWord
        }
        return TestFixtures.record(id: id,
                                   labels: labels,
                                   isScreenshot: isScreenshot,
                                   aesthetics: aesthetics,
                                   date: date,
                                   latitude: latitude,
                                   longitude: longitude,
                                   width: width,
                                   height: height,
                                   placeName: placeName,
                                   country: country,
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

    // MARK: - 3. Wider quality ranking

    func testBlurryShotRanksBelowSharpShotOfSamePlace() {
        let day = TestCalendar.date(2026, 8, 4, hour: 17)
        let sharp = record(id: "sharp", date: day, aesthetics: 0.3, placeName: "Nice", sharpness: 0.9, motionBlur: false)
        let blurry = record(id: "blurry", date: day.addingTimeInterval(3600), aesthetics: 0.7, placeName: "Nice", sharpness: 0.08, motionBlur: true)
        XCTAssertGreaterThan(PhotoScorer.qualityScore(sharp), PhotoScorer.qualityScore(blurry))

        let pickedOne = AlbumSelector.select(records: [blurry, sharp], rules: rules("1 photo", lower: 1, upper: 1))
        XCTAssertEqual(pickedOne.photos.map { $0.id }, ["sharp"], "the sharp photo wins the single slot")

        let pickedAll = AlbumSelector.select(records: [blurry, sharp], rules: rules("2 photos", lower: 2, upper: 2))
        XCTAssertEqual(pickedAll.photos.first?.id, "sharp", "the blurry shot ranks below the sharp one")
    }

    func testScreenshotOfPlaceNeverReplacesRealPhotoOfSamePlace() {
        let day = TestCalendar.date(2026, 8, 4)
        let real = record(id: "real-paris", date: day, aesthetics: 0.2, placeName: "Paris", labels: ["beach", "ocean"])
        let screenshot = record(id: "screenshot-paris", date: day, aesthetics: 1.0, placeName: "Paris", subject: .screenshot, isScreenshot: true, labels: ["beach", "ocean"])
        XCTAssertFalse(AlbumSelector.isPhotoOnly(screenshot))
        XCTAssertTrue(AlbumSelector.isPhotoOnly(real))

        let result = AlbumSelector.select(records: [screenshot, real], rules: rules("10 photos from Paris"))
        XCTAssertEqual(result.photos.map { $0.id }, ["real-paris"], "a requested real photo is never dropped for a screenshot of the subject")
        XCTAssertFalse(result.photos.contains { $0.id == "screenshot-paris" })
    }

    func testNearDuplicateOfBetterShotIsDropped() {
        let day = TestCalendar.date(2026, 8, 4, hour: 17)
        let better = record(id: "better", date: day, aesthetics: 0.4, placeName: "Nice", sharpness: 0.9, fingerprint: "aabbccdd00112233")
        let worse = record(id: "worse", date: day.addingTimeInterval(1.2), aesthetics: 0.2, placeName: "Nice", sharpness: 0.15, motionBlur: true, fingerprint: "aabbccdd00112230")
        let result = AlbumSelector.select(records: [worse, better], rules: rules("10 photos from Nice"))
        let ids = Set(result.photos.map { $0.id })
        XCTAssertTrue(ids.contains("better"))
        XCTAssertFalse(ids.contains("worse"), "a near-duplicate of a better shot is dropped")
        XCTAssertEqual(result.photos.count, 1)
    }

    // MARK: - 2. Why a photo is in the album

    func testCaptionLineComesFromTagsAndIsNilWhenNothingApplies() {
        let beachAugust = record(id: "aug", date: TestCalendar.date(2026, 8, 15), subject: .beach)
        let parse = AlbumPromptParser.parse("10 beach photos", now: now, calendar: calendar)
        XCTAssertEqual(AlbumSelector.captionLine(for: beachAugust, parse: parse, calendar: calendar), "Beach photo from August 2026")

        let result = AlbumSelector.select(records: [beachAugust], rules: rules("10 beach photos"))
        XCTAssertEqual(result.photos.first?.caption, "Beach photo from August 2026")

        var emptyTags = PhotoTags()
        emptyTags.subject = .unknown
        emptyTags.subjects = []
        let unknown = TestFixtures.record(id: "unknown", date: nil, tags: emptyTags)
        XCTAssertNil(AlbumSelector.captionLine(for: unknown, parse: AlbumPromptParser.parse("10 photos", now: now, calendar: calendar), calendar: calendar))
    }

    // MARK: - 1. Whole album editing

    func testRemovedPhotoStaysOutAfterReloadAndRemix() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("mediapics-v104-remove-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let pool = [
            record(id: "p1", date: TestCalendar.date(2026, 3, 1), subject: .beach),
            record(id: "p2", date: TestCalendar.date(2026, 3, 2), subject: .beach),
            record(id: "p3", date: TestCalendar.date(2026, 3, 3), subject: .beach)
        ]
        let snapshot = TestFixtures.snapshot(pool)
        let start = album(prompt: "3 beach photos", ids: ["p1", "p2", "p3"], cover: "p3")
        let removed = AlbumEditor.removing(album: start, photoID: "p2", records: snapshot, now: now)
        XCTAssertEqual(removed.assetIDs, ["p1", "p3"])
        XCTAssertTrue(removed.excludedPhotoIDs.contains("p2"), "the removal is stored as a per-album exclusion")
        XCTAssertEqual(removed.targetCount, 2)
        XCTAssertNotNil(removed.coverID)
        XCTAssertTrue(removed.assetIDs.contains(removed.coverID ?? ""), "the cover stays on a remaining photo")
        XCTAssertEqual(removed.coverID, "p1", "same-score cover tie picks the first remaining photo")

        let store = AlbumStore(directoryURL: directory)
        await store.save([removed])
        let reloaded = await AlbumStore(directoryURL: directory).albums()
        let loaded = try XCTUnwrap(reloaded.first)
        XCTAssertFalse(loaded.assetIDs.contains("p2"), "a removed photo stays out after reload")
        XCTAssertTrue(loaded.excludedPhotoIDs.contains("p2"))
        XCTAssertEqual(loaded.assetIDs, ["p1", "p3"])

        // A fresh remix of the same album also keeps the excluded photo out.
        let remixed = AlbumBuilder.remix(album: loaded,
                                         prompt: "10 beach photos",
                                         quantity: AlbumQuantity(lower: 10, upper: 10),
                                         orientation: .any,
                                         records: snapshot,
                                         progress: TestFixtures.progress(total: 3, tagged: 3),
                                         now: now,
                                         calendar: calendar)
        guard case .built(let after, _) = remixed else { return XCTFail("remix was blocked") }
        XCTAssertFalse(after.assetIDs.contains("p2"))
        XCTAssertTrue(after.excludedPhotoIDs.contains("p2"))
        XCTAssertEqual(Set(after.assetIDs), ["p1", "p3"])
    }

    func testHandAddedPhotoStaysInAlbumEvenIfItScoresLow() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("mediapics-v104-pin-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let pool = [
            record(id: "beach1", date: TestCalendar.date(2026, 4, 1), subject: .beach),
            record(id: "beach2", date: TestCalendar.date(2026, 4, 2), subject: .beach),
            record(id: "indoor-low", date: TestCalendar.date(2026, 4, 3), aesthetics: -0.8, sharpness: 0.05, subject: .indoor)
        ]
        let snapshot = TestFixtures.snapshot(pool)
        let start = album(prompt: "10 beach photos", lower: 10, upper: 10, ids: ["beach1", "beach2"], cover: "beach1")

        // Candidate list is the whole library, so the owner can pick the indoor photo by hand.
        let candidates = AlbumEditor.candidateIDs(for: start, records: snapshot, limit: 50)
        XCTAssertTrue(candidates.contains("indoor-low"), "hand picking can choose any library photo")

        let added = AlbumEditor.adding(album: start, photoIDs: ["indoor-low"], records: snapshot, now: now)
        XCTAssertTrue(added.assetIDs.contains("indoor-low"), "a hand-added photo always stays")
        XCTAssertTrue(added.pinnedPhotoIDs.contains("indoor-low"))
        XCTAssertEqual(added.targetCount, added.assetIDs.count)

        // A full remix with a prompt that would exclude it still keeps the pinned photo.
        let remixed = AlbumBuilder.remix(album: added,
                                         prompt: "10 beach photos",
                                         quantity: AlbumQuantity(lower: 10, upper: 10),
                                         orientation: .any,
                                         records: snapshot,
                                         progress: TestFixtures.progress(total: 3, tagged: 3),
                                         now: now,
                                         calendar: calendar)
        guard case .built(let after, let photos) = remixed else { return XCTFail("remix was blocked") }
        XCTAssertTrue(after.assetIDs.contains("indoor-low"), "a hand-added photo survives a full remix")
        XCTAssertTrue(after.pinnedPhotoIDs.contains("indoor-low"))
        XCTAssertEqual(after.assetIDs.count, photos.count)

        let store = AlbumStore(directoryURL: directory)
        await store.save([after])
        let reloaded = await AlbumStore(directoryURL: directory).albums()
        let loaded = try XCTUnwrap(reloaded.first)
        XCTAssertTrue(loaded.pinnedPhotoIDs.contains("indoor-low"))
        XCTAssertTrue(loaded.assetIDs.contains("indoor-low"))
    }

    func testManualCoverAndDragOrderStickAcrossReload() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("mediapics-v104-order-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let map = TestFixtures.snapshot([
            record(id: "p1", date: TestCalendar.date(2026, 5, 1)),
            record(id: "p2", date: TestCalendar.date(2026, 5, 2)),
            record(id: "p3", date: TestCalendar.date(2026, 5, 3))
        ])
        var current = album(prompt: "3 photos", ids: ["p1", "p2", "p3"], cover: "p3")

        // Change cover.
        current = AlbumEditor.settingCover(album: current, photoID: "p1", records: map, now: now)
        XCTAssertEqual(current.coverID, "p1")
        XCTAssertEqual(current.manualCoverID, "p1")

        // Drag the third photo to the front of the story.
        current = AlbumEditor.moving(album: current, photoID: "p3", toIndex: 0, records: map, now: now)
        XCTAssertEqual(current.assetIDs, ["p3", "p1", "p2"])
        XCTAssertEqual(current.manualOrder, ["p3", "p1", "p2"])
        XCTAssertEqual(current.coverID, "p1", "the chosen cover does not move when the order changes")

        let store = AlbumStore(directoryURL: directory)
        await store.save([current])
        let reloaded = await AlbumStore(directoryURL: directory).albums()
        let loaded = try XCTUnwrap(reloaded.first)
        XCTAssertEqual(loaded.assetIDs, ["p3", "p1", "p2"], "drag order sticks after reload")
        XCTAssertEqual(loaded.manualCoverID, "p1", "cover choice sticks after reload")
        XCTAssertEqual(loaded.coverID, "p1")

        // Removing the chosen cover falls back to an automatic cover.
        let afterRemove = AlbumEditor.removing(album: loaded, photoID: "p1", records: map, now: now)
        XCTAssertNil(afterRemove.manualCoverID)
        XCTAssertNotNil(afterRemove.coverID)
        XCTAssertEqual(afterRemove.assetIDs, ["p3", "p2"])
    }

    func testAddedPhotoClearsExclusionAndIsPinned() {
        let map = TestFixtures.snapshot([
            record(id: "p1", date: TestCalendar.date(2026, 6, 1)),
            record(id: "p2", date: TestCalendar.date(2026, 6, 2))
        ])
        var current = album(prompt: "2 photos", lower: 2, upper: 2, ids: ["p1", "p2"], cover: "p2")
        current = AlbumEditor.removing(album: current, photoID: "p1", records: map, now: now)
        XCTAssertTrue(current.excludedPhotoIDs.contains("p1"))
        current = AlbumEditor.adding(album: current, photoIDs: ["p1"], records: map, now: now)
        XCTAssertTrue(current.assetIDs.contains("p1"))
        XCTAssertFalse(current.excludedPhotoIDs.contains("p1"))
        XCTAssertTrue(current.pinnedPhotoIDs.contains("p1"))
    }
}
