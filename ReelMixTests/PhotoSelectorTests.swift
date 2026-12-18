import XCTest
import Foundation
@testable import ReelMix

final class PhotoSelectorTests: XCTestCase {
    private var baseRecords: [AssetRecord] {
        [
            TestFixtures.record(id: "landscape", labels: ["landscape", "mountain"], aesthetics: 0.8, date: TestCalendar.date(2026, 1, 5)),
            TestFixtures.record(id: "people", labels: ["person", "smile"], hasFace: true, hasPerson: true, aesthetics: 0.9, date: TestCalendar.date(2026, 1, 6)),
            TestFixtures.record(id: "food", labels: ["pizza", "food"], aesthetics: 0.6, date: TestCalendar.date(2026, 1, 7)),
            TestFixtures.record(id: "dog", labels: ["dog"], hasAnimal: true, aesthetics: 0.7, date: TestCalendar.date(2026, 1, 8)),
            TestFixtures.record(id: "beachPerson", labels: ["beach", "person"], hasPerson: true, aesthetics: 0.95, date: TestCalendar.date(2026, 1, 9)),
            TestFixtures.record(id: "faceOnly", labels: ["portrait"], hasFace: true, aesthetics: 0.85, date: TestCalendar.date(2026, 1, 10)),
            TestFixtures.record(id: "screenshot", labels: ["mountain"], isScreenshot: true, date: TestCalendar.date(2026, 1, 11)),
            TestFixtures.record(id: "document", labels: ["mountain"], isDocument: true, date: TestCalendar.date(2026, 1, 12)),
            TestFixtures.record(id: "video", labels: ["mountain"], isVideo: true, date: TestCalendar.date(2026, 1, 13)),
            TestFixtures.record(id: "small", labels: ["mountain"], width: 320, height: 240, date: TestCalendar.date(2026, 1, 14))
        ]
    }

    func testDefaultRulesExcludeScreenshotsDocumentsAndVideos() {
        let eligible = Set(PhotoSelector.filterEligible(baseRecords, request: TestFixtures.wants(count: 15)).map(\.id))
        XCTAssertFalse(eligible.contains("screenshot"))
        XCTAssertFalse(eligible.contains("document"))
        XCTAssertFalse(eligible.contains("video"))
        XCTAssertTrue(eligible.contains("landscape"))
        XCTAssertTrue(eligible.contains("people"))
    }

    func testNoPeopleHardRuleIsNeverBroken() {
        var filters = FilterRules()
        filters.excludePeople = true
        let picked = PhotoSelector.select(records: baseRecords, request: TestFixtures.wants(filters: filters, count: 15))
        XCTAssertEqual(Set(picked.map(\.id)), Set(["landscape", "food", "dog", "small"]))
        for photo in picked {
            XCTAssertFalse(LabelCatalog.containsPerson(photo.record), photo.record.id)
        }
    }

    func testNoFacesHardRuleExcludesFacesAndPeople() {
        var filters = FilterRules()
        filters.excludeFaces = true
        let picked = PhotoSelector.select(records: baseRecords, request: TestFixtures.wants(filters: filters, count: 15))
        let ids = Set(picked.map(\.id))
        XCTAssertFalse(ids.contains("people"))
        XCTAssertFalse(ids.contains("faceOnly"))
        XCTAssertTrue(ids.contains("landscape"))
        XCTAssertTrue(ids.contains("beachPerson"))
        for photo in picked {
            XCTAssertFalse(LabelCatalog.containsFace(photo.record), photo.record.id)
        }
    }

    func testOnlyPeopleReturnsOnlyPhotosWithPeople() {
        var filters = FilterRules()
        filters.onlyPeople = true
        let picked = PhotoSelector.select(records: baseRecords, request: TestFixtures.wants(filters: filters, count: 15))
        XCTAssertEqual(Set(picked.map(\.id)), Set(["people", "beachPerson", "faceOnly"]))
        for photo in picked {
            XCTAssertTrue(LabelCatalog.containsPerson(photo.record), photo.record.id)
        }
    }

