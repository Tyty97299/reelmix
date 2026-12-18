import XCTest
import Foundation
import UIKit
@testable import ReelMix

enum TestPlans {
    static func sample(captionStyle: CaptionStyle = .bold) -> ReelPlan {
        let template = TemplateLibrary.goldenHour
        let shot = ReelShot(assetID: "asset-1",
                            duration: 0.9,
                            motion: .kenBurns,
                            transitionOut: .cut,
                            preferredFrame: .fill,
                            frame: .auto,
                            cropX: 0,
                            cropY: 0,
                            zoom: 1,
                            lowerCaption: "hello",
                            reason: "test",
                            selectedLabels: [],
                            isUserPicked: false)
        return ReelPlan(templateID: template.id,
                        prompt: "golden summer",
                        engine: .rules,
                        filters: FilterRules(),
                        dateStart: nil,
                        dateEnd: nil,
                        year: nil,
                        tripQuery: nil,
                        tripID: nil,
                        referenceSummary: nil,
                        meanShotSeconds: nil,
                        hookText: "GOLDEN HOUR",
                        lowerCaption: "the light was perfect",
                        endTitle: "Golden Hour",
                        endSubtitle: "summer, kept close",
                        shots: [shot],
                        createdAt: Date(timeIntervalSince1970: 1_800_000_000),
                        captionStyle: captionStyle)
    }
}

final class CaptionStyleTests: XCTestCase {
    func testThreeDistinctStylesWithRealTypeValues() {
        XCTAssertEqual(CaptionStyle.allCases.map(\.name), ["Bold", "Clean", "Editorial"])
        XCTAssertEqual(Set(CaptionStyle.allCases).count, 3)
        for style in CaptionStyle.allCases {
            XCTAssertFalse(style.blurb.isEmpty)
            XCTAssertFalse(style.symbol.isEmpty)
            XCTAssertGreaterThan(style.hookPreferredSize, style.hookMinSize)
            XCTAssertGreaterThan(style.captionPreferredSize, style.captionMinSize)
            XCTAssertGreaterThan(style.endTitlePreferredSize, style.endTitleMinSize)
            XCTAssertGreaterThanOrEqual(style.captionStrokeWidth, 0)
            XCTAssertGreaterThanOrEqual(style.endSubtitleStrokeWidth, 0)
        }
        XCTAssertTrue(CaptionStyle.bold.usesRoundedFont)
        XCTAssertTrue(CaptionStyle.bold.uppercasesText)
        XCTAssertFalse(CaptionStyle.bold.uppercasesSubtitle)
        XCTAssertFalse(CaptionStyle.clean.usesRoundedFont)
        XCTAssertFalse(CaptionStyle.clean.uppercasesText)
        XCTAssertFalse(CaptionStyle.editorial.usesRoundedFont)
        XCTAssertTrue(CaptionStyle.editorial.uppercasesText)
        XCTAssertGreaterThan(CaptionStyle.editorial.hookTracking, CaptionStyle.clean.hookTracking)
        XCTAssertGreaterThan(CaptionStyle.editorial.endTitleTracking, CaptionStyle.bold.endTitleTracking)
        XCTAssertGreaterThan(CaptionStyle.bold.hookStrokeWidth, CaptionStyle.clean.hookStrokeWidth)
    }

    func testDefaultPlanStyleIsBold() {
        XCTAssertEqual(TestPlans.sample().captionStyle, .bold)
    }

    func testCaptionStyleRoundTripsInPlan() throws {
        let plan = TestPlans.sample(captionStyle: .editorial)
        let data = try JSONEncoder().encode(plan)
        let decoded = try JSONDecoder().decode(ReelPlan.self, from: data)
        XCTAssertEqual(decoded.captionStyle, .editorial)
        XCTAssertEqual(decoded, plan)
        for style in CaptionStyle.allCases {
            var edited = TestPlans.sample()
            edited.captionStyle = style
            let copy = try JSONDecoder().decode(ReelPlan.self, from: JSONEncoder().encode(edited))
            XCTAssertEqual(copy.captionStyle, style)
        }
    }

