import XCTest
import Foundation
@testable import ReelMix

final class RulesAndMergeTests: XCTestCase {
    private let calendar = TestCalendar.utc()
    private var now: Date { TestCalendar.date(2026, 6, 15) }

    private var referenceMatch: TemplateMatch {
        TemplateMatch(templateID: "clean-canvas", slotCount: 7, meanShotSeconds: 1.4, totalDuration: 11.2, score: 0, reason: "test")
    }

    func testPlainRequestWithoutStyleAllowsReferenceTemplate() {
        let prompt = "make something nice"
        let intent = PromptInterpreter.parse(prompt, now: now, calendar: calendar)
        XCTAssertEqual(intent.templateID, "golden-hour")
        XCTAssertFalse(MakeLogic.hasSpecificTemplateIntent(intent))
        let chosen = MakeLogic.effectiveTemplate(prompt: prompt, intent: intent, templateOverride: nil, referenceMatch: referenceMatch)
        XCTAssertEqual(chosen.id, "clean-canvas")
    }

    func testTemplateOverrideAlwaysWins() {
        let prompt = "make something nice"
        let intent = PromptInterpreter.parse(prompt, now: now, calendar: calendar)
        let chosen = MakeLogic.effectiveTemplate(prompt: prompt, intent: intent, templateOverride: "foodie", referenceMatch: referenceMatch)
        XCTAssertEqual(chosen.id, "foodie")
    }

    func testYearRecapPromptKeepsItsTemplateOverReference() {
        let prompt = "2026 recap"
        let intent = PromptInterpreter.parse(prompt, now: now, calendar: calendar)
        XCTAssertTrue(MakeLogic.hasSpecificTemplateIntent(intent))
        let chosen = MakeLogic.effectiveTemplate(prompt: prompt, intent: intent, templateOverride: nil, referenceMatch: referenceMatch)
        XCTAssertEqual(chosen.id, "year-recap")
    }

    func testEffectiveCountUsesReferenceThenClamps() {
        let intent = PromptInterpreter.parse("no people", now: now, calendar: calendar)
        let template = TemplateLibrary.cleanCanvas
        XCTAssertEqual(MakeLogic.maxCount(template: template, referenceMatch: referenceMatch), 15)
        XCTAssertEqual(MakeLogic.maxCount(template: template, referenceMatch: nil), template.maxCount)
        XCTAssertEqual(MakeLogic.effectiveCount(intent: intent, template: template, referenceMatch: referenceMatch, countOverride: nil), 7)
        XCTAssertEqual(MakeLogic.effectiveCount(intent: intent, template: template, referenceMatch: referenceMatch, countOverride: 99), 15)
        XCTAssertEqual(MakeLogic.effectiveCount(intent: intent, template: template, referenceMatch: referenceMatch, countOverride: 1), 3)
        XCTAssertEqual(MakeLogic.effectiveCount(intent: intent, template: template, referenceMatch: nil, countOverride: nil), min(template.shotCount, template.maxCount))
    }

    func testMergeNoPeopleKeepsRecapAndAddsHardFilter() {
        let baseIntent = PromptInterpreter.parse("2026 recap", now: now, calendar: calendar)
        let base = ReelBuildRequest(prompt: "2026 recap", intent: baseIntent)
        let delta = PromptInterpreter.parse("no people", now: now, calendar: calendar)
        let merged = RebuildMerger.merge(base: base,
                                         delta: IntelligenceOutcome(intent: delta, note: nil),
                                         instruction: "no people",
                                         calendar: calendar)
        XCTAssertEqual(merged.intent.templateID, "year-recap")
        XCTAssertTrue(merged.intent.filters.excludePeople)
        XCTAssertTrue(merged.intent.filters.excludeFaces)
        XCTAssertEqual(merged.intent.year, 2026)
        XCTAssertNotNil(merged.intent.dateStart)
        XCTAssertNotNil(merged.intent.dateEnd)
        XCTAssertEqual(merged.prompt, "2026 recap · no people")
    }

    func testMergeCountUpdatesCountAndKeepsRecipe() {
        let baseIntent = PromptInterpreter.parse("2026 recap", now: now, calendar: calendar)
        let base = ReelBuildRequest(prompt: "2026 recap", intent: baseIntent)
        let delta = PromptInterpreter.parse("12 photos", now: now, calendar: calendar)
        let merged = RebuildMerger.merge(base: base,
                                         delta: IntelligenceOutcome(intent: delta, note: nil),
                                         instruction: "12 photos",
                                         calendar: calendar)
        XCTAssertEqual(merged.intent.templateID, "year-recap")
        XCTAssertEqual(merged.intent.count, 12)
        XCTAssertEqual(merged.intent.filters, baseIntent.filters)
        XCTAssertEqual(merged.prompt, "2026 recap · 12 photos")
    }

    func testMergeNamedTemplateSwitchesTemplate() {
        let baseIntent = PromptInterpreter.parse("2026 recap", now: now, calendar: calendar)
        let base = ReelBuildRequest(prompt: "2026 recap", intent: baseIntent)
        let delta = PromptInterpreter.parse("golden hour", now: now, calendar: calendar)
        XCTAssertEqual(delta.templateID, "golden-hour")
        let merged = RebuildMerger.merge(base: base,
                                         delta: IntelligenceOutcome(intent: delta, note: nil),
                                         instruction: "golden hour",
                                         calendar: calendar)
        XCTAssertEqual(merged.intent.templateID, "golden-hour")
        XCTAssertNil(merged.intent.year)
        XCTAssertEqual(merged.prompt, "2026 recap · golden hour")
    }

    func testContainsTemplateName() {
        XCTAssertTrue(RebuildMerger.containsTemplateName("make it a clean canvas"))
        XCTAssertTrue(RebuildMerger.containsTemplateName("use hype cut"))
        XCTAssertFalse(RebuildMerger.containsTemplateName("no people"))
        XCTAssertFalse(RebuildMerger.containsTemplateName("12 photos"))
    }
}
