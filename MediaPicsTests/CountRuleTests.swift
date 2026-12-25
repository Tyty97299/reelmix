import XCTest
import Foundation
@testable import MediaPics

final class CountRuleTests: XCTestCase {
    private let calendar = TestCalendar.utc()
    private let now = TestCalendar.date(2026, 12, 21)

    private func photo(_ index: Int, width: Int = 3024, height: Int = 4032, year: Int = 2026, subject: SubjectKind = .landscape, mood: MoodTag = .calm) -> AssetRecord {
        TestFixtures.record(id: String(format: "p%03d", index),
                            aesthetics: Float(index % 10) / 10.0,
                            date: TestCalendar.date(year, 1 + (index % 12), 1 + (index % 27)),
                            width: width,
                            height: height,
                            tags: TestFixtures.tags(subject: subject, mood: mood))
    }

    private func records(_ count: Int, width: Int = 3024, height: Int = 4032, year: Int = 2026, subject: SubjectKind = .landscape, mood: MoodTag = .calm) -> [AssetRecord] {
        (0..<count).map { photo($0, width: width, height: height, year: year, subject: subject, mood: mood) }
    }

    func testExactCountIsPickedWhenEnoughPhotosMatch() {
        let pool = records(60)
        let result = AlbumBuilder.build(prompt: "30 photos of my 2026 year",
                                        quantity: AlbumQuantity(lower: 30, upper: 30),
                                        orientation: .any,
                                        records: TestFixtures.snapshot(pool),
                                        progress: TestFixtures.progress(total: 60, tagged: 60),
                                        now: now,
                                        calendar: calendar)
        guard case .built(let album, let photos) = result else { return XCTFail("album was blocked") }
        XCTAssertEqual(photos.count, 30)
        XCTAssertEqual(album.assetIDs.count, 30)
        XCTAssertNil(album.fallbackLine)
        XCTAssertEqual(album.targetCount, 30)
    }

    func testRangePicksWithinTheRangeAndTrimsToTheUpperBound() {
        let pool = records(60)
        // 60 matches for a 30-50 range: the picks stop at 50.
        let range = AlbumRules(parse: AlbumPromptParser.parse("30-50 photos", now: now, calendar: calendar),
                               quantity: AlbumQuantity(lower: 30, upper: 50),
                               orientation: .any)
        let trimmed = AlbumSelector.select(records: pool, rules: range)
        XCTAssertEqual(trimmed.photos.count, 50)
        XCTAssertNil(trimmed.fallbackLine)

        // 40 matches: all 40 sit inside the range, so no fallback line.
        let mid = AlbumSelector.select(records: records(40), rules: range)
        XCTAssertEqual(mid.photos.count, 40)
        XCTAssertNil(mid.fallbackLine)

        // 20 matches: below the lower bound, so the closest set is returned with one line.
        let short = AlbumSelector.select(records: records(20), rules: range)
        XCTAssertEqual(short.photos.count, 20)
        XCTAssertNotNil(short.fallbackLine)
        XCTAssertTrue(short.fallbackLine?.contains("closest set") == true)
        XCTAssertTrue(short.fallbackLine?.contains("Only 20 of 30") == true)
    }

