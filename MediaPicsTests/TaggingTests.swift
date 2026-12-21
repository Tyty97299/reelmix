import XCTest
import CoreGraphics
import Foundation
@testable import MediaPics

final class TaggingTests: XCTestCase {
    private let calendar = TestCalendar.utc()

    private func tags(labels: [String] = [],
                      hasFace: Bool = false,
                      hasPerson: Bool = false,
                      hasAnimal: Bool = false,
                      faceCount: Int = 0,
                      isDocument: Bool = false,
                      isScreenshot: Bool = false,
                      isVideo: Bool = false,
                      isScreenRecording: Bool = false,
                      width: Int = 3024,
                      height: Int = 4032,
                      date: Date? = nil,
                      sharpness: Double? = nil,
                      exposure: Double? = nil,
                      fingerprint: String? = nil,
                      dominant: RGBAColor? = nil,
                      largestFaceArea: Double? = nil,
                      placeName: String? = nil,
                      country: String? = nil) -> PhotoTags {
        var evidence = TagEvidence()
        evidence.labels = labels
        evidence.hasFace = hasFace
        evidence.hasPerson = hasPerson
        evidence.hasAnimal = hasAnimal
        evidence.faceCount = faceCount
        evidence.isDocument = isDocument
        evidence.isScreenshot = isScreenshot
        evidence.isVideo = isVideo
        evidence.isScreenRecording = isScreenRecording
        evidence.pixelWidth = width
        evidence.pixelHeight = height
        evidence.creationDate = date
        evidence.sharpness = sharpness
        evidence.exposure = exposure
        evidence.fingerprint = fingerprint
        evidence.dominantColor = dominant
        evidence.averageColor = dominant
        evidence.largestFaceArea = largestFaceArea
        evidence.placeName = placeName
        evidence.country = country
        return PhotoTagger.tags(from: evidence, calendar: calendar)
    }

    func testBeachSunsetIsTaggedFromRealEvidence() {
        let result = tags(labels: ["beach", "ocean", "sunset", "sky"],
                          date: TestCalendar.date(2026, 7, 14, hour: 18),
                          sharpness: 0.8,
                          exposure: 0.5,
                          fingerprint: "aabbccdd00112233",
                          dominant: RGBAColor(r: 0.9, g: 0.5, b: 0.2),
                          placeName: "Le Diamant",
                          country: "Martinique")
        XCTAssertEqual(result.subject, .beach)
        XCTAssertTrue(result.subjects.contains(.beach))
        XCTAssertTrue(result.subjects.contains(.landscape))
        XCTAssertEqual(result.timeOfDay, .sunset, "a sunset label wins over the clock")
        XCTAssertEqual(result.season, .summer)
        XCTAssertEqual(result.weather, .unknown, "no weather label, so it stays unknown")
        XCTAssertEqual(result.mood, .warm)
        XCTAssertEqual(result.quality, [.sharp])
        XCTAssertEqual(result.sharpnessWord, "sharp")
        XCTAssertEqual(result.peopleCount, 0)
        XCTAssertTrue(result.colors.contains("orange"))
        XCTAssertTrue(result.colors.contains("warm"))
        XCTAssertEqual(result.fingerprint, "aabbccdd00112233")
        XCTAssertEqual(result.orientation, "portrait")
        XCTAssertEqual(result.placeName, "Le Diamant")
        XCTAssertEqual(result.tagVersion, PhotoTagger.version)
        XCTAssertTrue(result.isTagged)
        XCTAssertTrue(result.oneLine.contains("beach"))
        XCTAssertTrue(result.oneLine.contains("sharp"))
    }

    func testUnsureTagsStayUnknown() {
        let result = tags(date: TestCalendar.date(2026, 2, 3, hour: 13))
        XCTAssertEqual(result.subject, .unknown)
        XCTAssertTrue(result.subjects.isEmpty)
        XCTAssertEqual(result.weather, .unknown)
        XCTAssertEqual(result.mood, .unknown)
        XCTAssertEqual(result.colors, [])
        XCTAssertEqual(result.quality, [])
        XCTAssertNil(result.sharpness)
        XCTAssertEqual(result.timeOfDay, .midday)
        XCTAssertEqual(result.season, .winter)
        XCTAssertFalse(result.isTagged)
    }