    func testOverlayRendererDrawsEveryStyleInsideCanvas() {
        for style in CaptionStyle.allCases {
            guard let hook = TextOverlayRenderer.hookOverlay(text: "Slow morning light", style: style) else {
                XCTFail("No hook image for \(style)")
                continue
            }
            XCTAssertGreaterThan(hook.image.width, 0)
            XCTAssertGreaterThan(hook.image.height, 0)
            XCTAssertGreaterThanOrEqual(hook.x, 0)
            XCTAssertLessThanOrEqual(hook.x + CGFloat(hook.image.width), TextOverlayRenderer.canvasWidth)
            XCTAssertGreaterThanOrEqual(hook.y, 0)
            XCTAssertLessThanOrEqual(hook.y + CGFloat(hook.image.height), TextOverlayRenderer.safeBottom)
            guard let caption = TextOverlayRenderer.captionOverlay(text: "nowhere else to be", style: style) else {
                XCTFail("No caption image for \(style)")
                continue
            }
            XCTAssertGreaterThan(caption.image.width, 0)
            XCTAssertGreaterThan(caption.image.height, 0)
            XCTAssertGreaterThanOrEqual(caption.x, 0)
            XCTAssertLessThanOrEqual(caption.x + CGFloat(caption.image.width), TextOverlayRenderer.canvasWidth)
            XCTAssertGreaterThanOrEqual(caption.y, 0)
            XCTAssertLessThanOrEqual(caption.y + CGFloat(caption.image.height), TextOverlayRenderer.safeBottom)
        }
    }

    func testBoldStyleKeepsTheOriginalOverlaySize() {
        let original = TextOverlayRenderer.captionOverlay(text: "hello")
        let bold = TextOverlayRenderer.captionOverlay(text: "hello", style: .bold)
        XCTAssertEqual(original?.image.width, bold?.image.width)
        XCTAssertEqual(original?.image.height, bold?.image.height)
        let legacyHook = TextOverlayRenderer.hookOverlay(text: "GOLDEN HOUR")
        let boldHook = TextOverlayRenderer.hookOverlay(text: "GOLDEN HOUR", style: .bold)
        XCTAssertEqual(legacyHook?.image.width, boldHook?.image.width)
        XCTAssertEqual(legacyHook?.image.height, boldHook?.image.height)
    }

    func testEndCardRendersEveryStyleAtFullCanvasSize() {
        for style in CaptionStyle.allCases {
            var plan = TestPlans.sample()
            plan.captionStyle = style
            let image = TextOverlayRenderer.endCardImage(plan: plan, template: plan.template)
            XCTAssertNotNil(image, "No end card for \(style)")
            XCTAssertEqual(image?.width, Int(TextOverlayRenderer.canvasWidth))
            XCTAssertEqual(image?.height, Int(TextOverlayRenderer.canvasHeight))
        }
    }
}

