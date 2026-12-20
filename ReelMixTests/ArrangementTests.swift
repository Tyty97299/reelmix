import XCTest
import Foundation
@testable import ReelMix

final class ArrangementTests: XCTestCase {
    private func selected(id: String,
                          score: Double,
                          subject: SubjectKind,
                          sharpness: Double = 0.8,
                          mood: MoodTag = .unknown,
                          time: TimeOfDay = .midday,
                          fingerprint: String? = nil,
                          orientation: String = "portrait",
                          date: Date? = nil) -> SelectedPhoto {
        var tags = PhotoTags()
        tags.subject = subject
        tags.subjects = [subject]
        tags.tagVersion = PhotoTagger.version
        tags.sharpness = sharpness
        tags.quality = sharpness >= 0.50 ? [.sharp] : (sharpness >= 0.28 ? [.soft] : [.blurry])
        tags.mood = mood
        tags.timeOfDay = time
        tags.fingerprint = fingerprint
        tags.orientation = orientation
        var record = TestFixtures.record(id: id, hasFace: subject == .person || subject == .group, hasPerson: subject == .person || subject == .group, date: date)
        record.tags = tags
        return SelectedPhoto(record: record, reason: "test", score: score, suggestedCaption: nil)
    }

    private func records(_ photos: [SelectedPhoto]) -> [String: AssetRecord] {
        var map: [String: AssetRecord] = [:]
        for photo in photos { map[photo.id] = photo.record }
        return map
    }

    func testOpenerIsTheInstantReadShot() {
        let blurryHigh = selected(id: "blurryHigh", score: 0.92, subject: .landscape, sharpness: 0.1)
        let sharpGood = selected(id: "sharpGood", score: 0.86, subject: .beach, sharpness: 0.9)
        let other = selected(id: "other", score: 0.7, subject: .food)
        let photos = [blurryHigh, sharpGood, other]
        let result = Arranger.arrange(photos: photos, records: records(photos), vectors: [:], template: TemplateLibrary.goldenHour)
        XCTAssertEqual(result.photos.first?.id, "sharpGood", "a sharp, known subject opens the reel")
        XCTAssertEqual(result.openingID, "sharpGood")
        XCTAssertEqual(result.bestID, "blurryHigh", "the best score is still held longest")
        XCTAssertEqual(result.photos.count, 3)
        XCTAssertEqual(Set(result.photos.map(\.id)), Set(["blurryHigh", "sharpGood", "other"]))
    }

    func testNearDuplicatePhotosAreNeverAdjacent() {
        let a = selected(id: "a", score: 0.90, subject: .beach)
        let aCopy = selected(id: "aCopy", score: 0.89, subject: .city)
        let b = selected(id: "b", score: 0.60, subject: .food)
        let c = selected(id: "c", score: 0.55, subject: .landscape)
        let photos = [a, aCopy, b, c]
        let vectors: [String: [Float]] = [
            "a": [1, 0, 0, 0],
            "aCopy": [1.01, 0, 0, 0],
            "b": [0, 1, 0, 0],
            "c": [0, 0, 1, 0]
        ]
        let result = Arranger.arrange(photos: photos, records: records(photos), vectors: vectors, template: TemplateLibrary.goldenHour)
        XCTAssertEqual(result.photos.count, 4)
        for index in 1..<result.photos.count {
            let distance = PhotoSelector.featureDistance(vectors[result.photos[index - 1].id]!, vectors[result.photos[index].id]!)!
            XCTAssertGreaterThanOrEqual(distance, PhotoSelector.nearDuplicateThreshold, "near-identical neighbours at \(index)")
        }
    }

    func testSameFingerprintPhotosAreNeverAdjacent() {
        let a = selected(id: "a", score: 0.9, subject: .beach, fingerprint: "00000000000000ff")
        let aCopy = selected(id: "aCopy", score: 0.85, subject: .food, fingerprint: "00000000000000ff")
        let b = selected(id: "b", score: 0.5, subject: .city)
        let c = selected(id: "c", score: 0.45, subject: .landscape)
        let photos = [a, aCopy, b, c]
        let result = Arranger.arrange(photos: photos, records: records(photos), vectors: [:], template: TemplateLibrary.cityBeat)
        for index in 1..<result.photos.count {
            let left = result.photos[index - 1].record.tags?.fingerprint
            let right = result.photos[index].record.tags?.fingerprint
            XCTAssertFalse(left != nil && left == right, "duplicate fingerprint neighbours at \(index)")
        }
    }

    func testNeighboursVarySubjectWhenPossible() {
        let beach1 = selected(id: "beach1", score: 0.90, subject: .beach)
        let beach2 = selected(id: "beach2", score: 0.85, subject: .beach)
        let food = selected(id: "food", score: 0.60, subject: .food)
        let city = selected(id: "city", score: 0.55, subject: .city)
        let photos = [beach1, beach2, food, city]
        let result = Arranger.arrange(photos: photos, records: records(photos), vectors: [:], template: TemplateLibrary.goldenHour)
        for index in 1..<result.photos.count {
            let left = result.photos[index - 1].record.tags?.subject
            let right = result.photos[index].record.tags?.subject
            XCTAssertNotEqual(left, right, "same subject neighbours at \(index)")
        }
    }