    func testEveryPickMatchesTheStoredOrientation() {
        var pool: [AssetRecord] = []
        pool.append(contentsOf: records(20, width: 3024, height: 4032))   // portrait
        pool.append(contentsOf: records(20, width: 4032, height: 3024).enumerated().map { index, record in
            TestFixtures.record(id: "l\(index)", aesthetics: record.aestheticsScore, date: record.creationDate, width: 4032, height: 3024, tags: record.tags)
        })
        pool.append(contentsOf: records(20, width: 2048, height: 2048).enumerated().map { index, record in
            TestFixtures.record(id: "s\(index)", aesthetics: record.aestheticsScore, date: record.creationDate, width: 2048, height: 2048, tags: record.tags)
        })
        let portrait = AlbumSelector.select(records: pool, rules: AlbumRules(parse: AlbumPromptParser.parse("30 portrait photos", now: now, calendar: calendar), quantity: AlbumQuantity(lower: 20, upper: 20), orientation: .portrait))
        XCTAssertEqual(portrait.photos.count, 20)
        XCTAssertTrue(portrait.photos.allSatisfy { $0.record.isPortraitPhoto })

        let landscape = AlbumSelector.select(records: pool, rules: AlbumRules(parse: AlbumPromptParser.parse("30 landscape orientation photos", now: now, calendar: calendar), quantity: AlbumQuantity(lower: 20, upper: 20), orientation: .landscape))
        XCTAssertEqual(landscape.photos.count, 20)
        XCTAssertTrue(landscape.photos.allSatisfy { $0.record.isLandscapePhoto })

        let square = AlbumSelector.select(records: pool, rules: AlbumRules(parse: AlbumPromptParser.parse("30 square photos", now: now, calendar: calendar), quantity: AlbumQuantity(lower: 20, upper: 20), orientation: .square))
        XCTAssertEqual(square.photos.count, 20)
        XCTAssertTrue(square.photos.allSatisfy { !$0.record.isPortraitPhoto && !$0.record.isLandscapePhoto })
    }

    func testVideosScreenRecordingsAndScreenshotsNeverEnterAnAlbum() {
        var pool = records(10)
        pool.append(TestFixtures.record(id: "video", isVideo: true, tags: TestFixtures.tags(subject: .video)))
        pool.append(TestFixtures.record(id: "recording", isVideo: true, tags: TestFixtures.tags(subject: .screenRecording)))
        var recordingTags = PhotoTags()
        recordingTags.isVideo = true
        recordingTags.isScreenRecording = true
        recordingTags.subject = .screenRecording
        pool.append(TestFixtures.record(id: "recording2", tags: recordingTags))
        pool.append(TestFixtures.record(id: "screenshot", isScreenshot: true, tags: TestFixtures.tags(subject: .screenshot)))
        pool.append(TestFixtures.record(id: "document", isDocument: true, tags: TestFixtures.tags(subject: .document)))
        let result = AlbumSelector.select(records: pool, rules: AlbumRules(parse: AlbumPromptParser.parse("50 photos", now: now, calendar: calendar), quantity: AlbumQuantity(lower: 50, upper: 50), orientation: .any))
        XCTAssertEqual(result.photos.count, 10)
        XCTAssertFalse(result.photos.contains { ["video", "recording", "recording2", "screenshot", "document"].contains($0.record.id) })
        XCTAssertNotNil(result.fallbackLine)
    }

    func testDatePlacePeopleAndSubjectRulesFilterRealTags() {
        var pool = records(15, year: 2026, subject: .beach)
        pool.append(contentsOf: records(15, year: 2025, subject: .beach).enumerated().map { index, record in
            TestFixtures.record(id: "old\(index)", aesthetics: record.aestheticsScore, date: record.creationDate, tags: record.tags)
        })
        let yearResult = AlbumSelector.select(records: pool, rules: AlbumRules(parse: AlbumPromptParser.parse("30 photos of my 2026 year", now: now, calendar: calendar), quantity: AlbumQuantity(lower: 10, upper: 10), orientation: .any))
        XCTAssertEqual(yearResult.photos.count, 10)
        XCTAssertTrue(yearResult.photos.allSatisfy { ($0.record.creationDate ?? .distantPast) >= TestCalendar.date(2026, 1, 1, hour: 0) })

        var peoplePool: [AssetRecord] = []
        for index in 0..<10 {
            peoplePool.append(TestFixtures.record(id: "person\(index)", hasFace: true, hasPerson: true, date: TestCalendar.date(2026, 3, 1), tags: TestFixtures.tags(subject: .person, peopleCount: 1)))
            peoplePool.append(TestFixtures.record(id: "land\(index)", date: TestCalendar.date(2026, 3, 1), tags: TestFixtures.tags(subject: .landscape, peopleCount: 0)))
        }
        let noPeople = AlbumSelector.select(records: peoplePool, rules: AlbumRules(parse: AlbumPromptParser.parse("20 photos, no people", now: now, calendar: calendar), quantity: AlbumQuantity(lower: 10, upper: 10), orientation: .any))
        XCTAssertEqual(noPeople.photos.count, 10)
        XCTAssertTrue(noPeople.photos.allSatisfy { !$0.record.hasPerson && $0.record.tags?.peopleCount == 0 })

        let onlyPeople = AlbumSelector.select(records: peoplePool, rules: AlbumRules(parse: AlbumPromptParser.parse("20 photos of only people", now: now, calendar: calendar), quantity: AlbumQuantity(lower: 10, upper: 10), orientation: .any))
        XCTAssertEqual(onlyPeople.photos.count, 10)
        XCTAssertTrue(onlyPeople.photos.allSatisfy { $0.record.hasPerson })

        let beach = AlbumSelector.select(records: peoplePool + pool.filter { ($0.creationDate ?? .distantPast) >= TestCalendar.date(2026, 1, 1, hour: 0) }.map {
            TestFixtures.record(id: "b" + $0.id, date: $0.creationDate, tags: $0.tags)
        }, rules: AlbumRules(parse: AlbumPromptParser.parse("10 beach photos", now: now, calendar: calendar), quantity: AlbumQuantity(lower: 10, upper: 10), orientation: .any))
        XCTAssertEqual(beach.photos.count, 10)
        XCTAssertTrue(beach.photos.allSatisfy { $0.record.tags?.subject == .beach })
    }

