import XCTest
import Foundation
import AVFoundation
import AudioToolbox
import CoreGraphics
import CoreImage
@testable import ReelMix

/// Unit tests for every new v1.4.0 editing rule.
final class BeatEditingTests: XCTestCase {
    func testEveryTemplateLandsOnTheBarInWholeOrHalfBeats() {
        for template in TemplateLibrary.all {
            let base = template.slotDurations(count: template.shotCount)
            let timing = BeatGrid.quantize(durations: base, bpm: template.beatBPM)
            guard let timing else {
                XCTFail("No timing for \(template.id)")
                continue
            }
            XCTAssertEqual(timing.beats.count, template.shotCount, template.id)
            XCTAssertTrue(timing.barAligned, "\(template.id) must land on a bar line, got \(timing.totalBeats) beats")
            XCTAssertTrue(timing.everyCutOnHalfBeat, "\(template.id) cuts must sit on a beat or half-beat")
            let bars = timing.totalBeats / timing.barBeats
            XCTAssertEqual(bars, bars.rounded(), accuracy: 0.001, template.id)
            for beat in timing.beats {
                XCTAssertGreaterThanOrEqual(beat, 0.5, template.id)
                XCTAssertLessThanOrEqual(beat, 12, template.id)
                XCTAssertEqual(beat * 2, (beat * 2).rounded(), accuracy: 0.001, "\(template.id) shot length must be whole or half beats")
            }
            XCTAssertEqual(timing.durationsSeconds.reduce(0, +), timing.totalSeconds, accuracy: 0.001, template.id)
        }
    }

    func testQuantizeSnapsEveryCutToTheNearestBeatOrHalfBeat() {
        // 120 BPM: one beat is 0.5 s. 0.31 s is nearer half a beat, 0.9 s is nearer 2 beats.
        let timing = BeatGrid.quantize(durations: [0.31, 0.9, 0.47, 0.72, 0.68, 0.55, 0.52, 0.41], bpm: 120)
        XCTAssertNotNil(timing)
        guard let timing else { return }
        XCTAssertEqual(timing.beats[0], 0.5, accuracy: 0.001)
        XCTAssertEqual(timing.beats[1], 2.0, accuracy: 0.001)
        XCTAssertEqual(timing.beats[2], 1.0, accuracy: 0.001)
        XCTAssertTrue(timing.barAligned)
        XCTAssertTrue(timing.everyCutOnHalfBeat)
    }

    func testBeatLabelReadsCutAndBeatForTheReasonLine() {
        let timing = BeatTiming(bpm: 120, firstBeat: 0, barBeats: 4, beats: [4, 4, 2, 2], starts: [0, 4, 8, 10], totalBeats: 12)
        XCTAssertEqual(timing.cutLabel(forShot: 2), "cut 3, beat 9")
        XCTAssertEqual(timing.beatLabel(forShot: 1), "beat 5")
        XCTAssertEqual(timing.beatLabel(forShot: 3), "beat 11")
        let half = BeatTiming(bpm: 120, firstBeat: 0, barBeats: 4, beats: [0.5, 1.0], starts: [0, 0.5], totalBeats: 1.5)
        XCTAssertEqual(half.beatLabel(forShot: 1), "beat 1.5")
        XCTAssertEqual(BeatTiming.beatsText(9), "9")
        XCTAssertEqual(BeatTiming.beatsText(9.5), "9.5")
    }

    func testReasonLineShowsTheBeatPositionOnEverySlot() {
        let records = ["a", "b", "c", "d"].map { TestFixtures.record(id: $0, labels: ["beach"]) }
        let photos = records.map { SelectedPhoto(record: $0, reason: "beach, sharp", score: 0.8, suggestedCaption: nil) }
        let intent = BuildIntent(rawText: "beach reel", templateID: TemplateLibrary.goldenHour.id, count: 4, filters: FilterRules(), year: nil, dateStart: nil, dateEnd: nil, tripQuery: nil, customHook: nil, engine: .rules)
        let music = MusicSettings(bpm: 120, source: "template beat grid", firstBeat: 0)
        let plan = PlanBuilder.makePlan(intent: intent, template: TemplateLibrary.goldenHour, photos: photos, calendar: TestCalendar.utc(), durations: [1.0, 1.0, 1.0, 1.0], music: music)
        XCTAssertNotNil(plan)
        guard let plan else { return }
        XCTAssertEqual(plan.shots[0].reason, "beach, sharp · cut 1, beat 1")
        XCTAssertEqual(plan.shots[1].reason, "beach, sharp · cut 2, beat 3")
        XCTAssertEqual(plan.shots[2].reason, "beach, sharp · cut 3, beat 5")
        XCTAssertEqual(plan.shots[3].reason, "beach, sharp · cut 4, beat 7")
        XCTAssertEqual(plan.shots[2].beatStart, 4)
        XCTAssertEqual(plan.shots[2].beatLength, 2)
        // Re-applying the timing never doubles the beat text.
        var copy = plan
        PlanBuilder.applyBeatTiming(to: &copy)
        XCTAssertEqual(copy.shots[1].reason, "beach, sharp · cut 2, beat 3")
        XCTAssertEqual(PlanBuilder.baseReason(copy.shots[0].reason), "beach, sharp")
    }