    func testBestShotIsHeldLongestAndTotalIsKept() {
        var a = selected(id: "a", score: 0.40, subject: .beach)
        var b = selected(id: "b", score: 0.95, subject: .food)
        var c = selected(id: "c", score: 0.50, subject: .city)
        var d = selected(id: "d", score: 0.45, subject: .landscape)
        a.score = 0.40; b.score = 0.95; c.score = 0.50; d.score = 0.45
        let photos = [a, b, c, d]
        let template = TemplateLibrary.goldenHour
        let base = template.slotDurations(count: photos.count)
        let result = Arranger.arrange(photos: photos, records: records(photos), vectors: [:], template: template)
        XCTAssertEqual(result.durations.count, 4)
        let bestIndex = result.photos.firstIndex { $0.id == "b" }!
        for (index, duration) in result.durations.enumerated() where index != bestIndex {
            XCTAssertGreaterThan(result.durations[bestIndex], duration, "best shot must be the longest")
        }
        XCTAssertEqual(result.durations.reduce(0, +), base.reduce(0, +), accuracy: 0.002, "total slot time stays the same")
        for duration in result.durations { XCTAssertGreaterThanOrEqual(duration, 0.22) }
    }

    func testWarmGoldenShotClosesTheStory() {
        let moody = selected(id: "moody", score: 0.95, subject: .city, mood: .moody, time: .night)
        let warm = selected(id: "warm", score: 0.88, subject: .landscape, mood: .warm, time: .sunset)
        let opener = selected(id: "opener", score: 0.80, subject: .beach, mood: .calm)
        let mid = selected(id: "mid", score: 0.60, subject: .food)
        let photos = [moody, warm, opener, mid]
        let result = Arranger.arrange(photos: photos, records: records(photos), vectors: [:], template: TemplateLibrary.goldenHour)
        XCTAssertEqual(result.photos.last?.id, "warm", "a warm sunset shot is the lead-in to the ending")
        XCTAssertEqual(result.closingID, "warm")
    }

    func testChronologicalTemplateKeepsTheStoryOrder() {
        let first = selected(id: "jan", score: 0.30, subject: .beach, date: TestCalendar.date(2026, 1, 10))
        let second = selected(id: "jun", score: 0.95, subject: .food, date: TestCalendar.date(2026, 6, 10))
        let third = selected(id: "oct", score: 0.50, subject: .landscape, date: TestCalendar.date(2026, 10, 10))
        let photos = [third, first, second]
        let result = Arranger.arrange(photos: photos, records: records(photos), vectors: [:], template: TemplateLibrary.yearRecap)
        XCTAssertEqual(result.photos.map(\.id), ["jan", "jun", "oct"])
        let bestIndex = result.photos.firstIndex { $0.id == "jun" }!
        for (index, duration) in result.durations.enumerated() where index != bestIndex {
            XCTAssertGreaterThan(result.durations[bestIndex], duration)
        }
    }

    func testArrangementIsDeterministic() {
        let photos = [
            selected(id: "a", score: 0.6, subject: .beach),
            selected(id: "b", score: 0.6, subject: .city),
            selected(id: "c", score: 0.6, subject: .food),
            selected(id: "d", score: 0.6, subject: .landscape)
        ]
        let template = TemplateLibrary.wanderlust
        let first = Arranger.arrange(photos: photos, records: records(photos), vectors: [:], template: template)
        let second = Arranger.arrange(photos: photos, records: records(photos), vectors: [:], template: template)
        XCTAssertEqual(first.photos.map(\.id), second.photos.map(\.id))
        XCTAssertEqual(first.durations, second.durations)
    }

    func testUntaggedPhotosStillArrangeAndKeepDurations() {
        let photos = [
            SelectedPhoto(record: TestFixtures.record(id: "one", labels: ["beach"]), reason: "test", score: 0.4, suggestedCaption: nil),
            SelectedPhoto(record: TestFixtures.record(id: "two", labels: ["food"]), reason: "test", score: 0.8, suggestedCaption: nil),
            SelectedPhoto(record: TestFixtures.record(id: "three", labels: ["city"]), reason: "test", score: 0.6, suggestedCaption: nil)
        ]
        let result = Arranger.arrange(photos: photos, records: records(photos), vectors: [:], template: TemplateLibrary.goldenHour)
        XCTAssertEqual(Set(result.photos.map(\.id)), Set(["one", "two", "three"]))
        XCTAssertEqual(result.durations.count, 3)
        XCTAssertEqual(result.bestID, "two")
    }
}
