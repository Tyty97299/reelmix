import XCTest
import Foundation
@testable import MediaPics

final class TimeEstimateTests: XCTestCase {
    private func freshDefaults() -> UserDefaults {
        let suite = "mediapics.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    func testSpeedIsMeasuredFromRealTaggingSamples() {
        let estimator = TaggingSpeedEstimator(defaults: freshDefaults())
        let start = Date(timeIntervalSince1970: 1_000)
        XCTAssertNil(estimator.photosPerSecond)
        XCTAssertNil(estimator.etaSeconds(remaining: 100))
        estimator.record(tagged: 100, at: start)
        estimator.record(tagged: 110, at: start.addingTimeInterval(10))
        // 10 photos in 10 seconds: 1 photo per second.
        XCTAssertEqual(estimator.measuredSecondsPerPhoto ?? 0, 1.0, accuracy: 0.0001)
        XCTAssertEqual(estimator.photosPerSecond ?? 0, 1.0, accuracy: 0.0001)
        XCTAssertEqual(estimator.etaSeconds(remaining: 50) ?? 0, 50.0, accuracy: 0.0001)
    }

    func testSamplesThatDoNotAdvanceAreIgnored() {
        let estimator = TaggingSpeedEstimator(defaults: freshDefaults())
        let start = Date(timeIntervalSince1970: 2_000)
        estimator.record(tagged: 10, at: start)
        estimator.record(tagged: 10, at: start.addingTimeInterval(30))
        XCTAssertNil(estimator.measuredSecondsPerPhoto, "no photos tagged means no measured speed")
        XCTAssertNil(estimator.etaSeconds(remaining: 40))
        estimator.record(tagged: 20, at: start.addingTimeInterval(40))
        XCTAssertEqual(estimator.measuredSecondsPerPhoto ?? 0, 4.0, accuracy: 0.0001)
        XCTAssertEqual(estimator.etaSeconds(remaining: 10) ?? 0, 40.0, accuracy: 0.0001)
    }

    func testEstimateSmoothsChangesInSpeed() {
        let estimator = TaggingSpeedEstimator(defaults: freshDefaults())
        let start = Date(timeIntervalSince1970: 3_000)
        estimator.record(tagged: 0, at: start)
        estimator.record(tagged: 10, at: start.addingTimeInterval(10))   // 1.0 s per photo
        estimator.record(tagged: 30, at: start.addingTimeInterval(30))   // 1.0 s per photo
        XCTAssertEqual(estimator.measuredSecondsPerPhoto ?? 0, 1.0, accuracy: 0.0001)
        // A slower stretch: 20 photos in 60 s = 3.0 s per photo. EMA: 1.0 * 0.65 + 3.0 * 0.35 = 1.7.
        estimator.record(tagged: 50, at: start.addingTimeInterval(90))
        XCTAssertEqual(estimator.measuredSecondsPerPhoto ?? 0, 1.7, accuracy: 0.0001)
        XCTAssertEqual(estimator.etaSeconds(remaining: 100) ?? 0, 170.0, accuracy: 0.0001)
    }

    func testMeasuredSpeedIsRememberedForTheNextLaunch() {
        let defaults = freshDefaults()
        let estimator = TaggingSpeedEstimator(defaults: defaults)
        let start = Date(timeIntervalSince1970: 4_000)
        estimator.record(tagged: 0, at: start)
        estimator.record(tagged: 25, at: start.addingTimeInterval(50))   // 2.0 s per photo
        let next = TaggingSpeedEstimator(defaults: defaults)
        XCTAssertEqual(next.measuredSecondsPerPhoto ?? 0, 2.0, accuracy: 0.0001)
        XCTAssertEqual(next.etaSeconds(remaining: 30) ?? 0, 60.0, accuracy: 0.0001)
        next.reset()
        XCTAssertNil(next.photosPerSecond)
    }

    func testEtaTextIsPlainWords() {
        XCTAssertEqual(IndexGate.etaText(0), "Almost done")
        XCTAssertEqual(IndexGate.etaText(1.0), "Almost done")
        XCTAssertEqual(IndexGate.etaText(40), "About 40 s left")
        XCTAssertEqual(IndexGate.etaText(59.4), "About 59 s left")
        XCTAssertEqual(IndexGate.etaText(60), "About 1 min left")
        XCTAssertEqual(IndexGate.etaText(90), "About 2 min left")
        XCTAssertEqual(IndexGate.etaText(1148), "About 20 min left")
        XCTAssertEqual(IndexGate.etaText(7200), "About 2 h left")
        XCTAssertEqual(IndexGate.etaText(5400), "About 1 h 30 min left")
    }

    func testProgressEtaLineUsesMeasuredSpeedOnly() {
        let measuring = TaggingProgress(total: 3500, tagged: 20, isScanning: true, photosPerSecond: nil, etaSeconds: nil)
        XCTAssertEqual(measuring.etaLine, "Measuring tagging speed")
        let paused = TaggingProgress(total: 3500, tagged: 20, isScanning: false, photosPerSecond: nil, etaSeconds: nil)
        XCTAssertNil(paused.etaLine, "no measured speed means no invented time left")
        let measured = TaggingProgress(total: 3500, tagged: 204, isScanning: true, photosPerSecond: 2.0, etaSeconds: 1648)
        XCTAssertEqual(measured.progressLine, "204 of 3,500 photos tagged")
        XCTAssertEqual(measured.etaLine, "About 28 min left")
    }
}
