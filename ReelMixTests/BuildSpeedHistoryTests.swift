import XCTest
import Foundation
@testable import ReelMix

final class BuildSpeedHistoryTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("reelmix-speed-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testNoHistorySaysEstimating() {
        XCTAssertEqual(BuildETA.text(seconds: nil), "Estimating...")
        XCTAssertNil(BuildETA.secondsRemaining(remainingFrames: 100, secondsPerFrame: nil))
        XCTAssertNil(BuildETA.secondsRemaining(remainingFrames: 0, secondsPerFrame: 0.2))
        XCTAssertNil(BuildETA.secondsRemaining(remainingFrames: 10, secondsPerFrame: 0))
    }

    func testETATextUsesPlainLanguage() {
        XCTAssertEqual(BuildETA.text(seconds: 0.4), "Almost done")
        XCTAssertEqual(BuildETA.text(seconds: 45.2), "About 45 s left")
        XCTAssertEqual(BuildETA.text(seconds: 60), "About 1 min left")
        XCTAssertEqual(BuildETA.text(seconds: 61), "About 2 min left")
        let remaining = BuildETA.secondsRemaining(remainingFrames: 30, secondsPerFrame: 0.25)
        XCTAssertEqual(remaining ?? 0, 7.5, accuracy: 0.0001)
    }

    func testMedianHandlesOddAndEvenCounts() {
        XCTAssertNil(BuildSpeedHistory.median([]))
        XCTAssertEqual(BuildSpeedHistory.median([3.0, 1.0, 2.0]) ?? 0, 2.0, accuracy: 0.0001)
        XCTAssertEqual(BuildSpeedHistory.median([4.0, 1.0, 3.0, 2.0]) ?? 0, 2.5, accuracy: 0.0001)
        XCTAssertNil(BuildSpeedHistory.median([.nan, .infinity]))
    }

    func testMeasuredSamplesFeedTheNextETAAndPersist() {
        let url = folder.appendingPathComponent("speed.json")
        let history = BuildSpeedHistory(fileURL: url)
        XCTAssertNil(history.medianSecondsPerFrame)
        XCTAssertNil(history.secondsRemaining(forRemainingFrames: 60))

        history.record(secondsPerFrame: 0.10, frames: 300)
        history.record(secondsPerFrame: 0.40, frames: 300)
        history.record(secondsPerFrame: 0.20, frames: 300)
        XCTAssertEqual(history.medianSecondsPerFrame ?? 0, 0.20, accuracy: 0.0001)

        history.record(secondsPerFrame: 0.30, frames: 300)
        history.record(secondsPerFrame: 0.80, frames: 300)
        history.record(secondsPerFrame: 0.05, frames: 300)
        XCTAssertEqual(history.recentSamples.count, 5)
        XCTAssertEqual(history.samples.count, 6)
        XCTAssertEqual(history.medianSecondsPerFrame ?? 0, 0.30, accuracy: 0.0001)
        XCTAssertEqual(history.secondsRemaining(forRemainingFrames: 30) ?? 0, 9.0, accuracy: 0.0001)

        history.record(secondsPerFrame: 0, frames: 100)
        history.record(secondsPerFrame: -1, frames: 100)
        history.record(secondsPerFrame: 0.2, frames: 0)
        XCTAssertEqual(history.samples.count, 6)

        let reloaded = BuildSpeedHistory(fileURL: url)
        XCTAssertEqual(reloaded.samples.count, 6)
        XCTAssertEqual(reloaded.medianSecondsPerFrame ?? 0, 0.30, accuracy: 0.0001)

        reloaded.clear()
        XCTAssertTrue(reloaded.samples.isEmpty)
        XCTAssertNil(BuildSpeedHistory(fileURL: url).medianSecondsPerFrame)
    }

    func testBuildProgressWeightsAddUpAndPercentIsReal() {
        let total = BuildProgressMath.weights.values.reduce(0, +)
        XCTAssertEqual(total, 1.0, accuracy: 0.0001)
        XCTAssertEqual(BuildProgressMath.start(of: .scanReady), 0.0, accuracy: 0.0001)
        XCTAssertEqual(BuildProgressMath.start(of: .understanding), 0.08, accuracy: 0.0001)
        XCTAssertEqual(BuildProgressMath.start(of: .picking), 0.12, accuracy: 0.0001)
        XCTAssertEqual(BuildProgressMath.start(of: .rendering), 0.20, accuracy: 0.0001)
        XCTAssertEqual(BuildProgressMath.overall(phase: .rendering, phaseFraction: 0.5), 0.6, accuracy: 0.0001)
        XCTAssertEqual(BuildProgressMath.overall(phase: .rendering, phaseFraction: 5), 1.0, accuracy: 0.0001)
        XCTAssertEqual(BuildProgressMath.percent(phase: .rendering, phaseFraction: 1), 100)
        XCTAssertEqual(BuildProgressMath.percent(phase: .scanReady, phaseFraction: 1), 8)
        var state = BuildProgressState()
        state.renderedFrames = 45
        state.totalFrames = 270
        XCTAssertEqual(state.renderedSeconds, 1.5, accuracy: 0.0001)
        XCTAssertEqual(state.totalSeconds, 9.0, accuracy: 0.0001)
    }
}