final class ProjectStoreTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("reelmix-project-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func sourceVideo(named name: String, bytes: [UInt8] = [1, 2, 3, 4]) throws -> URL {
        let url = root.appendingPathComponent(name)
        try Data(bytes).write(to: url)
        return url
    }

    func testSaveCopiesVideoAndReloadsTheFullPlan() throws {
        let store = ProjectStore(directory: root.appendingPathComponent("store"))
        var plan = TestPlans.sample(captionStyle: .editorial)
        plan.prompt = "cozy morning at home"
        plan.year = 2026
        plan.filters.requireGroups = ["food"]
        plan.engine = .appleIntelligence
        let source = try sourceVideo(named: "export-1.mp4", bytes: [9, 8, 7, 6])
        let savedAt = Date(timeIntervalSince1970: 1_000)
        let project = try store.save(plan: plan, videoURL: source, now: savedAt)

        XCTAssertEqual(project.id, plan.id)
        XCTAssertEqual(project.displayTitle, "cozy morning at home")
        XCTAssertEqual(project.templateName, "Golden Hour")
        XCTAssertEqual(project.shotCount, 1)
        XCTAssertEqual(project.captionStyleName, "Editorial")
        XCTAssertEqual(project.engineLabel, "Apple Intelligence")

        let savedVideo = store.videoURL(for: project)
        XCTAssertTrue(FileManager.default.fileExists(atPath: savedVideo.path))
        XCTAssertEqual(try Data(contentsOf: savedVideo), Data([9, 8, 7, 6]))
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path), "The original export should stay in place")
        XCTAssertNotEqual(savedVideo.standardizedFileURL.path, source.standardizedFileURL.path)

        let loaded = store.load()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].plan, plan)
        XCTAssertEqual(loaded[0].plan.captionStyle, .editorial)
        XCTAssertEqual(loaded[0].createdAt, savedAt)
        XCTAssertEqual(loaded[0].updatedAt, savedAt)

        let request = loaded[0].buildRequest
        XCTAssertEqual(request.prompt, "cozy morning at home")
        XCTAssertEqual(request.intent.templateID, "golden-hour")
        XCTAssertEqual(request.intent.year, 2026)
        XCTAssertEqual(request.intent.engine, .appleIntelligence)
        XCTAssertEqual(request.intent.filters.requireGroups, ["food"])
        XCTAssertEqual(request.intent.count, 1)
        XCTAssertEqual(request.meanShotSeconds, plan.meanShotSeconds)
        XCTAssertEqual(request.referenceSummary, plan.referenceSummary)
    }

    func testSavingTheSamePlanUpdatesInsteadOfDuplicating() throws {
        let store = ProjectStore(directory: root.appendingPathComponent("store"))
        let plan = TestPlans.sample()
        let first = try store.save(plan: plan, videoURL: try sourceVideo(named: "first.mp4", bytes: [1]), now: Date(timeIntervalSince1970: 100))
        var edited = plan
        edited.captionStyle = .clean
        edited.hookText = "NEW HOOK"
        let second = try store.save(plan: edited, videoURL: try sourceVideo(named: "second.mp4", bytes: [2, 2]), now: Date(timeIntervalSince1970: 200))

        let loaded = store.load()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(second.id, first.id)
        XCTAssertEqual(second.createdAt, first.createdAt)
        XCTAssertEqual(second.updatedAt, Date(timeIntervalSince1970: 200))
        XCTAssertEqual(second.videoFileName, first.videoFileName)
        XCTAssertEqual(try Data(contentsOf: store.videoURL(for: second)), Data([2, 2]))
        XCTAssertEqual(loaded.first?.plan.captionStyle, .clean)
        XCTAssertEqual(loaded.first?.plan.hookText, "NEW HOOK")
    }

    func testNewestReelComesFirstAndOldReelsAreCapped() throws {
        let store = ProjectStore(directory: root.appendingPathComponent("store"), maxProjects: 2)
        let source = try sourceVideo(named: "shared.mp4", bytes: [5])
        let plan1 = TestPlans.sample()
        let plan2 = TestPlans.sample()
        let plan3 = TestPlans.sample()
        let project1 = try store.save(plan: plan1, videoURL: source, now: Date(timeIntervalSince1970: 100))
        _ = try store.save(plan: plan2, videoURL: source, now: Date(timeIntervalSince1970: 200))
        let project3 = try store.save(plan: plan3, videoURL: source, now: Date(timeIntervalSince1970: 300))

        let loaded = store.load()
        XCTAssertEqual(loaded.map(\.id), [project3.id, plan2.id])
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.videoURL(for: project1).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.videoURL(for: project3).path))
    }

    func testDeleteRemovesEntryAndVideoOnlyForThatReel() throws {
        let store = ProjectStore(directory: root.appendingPathComponent("store"))
        let source = try sourceVideo(named: "shared.mp4", bytes: [5])
        let plan1 = TestPlans.sample()
        let plan2 = TestPlans.sample()
        let project1 = try store.save(plan: plan1, videoURL: source, now: Date(timeIntervalSince1970: 100))
        let project2 = try store.save(plan: plan2, videoURL: source, now: Date(timeIntervalSince1970: 200))
        try store.delete(project2)

        XCTAssertEqual(store.load().map(\.id), [project1.id])
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.videoURL(for: project2).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.videoURL(for: project1).path))
        XCTAssertEqual(try Data(contentsOf: store.videoURL(for: project1)), Data([5]))
    }

    func testSaveWithoutARenderedVideoFailsCleanly() {
        let store = ProjectStore(directory: root.appendingPathComponent("store"))
        let missing = root.appendingPathComponent("missing.mp4")
        XCTAssertThrowsError(try store.save(plan: TestPlans.sample(), videoURL: missing))
        XCTAssertTrue(store.loadRaw().isEmpty)
    }

    func testEntriesWithAMissingVideoAreHidden() throws {
        let store = ProjectStore(directory: root.appendingPathComponent("store"))
        let project = try store.save(plan: TestPlans.sample(), videoURL: try sourceVideo(named: "a.mp4"))
        try FileManager.default.removeItem(at: store.videoURL(for: project))
        XCTAssertTrue(store.load().isEmpty)
        XCTAssertEqual(store.loadRaw().count, 1)
    }

    func testTitleFallsBackToTemplateAndTruncatesLongPrompts() {
        var plan = TestPlans.sample()
        plan.prompt = "   "
        var project = SavedReelProject(id: plan.id, plan: plan, videoFileName: "v.mp4", createdAt: Date(), updatedAt: Date())
        XCTAssertEqual(project.displayTitle, "Golden Hour")

        plan.prompt = "a very long prompt that keeps going and going well past the limit for a card title"
        project.plan = plan
        XCTAssertLessThanOrEqual(project.displayTitle.count, SavedReelProject.maxTitleLength)
        XCTAssertTrue(project.displayTitle.hasSuffix("…"))
    }

    @MainActor
    func testProjectLibraryPublishesAndDeletes() throws {
        let store = ProjectStore(directory: root.appendingPathComponent("library"))
        let library = ProjectLibrary(store: store)
        XCTAssertTrue(library.projects.isEmpty)
        let plan = TestPlans.sample(captionStyle: .clean)
        let source = try sourceVideo(named: "library.mp4", bytes: [7, 7, 7])
        let saved = library.save(plan: plan, videoURL: source)
        XCTAssertNotNil(saved)
        XCTAssertEqual(library.projects.map(\.id), [plan.id])
        XCTAssertTrue(library.hasSavedProject(id: plan.id))
        guard let saved else { return }
        XCTAssertTrue(FileManager.default.fileExists(atPath: library.videoURL(for: saved).path))
        library.delete(saved)
        XCTAssertTrue(library.projects.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: library.videoURL(for: saved).path))
    }
}

