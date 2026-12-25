import XCTest
import Foundation
@testable import MediaPics

/// v1.0.3 pass: photo scoring, burst collapse, date and place order, place names from
/// GPS coordinates, live album edits and the tag cache.
final class AlbumV103Tests: XCTestCase {
    private let calendar = TestCalendar.utc()
    private let now = TestCalendar.date(2026, 12, 25)

    private func record(id: String,
                        date: Date? = nil,
                        aesthetics: Float = 0.2,
                        placeName: String? = nil,
                        country: String? = nil,
                        latitude: Double? = nil,
                        longitude: Double? = nil,
                        sharpness: Double = 0.8,
                        exposure: Double? = 0.5,
                        motionBlur: Bool? = false,
                        closedEyes: Int? = 0,
                        faceCaptureQuality: Double? = 0.7,
                        textOverlayShare: Double? = 0.0,
                        faces: Int? = nil,
                        fingerprint: String? = nil,
                        subject: SubjectKind = .beach,
                        mood: MoodTag = .calm,
                        tags customTags: PhotoTags? = nil) -> AssetRecord {
        let tags = customTags ?? TestFixtures.tags(subject: subject,
                                                   mood: mood,
                                                   place: placeName,
                                                   sharpness: sharpness,
                                                   exposure: exposure,
                                                   motionBlur: motionBlur,
                                                   closedEyes: closedEyes,
                                                   faceCaptureQuality: faceCaptureQuality,
                                                   textOverlayShare: textOverlayShare,
                                                   faces: faces,
                                                   fingerprint: fingerprint)
        return TestFixtures.record(id: id,
                                   aesthetics: aesthetics,
                                   date: date,
                                   latitude: latitude,
                                   longitude: longitude,
                                   placeName: placeName,
                                   country: country,
                                   tags: tags)
    }

    // MARK: - 1. Scoring

    func testScoringPrefersSharpOpenEyesCleanShotOverBlurryClosedEyesTextShot() {
        let good = record(id: "good",
                          date: TestCalendar.date(2026, 7, 1),
                          aesthetics: 0.4,
                          sharpness: 0.85,
                          exposure: 0.5,
                          motionBlur: false,
                          closedEyes: 0,
                          faceCaptureQuality: 0.85,
                          textOverlayShare: 0.0,
                          faces: 2)
        let bad = record(id: "bad",
                         date: TestCalendar.date(2026, 7, 2),
                         aesthetics: 0.6,
                         sharpness: 0.15,
                         exposure: 0.05,
                         motionBlur: true,
                         closedEyes: 2,
                         faceCaptureQuality: 0.2,
                         textOverlayShare: 0.25,
                         faces: 2)
        XCTAssertGreaterThan(PhotoScorer.qualityScore(good), PhotoScorer.qualityScore(bad))
        XCTAssertTrue(PhotoScorer.facesHaveOpenEyes(good.tags))
        XCTAssertTrue(PhotoScorer.hasClosedEyes(bad.tags))
        XCTAssertTrue(PhotoScorer.hasMotionBlur(bad.tags))
        XCTAssertTrue(PhotoScorer.hasHeavyTextOverlay(bad.tags))

        let result = AlbumSelector.select(records: [bad, good],
                                          rules: AlbumRules(parse: AlbumPromptParser.parse("1 photo", now: now, calendar: calendar),
                                                            quantity: AlbumQuantity(lower: 1, upper: 1),
                                                            orientation: .any))
        XCTAssertEqual(result.photos.first?.record.id, "good", "the highest scoring photo is picked")
    }

    func testTagsRecordMotionBlurClosedEyesAndTextOverlay() {
        var evidence = TagEvidence()
        evidence.labels = ["portrait", "beach"]
        evidence.hasCameraMetadata = true
        evidence.hasFace = true
        evidence.hasPerson = true
        evidence.faceCount = 1
        evidence.pixelWidth = 3024
        evidence.pixelHeight = 4032
        evidence.sharpness = 0.7
        evidence.exposure = 0.5
        evidence.motionBlur = true
        evidence.closedEyes = 1
        evidence.faceCaptureQuality = 0.3
        evidence.textOverlayShare = 0.2
        let tags = PhotoTagger.tags(from: evidence, calendar: calendar)
        XCTAssertEqual(tags.motionBlur, true)
        XCTAssertEqual(tags.closedEyes, 1)
        XCTAssertEqual(tags.faceCaptureQuality, 0.3)
        XCTAssertEqual(tags.textOverlayShare, 0.2)
        XCTAssertTrue(tags.quality.contains(.motionBlur))
        XCTAssertTrue(tags.quality.contains(.closedEyes))
        XCTAssertTrue(tags.quality.contains(.heavyText))
    }