    func testDefaultOrderGroupsByDateAndPlaceWithBestPhotoAsCover() {
        var pool: [AssetRecord] = []
        pool.append(TestFixtures.record(id: "warm", aesthetics: 0.4, date: TestCalendar.date(2026, 1, 1), tags: TestFixtures.tags(subject: .beach, mood: .warm)))
        pool.append(TestFixtures.record(id: "strong", aesthetics: 0.9, date: TestCalendar.date(2026, 1, 2), tags: TestFixtures.tags(subject: .landscape, mood: .calm)))
        pool.append(TestFixtures.record(id: "mid1", aesthetics: 0.2, date: TestCalendar.date(2026, 1, 3), tags: TestFixtures.tags(subject: .city, mood: .calm)))
        pool.append(TestFixtures.record(id: "mid2", aesthetics: 0.1, date: TestCalendar.date(2026, 1, 4), tags: TestFixtures.tags(subject: .food, mood: .calm)))
        let result = AlbumSelector.select(records: pool, rules: AlbumRules(parse: AlbumPromptParser.parse("4 photos", now: now, calendar: calendar), quantity: AlbumQuantity(lower: 4, upper: 4), orientation: .any))
        XCTAssertEqual(result.photos.count, 4)
        XCTAssertEqual(result.photos.map(\.record.id), ["warm", "strong", "mid1", "mid2"], "photos are grouped by day and place in date order by default")
        let cover = AlbumSelector.coverID(for: result.photos, parse: AlbumPromptParser.parse("4 photos", now: now, calendar: calendar))
        XCTAssertEqual(cover, "strong", "the highest scoring photo is the cover")
    }

