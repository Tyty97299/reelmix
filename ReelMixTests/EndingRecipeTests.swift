import XCTest
import CoreGraphics
import Foundation
@testable import ReelMix

final class EndingRecipeTests: XCTestCase {
    func testEveryTemplateHasALayeredEndingWithRealTiming() {
        XCTAssertEqual(TemplateLibrary.all.count, 12)
        var designs = Set<EndingDesign>()
        for template in TemplateLibrary.all {
            designs.insert(template.endingDesign)
            XCTAssertGreaterThanOrEqual(template.endCardDuration, 2.0, "\(template.id) ending must be at least 2 seconds")
            XCTAssertLessThanOrEqual(template.endCardDuration, 3.0, "\(template.id) ending must stay under 3 seconds")
            XCTAssertGreaterThanOrEqual(template.defaultDuration, 6.0, template.id)
            XCTAssertLessThanOrEqual(template.defaultDuration, 15.0, template.id)
            let endFrames = Int((template.endCardDuration * Double(ReelTemplate.framesPerSecond)).rounded())
            let recipe = EndingRecipe.make(design: template.endingDesign, shotCount: template.shotCount, endFrames: endFrames)
            XCTAssertGreaterThanOrEqual(recipe.tileCount, 3, "\(template.id) ending shows a multi-photo collage")
            XCTAssertLessThanOrEqual(recipe.tileCount, 5, "\(template.id) ending stays between 3 and 5 photos")
            XCTAssertEqual(recipe.tileCount, template.endingDesign.capacity, template.id)
            XCTAssertEqual(recipe.frames, endFrames)
            XCTAssertTrue(recipe.holdsLastFrame, template.id)
            XCTAssertLessThan(recipe.holdStartFrame, recipe.frames, template.id)
            XCTAssertGreaterThanOrEqual(recipe.frames - recipe.holdStartFrame, 6, template.id)
            XCTAssertLessThan(recipe.textStartFrame, recipe.frames, template.id)
            XCTAssertEqual(recipe.tiles.map(\.shotOffsetFromEnd), Array(0..<recipe.tileCount), template.id)
            for tile in recipe.tiles {
                XCTAssertTrue(EndingRecipe.canvas.contains(tile.rect), "\(template.id) tile outside the canvas")
                XCTAssertGreaterThanOrEqual(tile.appearsFrame, recipe.dissolveFrames, "\(template.id) tiles build after the dissolve starts")
                XCTAssertLessThanOrEqual(tile.appearsFrame + tile.popFrames, recipe.frames, "\(template.id) tile must finish before the reel ends")
                XCTAssertGreaterThanOrEqual(tile.rect.minY, 800, "\(template.id) tiles stay above the caption band")
                XCTAssertGreaterThan(tile.rect.width, 200, template.id)
                XCTAssertGreaterThan(tile.rect.height, 200, template.id)
            }
            for i in 0..<recipe.tiles.count {
                for j in (i + 1)..<recipe.tiles.count {
                    let a = recipe.tiles[i].rect.insetBy(dx: 1, dy: 1)
                    let b = recipe.tiles[j].rect.insetBy(dx: 1, dy: 1)
                    XCTAssertFalse(a.intersects(b), "\(template.id) tiles \(i) and \(j) overlap")
                }
            }
        }
        XCTAssertEqual(designs, Set(EndingDesign.allCases), "all four ending designs are used by templates")
    }

    func testAllDesignsAndCountsStayInsideTheCanvasWithoutOverlap() {
        for design in EndingDesign.allCases {
            for count in 1...design.capacity {
                let rects = EndingRecipe.layout(design: design, count: count)
                XCTAssertEqual(rects.count, count, "\(design.rawValue) \(count)")
                for rect in rects {
                    XCTAssertTrue(EndingRecipe.canvas.contains(rect), "\(design.rawValue) \(count) rect outside canvas")
                    XCTAssertGreaterThanOrEqual(rect.minY, 800, "\(design.rawValue) \(count) rect in caption band")
                }
                for i in 0..<rects.count {
                    for j in (i + 1)..<rects.count {
                        XCTAssertFalse(rects[i].insetBy(dx: 1, dy: 1).intersects(rects[j].insetBy(dx: 1, dy: 1)), "\(design.rawValue) \(count) overlap \(i)-\(j)")
                    }
                }
            }
        }
    }

    func testSmallPlanGetsFewerTilesAndStillHolds() {
        let recipe = EndingRecipe.make(design: .grid, shotCount: 2, endFrames: 78)
        XCTAssertLessThanOrEqual(recipe.tileCount, 2)
        XCTAssertGreaterThanOrEqual(recipe.tileCount, 1)
        XCTAssertTrue(recipe.holdsLastFrame)
        for tile in recipe.tiles {
            XCTAssertLessThanOrEqual(tile.appearsFrame + tile.popFrames, recipe.frames)
        }
        let empty = EndingRecipe.make(design: .stack, shotCount: 0, endFrames: 60)
        XCTAssertEqual(empty.tileCount, 0)
        XCTAssertTrue(empty.holdsLastFrame)
    }

    func testRecipeIsDeterministicAndTilesStagger() {
        let first = EndingRecipe.make(design: .heroTiles, shotCount: 8, endFrames: 75)
        let second = EndingRecipe.make(design: .heroTiles, shotCount: 8, endFrames: 75)
        XCTAssertEqual(first, second)
        let appears = first.tiles.map(\.appearsFrame)
        for index in 1..<appears.count {
            XCTAssertGreaterThan(appears[index], appears[index - 1], "tiles pop in one after another")
        }
        XCTAssertLessThanOrEqual(appears.last ?? 0, first.holdStartFrame, "all tiles are on screen before the hold")
    }

