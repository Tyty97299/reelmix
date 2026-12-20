import XCTest
import Foundation
@testable import ReelMix

final class SelectionV2Tests: XCTestCase {
    private func record(id: String,
                        subject: SubjectKind,
                        sharpness: Double? = 0.8,
                        people: Int? = 0,
                        time: TimeOfDay = .midday,
                        mood: MoodTag = .unknown,
                        labels: [String] = [],
                        hasFace: Bool = false,
                        hasPerson: Bool = false,
                        aesthetics: Float = 0.5,
                        date: Date = TestCalendar.date(2026, 7, 10)) -> AssetRecord {
        var tags = PhotoTags()
        tags.subject = subject
        tags.subjects = [subject]
        tags.tagVersion = PhotoTagger.version
        tags.sharpness = sharpness
        tags.peopleCount = people
        tags.timeOfDay = time
        tags.mood = mood
        if let sharpness {
            tags.quality = sharpness >= 0.50 ? [.sharp] : (sharpness >= 0.28 ? [.soft] : [.blurry])
        }
        tags.season = .summer
        var record = TestFixtures.record(id: id, labels: labels, hasFace: hasFace, hasPerson: hasPerson, aesthetics: aesthetics, date: date)
        record.tags = tags
        return record
    }

    func testTagWishRanksMatchingPhotosFirst() {
        let records = [
            record(id: "beachSharp", subject: .beach, sharpness: 0.9, time: .goldenHour, labels: ["beach"], aesthetics: 0.4),
            record(id: "landscapeSharp", subject: .landscape, sharpness: 0.9, labels: ["mountain"], aesthetics: 0.6),
            record(id: "beachSoft", subject: .beach, sharpness: 0.35, labels: ["beach"], aesthetics: 0.9),
            record(id: "food", subject: .food, sharpness: 0.8, labels: ["food"], aesthetics: 0.5)
        ]
        let wish = TagWishParser.parse("beach photos, sharp", filters: FilterRules())
        var request = TestFixtures.wants(count: 4)
        request.tagWish = wish
        let picked = PhotoSelector.select(records: records, request: request)
        XCTAssertEqual(picked.count, 4)
        XCTAssertEqual(picked.first?.id, "beachSharp", "the photo that matches the beach wish and is sharp comes first")
        XCTAssertTrue(picked.first?.reason.contains("beach") == true)
        XCTAssertTrue(picked.first?.reason.contains("golden hour") == true)
        XCTAssertTrue(picked.first?.reason.contains("sharp") == true)
    }

    func testHardFiltersAreNeverBrokenByTagWishes() {
        let records = [
            record(id: "beachPerson", subject: .beach, people: 2, labels: ["beach", "person"], hasFace: true, hasPerson: true, aesthetics: 0.95),
            record(id: "beachAlone", subject: .beach, people: 0, labels: ["beach"], aesthetics: 0.5),
            record(id: "foodPerson", subject: .food, people: 1, labels: ["food", "person"], hasFace: true, hasPerson: true, aesthetics: 0.9),
            record(id: "cityAlone", subject: .city, people: 0, labels: ["city"], aesthetics: 0.4)
        ]
        var filters = FilterRules()
        filters.excludePeople = true
        filters.normalize()
        let wish = TagWishParser.parse("beach photos with people", filters: filters)
        XCTAssertFalse(wish.subjects.contains(.person), "a people wish is dropped when people are excluded")
        XCTAssertTrue(wish.subjects.contains(.beach))
        var request = TestFixtures.wants(filters: filters, count: 10)
        request.tagWish = wish
        let picked = PhotoSelector.select(records: records, request: request)
        XCTAssertEqual(Set(picked.map(\.id)), Set(["beachAlone", "cityAlone"]))
        for photo in picked {
            XCTAssertFalse(LabelCatalog.containsPerson(photo.record), photo.record.id)
            XCTAssertTrue(photo.reason.contains("no people"), photo.reason)
        }
        XCTAssertEqual(picked.first?.id, "beachAlone")
        XCTAssertEqual(picked.last?.reason.contains("best available"), true, "a non-beach fallback says so honestly")
    }