    func testSamePromptAndLibraryGiveTheSameAlbumEveryTime() {
        let pool = records(60)
        let reversed = Array(pool.reversed())
        let rules = AlbumRules(parse: AlbumPromptParser.parse("20 portrait photos of my 2026 year", now: now, calendar: calendar),
                               quantity: AlbumQuantity(lower: 20, upper: 20),
                               orientation: .portrait)
        let first = AlbumSelector.select(records: pool, rules: rules)
        let second = AlbumSelector.select(records: reversed, rules: rules)
        XCTAssertEqual(first.photos.map(\.id), second.photos.map(\.id))
        XCTAssertEqual(first.fallbackLine, second.fallbackLine)
        XCTAssertEqual(first.targetCount, second.targetCount)

        let a = AlbumBuilder.build(prompt: "20 portrait photos of my 2026 year",
                                   quantity: AlbumQuantity(lower: 20, upper: 20),
                                   orientation: .portrait,
                                   records: TestFixtures.snapshot(pool),
                                   progress: TestFixtures.progress(total: 60, tagged: 60),
                                   now: now,
                                   calendar: calendar)
        let b = AlbumBuilder.build(prompt: "20 portrait photos of my 2026 year",
                                   quantity: AlbumQuantity(lower: 20, upper: 20),
                                   orientation: .portrait,
                                   records: TestFixtures.snapshot(reversed),
                                   progress: TestFixtures.progress(total: 60, tagged: 60),
                                   now: now,
                                   calendar: calendar)
        guard case .built(let albumA, _) = a, case .built(let albumB, _) = b else { return XCTFail("album was blocked") }
        XCTAssertEqual(albumA.assetIDs, albumB.assetIDs)
        XCTAssertEqual(albumA.name, albumB.name)
        XCTAssertEqual(albumA.coverID, albumB.coverID)
        XCTAssertEqual(albumA.understoodLine, albumB.understoodLine)
        XCTAssertEqual(albumA.fallbackLine, albumB.fallbackLine)
    }

    func testRequestedCountIsExactAndNotPaddedWithNonMatchingPhotos() {
        var pool = records(25, year: 2026, subject: .beach)
        pool.append(contentsOf: records(40, year: 2025, subject: .beach).enumerated().map { index, record in
            TestFixtures.record(id: "other\(index)", aesthetics: record.aestheticsScore, date: record.creationDate, tags: record.tags)
        })
        let result = AlbumBuilder.build(prompt: "30 photos of my 2026 year",
                                        quantity: AlbumQuantity(lower: 30, upper: 30),
                                        orientation: .any,
                                        records: TestFixtures.snapshot(pool),
                                        progress: TestFixtures.progress(total: 65, tagged: 65),
                                        now: now,
                                        calendar: calendar)
        guard case .built(let album, let photos) = result else { return XCTFail("album was blocked") }
        XCTAssertEqual(photos.count, 25, "never pad the album with photos that do not match")
        XCTAssertEqual(album.assetIDs.count, 25)
        XCTAssertTrue(photos.allSatisfy { ($0.record.creationDate ?? .distantPast) >= TestCalendar.date(2026, 1, 1, hour: 0) })
        XCTAssertTrue(album.fallbackLine?.contains("Only 25 of 30") == true)

        let enough = AlbumSelector.select(records: records(60, year: 2026), rules: AlbumRules(parse: AlbumPromptParser.parse("30 photos of my 2026 year", now: now, calendar: calendar), quantity: AlbumQuantity(lower: 30, upper: 30), orientation: .any))
        XCTAssertEqual(enough.photos.count, 30, "the exact count is honoured when enough photos match")
        XCTAssertNil(enough.fallbackLine)
    }

    func testMultipleSubjectWordsMatchAnyRequestedScene() {
        var pool: [AssetRecord] = []
        for index in 0..<12 {
            pool.append(TestFixtures.record(id: "beach\(index)", aesthetics: Float(index % 5) / 10.0, date: TestCalendar.date(2026, 3, 1 + index), tags: TestFixtures.tags(subject: .beach)))
            pool.append(TestFixtures.record(id: "food\(index)", aesthetics: Float(index % 5) / 10.0, date: TestCalendar.date(2026, 4, 1 + index), tags: TestFixtures.tags(subject: .food)))
            pool.append(TestFixtures.record(id: "city\(index)", aesthetics: 0.9, date: TestCalendar.date(2026, 5, 1 + index), tags: TestFixtures.tags(subject: .city)))
        }
        let parse = AlbumPromptParser.parse("20 beach and food photos", now: now, calendar: calendar)
        XCTAssertTrue(parse.subjectGroups.contains("beach"))
        XCTAssertTrue(parse.subjectGroups.contains("food"))
        let result = AlbumSelector.select(records: pool, rules: AlbumRules(parse: parse, quantity: AlbumQuantity(lower: 20, upper: 20), orientation: .any))
        XCTAssertEqual(result.photos.count, 20)
        XCTAssertTrue(result.photos.allSatisfy { $0.record.tags?.subject == .beach || $0.record.tags?.subject == .food })
        XCTAssertNil(result.fallbackLine)
    }

