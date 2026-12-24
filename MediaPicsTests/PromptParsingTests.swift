import XCTest
import Foundation
@testable import MediaPics

final class PromptParsingTests: XCTestCase {
    private let calendar = TestCalendar.utc()
    private let now = TestCalendar.date(2026, 12, 21)

    private func parse(_ text: String) -> AlbumPromptParse {
        AlbumPromptParser.parse(text, now: now, calendar: calendar)
    }

    func testExamplePromptReadsRangeYearAndOrientation() {
        let result = parse("make an album of 30-50 pictures of my 2026 year")
        XCTAssertEqual(result.quantity, AlbumQuantity(lower: 30, upper: 50))
        XCTAssertEqual(result.year, 2026)
        XCTAssertEqual(result.dateStart, TestCalendar.date(2026, 1, 1, hour: 0))
        XCTAssertEqual(result.dateEnd, TestCalendar.date(2027, 1, 1, hour: 0))
        XCTAssertNil(result.place)
        XCTAssertNil(result.mood)
        XCTAssertTrue(result.subjectGroups.isEmpty)
        XCTAssertTrue(result.chronological)
        let line = AlbumBuilder.understoodLine(parse: result, quantity: result.quantity ?? .defaultValue, orientation: result.orientation ?? .any)
        XCTAssertEqual(line, "30-50 photos · 2026 · Any orientation")
        XCTAssertEqual(AlbumSelector.albumName(for: result, orientation: .any, now: now, calendar: calendar), "2026 in Photos")
    }

    func testCountRangeAndSingleCountAreRead() {
        XCTAssertEqual(parse("30 photos").quantity, AlbumQuantity(lower: 30, upper: 30))
        XCTAssertEqual(parse("40 pictures of my dog").quantity, AlbumQuantity(lower: 40, upper: 40))
        XCTAssertEqual(parse("50 beach photos").quantity, AlbumQuantity(lower: 50, upper: 50))
        XCTAssertEqual(parse("30-50 pictures").quantity, AlbumQuantity(lower: 30, upper: 50))
        XCTAssertEqual(parse("30 to 50 photos").quantity, AlbumQuantity(lower: 30, upper: 50))
        XCTAssertEqual(parse("between 30 and 50 photos").quantity, AlbumQuantity(lower: 30, upper: 50))
        XCTAssertEqual(parse("an album of 40").quantity, AlbumQuantity(lower: 40, upper: 40))
        XCTAssertNil(parse("beach photos").quantity)
        XCTAssertEqual(parse("999 photos").quantity, AlbumQuantity(lower: 500, upper: 500))
        XCTAssertEqual(parse("0 photos").quantity, AlbumQuantity(lower: 1, upper: 1))
    }

    func testOrientationWords() {
        XCTAssertEqual(parse("30 portrait photos").orientation, .portrait)
        XCTAssertEqual(parse("30 photos in landscape orientation").orientation, .landscape)
        XCTAssertEqual(parse("30 landscape format photos").orientation, .landscape)
        XCTAssertEqual(parse("30 square photos").orientation, .square)
        XCTAssertEqual(parse("30 photos, any orientation").orientation, .any)
        XCTAssertNil(parse("30 photos of my year").orientation)
        // "landscape photos" without orientation words is a subject, not an orientation.
        let landscapeSubject = parse("30 landscape photos")
        XCTAssertNil(landscapeSubject.orientation)
        XCTAssertTrue(landscapeSubject.subjectGroups.contains("landscape"))
        // "in landscape" is an orientation, not a landscape scene subject.
        let landscapeOrientation = parse("40 photos in landscape")
        XCTAssertEqual(landscapeOrientation.orientation, .landscape)
        XCTAssertFalse(landscapeOrientation.subjectGroups.contains("landscape"))
        XCTAssertNil(landscapeOrientation.place)
        let beachLandscape = parse("40 beach photos in landscape")
        XCTAssertEqual(beachLandscape.orientation, .landscape)
        XCTAssertTrue(beachLandscape.subjectGroups.contains("beach"))
        XCTAssertFalse(beachLandscape.subjectGroups.contains("landscape"))
        XCTAssertNil(beachLandscape.place)
    }

    func testSeasonsMonthsRelativeDatesAndYears() {
        let summer = parse("40 beach photos from summer 2025 in portrait")
        XCTAssertEqual(summer.season, "summer")
        XCTAssertEqual(summer.year, 2025)
        XCTAssertEqual(summer.dateStart, TestCalendar.date(2025, 6, 1, hour: 0))
        XCTAssertEqual(summer.dateEnd, TestCalendar.date(2025, 9, 1, hour: 0))
        XCTAssertTrue(summer.dateWords.contains("summer 2025"))
        XCTAssertEqual(summer.orientation, .portrait)
        XCTAssertTrue(summer.subjectGroups.contains("beach"))
        XCTAssertEqual(AlbumSelector.albumName(for: summer, orientation: .portrait, now: now, calendar: calendar), "Summer 2025")

        let july = parse("30 photos from July 2026")
        XCTAssertEqual(july.month, 7)
        XCTAssertEqual(july.dateStart, TestCalendar.date(2026, 7, 1, hour: 0))
        XCTAssertEqual(july.dateEnd, TestCalendar.date(2026, 8, 1, hour: 0))
        XCTAssertEqual(AlbumSelector.albumName(for: july, orientation: .any, now: now, calendar: calendar), "July 2026")

        XCTAssertEqual(parse("40 photos from last year").year, 2025)
        XCTAssertEqual(parse("40 photos from this year").year, 2026)
        let lastMonth = parse("40 photos from last month")
        XCTAssertEqual(lastMonth.dateStart, TestCalendar.date(2026, 11, 1, hour: 0))
        XCTAssertEqual(lastMonth.dateEnd, TestCalendar.date(2026, 12, 1, hour: 0))
        XCTAssertTrue(lastMonth.dateWords.contains("last month"))
    }