    func testFlashyTransitionsNeverStartOnTheBeatDrop() {
        for template in TemplateLibrary.all {
            let timing = BeatTiming(bpm: 120, firstBeat: 0, barBeats: 4, beats: Array(repeating: 1, count: 12), starts: (0..<12).map { Double($0) }, totalBeats: 12)
            XCTAssertEqual(timing.dropStartBeat, 8)
            XCTAssertTrue(timing.startsOnDrop(8))
            let resolved = TransitionPolicy.resolve(template: template, count: 12, timing: timing)
            XCTAssertEqual(resolved.count, 12)
            XCTAssertFalse(TransitionPolicy.isFlashy(resolved[8]), "\(template.id) put a flashy transition on the beat drop")
            XCTAssertTrue([TransitionKind.cut, .slide, .matchCut].contains(resolved[8]), template.id)
            // Other cuts keep the template's own transitions.
            XCTAssertEqual(resolved[0], template.transition(after: 0), template.id)
        }
        XCTAssertTrue(TransitionPolicy.isFlashy(.flash))
        XCTAssertTrue(TransitionPolicy.isFlashy(.lightLeak))
        XCTAssertTrue(TransitionPolicy.isFlashy(.zoomBlur))
        XCTAssertTrue(TransitionPolicy.isFlashy(.whipPan))
        XCTAssertTrue(TransitionPolicy.isFlashy(.zoomPunch))
        XCTAssertFalse(TransitionPolicy.isFlashy(.cut))
        XCTAssertFalse(TransitionPolicy.isFlashy(.matchCut))
        XCTAssertEqual(TransitionPolicy.calmTransition(for: .flash, template: TemplateLibrary.goldenHour), .matchCut)
        XCTAssertEqual(TransitionPolicy.calmTransition(for: .whipPan, template: TemplateLibrary.hypeCut), .cut)
        XCTAssertFalse(TransitionPolicy.dropSafeKinds(template: TemplateLibrary.hypeCut).contains(.flash))
    }

    func testNewTransitionsRenderAtFullCanvas() {
        XCTAssertEqual(TransitionKind.lightLeak.label, "Light leak")
        XCTAssertEqual(TransitionKind.zoomBlur.label, "Zoom blur")
        XCTAssertGreaterThan(Transitions.frameCount(for: .lightLeak), 0)
        XCTAssertGreaterThan(Transitions.frameCount(for: .zoomBlur), 0)
        let a = CIImage(color: CIColor(red: 0.8, green: 0.2, blue: 0.1)).cropped(to: Transitions.canvas)
        let b = CIImage(color: CIColor(red: 0.1, green: 0.4, blue: 0.9)).cropped(to: Transitions.canvas)
        for kind in TransitionKind.allCases {
            for p in [0.0, 0.25, 0.5, 0.75, 1.0] {
                let blended = Transitions.blend(outgoing: a, incoming: b, kind: kind, progress: p)
                XCTAssertEqual(blended.extent.width, Transitions.canvas.width, accuracy: 1.5, "\(kind.rawValue) at \(p)")
                XCTAssertEqual(blended.extent.height, Transitions.canvas.height, accuracy: 1.5, "\(kind.rawValue) at \(p)")
            }
        }
        let leak = Transitions.lightLeakLayer(progress: 0.5)
        XCTAssertEqual(leak.extent.width, Transitions.canvas.width, accuracy: 1.5)
        XCTAssertEqual(leak.extent.height, Transitions.canvas.height, accuracy: 1.5)
        var templatesWithNew: Set<String> = []
        for template in TemplateLibrary.all {
            if template.transitionPattern.contains(.lightLeak) { templatesWithNew.insert("lightLeak") }
            if template.transitionPattern.contains(.zoomBlur) { templatesWithNew.insert("zoomBlur") }
        }
        XCTAssertEqual(templatesWithNew, ["lightLeak", "zoomBlur"], "templates use the new transitions")
    }
}

final class MotionAndSpeedTests: XCTestCase {
    func testKenBurnsAlternatesDirectionBetweenNeighbours() {
        let still = TestFixtures.record(id: "still")
        var kinds: [MotionKind] = []
        for index in 0..<6 {
            kinds.append(MotionPlanner.motion(forShot: index, record: still))
        }
        XCTAssertEqual(kinds, [.kenBurns, .kenBurnsOut, .kenBurns, .kenBurnsOut, .kenBurns, .kenBurnsOut])
        XCTAssertEqual(MotionKind.kenBurns.label, "Gentle Ken Burns push")
        XCTAssertEqual(MotionKind.kenBurnsOut.label, "Gentle Ken Burns pull")
        for index in 1..<kinds.count {
            XCTAssertNotEqual(kinds[index], kinds[index - 1], "push and pull alternate between neighbours")
        }
    }

