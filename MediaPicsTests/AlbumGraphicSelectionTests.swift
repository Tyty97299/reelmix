import XCTest
import Foundation
@testable import MediaPics

/// Real-photo evidence rules: saved graphics never enter an album, scene tags need
/// camera metadata, the count always agrees with the photo list and the fallback line,
/// and 2026 camera photos match a places prompt with or without a place name.
final class AlbumGraphicSelectionTests: XCTestCase {
    private let calendar = TestCalendar.utc()
    private let now = TestCalendar.date(2026, 12, 21)
    private let prompt = "Make an album of the best places i've been during my 2026 year"

    private func tag(from evidence: TagEvidence) -> PhotoTags {
        PhotoTagger.tags(from: evidence, calendar: calendar)
    }

    private func graphicRecord(id: String, labels: [String], isPNG: Bool = false, flat: Double = 0.7, ocr: String = "", hasFace: Bool = false) -> AssetRecord {
        var evidence = TagEvidence()
        evidence.labels = labels
        evidence.hasCameraMetadata = false
        evidence.isPNG = isPNG
        evidence.flatColorShare = flat
        evidence.ocrText = ocr
        evidence.hasFace = hasFace
        evidence.hasPerson = hasFace
        evidence.faceCount = hasFace ? 1 : 0
        evidence.pixelWidth = 1200
        evidence.pixelHeight = 1200
        evidence.creationDate = TestCalendar.date(2026, 6, 10)
        let labelsForRecord = labels
        return TestFixtures.record(id: id,
                                   labels: labelsForRecord,
                                   hasFace: hasFace,
                                   hasPerson: hasFace,
                                   date: TestCalendar.date(2026, 6, 10),
                                   width: 1200,
                                   height: 1200,
                                   tags: tag(from: evidence))
    }

    private func travelRecord(id: String, date: Date = TestCalendar.date(2026, 7, 14, hour: 18), latitude: Double? = nil, longitude: Double? = nil, place: String? = nil, face: Bool = false, labels: [String]? = nil, aesthetics: Float = 0.2) -> AssetRecord {
        var evidence = TagEvidence()
        evidence.labels = labels ?? (face ? ["portrait", "smile", "person"] : ["beach", "ocean", "sunset", "sky", "waterfront"])
        evidence.hasCameraMetadata = true
        evidence.isPNG = false
        evidence.flatColorShare = 0.10
        evidence.hasFace = face
        evidence.hasPerson = face
        evidence.faceCount = face ? 1 : 0
        evidence.pixelWidth = 3024
        evidence.pixelHeight = 4032
        evidence.creationDate = date
        evidence.sharpness = 0.7
        evidence.exposure = 0.5
        let tags = tag(from: evidence)
        return TestFixtures.record(id: id,
                                   labels: evidence.labels,
                                   hasFace: face,
                                   hasPerson: face,
                                   aesthetics: aesthetics,
                                   date: date,
                                   latitude: latitude,
                                   longitude: longitude,
                                   placeName: place,
                                   tags: tags)
    }

    private func assertCountsAgree(_ album: Album, _ photos: [AlbumPhoto], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(album.assetIDs.count, photos.count, "header count and photo list must agree", file: file, line: line)
        XCTAssertEqual(album.targetCount, photos.count, "stored count and photo list must agree", file: file, line: line)
        if let fallback = album.fallbackLine, fallback.contains("Only ") {
            XCTAssertTrue(fallback.contains("Only \(photos.count) of "), "the fallback line must state the real photo count", file: file, line: line)
        }
    }