    func testGroupPhotoCountsPeopleAndSelfieNeedsABigSingleFace() {
        let group = tags(labels: ["friends"], hasFace: true, hasPerson: true, faceCount: 4, date: TestCalendar.date(2026, 4, 12, hour: 20))
        XCTAssertEqual(group.subject, .group)
        XCTAssertEqual(group.peopleCount, 4)
        XCTAssertTrue(group.subjects.contains(.person))
        XCTAssertEqual(group.timeOfDay, .dusk)
        XCTAssertEqual(group.season, .spring)

        let selfie = tags(labels: ["smile"], hasFace: true, hasPerson: true, faceCount: 1, largestFaceArea: 0.21)
        XCTAssertEqual(selfie.subject, .selfie)
        XCTAssertEqual(selfie.peopleCount, 1)

        let farFace = tags(labels: ["landscape"], hasFace: true, hasPerson: true, faceCount: 1, largestFaceArea: 0.02)
        XCTAssertEqual(farFace.subject, .landscape, "a tiny face in a landscape does not make it a selfie")
        XCTAssertEqual(farFace.peopleCount, 1)

        let personNoFace = tags(labels: ["smile"], hasPerson: true, faceCount: 0)
        XCTAssertEqual(personNoFace.subject, .person)
        XCTAssertNil(personNoFace.peopleCount, "a person without a face keeps the count unknown")
    }

    func testScreenshotsRecordingsDocumentsAndVideos() {
        XCTAssertEqual(tags(labels: ["text"], isScreenshot: true).subject, .screenshot)
        let recording = tags(labels: ["text"], isVideo: true, isScreenRecording: true)
        XCTAssertEqual(recording.subject, .screenRecording)
        XCTAssertTrue(recording.subjects.contains(.video))
        XCTAssertTrue(recording.isScreenRecording)
        XCTAssertTrue(recording.isVideo)
        let video = tags(labels: ["beach"], isVideo: true)
        XCTAssertEqual(video.subject, .beach, "a beach video keeps its real scene as the subject")
        XCTAssertTrue(video.subjects.contains(.video))
        XCTAssertEqual(tags(labels: ["text"], isDocument: true).subject, .document)
    }

    func testTimeOfDayBucketsFromTheClock() {
        let expectations: [(Int, TimeOfDay)] = [(5, .dawn), (9, .morning), (13, .midday), (18, .goldenHour), (19, .sunset), (21, .dusk), (23, .night), (2, .night)]
        for (hour, expected) in expectations {
            let result = tags(date: TestCalendar.date(2026, 6, 10, hour: hour))
            XCTAssertEqual(result.timeOfDay, expected, "hour \(hour)")
        }
    }

    func testSeasonsFromTheCalendar() {
        let expectations: [(Int, SeasonTag)] = [(1, .winter), (2, .winter), (4, .spring), (5, .spring), (7, .summer), (8, .summer), (10, .autumn), (11, .autumn), (12, .winter)]
        for (month, expected) in expectations {
            let result = tags(date: TestCalendar.date(2026, month, 15, hour: 12))
            XCTAssertEqual(result.season, expected, "month \(month)")
        }
    }

    func testWeatherLookOnlyFromClearLabels() {
        XCTAssertEqual(tags(labels: ["rain", "umbrella"]).weather, .rain)
        XCTAssertEqual(tags(labels: ["snow", "mountain"]).weather, .snow)
        XCTAssertEqual(tags(labels: ["fog", "forest"]).weather, .fog)
        XCTAssertEqual(tags(labels: ["overcast", "clouds"]).weather, .cloudy)
        XCTAssertEqual(tags(labels: ["sunny", "park"]).weather, .sunny)
        XCTAssertEqual(tags(labels: ["indoor", "room"]).weather, .indoor)
        XCTAssertEqual(tags(labels: ["mountain"]).weather, .unknown)
    }