    func testPlacesPeopleSubjectsAndMood() {
        let trip = parse("the best 50 pictures of my trip to Martinique")
        XCTAssertEqual(trip.quantity, AlbumQuantity(lower: 50, upper: 50))
        XCTAssertEqual(trip.place, "Martinique")
        XCTAssertEqual(AlbumSelector.albumName(for: trip, orientation: .any, now: now, calendar: calendar), "Martinique Days")

        let dog = parse("30 photos of my dog, no people")
        XCTAssertTrue(dog.noPeople)
        XCTAssertFalse(dog.onlyPeople)
        XCTAssertFalse(dog.onlyGroup)
        XCTAssertTrue(dog.subjectGroups.contains("dogs"))
        XCTAssertEqual(AlbumSelector.albumName(for: dog, orientation: .any, now: now, calendar: calendar), "Pet Days")

        let people = parse("40 photos of only people")
        XCTAssertTrue(people.onlyPeople)
        XCTAssertFalse(people.noPeople)

        let selfie = parse("30 selfies only")
        XCTAssertTrue(selfie.onlySelfie)

        let group = parse("30 group photos with friends")
        XCTAssertTrue(group.onlyGroup)

        let food = parse("50 food photos, no animals")
        XCTAssertTrue(food.subjectGroups.contains("food"))
        XCTAssertTrue(food.excludedGroups.contains("animals"))

        let night = parse("40 night photos")
        XCTAssertTrue(night.subjectGroups.contains("night"))

        let cozy = parse("30 cozy photos of my cat")
        XCTAssertEqual(cozy.mood, .calm)
        XCTAssertEqual(cozy.moodWord, "calm")
        XCTAssertEqual(AlbumSelector.albumName(for: cozy, orientation: .any, now: now, calendar: calendar), "Calm Moments")

        let warm = parse("40 warm golden beach photos")
        XCTAssertEqual(warm.mood, .warm)
        XCTAssertTrue(warm.subjectGroups.contains("beach"))
    }

    func testExplicitAlbumNameAndSummary() {
        let named = parse("make an album called Beach Days with 30 photos")
        XCTAssertEqual(named.explicitName, "Beach Days")
        XCTAssertEqual(named.quantity, AlbumQuantity(lower: 30, upper: 30))
        XCTAssertEqual(AlbumSelector.albumName(for: named, orientation: .any, now: now, calendar: calendar), "Beach Days")

        let summary = parse("30-50 portrait beach photos of my 2026 year, no people")
        let line = AlbumBuilder.understoodLine(parse: summary, quantity: AlbumQuantity(lower: 30, upper: 50), orientation: .portrait)
        XCTAssertTrue(line.contains("30-50 photos"))
        XCTAssertTrue(line.contains("2026"))
        XCTAssertTrue(line.contains("beach"))
        XCTAssertTrue(line.contains("no people"))
        XCTAssertTrue(line.contains("Portrait orientation"))
    }

    func testMonthsSeasonsAndRelativeDatesNeverBecomePlaces() {
        XCTAssertNil(parse("30 photos from July 2026").place)
        XCTAssertNil(parse("40 beach photos from summer 2025").place)
        XCTAssertNil(parse("40 photos from last month").place)
        XCTAssertNil(parse("30 photos from 2026").place)
        XCTAssertNil(parse("30 photos from this week").place)
        XCTAssertEqual(parse("50 photos of my trip to Paris").place, "Paris")
        XCTAssertEqual(parse("30 photos from Paris").place, "Paris")
    }

    func testSelfieWordsMeanSelfiesUnlessNoPeopleIsSaid() {
        let plain = parse("30 selfies")
        XCTAssertTrue(plain.onlySelfie)
        XCTAssertFalse(plain.onlyPeople)
        let only = parse("30 selfies only")
        XCTAssertTrue(only.onlySelfie)
        let notSelfie = parse("30 selfies, no people")
        XCTAssertFalse(notSelfie.onlySelfie)
        XCTAssertTrue(notSelfie.noPeople)
        let people = parse("30 photos of only people")
        XCTAssertTrue(people.onlyPeople)
        XCTAssertFalse(people.onlySelfie)
    }

    func testEmptyAndNoiseTextStaySafe() {
        let empty = parse("")
        XCTAssertNil(empty.quantity)
        XCTAssertNil(empty.year)
        XCTAssertNil(empty.place)
        XCTAssertTrue(empty.subjectGroups.isEmpty)
        XCTAssertEqual(AlbumSelector.albumName(for: empty, orientation: .square, now: now, calendar: calendar), "Square Photos")
        XCTAssertEqual(AlbumSelector.albumName(for: empty, orientation: .any, now: now, calendar: calendar), "Best of My Photos")
    }
}