    func testOnlyTheRealTravelPhotoIsPickedForBestPlacesIn2026() {
        let pool: [AssetRecord] = [
            // App-style logo on a gradient: no camera data, flat PNG.
            graphicRecord(id: "app-icon", labels: ["app icon", "logo", "graphic design", "symbol"], isPNG: true, flat: 0.82),
            // Bull mascot logo.
            graphicRecord(id: "bull-logo", labels: ["logo", "mascot", "bull", "illustration"], isPNG: true, flat: 0.66),
            // Illustration of girls on a scooter.
            graphicRecord(id: "scooter-art", labels: ["illustration", "cartoon", "girl", "scooter"], flat: 0.61),
            // Night mountain wallpaper saved from the web.
            graphicRecord(id: "night-wallpaper", labels: ["wallpaper", "mountain", "night", "sky", "landscape"], flat: 0.72),
            // Abstract art.
            graphicRecord(id: "abstract-art", labels: ["abstract art", "digital art", "pattern", "graphic"], flat: 0.69),
            // Meme with embedded text and a dog.
            graphicRecord(id: "meme", labels: ["meme", "text", "dog", "funny"], ocr: "when the weekend starts", flat: 0.52),
            // Real camera travel photo.
            travelRecord(id: "real-travel", latitude: 14.46, longitude: -61.05, place: "Le Diamant")
        ]
        let result = AlbumBuilder.build(prompt: prompt,
                                        quantity: AlbumQuantity(lower: 30, upper: 50),
                                        orientation: .any,
                                        records: TestFixtures.snapshot(pool),
                                        progress: TestFixtures.progress(total: pool.count, tagged: pool.count),
                                        now: now,
                                        calendar: calendar)
        guard case .built(let album, let photos) = result else { return XCTFail("album was blocked") }
        XCTAssertEqual(photos.map(\.id), ["real-travel"], "only the real camera travel photo belongs in the album")
        XCTAssertEqual(photos.count, 1)
        XCTAssertEqual(photos.count, album.assetIDs.count)
        XCTAssertEqual(album.targetCount, photos.count)
        XCTAssertEqual(album.fallbackLine?.contains("Only 1 of 30") == true, true, "fewer than the requested minimum matches, so one plain line says why")
        assertCountsAgree(album, photos)
        for graphic in ["app-icon", "bull-logo", "scooter-art", "night-wallpaper", "abstract-art", "meme"] {
            XCTAssertFalse(AlbumSelector.isPhotoOnly(pool.first { $0.id == graphic }!), "\(graphic) must be dropped from albums")
            XCTAssertFalse(AlbumSelector.matchesGroup(pool.first { $0.id == graphic }!, group: "travel"), "\(graphic) must not satisfy travel")
        }
        XCTAssertTrue(AlbumSelector.matchesGroup(pool.first { $0.id == "real-travel" }!, group: "travel"))
    }

    func testGraphicsAreNotTaggedAsPlaces() {
        let icon = graphicRecord(id: "icon", labels: ["city", "skyline", "landscape", "logo"], isPNG: true)
        let tags = icon.tags
        XCTAssertEqual(tags?.isGraphic, true)
        XCTAssertFalse(tags?.subjects.contains(.city) == true, "a saved logo is never tagged as a city")
        XCTAssertFalse(tags?.subjects.contains(.landscape) == true, "a saved logo is never tagged as a landscape")
        XCTAssertFalse(AlbumSelector.matchesGroup(icon, group: "city"))
        XCTAssertFalse(AlbumSelector.matchesGroup(icon, group: "landscape"))
        XCTAssertFalse(AlbumSelector.matchesGroup(icon, group: "beach"))
        XCTAssertFalse(AlbumSelector.matchesGroup(icon, group: "nature"))
    }

    func testPlacesPromptParsesWithoutInventingAPlace() {
        let parse = AlbumPromptParser.parse(prompt, now: now, calendar: calendar)
        XCTAssertTrue(parse.subjectGroups.contains("travel"))
        XCTAssertTrue(parse.subjectWords.contains("places"))
        XCTAssertNil(parse.place, "no place name was given, so the prompt must not invent one")
        XCTAssertEqual(parse.year, 2026)
        XCTAssertNotNil(parse.dateStart)
        XCTAssertNotNil(parse.dateEnd)
    }