    func testMotionClipsGetNoAddedMotion() {
        let video = TestFixtures.record(id: "video", isVideo: true)
        XCTAssertTrue(MotionPlanner.isMotionClip(video))
        XCTAssertEqual(MotionPlanner.motion(forShot: 0, record: video), .still)
        XCTAssertEqual(MotionPlanner.motion(forShot: 1, record: video), .still)
        var tagged = TestFixtures.record(id: "tagged")
        var tags = PhotoTags()
        tags.isVideo = true
        tagged.tags = tags
        XCTAssertTrue(MotionPlanner.isMotionClip(tagged))
        XCTAssertEqual(MotionPlanner.motion(forShot: 2, record: tagged), .still)
        XCTAssertFalse(MotionPlanner.isMotionClip(TestFixtures.record(id: "photo")))
        XCTAssertEqual(MotionKind.still.label, "No added motion (motion clip)")
    }

    func testMotionIsEasedAtBothEnds() {
        XCTAssertEqual(MotionPlanner.ease(0), 0, accuracy: 0.0001)
        XCTAssertEqual(MotionPlanner.ease(1), 1, accuracy: 0.0001)
        XCTAssertEqual(MotionPlanner.ease(0.5), 0.5, accuracy: 0.0001)
        XCTAssertLessThan(MotionPlanner.ease(0.1), 0.1, "slow start")
        XCTAssertGreaterThan(MotionPlanner.ease(0.9), 0.9, "slow finish")
        var previous = -1.0
        for step in 0...20 {
            let value = MotionPlanner.ease(Double(step) / 20.0)
            XCTAssertGreaterThan(value, previous)
            previous = value
        }
        XCTAssertEqual(MotionPlanner.ease(-1), 0)
        XCTAssertEqual(MotionPlanner.ease(2), 1)
    }

    func testSpeedRampCurveAndTimeWarpKeepTheBeat() {
        let ramp = SpeedRamp.actionBurst
        XCTAssertEqual(ramp, .actionBurst)
        XCTAssertTrue(ramp.label.contains("1x to 0.5x and back"))
        XCTAssertEqual(ramp.speed(at: 0), 1.0, accuracy: 0.0001)
        XCTAssertEqual(ramp.speed(at: 0.5), 0.5, accuracy: 0.0001)
        XCTAssertEqual(ramp.speed(at: 1), 1.0, accuracy: 0.0001)
        XCTAssertEqual(ramp.speed(at: 0.25), ramp.speed(at: 0.75), accuracy: 0.0001)
        XCTAssertEqual(ramp.timeWarp(at: 0), 0, accuracy: 0.0001)
        XCTAssertEqual(ramp.timeWarp(at: 0.5), 0.5, accuracy: 0.0001)
        XCTAssertEqual(ramp.timeWarp(at: 1), 1, accuracy: 0.0001)
        var previous = -1.0
        for step in 0...40 {
            let value = ramp.timeWarp(at: Double(step) / 40.0)
            XCTAssertGreaterThan(value, previous)
            previous = value
        }
        // Time warp slows the middle: a quarter of the way in, more progress has been made
        // than at a constant rate, and at three quarters less.
        XCTAssertGreaterThan(ramp.timeWarp(at: 0.25), 0.25)
        XCTAssertLessThan(ramp.timeWarp(at: 0.75), 0.75)
    }

    func testSpeedRampOnlyOnShortActionBursts() {
        // Hype Cut is the action template: at most two consecutive shots in the middle.
        let hype = SpeedRampPlanner.rampedIndices(count: 12, template: TemplateLibrary.hypeCut) { _ in false }
        XCTAssertLessThanOrEqual(hype.count, 2)
        XCTAssertEqual(hype.count, 2)
        XCTAssertEqual(hype.sorted(), [5, 6])
        XCTAssertFalse(hype.contains(0))
        XCTAssertFalse(hype.contains(11))
        // A motion clip is never ramped.
        let withClip = SpeedRampPlanner.rampedIndices(count: 12, template: TemplateLibrary.hypeCut) { $0 == 6 }
        XCTAssertFalse(withClip.contains(6))
        // Calm and medium templates never ramp.
        for template in TemplateLibrary.all where template.energy < 0.8 {
            XCTAssertTrue(SpeedRampPlanner.rampedIndices(count: template.shotCount, template: template) { _ in false }.isEmpty, template.id)
        }
        XCTAssertTrue(SpeedRampPlanner.rampedIndices(count: 4, template: TemplateLibrary.hypeCut) { _ in false }.isEmpty)
    }

    func testPlanMarksTheSpeedRampBurstAndKeepsItsDuration() {
        let photos = (0..<12).map { SelectedPhoto(record: TestFixtures.record(id: "p\($0)"), reason: "action", score: 0.7, suggestedCaption: nil) }
        let intent = BuildIntent(rawText: "gym hype", templateID: TemplateLibrary.hypeCut.id, count: 12, filters: FilterRules(), year: nil, dateStart: nil, dateEnd: nil, tripQuery: nil, customHook: nil, engine: .rules)
        let durations = TemplateLibrary.hypeCut.slotDurations(count: 12)
        let plan = PlanBuilder.makePlan(intent: intent, template: TemplateLibrary.hypeCut, photos: photos, calendar: TestCalendar.utc(), durations: durations)
        XCTAssertNotNil(plan)
        guard let plan else { return }
        let ramped = plan.shots.filter { $0.speedRamp == .actionBurst }
        XCTAssertEqual(ramped.count, 2)
        XCTAssertEqual(plan.shots.map { $0.duration }, durations, "a speed ramp never moves a cut")
        for shot in ramped {
            XCTAssertTrue(shot.reason.contains("speed ramp 1x to 0.5x and back"))
        }
    }
}