    func testPlaceFilterMatchesPlaceOrCountry() {
        var pool: [AssetRecord] = []
        for index in 0..<10 {
            pool.append(TestFixtures.record(id: "m\(index)", date: TestCalendar.date(2026, 2, 1 + index), placeName: "Le Diamant", country: "Martinique", tags: TestFixtures.tags(subject: .beach, place: "Le Diamant")))
            pool.append(TestFixtures.record(id: "p\(index)", date: TestCalendar.date(2026, 2, 1 + index), placeName: "Paris", country: "France", tags: TestFixtures.tags(subject: .beach, place: "Paris")))
        }
        let result = AlbumSelector.select(records: pool, rules: AlbumRules(parse: AlbumPromptParser.parse("10 photos of my trip to Martinique", now: now, calendar: calendar), quantity: AlbumQuantity(lower: 10, upper: 10), orientation: .any))
        XCTAssertEqual(result.photos.count, 10)
        XCTAssertTrue(result.photos.allSatisfy { $0.record.country == "Martinique" })
        XCTAssertNil(result.fallbackLine)
    }

    func testOrientationShortfallReturnsOnlyMatchingPhotosWithOneLine() {
        var pool: [AssetRecord] = []
        for index in 0..<8 {
            pool.append(TestFixtures.record(id: "portrait\(index)", date: TestCalendar.date(2026, 6, 1 + index), width: 3024, height: 4032, tags: TestFixtures.tags(subject: .landscape)))
        }
        for index in 0..<20 {
            pool.append(TestFixtures.record(id: "land\(index)", date: TestCalendar.date(2026, 6, 1 + index), width: 4032, height: 3024, tags: TestFixtures.tags(subject: .landscape)))
        }
        let result = AlbumSelector.select(records: pool, rules: AlbumRules(parse: AlbumPromptParser.parse("30 portrait photos", now: now, calendar: calendar), quantity: AlbumQuantity(lower: 30, upper: 30), orientation: .portrait))
        XCTAssertEqual(result.photos.count, 8)
        XCTAssertTrue(result.photos.allSatisfy { $0.record.isPortraitPhoto })
        XCTAssertTrue(result.fallbackLine?.contains("Only 8 of 30") == true)
    }

    func testEmptyLibraryAndNoMatchGiveAPlainLine() {
        let empty = AlbumSelector.select(records: [], rules: AlbumRules(parse: AlbumPromptParser.parse("30 photos", now: now, calendar: calendar), quantity: AlbumQuantity(lower: 30, upper: 30), orientation: .any))
        XCTAssertTrue(empty.photos.isEmpty)
        XCTAssertNotNil(empty.fallbackLine)
        XCTAssertTrue(empty.fallbackLine?.contains("No photos match") == true)
    }

    func testNoMatchReturnsClosestPhotosFromLibrary() {
        var pool: [AssetRecord] = []
        for index in 0..<12 {
            pool.append(TestFixtures.record(id: "city\(index)", aesthetics: Float(index % 4) / 10.0, date: TestCalendar.date(2026, 5, 1 + index), width: 4032, height: 3024, tags: TestFixtures.tags(subject: .city)))
        }
        let parse = AlbumPromptParser.parse("6 beach photos", now: now, calendar: calendar)
        let rules = AlbumRules(parse: parse, quantity: AlbumQuantity(lower: 6, upper: 6), orientation: .any)
        let first = AlbumSelector.select(records: pool, rules: rules)
        let second = AlbumSelector.select(records: Array(pool.reversed()), rules: rules)
        XCTAssertTrue(first.photos.isEmpty)
        XCTAssertEqual(first.matchedCount, 0)
        XCTAssertTrue(first.fallbackLine?.contains("No photos match") == true)
        XCTAssertEqual(first.photos.map(\.record.id), second.photos.map(\.record.id))
    }
}