    func testOnlyLandscapesIsAHardSceneRuleWithoutPeople() {
        var filters = FilterRules()
        filters.requireGroups = ["landscape"]
        let picked = PhotoSelector.select(records: baseRecords, request: TestFixtures.wants(filters: filters, count: 15))
        XCTAssertEqual(Set(picked.map(\.id)), Set(["landscape", "small"]))
        for photo in picked {
            XCTAssertTrue(LabelCatalog.matches(photo.record, groupID: "landscape"), photo.record.id)
            XCTAssertFalse(LabelCatalog.containsPerson(photo.record), photo.record.id)
        }
        XCTAssertFalse(picked.contains { $0.record.id == "beachPerson" })
        XCTAssertFalse(picked.contains { $0.record.id == "people" })
        XCTAssertFalse(picked.contains { $0.record.id == "food" })
        XCTAssertFalse(picked.contains { $0.record.id == "dog" })
    }

    func testOnlyFoodReturnsOnlyFood() {
        var filters = FilterRules()
        filters.requireGroups = ["food"]
        let picked = PhotoSelector.select(records: baseRecords, request: TestFixtures.wants(filters: filters, count: 15))
        XCTAssertEqual(picked.map(\.id), ["food"])
    }

    func testTripAndDateWindowAreHardFilters() {
        var request = TestFixtures.wants(count: 15)
        request.tripAssetIDs = ["landscape", "food"]
        let tripEligible = Set(PhotoSelector.filterEligible(baseRecords, request: request).map(\.id))
        XCTAssertEqual(tripEligible, Set(["landscape", "food"]))

        var dated = TestFixtures.wants(count: 15)
        dated.dateStart = TestCalendar.date(2026, 1, 6, hour: 0)
        dated.dateEnd = TestCalendar.date(2026, 1, 9, hour: 0)
        let dateEligible = Set(PhotoSelector.filterEligible(baseRecords, request: dated).map(\.id))
        XCTAssertEqual(dateEligible, Set(["people", "food", "dog"]))
    }

    func testNearDuplicateFeatureVectorsAreSuppressed() {
        let records = ["dupA", "dupB", "dupC", "dupD"].map {
            TestFixtures.record(id: $0, labels: ["landscape", "mountain"])
        }
        let vectors: [String: [Float]] = [
            "dupA": [1, 0, 0, 0],
            "dupB": [1.001, 0, 0, 0],
            "dupC": [0, 5, 0, 0],
            "dupD": [0, 0, 6, 0]
        ]
        let picked = PhotoSelector.select(records: records, request: TestFixtures.wants(count: 4), featureVectors: vectors)
        XCTAssertEqual(picked.count, 3)
        let ids = Set(picked.map(\.id))
        XCTAssertEqual(ids, Set(["dupA", "dupC", "dupD"]))
        XCTAssertTrue(!(ids.contains("dupA") && ids.contains("dupB")))
    }

    func testYearRecapSpreadsAcrossMonthsWithSeasonCaptions() {
        let records = [
            TestFixtures.record(id: "feb", labels: ["mountain"], date: TestCalendar.date(2026, 2, 10)),
            TestFixtures.record(id: "sep", labels: ["mountain"], date: TestCalendar.date(2026, 9, 10)),
            TestFixtures.record(id: "jan", labels: ["mountain"], date: TestCalendar.date(2026, 1, 10)),
            TestFixtures.record(id: "may", labels: ["mountain"], date: TestCalendar.date(2026, 5, 10)),
            TestFixtures.record(id: "old", labels: ["mountain"], date: TestCalendar.date(2025, 12, 10))
        ]
        var request = TestFixtures.wants(template: TemplateLibrary.yearRecap, count: 3, calendar: TestCalendar.utc())
        request.year = 2026
        request.dateStart = TestCalendar.date(2026, 1, 1, hour: 0)
        request.dateEnd = TestCalendar.date(2027, 1, 1, hour: 0)
        let picked = PhotoSelector.select(records: records, request: request)
        XCTAssertEqual(picked.map(\.id), ["jan", "may", "sep"])
        XCTAssertEqual(picked.map { $0.suggestedCaption ?? "" }, ["WINTER", "SPRING", "AUTUMN"])
        for photo in picked {
            XCTAssertTrue(photo.reason.contains("from 2026"), photo.reason)
        }
    }
}