final class ColourAndTitleTests: XCTestCase {
    private func photo(id: String, exposure: Double?, warmth: Double?, skin: Bool = false) -> AssetRecord {
        var record = TestFixtures.record(id: id, hasFace: skin, hasPerson: skin)
        if let exposure {
            var tags = record.tags ?? PhotoTags()
            tags.exposure = exposure
            record.tags = tags
        }
        if let warmth {
            record.averageColor = RGBAColor(r: 0.5 + warmth / 2, g: 0.5, b: 0.5 - warmth / 2)
        }
        return record
    }

    func testExposureIsMatchedAcrossNeighboursWithinTheSubtleLimit() {
        let records: [AssetRecord?] = [photo(id: "dark", exposure: 0.2, warmth: nil), photo(id: "mid", exposure: 0.5, warmth: nil), photo(id: "bright", exposure: 0.8, warmth: nil)]
        let adjustments = ColourMatcher.adjustments(records: records, look: .natural)
        XCTAssertEqual(adjustments.count, 3)
        XCTAssertGreaterThan(adjustments[0].brightness, adjustments[1].brightness, "the dark photo is lifted")
        XCTAssertGreaterThan(adjustments[1].brightness, adjustments[2].brightness, "the bright photo is pulled down")
        XCTAssertGreaterThan(adjustments[0].brightness, 0)
        XCTAssertLessThan(adjustments[2].brightness, 0)
        for adjustment in adjustments {
            XCTAssertLessThanOrEqual(abs(adjustment.brightness), ColourMatcher.maximumBrightnessShift + 0.01, "kept subtle")
            XCTAssertLessThan(abs(adjustment.rGain - 1), 0.02, "kept subtle")
            XCTAssertLessThan(abs(adjustment.bGain - 1), 0.02, "kept subtle")
        }
        // Photos without measurements get only the template look.
        let unknown = ColourMatcher.adjustments(records: [nil, nil], look: .warmFilm)
        XCTAssertEqual(unknown[0], unknown[1])
    }

    func testWhiteBalanceIsMatchedAndSkinTonesAreProtected() {
        let cool = photo(id: "cool", exposure: 0.5, warmth: -0.2)
        let warmPhoto = photo(id: "warm", exposure: 0.5, warmth: 0.2)
        let pair = ColourMatcher.adjustments(records: [cool, warmPhoto], look: .natural)
        XCTAssertGreaterThan(pair[0].rGain, pair[0].bGain, "the cool photo is warmed up")
        XCTAssertLessThan(pair[1].rGain, pair[1].bGain, "the warm photo is cooled down")
        XCTAssertLessThanOrEqual(abs(pair[0].rGain - 1), ColourMatcher.maximumWhiteBalanceShift + 0.01)
        // Same data, but with a person in the photo: the correction is smaller.
        let skin = photo(id: "skin", exposure: 0.2, warmth: 0.3, skin: true)
        let plain = photo(id: "plain", exposure: 0.2, warmth: 0.3)
        XCTAssertTrue(ColourMatcher.hasSkin(skin))
        XCTAssertFalse(ColourMatcher.hasSkin(plain))
        let matched = ColourMatcher.adjustments(records: [photo(id: "a", exposure: 0.5, warmth: 0.0), photo(id: "b", exposure: 0.5, warmth: 0.0), skin, plain], look: .natural)
        let skinExposure = matched[2].brightness - ColourLook.natural.brightnessShift
        let plainExposure = matched[3].brightness - ColourLook.natural.brightnessShift
        XCTAssertLessThan(abs(skinExposure), abs(plainExposure), "skin tones take a smaller exposure change")
        let skinCool = matched[2].rGain - ColourLook.natural.rShift - 1
        let plainCool = matched[3].rGain - ColourLook.natural.rShift - 1
        XCTAssertLessThan(abs(skinCool), abs(plainCool), "skin tones are never cooled as much as other photos")
        XCTAssertLessThan(skinCool, 0, "a warm skin photo is still pulled gently toward the reel balance")
    }

    func testEveryTemplateHasItsOwnSubtleLook() {
        var looks: Set<ColourLook> = []
        for template in TemplateLibrary.all {
            looks.insert(template.look)
            XCTAssertEqual(template.look, template.look)
            XCTAssertLessThan(abs(template.look.rShift), 0.02, template.id)
            XCTAssertLessThan(abs(template.look.bShift), 0.02, template.id)
            XCTAssertLessThan(abs(template.look.brightnessShift), 0.02, template.id)
        }
        XCTAssertTrue(looks.contains(.warmFilm))
        XCTAssertTrue(looks.contains(.coolClean))
        XCTAssertTrue(looks.contains(.highContrast))
        XCTAssertEqual(ColourLook.warmFilm.label, "warm film")
        XCTAssertEqual(ColourLook.coolClean.label, "cool clean")
        XCTAssertEqual(ColourLook.highContrast.label, "high contrast")
        XCTAssertGreaterThan(ColourLook.warmFilm.rShift, ColourLook.warmFilm.bShift)
        XCTAssertGreaterThan(ColourLook.coolClean.bShift, ColourLook.coolClean.rShift)
    }