    func test2026CameraPhotosMatchWithCoordinatesOnlyOrNoPlace() {
        let pool: [AssetRecord] = [
            travelRecord(id: "gps-only", latitude: 14.46, longitude: -61.05, place: nil),
            travelRecord(id: "no-place", date: TestCalendar.date(2026, 8, 3, hour: 11), latitude: nil, longitude: nil, place: nil),
            travelRecord(id: "old-2025", date: TestCalendar.date(2025, 8, 3, hour: 11), place: "Paris")
        ]
        let result = AlbumSelector.select(records: pool, rules: AlbumRules(parse: AlbumPromptParser.parse(prompt, now: now, calendar: calendar), quantity: AlbumQuantity(lower: 1, upper: 3), orientation: .any))
        XCTAssertEqual(Set(result.photos.map(\.id)), ["gps-only", "no-place"], "real 2026 camera travel photos match even without a place name; older photos stay out")
        XCTAssertNil(result.fallbackLine)
        XCTAssertEqual(result.targetCount, result.photos.count)
    }

    func testExactCountIsHonouredAndHeaderFallbackAndPhotosAgree() {
        let pool = (0..<12).map { index in
            travelRecord(id: String(format: "trip%02d", index), date: TestCalendar.date(2026, 3, 1 + index, hour: 18), place: index % 2 == 0 ? "Nice" : nil, latitude: index % 2 == 1 ? 43.7 : nil, longitude: index % 2 == 1 ? 7.26 : nil)
        }
        let enough = AlbumBuilder.build(prompt: prompt,
                                        quantity: AlbumQuantity(lower: 5, upper: 8),
                                        orientation: .any,
                                        records: TestFixtures.snapshot(pool),
                                        progress: TestFixtures.progress(total: 12, tagged: 12),
                                        now: now,
                                        calendar: calendar)
        guard case .built(let album, let photos) = enough else { return XCTFail("album was blocked") }
        XCTAssertEqual(photos.count, 8, "the requested upper bound is honoured exactly when enough photos match")
        XCTAssertEqual(album.assetIDs.count, 8)
        XCTAssertNil(album.fallbackLine)
        assertCountsAgree(album, photos)

        let shortPool = Array(pool.prefix(3))
        let short = AlbumBuilder.build(prompt: prompt,
                                       quantity: AlbumQuantity(lower: 5, upper: 8),
                                       orientation: .any,
                                       records: TestFixtures.snapshot(shortPool),
                                       progress: TestFixtures.progress(total: 3, tagged: 3),
                                       now: now,
                                       calendar: calendar)
        guard case .built(let shortAlbum, let shortPhotos) = short else { return XCTFail("album was blocked") }
        XCTAssertEqual(shortPhotos.count, 3, "the album holds only the photos that pass the filters")
        XCTAssertTrue(shortAlbum.fallbackLine?.contains("Only 3 of 5") == true)
        assertCountsAgree(shortAlbum, shortPhotos)
    }

    func testOutdoorSunsetAndWaterRankAbovePortraitsForPlaces() {
        let pool: [AssetRecord] = [
            travelRecord(id: "portrait", date: TestCalendar.date(2026, 5, 2), latitude: 48.85, longitude: 2.35, place: "Paris", face: true, labels: ["portrait", "baby", "family", "smile"], aesthetics: 0.95),
            travelRecord(id: "sunset-water", date: TestCalendar.date(2026, 7, 2, hour: 18), latitude: 43.7, longitude: 7.26, place: "Nice", face: false, labels: ["beach", "ocean", "sunset", "skyline", "waterfront", "landmark"], aesthetics: 0.3)
        ]
        let result = AlbumSelector.select(records: pool, rules: AlbumRules(parse: AlbumPromptParser.parse(prompt, now: now, calendar: calendar), quantity: AlbumQuantity(lower: 1, upper: 1), orientation: .any))
        XCTAssertEqual(result.photos.count, 1)
        XCTAssertEqual(result.photos.first?.id, "sunset-water", "an outdoor sunset waterfront photo ranks above a portrait")
    }
}
