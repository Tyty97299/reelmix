import XCTest
import Foundation
@testable import ReelMix

final class PromptInterpreterTests: XCTestCase {
    private let calendar = TestCalendar.utc()
    private let now = TestCalendar.date(2026, 6, 15)

    func testYearRecapParsesYearTemplateAndDateWindow() {
        let intent = PromptInterpreter.parse("2026 recap", now: now, calendar: calendar)
        XCTAssertEqual(intent.templateID, "year-recap")
        XCTAssertEqual(intent.year, 2026)
        XCTAssertEqual(intent.count, nil)
        XCTAssertEqual(intent.dateStart, TestCalendar.date(2026, 1, 1, hour: 0))
        XCTAssertEqual(intent.dateEnd, TestCalendar.date(2027, 1, 1, hour: 0))
        XCTAssertEqual(intent.engine, .rules)
        let line = intent.understoodLine(calendar: calendar)
        XCTAssertTrue(line.hasPrefix("2026 recap:"), line)
        XCTAssertTrue(line.contains("12 photos"), line)
    }

    func testPhotoCountIsParsedAndClamped() {
        XCTAssertEqual(PromptInterpreter.parse("12 photos of my dog", now: now, calendar: calendar).count, 12)
        XCTAssertEqual(PromptInterpreter.parse("99 photos", now: now, calendar: calendar).count, 15)
        XCTAssertEqual(PromptInterpreter.parse("2 photos", now: now, calendar: calendar).count, 3)
        XCTAssertNil(PromptInterpreter.parse("a fun reel", now: now, calendar: calendar).count)
    }

    func testNoPeopleSetsHardExclusion() {
        let intent = PromptInterpreter.parse("no people", now: now, calendar: calendar)
        XCTAssertTrue(intent.filters.excludePeople)
        XCTAssertTrue(intent.filters.excludeFaces)
        XCTAssertFalse(intent.filters.onlyPeople)
        XCTAssertEqual(intent.templateID, "golden-hour")
    }

    func testOnlyLandscapesIsHardRuleAndExcludesPeople() {
        let intent = PromptInterpreter.parse("only landscapes", now: now, calendar: calendar)
        XCTAssertTrue(intent.filters.requireGroups.contains("landscape"))
        XCTAssertTrue(intent.filters.excludePeople)
        XCTAssertTrue(intent.filters.excludeFaces)
        XCTAssertEqual(intent.templateID, "golden-hour")
    }

    func testSubjectFiltersChooseMatchingTemplates() {
        let food = PromptInterpreter.parse("only food", now: now, calendar: calendar)
        XCTAssertTrue(food.filters.requireGroups.contains("food"))
        XCTAssertEqual(food.templateID, "foodie")

        let pets = PromptInterpreter.parse("only pets", now: now, calendar: calendar)
        XCTAssertTrue(pets.filters.requireGroups.contains("pets"))
        XCTAssertEqual(pets.templateID, "pawfect")

        let dog = PromptInterpreter.parse("8 photos of my dog", now: now, calendar: calendar)
        XCTAssertEqual(dog.templateID, "pawfect")
        XCTAssertEqual(dog.count, 8)

        let people = PromptInterpreter.parse("only people", now: now, calendar: calendar)
        XCTAssertTrue(people.filters.onlyPeople)
        XCTAssertEqual(people.templateID, "main-character")
    }

    func testTripMentionMatchesOfflineGazetteer() {
        let intent = PromptInterpreter.parse("from my Martinique trip", now: now, calendar: calendar)
        let query = (intent.tripQuery ?? "").lowercased()
        XCTAssertFalse(query.isEmpty)
        XCTAssertTrue(query.contains("martinique"), "trip query was \(intent.tripQuery ?? "nil")")
        XCTAssertEqual(intent.templateID, "wanderlust")
    }

    func testExplicitTemplateNameWins() {
        let intent = PromptInterpreter.parse("make it a clean canvas reel", now: now, calendar: calendar)
        XCTAssertEqual(intent.templateID, "clean-canvas")
    }

    func testNormalizeStripsPunctuationAndCase() {
        XCTAssertEqual(PromptInterpreter.normalize("  Only   LANDSCAPES!! "), "only landscapes")
    }
}