    func testColourAdjustmentChangesPixelsAndNeutralDoesNot() {
        let canvas = CGRect(x: 0, y: 0, width: 1080, height: 1920)
        let base = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(to: canvas)
        let graded = ShotComposer.grade(base, with: TemplateLibrary.goldenHour.grade, colour: ColourAdjustment(rGain: 1.04, gGain: 1.0, bGain: 0.96, brightness: 0.02))
        XCTAssertEqual(graded.extent.width, canvas.width, accuracy: 0.5)
        XCTAssertEqual(graded.extent.height, canvas.height, accuracy: 0.5)
        let context = CIContext(options: [.workingColorSpace: NSNull()])
        let neutral = ShotComposer.grade(base, with: TemplateLibrary.goldenHour.grade, colour: .neutral)
        if let a = context.createCGImage(graded, from: canvas), let b = context.createCGImage(neutral, from: canvas),
           let da = a.dataProvider?.data, let db = b.dataProvider?.data {
            XCTAssertNotEqual(da as Data, db as Data, "the colour match changes the pixels")
        } else {
            XCTFail("Could not render the graded images")
        }
        XCTAssertEqual(ColourAdjustment.neutral.rGain, 1)
        XCTAssertTrue(ColourAdjustment.neutral.isNeutral)
    }

    func testTitlesStayInsideTheTikTokSafeZones() {
        let zone = TextOverlayRenderer.safeZone
        XCTAssertGreaterThanOrEqual(zone.top, 220, "clear of TikTok's top bar")
        XCTAssertGreaterThanOrEqual(zone.left, 40)
        XCTAssertLessThanOrEqual(zone.right, TextOverlayRenderer.canvasWidth * 0.85, "clear of the right-side buttons")
        XCTAssertLessThanOrEqual(zone.bottom, TextOverlayRenderer.canvasHeight * 0.80, "clear of the caption bar")
        XCTAssertEqual(TextOverlayRenderer.safeRight, CGFloat(zone.right), accuracy: 0.01)
        XCTAssertEqual(TextOverlayRenderer.safeBottom, CGFloat(zone.bottom), accuracy: 0.01)
        for style in CaptionStyle.allCases {
            for look in ColourLook.allCases {
                guard let hook = TextOverlayRenderer.hookOverlay(text: "Slow morning light", style: style, look: look) else {
                    XCTFail("No hook for \(style) \(look)")
                    continue
                }
                XCTAssertTrue(zone.contains(x: Double(hook.x), y: Double(hook.y), width: Double(hook.image.width), height: Double(hook.image.height)), "hook \(style.rawValue) \(look.rawValue) leaves the safe zone")
                XCTAssertEqual(hook.y, TextOverlayRenderer.safeTop, accuracy: 0.01)
                guard let caption = TextOverlayRenderer.captionOverlay(text: "nowhere else to be", style: style, look: look) else {
                    XCTFail("No caption for \(style) \(look)")
                    continue
                }
                XCTAssertTrue(zone.contains(x: Double(caption.x), y: Double(caption.y), width: Double(caption.image.width), height: Double(caption.image.height)), "lower third \(style.rawValue) \(look.rawValue) leaves the safe zone")
                XCTAssertLessThanOrEqual(caption.y + CGFloat(caption.image.height), TextOverlayRenderer.safeBottom + 0.5)
            }
        }
    }

    func testTemplateLookDrivesTheTypeScale() {
        let cool = TextOverlayRenderer.hookOverlay(text: "CITY BEAT", style: .clean, look: .coolClean)
        let contrast = TextOverlayRenderer.hookOverlay(text: "CITY BEAT", style: .clean, look: .highContrast)
        XCTAssertNotNil(cool)
        XCTAssertNotNil(contrast)
        XCTAssertGreaterThan(contrast?.image.height ?? 0, cool?.image.height ?? 0, "the high contrast look sets a larger title")
        for template in TemplateLibrary.all {
            XCTAssertNotNil(TextOverlayRenderer.hookOverlay(text: template.hook, style: .bold, look: template.look), template.id)
            if let lower = template.lowerCaption {
                XCTAssertNotNil(TextOverlayRenderer.captionOverlay(text: lower, style: .clean, look: template.look), template.id)
            }
        }
    }
}