    // MARK: - 1. Burst collapse

    func testBurstAndNearIdenticalShotsCollapseToOneKeepingTheBest() {
        let date = TestCalendar.date(2026, 8, 4, hour: 17)
        let burstA = record(id: "burstA", date: date, aesthetics: 0.1, fingerprint: "aabbccdd00112233")
        let burstB = record(id: "burstB", date: date.addingTimeInterval(1.4), aesthetics: 0.7, fingerprint: "aabbccdd00112230")
        let burstC = record(id: "burstC", date: date.addingTimeInterval(1.8), aesthetics: 0.3, fingerprint: "aabbccdd00112231")
        let other = record(id: "other", date: TestCalendar.date(2026, 8, 5), aesthetics: 0.2, fingerprint: "ffffffffffffffff")
        let result = AlbumSelector.select(records: [burstA, burstB, burstC, other],
                                          rules: AlbumRules(parse: AlbumPromptParser.parse("10 photos", now: now, calendar: calendar),
                                                            quantity: AlbumQuantity(lower: 10, upper: 10),
                                                            orientation: .any))
        let ids = Set(result.photos.map(\.id))
        XCTAssertTrue(ids.contains("burstB"), "the best shot of the burst is kept")
        XCTAssertFalse(ids.contains("burstA"))
        XCTAssertFalse(ids.contains("burstC"))
        XCTAssertTrue(ids.contains("other"))
        XCTAssertEqual(result.photos.count, 2)
        XCTAssertEqual(result.targetCount, 2)
        XCTAssertTrue(result.fallbackLine?.contains("Only 2 of 10") == true)
    }

    // MARK: - 2. Order and cover

    func testOrderGroupsSameDayAndPlaceTogetherAndCoverIsHighestScore() {
        let parisDay = TestCalendar.date(2026, 5, 10, hour: 10)
        let niceDay = TestCalendar.date(2026, 5, 11, hour: 10)
        let pool = [
            record(id: "paris-b", date: parisDay, aesthetics: 0.1, placeName: "Paris"),
            record(id: "nice-a", date: niceDay, aesthetics: 0.8, placeName: "Nice"),
            record(id: "paris-a", date: parisDay.addingTimeInterval(7200), aesthetics: 0.5, placeName: "Paris"),
            record(id: "nice-b", date: niceDay.addingTimeInterval(3600), aesthetics: 0.2, placeName: "Nice")
        ]
        let parse = AlbumPromptParser.parse("4 photos", now: now, calendar: calendar)
        let result = AlbumSelector.select(records: pool,
                                          rules: AlbumRules(parse: parse,
                                                            quantity: AlbumQuantity(lower: 4, upper: 4),
                                                            orientation: .any))
        let ids = result.photos.map(\.id)
        // Same day and place stay together, in date order, best score first inside each group.
        XCTAssertEqual(ids, ["paris-a", "paris-b", "nice-a", "nice-b"])
        XCTAssertEqual(AlbumSelector.coverID(for: result.photos, parse: parse), "nice-a")
    }

    // MARK: - 3. Place names from GPS

    func testTypedPlaceMatchesCoordinateOnlyPhotoWithNoVisionPlaceLabel() {
        // Paris coordinates, no stored place name, no place in the Vision tags.
        let paris = record(id: "paris-gps",
                           date: TestCalendar.date(2026, 6, 2),
                           placeName: nil,
                           country: nil,
                           latitude: 48.8566,
                           longitude: 2.3522)
        let elsewhere = record(id: "other-gps",
                               date: TestCalendar.date(2026, 6, 3),
                               placeName: nil,
                               country: nil,
                               latitude: 40.7128,
                               longitude: -74.0060)
        XCTAssertNil(paris.placeName)
        XCTAssertTrue(PlaceResolver.matches(record: paris, place: "Paris"))
        XCTAssertFalse(PlaceResolver.matches(record: elsewhere, place: "Paris"))
        let result = AlbumSelector.select(records: [paris, elsewhere],
                                          rules: AlbumRules(parse: AlbumPromptParser.parse("10 photos from Paris", now: now, calendar: calendar),
                                                            quantity: AlbumQuantity(lower: 10, upper: 10),
                                                            orientation: .any))
        XCTAssertEqual(result.photos.map(\.id), ["paris-gps"])
    }

