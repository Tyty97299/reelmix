import XCTest
import Foundation
@testable import ReelMix

final class TemplateMatcherTests: XCTestCase {
    private func analysis(duration: Double,
                          shotCount: Int,
                          labels: [String] = [],
                          energy: Double = 0.4,
                          brightness: Double = 0.5,
                          hasAudio: Bool = false) -> ReferenceAnalysis {
        let cuts = (1..<max(1, shotCount)).map { Double($0) * duration / Double(max(1, shotCount)) }
        return ReferenceAnalysis(duration: duration,
                                 shotCount: shotCount,
                                 cutTimes: cuts,
                                 cutRate: duration > 0 ? Double(shotCount) / duration : 0,
                                 brightness: brightness,
                                 palette: [],
                                 labels: labels,
                                 ocrText: "",
                                 bpm: nil,
                                 energy: energy,
                                 hasAudio: hasAudio,
                                 keyVectors: [])
    }

    func testFastReferenceMatchesAKnownTemplateAndKeepsRealDuration() {
        let reference = analysis(duration: 9, shotCount: 14, labels: ["sport"], energy: 0.8, brightness: 0.55)
        let match = TemplateMatcher.match(reference)
        guard let template = TemplateLibrary.template(id: match.templateID) else {
            return XCTFail("Unknown template \(match.templateID)")
        }
        XCTAssertGreaterThanOrEqual(match.slotCount, 3)
        XCTAssertLessThanOrEqual(match.slotCount, template.maxCount)
        XCTAssertGreaterThanOrEqual(match.meanShotSeconds, 0.3 - 0.0001)
        XCTAssertLessThanOrEqual(match.meanShotSeconds, 2.0 + 0.0001)
        let expected = Double(match.slotCount) * match.meanShotSeconds + template.endCardDuration
        XCTAssertEqual(match.totalDuration, expected, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(match.totalDuration, 6.0 - 0.001)
        XCTAssertLessThanOrEqual(match.totalDuration, 15.0 + 0.001)
        XCTAssertTrue(match.reason.contains(template.name), match.reason)
        XCTAssertTrue(match.reason.contains("shots"), match.reason)
    }

    func testShortAndLongReferencesStayInsideSixToFifteenSeconds() {
        let cases: [(Double, Int)] = [(2.0, 1), (45.0, 30), (30.0, 4)]
        for (duration, shots) in cases {
            let match = TemplateMatcher.match(analysis(duration: duration, shotCount: shots, labels: ["landscape"]))
            XCTAssertNotNil(TemplateLibrary.template(id: match.templateID))
            XCTAssertGreaterThanOrEqual(match.totalDuration, 6.0 - 0.001, "duration \(duration)")
            XCTAssertLessThanOrEqual(match.totalDuration, 15.0 + 0.001, "duration \(duration)")
            XCTAssertGreaterThanOrEqual(match.slotCount, 3)
            XCTAssertLessThanOrEqual(match.slotCount, 15)
        }
    }

    func testEnergyEstimateTracksCutRate() {
        let calm = analysis(duration: 12, shotCount: 3, labels: ["landscape"], energy: 0.1, brightness: 0.4)
        let fast = analysis(duration: 9, shotCount: 14, labels: ["sport"], energy: 0.9, brightness: 0.55)
        XCTAssertLessThan(TemplateMatcher.energyEstimate(for: calm), TemplateMatcher.energyEstimate(for: fast))
    }

    func testEveryTemplateIsWellFormed() {
        XCTAssertEqual(TemplateLibrary.all.count, 12)
        for template in TemplateLibrary.all {
            XCTAssertEqual(TemplateLibrary.template(id: template.id)?.id, template.id)
            XCTAssertGreaterThanOrEqual(template.shotCount, 3)
            XCTAssertLessThanOrEqual(template.shotCount, template.maxCount)
            let total = template.defaultDuration
            XCTAssertGreaterThanOrEqual(total, 6.0 - 0.15, template.id)
            XCTAssertLessThanOrEqual(total, 15.0 + 0.15, template.id)
            for count in [3, template.shotCount, template.maxCount] {
                let durations = template.slotDurations(count: count)
                XCTAssertEqual(durations.count, count)
                XCTAssertTrue(durations.allSatisfy { $0 > 0 })
                let sum = template.totalDuration(count: count)
                XCTAssertLessThanOrEqual(sum, 15.0 + 0.2, template.id)
            }
            let match = TemplateMatcher.match(analysis(duration: 10, shotCount: 6, labels: template.sceneGroups))
            XCTAssertGreaterThanOrEqual(match.slotCount, 3)
            XCTAssertLessThanOrEqual(match.slotCount, template.maxCount)
            XCTAssertGreaterThanOrEqual(match.totalDuration, 6.0 - 0.001)
            XCTAssertLessThanOrEqual(match.totalDuration, 15.0 + 0.001)
        }
    }
}