final class AudioImportTests: XCTestCase {
    func testFadeInAndFadeOutAreSmooth() {
        let plan = AudioMixPlan(duration: 10, fadeIn: 0.2, fadeOut: 0.5)
        XCTAssertEqual(plan.fadeGain(at: 0), 0, accuracy: 0.0001)
        XCTAssertEqual(plan.fadeGain(at: 0.1), 0.5, accuracy: 0.0001)
        XCTAssertEqual(plan.fadeGain(at: 0.2), 1, accuracy: 0.0001)
        XCTAssertEqual(plan.fadeGain(at: 5), 1, accuracy: 0.0001)
        XCTAssertEqual(plan.fadeGain(at: 9.5), 1, accuracy: 0.0001)
        XCTAssertEqual(plan.fadeGain(at: 9.75), 0.5, accuracy: 0.0001)
        XCTAssertEqual(plan.fadeGain(at: 10), 0, accuracy: 0.0001)
        XCTAssertEqual(plan.fadeGain(at: 12), 0, accuracy: 0.0001)
        XCTAssertEqual(plan.fadeGain(at: -1), 0, accuracy: 0.0001)
    }

    func testMusicIsDuckedUnderTheVoice() {
        let plan = AudioMixPlan(duration: 10, voiceIntervals: [VoiceInterval(start: 3, end: 6)])
        XCTAssertEqual(plan.duckGain(at: 1), plan.musicLevel, accuracy: 0.0001)
        XCTAssertEqual(plan.duckGain(at: 4.5), plan.duckedLevel, accuracy: 0.0001)
        XCTAssertEqual(plan.duckGain(at: 8), plan.musicLevel, accuracy: 0.0001)
        let rampMid = plan.duckGain(at: 3.0)
        XCTAssertLessThan(rampMid, plan.musicLevel)
        XCTAssertGreaterThan(rampMid, plan.duckedLevel)
        XCTAssertTrue(plan.ducksMusic)
        XCTAssertFalse(AudioMixPlan(duration: 10).ducksMusic)
        // The music gain is the duck times the fade.
        let withFade = AudioMixPlan(duration: 10, voiceIntervals: [VoiceInterval(start: 0.0, end: 1.0)])
        XCTAssertEqual(withFade.musicGain(at: 0.5), withFade.duckGain(at: 0.5) * withFade.fadeGain(at: 0.5), accuracy: 0.0001)
        XCTAssertEqual(withFade.voiceGain(at: 0.5), withFade.fadeGain(at: 0.5), accuracy: 0.0001)
        XCTAssertEqual(AudioMixPlan.defaultDuckedLevel, 0.10)
        XCTAssertLessThan(AudioMixPlan.defaultDuckedLevel, AudioMixPlan.defaultMusicLevel)
    }

    func testBeatDetectorFindsTheTempoAndFirstBeatOfASyntheticPulse() {
        let rate = 100.0
        let count = 800
        var envelope = [Double](repeating: 0.02, count: count)
        for index in stride(from: 10, to: count, by: 50) {
            for offset in 0..<3 where index + offset < count { envelope[index + offset] = 1.0 }
        }
        let estimate = AudioBeatDetector.estimate(envelope: envelope, rate: rate)
        XCTAssertNotNil(estimate)
        guard let estimate else { return }
        XCTAssertEqual(estimate.bpm, 120, accuracy: 1.5)
        XCTAssertEqual(estimate.firstBeat, 0.10, accuracy: 0.04)
        XCTAssertGreaterThan(estimate.confidence, 0.2)
        XCTAssertFalse(estimate.onsetTimes.isEmpty)
        XCTAssertNil(AudioBeatDetector.estimate(envelope: [Double](repeating: 0, count: 200), rate: rate), "silence has no beat grid")
        XCTAssertNil(AudioBeatDetector.estimate(envelope: [0.3], rate: rate))
        XCTAssertEqual(AudioBeatDetector.onsetStrength(envelope: [0, 1, 0.2, 0.5]).map { ($0 * 10).rounded() / 10 }, [0, 1, 0, 0.3])
    }