final class TemplateV11Tests: XCTestCase {
    func testLibraryHasTwelveTemplatesIncludingTheTwoNewOnes() {
        XCTAssertEqual(TemplateLibrary.all.count, 12)
        XCTAssertEqual(Set(TemplateLibrary.all.map(\.id)).count, 12)
        XCTAssertEqual(TemplateLibrary.template(named: "Slow Living")?.id, "slow-living")
        XCTAssertEqual(TemplateLibrary.template(named: "City Beat")?.id, "city-beat")
        for template in [TemplateLibrary.slowLiving, TemplateLibrary.cityBeat] {
            XCTAssertGreaterThanOrEqual(template.defaultDuration, 6.0)
            XCTAssertLessThanOrEqual(template.defaultDuration, 15.0)
            XCTAssertGreaterThanOrEqual(template.maxCount, template.shotCount)
            XCTAssertFalse(template.symbol.isEmpty)
            XCTAssertFalse(template.bestFor.isEmpty)
            XCTAssertEqual(template.rhythm.count, template.shotCount)
            XCTAssertEqual(template.motionPattern.count, template.shotCount)
            XCTAssertEqual(template.transitionPattern.count, template.shotCount)
            XCTAssertEqual(template.framePattern.count, template.shotCount)
            let durations = template.slotDurations(count: template.shotCount)
            XCTAssertEqual(durations.count, template.shotCount)
            XCTAssertEqual(durations.reduce(0, +), Double(template.shotCount) * template.shotSeconds, accuracy: 0.002)
        }
    }

    func testPromptKeywordsAndNamesPickTheNewTemplates() {
        let calendar = TestCalendar.utc()
        let now = TestCalendar.date(2026, 12, 18)
        let cozy = PromptInterpreter.parse("cozy morning at home", now: now, calendar: calendar)
        XCTAssertEqual(cozy.templateID, "slow-living")
        let cozyCoffee = PromptInterpreter.parse("cozy coffee and a book", now: now, calendar: calendar)
        XCTAssertEqual(cozyCoffee.templateID, "slow-living")
        let city = PromptInterpreter.parse("city street walk", now: now, calendar: calendar)
        XCTAssertEqual(city.templateID, "city-beat")
        let named = PromptInterpreter.parse("make a city beat reel", now: now, calendar: calendar)
        XCTAssertEqual(named.templateID, "city-beat")
        let count = PromptInterpreter.parse("8 cozy photos", now: now, calendar: calendar)
        XCTAssertEqual(count.templateID, "slow-living")
        XCTAssertEqual(count.count, 8)
    }

    func testMatcherPicksCityBeatForAStreetReference() {
        let labels = ["architecture", "street", "city"]
        let shotCount = 10
        let duration = 8.0
        let cuts = (1..<shotCount).map { Double($0) * duration / Double(shotCount) }
        let reference = ReferenceAnalysis(duration: duration,
                                          shotCount: shotCount,
                                          cutTimes: cuts,
                                          cutRate: Double(shotCount) / duration,
                                          brightness: 0.5,
                                          palette: [],
                                          labels: labels,
                                          ocrText: "",
                                          bpm: nil,
                                          energy: 0.6,
                                          hasAudio: false,
                                          keyVectors: [])
        let match = TemplateMatcher.match(reference)
        XCTAssertEqual(match.templateID, "city-beat")
        XCTAssertGreaterThanOrEqual(match.totalDuration, 6.0 - 0.001)
        XCTAssertLessThanOrEqual(match.totalDuration, 15.0 + 0.001)
        XCTAssertNotNil(TemplateLibrary.template(id: match.templateID))
    }
}