    func testQualityFlagsFromMeasuredPixels() {
        XCTAssertTrue(tags(sharpness: 0.9).quality.contains(.sharp))
        XCTAssertTrue(tags(sharpness: 0.4).quality.contains(.soft))
        XCTAssertTrue(tags(sharpness: 0.1).quality.contains(.blurry))
        XCTAssertTrue(tags(exposure: 0.05).quality.contains(.dark))
        XCTAssertTrue(tags(exposure: 0.95).quality.contains(.bright))
        XCTAssertTrue(tags(width: 640, height: 480).quality.contains(.lowResolution))
        XCTAssertEqual(tags(sharpness: 0.1).sharpnessWord, "blurry")
        XCTAssertEqual(tags(sharpness: 0.4).sharpnessWord, "slightly soft")
    }

    func testColourNamesFromRealRGB() {
        XCTAssertEqual(PhotoTagger.colorName(RGBAColor(r: 0.9, g: 0.1, b: 0.1)), "red")
        XCTAssertEqual(PhotoTagger.colorName(RGBAColor(r: 0.1, g: 0.5, b: 0.9)), "blue")
        XCTAssertEqual(PhotoTagger.colorName(RGBAColor(r: 0.1, g: 0.6, b: 0.2)), "green")
        XCTAssertEqual(PhotoTagger.colorName(RGBAColor(r: 0.95, g: 0.95, b: 0.95)), "white")
        XCTAssertEqual(PhotoTagger.colorName(RGBAColor(r: 0.02, g: 0.02, b: 0.03)), "black")
        XCTAssertEqual(PhotoTagger.colorName(RGBAColor(r: 0.5, g: 0.5, b: 0.52)), "gray")
    }

    func testImageQualityIsSharpHighForEdgesAndZeroForFlat() {
        let size = 64
        let sharp = makeImage(size: size) { context in
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: size, height: size))
            context.setFillColor(gray: 1, alpha: 1)
            for y in stride(from: 0, to: size, by: 8) {
                for x in stride(from: 0, to: size, by: 8) where ((x / 8) + (y / 8)) % 2 == 0 {
                    context.fill(CGRect(x: x, y: y, width: 8, height: 8))
                }
            }
        }
        let flat = makeImage(size: size) { context in
            context.setFillColor(gray: 0.5, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: size, height: size))
        }
        let sharpMetrics = ImageQuality.measure(cgImage: sharp)
        let flatMetrics = ImageQuality.measure(cgImage: flat)
        XCTAssertGreaterThan(sharpMetrics.sharpness, 0.5)
        XCTAssertLessThan(flatMetrics.sharpness, 0.05)
        XCTAssertEqual(flatMetrics.exposure, 0.5, accuracy: 0.05)
        XCTAssertEqual(sharpMetrics.fingerprint.count, 16)
        XCTAssertNotEqual(sharpMetrics.fingerprint, flatMetrics.fingerprint)
        XCTAssertEqual(ImageQuality.hamming("0000000000000000", "0000000000000003"), 2)
        XCTAssertNil(ImageQuality.hamming("not-hex", "0000000000000000"))
    }

    func testPersonClustererGroupsRecurringFaces() {
        let records = [
            makeRecord(id: "a", date: TestCalendar.date(2026, 1, 1)),
            makeRecord(id: "b", date: TestCalendar.date(2026, 1, 2)),
            makeRecord(id: "c", date: TestCalendar.date(2026, 1, 3)),
            makeRecord(id: "d", date: TestCalendar.date(2026, 1, 4))
        ]
        let vectors: [String: [Float]] = [
            "a": [1, 0, 0, 0],
            "b": [1.02, 0.01, 0, 0],
            "c": [0, 1, 0, 0],
            "d": [0.01, 1.01, 0, 0]
        ]
        let groups = PersonClusterer.assign(records: records, faceVectors: vectors)
        XCTAssertEqual(groups["a"], ["Person 1"])
        XCTAssertEqual(groups["b"], ["Person 1"])
        XCTAssertEqual(groups["c"], ["Person 2"])
        XCTAssertEqual(groups["d"], ["Person 2"])
    }

    // MARK: - Helpers

    private func makeRecord(id: String, date: Date) -> AssetRecord {
        TestFixtures.record(id: id, date: date)
    }

    private func makeImage(size: Int, draw: (CGContext) -> Void) -> CGImage {
        let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        draw(context)
        return context.makeImage()!
    }
}