    func testAudioFileAnalyzerReadsARealPulseFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("reelmix-audio-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("pulse.caf")
        let sampleRate = 44100.0
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        do {
            let file = try AVAudioFile(forWriting: url, settings: settings)
            let frames = AVAudioFrameCount(sampleRate * 8.0)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames), let channel = buffer.floatChannelData?[0] else {
                XCTFail("Could not make a test audio buffer")
                return
            }
            buffer.frameLength = frames
            for frame in 0..<Int(frames) {
                channel[frame] = 0.02
            }
            let beatSamples = Int(sampleRate * 0.5)   // 120 BPM
            var position = Int(sampleRate * 0.05)
            while position < Int(frames) - 400 {
                for offset in 0..<400 {
                    channel[position + offset] = Float(0.9 * exp(-Double(offset) / 90.0))
                }
                position += beatSamples
            }
            try file.write(from: buffer)
        }
        let result = try AudioFileAnalyzer.analyze(url: url)
        XCTAssertEqual(result.duration, 8.0, accuracy: 0.15)
        guard let bpm = result.bpm else {
            XCTFail("No tempo detected in a 120 BPM pulse file")
            return
        }
        XCTAssertEqual(bpm, 120, accuracy: 3.0)
        XCTAssertGreaterThanOrEqual(result.firstBeat, 0)
        XCTAssertLessThan(result.firstBeat, 0.6)
        XCTAssertGreaterThan(result.confidence, 0.1)
    }

    func testAudioLibraryCopiesThePickedFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("reelmix-audio-copy-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("my voice memo.m4a")
        let payload = Data([1, 2, 3, 4, 5, 6, 7, 8])
        try payload.write(to: source)
        let imported = try AudioLibrary.importFile(from: source)
        XCTAssertEqual(imported.fileName, "my voice memo.m4a")
        XCTAssertTrue(FileManager.default.fileExists(atPath: imported.url.path))
        XCTAssertEqual(try Data(contentsOf: imported.url), payload)
        XCTAssertEqual(AudioLibrary.url(for: imported.fileName).lastPathComponent, "my voice memo.m4a")
        XCTAssertEqual(AudioImportKind.track.label, "Track I own")
        XCTAssertEqual(AudioImportKind.voiceMemo.label, "Voice memo")
    }

    func testMusicSettingsKeepsTheOldSummaryAndAddsImportedAudio() {
        let plain = MusicSettings(bpm: 120, source: "template beat grid")
        XCTAssertEqual(plain.summaryLine, "120 BPM · template beat grid")
        XCTAssertFalse(plain.hasImportedAudio)
        let imported = MusicSettings(linkOrTrack: "", trackName: "", spotifyKind: nil, spotifyID: nil, bpm: 118, source: "imported audio beat grid", audioFileName: "pulse.caf", audioDuration: 8, audioKind: "track", firstBeat: 0.1, fadeIn: 0.15, fadeOut: 0.45, duckUnderVoice: true, musicLevel: 0.3, duckedLevel: 0.1, audioConfidence: 0.8)
        XCTAssertTrue(imported.hasImportedAudio)
        XCTAssertTrue(imported.summaryLine.contains("imported audio pulse.caf"))
        XCTAssertTrue(imported.summaryLine.contains("118 BPM"))
        XCTAssertEqual(imported.firstBeat, 0.1)
        XCTAssertEqual(imported.fadeOut, 0.45)
    }
}

final class EndingBeatAndABTests: XCTestCase {
    func testEndingCollageLandsItsLastTileOnTheFinalBeatThenHolds() {
        for template in TemplateLibrary.all {
            let endFrames = Int((template.endCardDuration * Double(ReelTemplate.framesPerSecond)).rounded())
            let hold = max(6, Int((Double(endFrames) * 0.26).rounded()))
            let holdStart = endFrames - hold
            let beatFrame = holdStart - 4
            let recipe = EndingRecipe.make(design: template.endingDesign, shotCount: template.shotCount, endFrames: endFrames, lastBeatFrame: beatFrame)
            XCTAssertEqual(recipe.lastLandingFrame, beatFrame, "\(template.id) last tile must land on the final beat")
            XCTAssertLessThanOrEqual(recipe.lastLandingFrame, recipe.holdStartFrame, "\(template.id) lands before the hold")
            XCTAssertTrue(recipe.holdsLastFrame, template.id)
            XCTAssertGreaterThanOrEqual(recipe.tiles.last?.appearsFrame ?? 0, recipe.dissolveFrames, template.id)
            let appears = recipe.tiles.map(\.appearsFrame)
            for index in 1..<appears.count {
                XCTAssertGreaterThan(appears[index], appears[index - 1], "\(template.id) tiles pop in one after another")
            }
            XCTAssertLessThanOrEqual(recipe.textStartFrame, recipe.frames, template.id)
        }
        let late = EndingRecipe.make(design: .grid, shotCount: 8, endFrames: 78, lastBeatFrame: 999)
        XCTAssertLessThanOrEqual(late.lastLandingFrame, late.holdStartFrame, "a beat after the hold still lands before the hold")
        let early = EndingRecipe.make(design: .grid, shotCount: 8, endFrames: 78, lastBeatFrame: 1)
        XCTAssertGreaterThanOrEqual(early.tiles.first?.appearsFrame ?? 0, early.dissolveFrames, "tiles never pop in before the dissolve")
        XCTAssertEqual(late.holdsLastFrame, true)
    }

    func testRendererFindsTheFinalBeatInsideTheEnding() {
        var plan = TestPlans.sample()
        plan.music = MusicSettings(bpm: 120, source: "template beat grid", firstBeat: 0)
        let schedule = ReelRenderer.makeSchedule(for: plan)
        let frame = ReelRenderer.lastBeatFrameInEnding(plan: plan, template: plan.template, schedule: schedule, fps: 30)
        XCTAssertNotNil(frame)
        if let frame {
            let holdStart = schedule.endFrames - max(6, Int((Double(schedule.endFrames) * 0.26).rounded()))
            XCTAssertGreaterThan(frame, 0)
            XCTAssertLessThanOrEqual(frame, holdStart)
            // Every beat is 0.5 s = 15 frames, so the beat frame sits on a 15-frame grid from the ending start.
            let endingStart = Double(schedule.endStart) / 30.0
            let beatTime = endingStart + Double(frame) / 30.0
            let beats = beatTime / 0.5
            XCTAssertEqual(beats, beats.rounded(), accuracy: 0.05, "the landing frame is a real beat of the grid")
        }
        var noGrid = TestPlans.sample()
        noGrid.music = MusicSettings(bpm: 120, source: "x", firstBeat: 100)
        XCTAssertNil(ReelRenderer.lastBeatFrameInEnding(plan: noGrid, template: noGrid.template, schedule: ReelRenderer.makeSchedule(for: noGrid), fps: 30))
    }