    func testReverseGeocodedPlaceNameMatchesTypedPlaceEvenWithoutVisionLabel() {
        let record = record(id: "geocoded",
                            date: TestCalendar.date(2026, 6, 4),
                            placeName: "Le Diamant",
                            country: "Martinique",
                            latitude: 14.46,
                            longitude: -61.05,
                            subject: .other)
        XCTAssertFalse(record.labels.contains(where: { $0.lowercased().contains("martinique") }))
        XCTAssertTrue(PlaceResolver.matches(record: record, place: "Martinique"))
        XCTAssertTrue(PlaceResolver.matches(record: record, place: "Le Diamant"))
        let parse = AlbumPromptParser.parse("the best places i've been in 2026", now: now, calendar: calendar)
        XCTAssertTrue(AlbumSelector.matchesGroup(record, group: "travel"), "a real camera photo with a resolved place matches places")
        XCTAssertNotNil(parse)
    }

    func testPlaceNameCacheStoresAndReturnsResolvedPlace() async {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("mediapics-place-cache-\(UUID().uuidString)", isDirectory: true)
        let key = PlaceResolver.cacheKey(latitude: 14.461, longitude: -61.05)
        let place = ResolvedPlace(name: "Le Diamant", country: "Martinique", countryCode: "MQ")
        let cache = PlaceNameCache()
        await cache.set(place, for: key, directory: directory)
        let loaded = await cache.value(for: key, directory: directory)
        XCTAssertEqual(loaded, place)
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - 4. Live album edits

    func testRemoveOnePhotoAndAddPhotosKeepCountsAndCoverInStep() {
        let pool = [
            record(id: "p1", date: TestCalendar.date(2026, 3, 1), aesthetics: 0.3),
            record(id: "p2", date: TestCalendar.date(2026, 3, 2), aesthetics: 0.9),
            record(id: "p3", date: TestCalendar.date(2026, 3, 3), aesthetics: 0.2)
        ]
        let snapshot = TestFixtures.snapshot(pool)
        let parse = AlbumPromptParser.parse("3 photos", now: now, calendar: calendar)
        var album = Album(id: "a1", name: "Test", prompt: "3 photos", quantityLower: 3, quantityUpper: 3,
                          orientation: .any, assetIDs: ["p1", "p2", "p3"], coverID: "p2", targetCount: 3,
                          fallbackLine: nil, understoodLine: "3 photos", createdAt: now, updatedAt: now, remixCount: 0)
        let removed = AlbumEditor.removing(album: album, photoID: "p2", records: snapshot, now: now)
        XCTAssertEqual(removed.assetIDs, ["p1", "p3"])
        XCTAssertEqual(removed.targetCount, 2)
        XCTAssertEqual(removed.coverID, "p1")
        XCTAssertEqual(removed.fallbackLine?.contains("Only 2 of 3") == true, true)

        album = AlbumEditor.adding(album: removed, photoIDs: ["p2"], records: snapshot, now: now)
        XCTAssertEqual(Set(album.assetIDs), ["p1", "p2", "p3"])
        XCTAssertEqual(album.targetCount, 3)
        XCTAssertEqual(album.coverID, "p2")
        XCTAssertNil(album.fallbackLine)

        let candidates = AlbumEditor.candidateIDs(for: removed, records: snapshot, limit: 10)
        XCTAssertEqual(Set(candidates), ["p2"])
        XCTAssertNotNil(parse)
    }

    func testFollowUpRemixMoreSunsetsKeepsExistingAndAddsBestSunset() {
        var sunsetTags = TestFixtures.tags(subject: .landscape, mood: .warm, timeOfDay: .sunset)
        sunsetTags.subjects = [.landscape, .beach]
        var plainTags = TestFixtures.tags(subject: .indoor, mood: .calm)
        plainTags.subjects = [.indoor]
        let pool = [
            record(id: "base", date: TestCalendar.date(2026, 4, 1), tags: plainTags),
            record(id: "sun1", date: TestCalendar.date(2026, 4, 2), aesthetics: 0.5, tags: sunsetTags),
            record(id: "sun2", date: TestCalendar.date(2026, 4, 3), aesthetics: 0.9, tags: sunsetTags)
        ]
        XCTAssertEqual(pool.count, 3)
        let baseAlbum = Album(id: "a2", name: "2026 in Photos", prompt: "photos of my 2026 year",
                              quantityLower: 1, quantityUpper: 2, orientation: .any,
                              assetIDs: ["base"], coverID: "base", targetCount: 1,
                              fallbackLine: nil, understoodLine: "1-2 photos · 2026",
                              createdAt: TestCalendar.date(2026, 1, 1), updatedAt: now, remixCount: 0)
        let outcome = AlbumBuilder.remix(album: baseAlbum,
                                        prompt: "more sunsets",
                                        quantity: AlbumQuantity(lower: 1, upper: 2),
                                        orientation: .any,
                                        records: TestFixtures.snapshot(pool),
                                        progress: TestFixtures.progress(total: 3, tagged: 3),
                                        now: now,
                                        calendar: calendar)
        guard case .built(let album, let photos) = outcome else { return XCTFail("remix was blocked") }
        XCTAssertTrue(album.assetIDs.contains("base"), "the existing photo stays in the album")
        XCTAssertTrue(album.assetIDs.contains("sun2") || album.assetIDs.contains("sun1"), "matching sunsets are added")
        XCTAssertEqual(album.assetIDs.count, photos.count)
        XCTAssertEqual(album.targetCount, photos.count)
        XCTAssertGreaterThanOrEqual(album.remixCount, 1)
        XCTAssertTrue(album.prompt.contains("more sunsets"))
    }

    // MARK: - 5. Tag cache

    func testTagCacheKeepsProgressLineAndTimeLeftAfterReopen() {
        let suite = "mediapics.test.tagcache.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let cache = TagCacheStore(defaults: defaults)
        XCTAssertNil(cache.load())
        cache.save(total: 1200, tagged: 300, at: TestCalendar.date(2026, 12, 25))
        let snapshot = cache.load()
        XCTAssertEqual(snapshot?.total, 1200)
        XCTAssertEqual(snapshot?.tagged, 300)
        XCTAssertEqual(snapshot?.isComplete, false)

        let progress = TagCache.progress(snapshot: snapshot, photosPerSecond: 2.0, isScanning: false)
        XCTAssertEqual(progress?.progressLine, "300 of 1,200 photos tagged")
        XCTAssertEqual(progress?.etaSeconds, 450)
        XCTAssertEqual(progress?.etaLine, "About 8 min left")

        // The measured speed is kept for the next launch too.
        let estimator = TaggingSpeedEstimator(defaults: defaults)
        estimator.record(tagged: 100, at: TestCalendar.date(2026, 12, 25))
        estimator.record(tagged: 110, at: TestCalendar.date(2026, 12, 25).addingTimeInterval(5))
        let reopened = TaggingSpeedEstimator(defaults: defaults)
        XCTAssertNotNil(reopened.measuredSecondsPerPhoto)
        XCTAssertEqual(reopened.measuredSecondsPerPhoto ?? 0, 0.5, accuracy: 0.001)
        XCTAssertEqual(reopened.etaSeconds(remaining: 900) ?? 0, 450, accuracy: 0.001)

        // Completed cache keeps the gate open on the next launch: no re-tag.
        cache.save(total: 1200, tagged: 1200)
        let done = cache.load()
        XCTAssertEqual(done?.isComplete, true)
        let reopenedProgress = TagCache.progress(snapshot: done, photosPerSecond: 2.0, isScanning: false)
        XCTAssertEqual(reopenedProgress?.isComplete, true)
        XCTAssertNil(reopenedProgress?.etaLine)
        XCTAssertTrue(IndexGate.allowsAlbumCreation(total: done?.total ?? 0, tagged: done?.tagged ?? 0))
    }
}