    func testEveryTemplateUsesVariedRealTransitionsIncludingMatchCut() {
        var matchCutTemplates = 0
        for template in TemplateLibrary.all {
            XCTAssertEqual(template.transitionPattern.count, template.shotCount, template.id)
            XCTAssertEqual(template.motionPattern.count, template.shotCount, template.id)
            XCTAssertEqual(template.rhythm.count, template.shotCount, template.id)
            XCTAssertEqual(template.framePattern.count, template.shotCount, template.id)
            if template.transitionPattern.contains(.matchCut) { matchCutTemplates += 1 }
            let kinds = Set(template.transitionPattern)
            XCTAssertGreaterThanOrEqual(kinds.count, 2, "\(template.id) uses more than one transition")
            XCTAssertFalse(template.transitionPattern.allSatisfy { $0 == .cut }, "\(template.id) is not only hard cuts")
        }
        XCTAssertGreaterThanOrEqual(matchCutTemplates, 4)
        XCTAssertEqual(TransitionKind.matchCut.label, "Match cut")
        XCTAssertEqual(Transitions.frameCount(for: .matchCut), 6)
        XCTAssertEqual(Transitions.frameCount(for: .cut), 0)
        XCTAssertGreaterThan(Transitions.frameCount(for: .flash), 0)
        XCTAssertGreaterThan(Transitions.frameCount(for: .whipPan), 0)
        XCTAssertGreaterThan(Transitions.frameCount(for: .slide), 0)
        XCTAssertGreaterThan(Transitions.frameCount(for: .zoomPunch), 0)
    }

    func testPlanBuilderKeepsArrangedDurationsAndMusic() {
        let records = ["a", "b", "c"].map { TestFixtures.record(id: $0, labels: ["beach"]) }
        let photos = records.map { SelectedPhoto(record: $0, reason: "beach, sharp, no people", score: 0.8, suggestedCaption: nil) }
        let intent = BuildIntent(rawText: "beach reel", templateID: TemplateLibrary.goldenHour.id, count: 3, filters: FilterRules(), year: nil, dateStart: nil, dateEnd: nil, tripQuery: nil, customHook: nil, engine: .rules)
        let music = MusicSettings(linkOrTrack: "https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT", trackName: "Spotify track 4cOdK2", spotifyKind: "track", spotifyID: "4cOdK2wGLETKBW3PvgPWqT", bpm: 120, source: "template beat grid")
        let plan = PlanBuilder.makePlan(intent: intent, template: TemplateLibrary.goldenHour, photos: photos, calendar: TestCalendar.utc(), durations: [1.1, 0.7, 0.9], music: music)
        XCTAssertNotNil(plan)
        XCTAssertEqual(plan?.shots.map(\.duration), [1.1, 0.7, 0.9])
        XCTAssertEqual(plan?.music?.bpm, 120)
        XCTAssertEqual(plan?.music?.spotifyID, "4cOdK2wGLETKBW3PvgPWqT")
        XCTAssertEqual(plan?.totalDuration ?? 0, 2.7 + TemplateLibrary.goldenHour.endCardDuration, accuracy: 0.001)
        XCTAssertEqual(plan?.template.endingDesign, .grid)
        // Wrong duration count is rejected, never silently mismatched.
        XCTAssertNil(PlanBuilder.makePlan(intent: intent, template: TemplateLibrary.goldenHour, photos: photos, calendar: TestCalendar.utc(), durations: [1.0, 1.0]))
    }

    func testEndingBackgroundFallsBackToTemplateGradient() {
        let background = EndingComposer.background(from: nil, template: TemplateLibrary.goldenHour)
        XCTAssertEqual(background.extent.width, EndingRecipe.canvasWidth, accuracy: 0.5)
        XCTAssertEqual(background.extent.height, EndingRecipe.canvasHeight, accuracy: 0.5)
    }

    func testOldPlanJSONWithoutMusicStillDecodes() throws {
        let shot = ReelShot(assetID: "asset-1", duration: 0.9, motion: .kenBurns, transitionOut: .cut, preferredFrame: .fill, reason: "test")
        let plan = ReelPlan(templateID: TemplateLibrary.goldenHour.id, prompt: "p", engine: .rules, filters: FilterRules(), dateStart: nil, dateEnd: nil, year: nil, tripQuery: nil, tripID: nil, referenceSummary: nil, meanShotSeconds: nil, hookText: "H", lowerCaption: nil, endTitle: "T", endSubtitle: "S", shots: [shot], music: MusicSettings(bpm: 120, source: "template beat grid"))
        let data = try JSONEncoder().encode(plan)
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        XCTAssertNotNil(object["music"])
        object.removeValue(forKey: "music")
        let stripped = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(ReelPlan.self, from: stripped)
        XCTAssertNil(decoded.music)
        XCTAssertEqual(decoded.shots.count, 1)
        // A plan without music encodes no music key at all, and still decodes.
        let plain = try JSONEncoder().encode(ReelPlan(templateID: TemplateLibrary.goldenHour.id, prompt: "p", engine: .rules, filters: FilterRules(), dateStart: nil, dateEnd: nil, year: nil, tripQuery: nil, tripID: nil, referenceSummary: nil, meanShotSeconds: nil, hookText: "H", lowerCaption: nil, endTitle: "T", endSubtitle: "S", shots: [shot]))
        let plainText = String(decoding: plain, as: UTF8.self)
        XCTAssertFalse(plainText.contains("\"music\""))
        XCTAssertNil(try JSONDecoder().decode(ReelPlan.self, from: plain).music)
    }
}