    func testArrangementBIsTheSamePhotosInTheOppositeOrder() {
        let photos = (0..<5).map { index in SelectedPhoto(record: TestFixtures.record(id: "photo-\(index)", labels: ["beach", "sky"]), reason: "beach \(index)", score: Double(index) / 10.0, suggestedCaption: nil) }
        let map = Dictionary(uniqueKeysWithValues: photos.map { ($0.record.id, $0.record) })
        let a = Arranger.arrange(photos: photos, records: map, vectors: [:], template: TemplateLibrary.goldenHour)
        let b = Arranger.alternate(photos: photos, records: map, vectors: [:], template: TemplateLibrary.goldenHour)
        XCTAssertEqual(Set(a.photos.map(\.id)), Set(b.photos.map(\.id)), "B uses the same photos")
        XCTAssertEqual(b.photos.map(\.id), Array(a.photos.map(\.id).reversed()), "B reverses the order")
        XCTAssertEqual(b.durations, Array(a.durations.reversed()), "each photo keeps its own shot length")
        XCTAssertEqual(b.bestID, a.bestID)
        XCTAssertNotEqual(a.photos.map(\.id), b.photos.map(\.id))
        XCTAssertEqual(b.photos.count, a.photos.count)
        XCTAssertEqual(Arranger.alternate(photos: photos, records: map, vectors: [:], template: TemplateLibrary.goldenHour), b, "B is deterministic")
    }

    func testPlanBuilderAlternateArrangementRetimesOnTheBeatGrid() {
        let records = ["a", "b", "c", "d"].map { TestFixtures.record(id: $0) }
        let photos = records.map { SelectedPhoto(record: $0, reason: "pick \($0.id)", score: 0.8, suggestedCaption: nil) }
        let map = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) })
        let intent = BuildIntent(rawText: "reel", templateID: TemplateLibrary.goldenHour.id, count: 4, filters: FilterRules(), year: nil, dateStart: nil, dateEnd: nil, tripQuery: nil, customHook: nil, engine: .rules)
        let music = MusicSettings(bpm: 120, source: "template beat grid", firstBeat: 0)
        guard let plan = PlanBuilder.makePlan(intent: intent, template: TemplateLibrary.goldenHour, photos: photos, calendar: TestCalendar.utc(), durations: [1.0, 1.0, 1.0, 1.0], music: music) else {
            XCTFail("No plan")
            return
        }
        let alternate = PlanBuilder.alternateArrangement(of: plan, records: map)
        XCTAssertEqual(alternate.shots.map(\.assetID), Array(plan.shots.map(\.assetID).reversed()))
        XCTAssertEqual(alternate.shots.map(\.duration), Array(plan.shots.map(\.duration).reversed()))
        XCTAssertEqual(alternate.shots[0].reason, "pick d · cut 1, beat 1")
        XCTAssertEqual(alternate.shots[3].reason, "pick a · cut 4, beat 7")
        XCTAssertEqual(alternate.shots.map(\.beatStart), [0, 2, 4, 6])
        XCTAssertEqual(alternate.music, plan.music)
    }

    func testTemplatePreviewsAreRealFramesAndCoverEveryTemplate() {
        for template in TemplateLibrary.all {
            let url = TemplatePreviewStudio.url(for: template)
            XCTAssertEqual(url.pathExtension, "mp4")
            XCTAssertTrue(url.lastPathComponent.hasPrefix(template.id))
        }
        XCTAssertEqual(TemplatePreviewStudio.totalFrames, 24)
        XCTAssertEqual(TemplatePreviewStudio.width, 270)
        XCTAssertEqual(TemplatePreviewStudio.height, 480)
        let frames = TemplatePreviewStudio.sourceFrames(for: TemplateLibrary.goldenHour)
        XCTAssertEqual(frames.first.extent.width, Transitions.canvas.width, accuracy: 1.5)
        XCTAssertEqual(frames.first.extent.height, Transitions.canvas.height, accuracy: 1.5)
        XCTAssertEqual(frames.second.extent.width, Transitions.canvas.width, accuracy: 1.5)
        for index in [0, 5, 9, 10, 11, 12, 18, 23] {
            let image = TemplatePreviewStudio.frame(first: frames.first, second: frames.second, index: index)
            XCTAssertEqual(image.extent.width, Transitions.canvas.width, accuracy: 1.5, "frame \(index)")
            XCTAssertEqual(image.extent.height, Transitions.canvas.height, accuracy: 1.5, "frame \(index)")
        }
        let push = TemplatePreviewStudio.frame(first: frames.first, second: frames.second, index: 0)
        let pull = TemplatePreviewStudio.frame(first: frames.first, second: frames.second, index: 23)
        XCTAssertEqual(push.extent.size, pull.extent.size)
    }
}