    func testOnlyFoodTagWishCannotLetOtherPhotosIn() {
        let records = [
            record(id: "food", subject: .food, labels: ["food"]),
            record(id: "beach", subject: .beach, labels: ["beach"])
        ]
        var filters = FilterRules()
        filters.requireGroups = ["food"]
        filters.normalize()
        var request = TestFixtures.wants(filters: filters, count: 5)
        request.tagWish = TagWishParser.parse("only food", filters: filters)
        let picked = PhotoSelector.select(records: records, request: request)
        XCTAssertEqual(picked.map(\.id), ["food"])
    }

    func testReasonLineIsOnePlainLineFromTags() {
        let beach = record(id: "beach", subject: .beach, sharpness: 0.9, people: 0, time: .goldenHour, labels: ["beach"])
        let request = TestFixtures.wants(count: 3)
        let reason = PhotoSelector.reason(for: beach, request: request, referenceUsed: false)
        XCTAssertEqual(reason, "beach, golden hour, sharp, no people")
    }

    func testYearRecapReasonKeepsTheYearWithTags() {
        let photo = record(id: "mountain", subject: .landscape, labels: ["mountain"], date: TestCalendar.date(2026, 3, 10))
        var request = TestFixtures.wants(template: TemplateLibrary.yearRecap, count: 3)
        request.year = 2026
        let reason = PhotoSelector.reason(for: photo, request: request, referenceUsed: false)
        XCTAssertTrue(reason.contains("from 2026"), reason)
    }

    func testTagWishParserReadsRealWishesAndDropsExcludedPeople() {
        let filters = FilterRules()
        let beach = TagWishParser.parse("beach sunset photos with friends", filters: filters)
        XCTAssertTrue(beach.subjects.contains(.beach))
        XCTAssertTrue(beach.times.contains(.sunset))
        XCTAssertTrue(beach.subjects.contains(.person))
        XCTAssertTrue(beach.summaryWords.contains("beach"))

        let cozy = TagWishParser.parse("cozy coffee morning", filters: filters)
        XCTAssertTrue(cozy.subjects.contains(.food))
        XCTAssertTrue(cozy.subjects.contains(.indoor))
        XCTAssertTrue(cozy.moods.contains(.calm))
        XCTAssertTrue(cozy.times.contains(.morning))

        let dog = TagWishParser.parse("sharp dog photos in winter, not blurry", filters: filters)
        XCTAssertTrue(dog.subjects.contains(.animal))
        XCTAssertTrue(dog.seasons.contains(.winter))
        XCTAssertTrue(dog.wantsSharp)
        XCTAssertTrue(dog.noBlurry)

        var noPeople = FilterRules()
        noPeople.excludePeople = true
        noPeople.normalize()
        let excluded = TagWishParser.parse("friends at the beach", filters: noPeople)
        XCTAssertFalse(excluded.subjects.contains(.person))
        XCTAssertTrue(excluded.subjects.contains(.beach))
    }

    func testTagWishMatchScoreUsesTagsOnly() {
        let wish = TagWishParser.parse("beach, golden hour, sharp", filters: FilterRules())
        var match = record(id: "a", subject: .beach, sharpness: 0.9, time: .goldenHour, labels: ["beach"])
        match.tags?.mood = .warm
        match.tags?.colors = ["golden"]
        XCTAssertEqual(wish.matchScore(match) ?? 0, 1.0, accuracy: 0.001)
        let miss = record(id: "b", subject: .food, sharpness: 0.2, time: .night, labels: ["food"])
        XCTAssertEqual(wish.matchScore(miss) ?? 1, 0.0, accuracy: 0.001)
        let untagged = TestFixtures.record(id: "c", labels: ["beach"])
        XCTAssertNil(wish.matchScore(untagged), "records without a current tag set get no tag score")
        XCTAssertTrue(wish.matchesKind(match))
        XCTAssertFalse(wish.matchesKind(miss))
    }
}
