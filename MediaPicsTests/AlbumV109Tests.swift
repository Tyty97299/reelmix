import XCTest
import UIKit
import Foundation
@testable import MediaPics

/// v1.0.9 pass: optional title and end card text that fits inside the TikTok middle
/// safe zone, imported music trimmed to the video length with fades and volume, beat
/// detection and beat-snapped photo changes, and both 1080p export sizes.
final class AlbumV109Tests: XCTestCase {
    // MARK: - Text fitting and safe zone

    func testTextStaysInsideTikTokMiddleSafeZoneForPortraitAndSquare() throws {
        for size in AlbumVideoSize.allCases {
            let canvas = CGSize(width: size.pixelWidth, height: size.pixelHeight)
            let safe = AlbumVideoTextLayout.safeRect(canvas: canvas)
            XCTAssertGreaterThanOrEqual(safe.minY, canvas.height * 0.14, "the safe zone stays below the top caption area")
            XCTAssertLessThanOrEqual(safe.maxY, canvas.height * 0.78, "the safe zone stays above the bottom caption and controls")
            XCTAssertLessThanOrEqual(safe.maxX, canvas.width * 0.86, "the safe zone stays clear of the right-side buttons")

            let short = try XCTUnwrap(AlbumVideoTextLayout.overlay(text: "Summer 2026", canvas: canvas, preferredFontSize: 80, isEndCard: false))
            XCTAssertEqual(short.text, "Summer 2026")
            XCTAssertFalse(short.isEndCard)
            XCTAssertTrue(safe.contains(short.rect), "a short title stays inside the middle safe zone")
            XCTAssertGreaterThan(short.fontSize, 30, "a short title uses a large readable size")

            let longWords = "Our long family trip through the mountains, the beach, the city and every sunset we saw together in 2026"
            let long = try XCTUnwrap(AlbumVideoTextLayout.overlay(text: longWords, canvas: canvas, preferredFontSize: 80, isEndCard: false))
            XCTAssertTrue(safe.contains(long.rect), "a long title is still fully inside the middle safe zone, never clipped")
            XCTAssertLessThanOrEqual(long.fontSize, short.fontSize, "a long title never grows past the short title size")
            XCTAssertGreaterThanOrEqual(long.fontSize, 1)

            let endCard = try XCTUnwrap(AlbumVideoTextLayout.overlay(text: "Made with love, Grandma and Grandpa", canvas: canvas, preferredFontSize: 90, isEndCard: true))
            XCTAssertTrue(endCard.isEndCard)
            XCTAssertTrue(safe.contains(endCard.rect), "an end card stays inside the middle safe zone")
            XCTAssertLessThanOrEqual(endCard.text.count, AlbumVideoSettings.maxEndCardLength)

            // Empty text makes no overlay at all.
            XCTAssertNil(AlbumVideoTextLayout.overlay(text: "   ", canvas: canvas, preferredFontSize: 80, isEndCard: false))
            XCTAssertNil(AlbumVideoTextLayout.overlay(text: "\n", canvas: canvas, preferredFontSize: 80, isEndCard: true))
        }
    }

    func testTextIsCappedAndSafeZoneContainsDrawnRectHeight() throws {
        let canvas = CGSize(width: 1080, height: 1920)
        let safe = AlbumVideoTextLayout.safeRect(canvas: canvas)
        let veryLong = String(repeating: "A very long title ", count: 30)
        let overlay = try XCTUnwrap(AlbumVideoTextLayout.overlay(text: veryLong, canvas: canvas, preferredFontSize: 80, isEndCard: false))
        XCTAssertEqual(overlay.text.count, AlbumVideoSettings.maxTitleLength, "the title text is capped at the input limit")
        XCTAssertLessThanOrEqual(overlay.rect.maxY, safe.maxY + 0.5, "the fitted height never runs past the safe zone")
        XCTAssertLessThanOrEqual(overlay.rect.maxX, safe.maxX + 0.5, "the fitted width never runs past the safe zone")
        XCTAssertGreaterThan(overlay.rect.height, 0)

        let settings = AlbumVideoSettings(titleText: veryLong, endCardText: String(repeating: "End ", count: 40))
        XCTAssertEqual(settings.effectiveTitle.count, AlbumVideoSettings.maxTitleLength)
        XCTAssertEqual(settings.effectiveEndCard, String(String(repeating: "End ", count: 40).prefix(AlbumVideoSettings.maxEndCardLength)).trimmingCharacters(in: .whitespaces), "the end card text is capped at the input limit")
    }

    func testEndCardShowsOnlyOnTheLastPhotoAndTitleCanStayOff() {
        let silent = AlbumVideoSettings(look: .slowZoom, secondsPerPhoto: 3.0, size: .portrait1080)
        XCTAssertEqual(silent.effectiveTitle, "")
        XCTAssertEqual(silent.effectiveEndCard, "")
        XCTAssertFalse(silent.hasAudio, "with no audio the video stays silent")
        XCTAssertEqual(silent.syncedBeatCount, 0)

        let withText = AlbumVideoSettings(secondsPerPhoto: 3.0, titleText: "Trip 2026", endCardText: "The End")
        let timeline = AlbumVideoTimeline(photoCount: 3, settings: withText)
        XCTAssertFalse(timeline.isEndCardFrame(0))
        XCTAssertFalse(timeline.isEndCardFrame(timeline.totalFrames / 2))
        XCTAssertTrue(timeline.isEndCardFrame(timeline.totalFrames - 1), "the end card shows on the final photo")
        XCTAssertTrue(timeline.isEndCardFrame(timeline.totalFrames - 30), "the end card shows for the last 1.5 seconds")
    }

    // MARK: - Audio trimming, fades and volume

    func testAudioTrimsToVideoLengthAndFadesInsideTheClip() {
        let plan = AlbumAudioTrimPlan.plan(audioDuration: 45, videoDuration: 12, volume: 0.8, fadeIn: 0.5, fadeOut: 0.8)
        XCTAssertEqual(plan.start, 0, "the track starts at the beginning")
        XCTAssertEqual(plan.duration, 12, "a longer track is trimmed to the video length")
        XCTAssertEqual(plan.fadeIn, 0.5, accuracy: 0.0001)
        XCTAssertEqual(plan.fadeOut, 0.8, accuracy: 0.0001)
        XCTAssertEqual(plan.volume, 0.8, accuracy: 0.0001)
        XCTAssertLessThanOrEqual(plan.fadeIn + plan.fadeOut, plan.duration)

        let short = AlbumAudioTrimPlan.plan(audioDuration: 4, videoDuration: 12, volume: 2.0, fadeIn: 3, fadeOut: 3)
        XCTAssertEqual(short.duration, 4, "a short track is kept and still stops at the video end")
        XCTAssertEqual(short.volume, 1.0, accuracy: 0.0001, "volume is clamped to 100%")
        XCTAssertLessThanOrEqual(short.fadeIn, short.duration / 2 + 0.0001)
        XCTAssertLessThanOrEqual(short.fadeOut, short.duration / 2 + 0.0001)

        let muted = AlbumAudioTrimPlan.plan(audioDuration: 10, videoDuration: 6, volume: -1, fadeIn: 0, fadeOut: 0)
        XCTAssertEqual(muted.duration, 6)
        XCTAssertEqual(muted.volume, 0, accuracy: 0.0001, "volume is clamped to 0%")
        XCTAssertEqual(muted.fadeIn, 0)
        XCTAssertEqual(muted.fadeOut, 0)

        XCTAssertEqual(AlbumAudioTrimPlan.plan(audioDuration: 0, videoDuration: 6, volume: 0.8, fadeIn: 0.5, fadeOut: 0.8).duration, 0)
    }

    // MARK: - Beat detection and beat snapping

    private func clickTrack(duration: Double, bpm: Double, sampleRate: Double) -> [Float] {
        let count = Int(duration * sampleRate)
        let interval = 60.0 / bpm
        var samples = [Float](repeating: 0, count: count)
        for index in 0..<count {
            let time = Double(index) / sampleRate
            let sinceBeat = time.truncatingRemainder(dividingBy: interval)
            if sinceBeat < 0.03 {
                samples[index] = Float(sin(2 * Double.pi * 1000 * sinceBeat) * exp(-sinceBeat * 80) * 0.9)
            }
        }
        return samples
    }

    func testBeatDetectionFindsClickTrackBeatsAndIgnoresSilence() {
        let rate = 44_100.0
        let samples = clickTrack(duration: 8.0, bpm: 120.0, sampleRate: rate)
        let beats = AlbumBeatDetector.detectBeats(samples: samples, sampleRate: rate)
        XCTAssertGreaterThanOrEqual(beats.count, 12, "a 120 BPM click track gives about 16 beats in 8 seconds")
        XCTAssertLessThanOrEqual(beats.count, 17)
        let gaps = zip(beats.dropFirst(), beats).map { $0 - $1 }
        XCTAssertFalse(gaps.isEmpty)
        let averageGap = gaps.reduce(0, +) / Double(gaps.count)
        XCTAssertEqual(averageGap, 0.5, accuracy: 0.08, "120 BPM beats are about half a second apart")
        XCTAssertTrue(beats.allSatisfy { $0 >= 0 && $0 <= 8.0 })

        let silent = [Float](repeating: 0, count: 44_100 * 3)
        XCTAssertTrue(AlbumBeatDetector.detectBeats(samples: silent, sampleRate: rate).isEmpty, "silence has no beats")
        XCTAssertTrue(AlbumBeatDetector.detectBeats(samples: Array(samples.prefix(100)), sampleRate: rate).isEmpty, "a tiny clip has no beats")
    }

    func testBeatDetectionOnTheFixtureWAVFile() async throws {
        let url = try AlbumAudioFixture.makeClickTrack(duration: 6.0, bpm: 120.0)
        defer { try? FileManager.default.removeItem(at: url) }
        let duration = await AlbumBeatDetector.duration(of: url)
        XCTAssertEqual(duration, 6.0, accuracy: 0.2)
        let beats = await AlbumBeatDetector.detectBeats(in: url)
        XCTAssertGreaterThanOrEqual(beats.count, 9, "the real WAV fixture gives beats for the UI test")
        let notes = AlbumVideoSettings(audioURL: url, beatTimes: beats)
        XCTAssertEqual(notes.syncedBeatCount, beats.count)
        XCTAssertTrue(notes.beatSyncLine.contains("Synced"), "the note says the photo changes are synced")
        XCTAssertTrue(notes.beatSyncLine.contains("\(beats.count) beats"), "the note shows the beat count")
    }

    func testPhotoCutsSnapToTheNearestBeatsAndStayInOrder() {
        let beats = [0.48, 1.02, 1.96, 2.51, 3.98, 4.52, 5.49, 7.02]
        let cuts = AlbumBeatSync.photoCuts(secondsPerPhoto: 2.0, photoCount: 4, beats: beats, enabled: true)
        XCTAssertEqual(cuts.count, 5)
        XCTAssertEqual(cuts.first ?? -1, 0)
        XCTAssertEqual(cuts.last ?? -1, 8.0, accuracy: 0.0001, "the video still ends at the full length")
        XCTAssertEqual(cuts[1], 1.96, accuracy: 0.0001, "the first photo change snaps to the beat near 2 s")
        XCTAssertEqual(cuts[2], 3.98, accuracy: 0.0001, "the second photo change snaps to the beat near 4 s")
        for index in 1..<cuts.count {
            XCTAssertGreaterThan(cuts[index], cuts[index - 1], "photo cuts always move forward")
        }
        // Duplicate beats near one target cannot make two photo slots collapse.
        let clustered = AlbumBeatSync.photoCuts(secondsPerPhoto: 1.5, photoCount: 4, beats: Array(repeating: 1.5, count: 20), enabled: true)
        for index in 1..<clustered.count {
            XCTAssertGreaterThan(clustered[index], clustered[index - 1] + 0.0001)
        }
        // No beats or sync off keeps the even timer cuts.
        XCTAssertEqual(AlbumBeatSync.photoCuts(secondsPerPhoto: 2.0, photoCount: 3, beats: [], enabled: true), [0, 2, 4, 6])
        XCTAssertEqual(AlbumBeatSync.photoCuts(secondsPerPhoto: 2.0, photoCount: 3, beats: beats, enabled: false), [0, 2, 4, 6])
    }

    func testBeatSnappedTimelineChangesPhotoOnTheBeatWithoutMusicRemainingSilent() {
        let beats = [0.48, 1.02, 1.96, 2.51, 3.98, 4.52, 5.49, 7.02]
        let music = AlbumVideoSettings(look: .hardCut,
                                       secondsPerPhoto: 2.0,
                                       size: .portrait1080,
                                       audioURL: URL(fileURLWithPath: "/tmp/MediaPics-test-track.wav"),
                                       musicVolume: 0.6,
                                       beatTimes: beats,
                                       beatSyncEnabled: true)
        let timeline = AlbumVideoTimeline(photoCount: 4, settings: music)
        XCTAssertEqual(timeline.totalDuration, 8.0, accuracy: 0.0001)
        XCTAssertEqual(timeline.totalFrames, 240)
        // 1.96 s is frame 58.8, so frame 58 is still photo 1 and frame 60 is photo 2.
        XCTAssertEqual(timeline.frameState(atFrame: 0).primaryIndex, 0)
        XCTAssertEqual(timeline.frameState(atFrame: 58).primaryIndex, 0)
        XCTAssertEqual(timeline.frameState(atFrame: 60).primaryIndex, 1, "the photo changes on the snapped beat, not at 2.0 s")
        XCTAssertEqual(timeline.frameState(atFrame: 120).primaryIndex, 2)
        XCTAssertEqual(timeline.frameState(atFrame: 239).primaryIndex, 3)

        let silent = AlbumVideoSettings(look: .hardCut, secondsPerPhoto: 2.0, beatTimes: beats, beatSyncEnabled: true)
        let silentTimeline = AlbumVideoTimeline(photoCount: 4, settings: silent)
        XCTAssertEqual(silentTimeline.cuts, [0, 2, 4, 6, 8], "with no audio the timeline uses the timer, not beats")
        XCTAssertEqual(silent.syncedBeatCount, 0)
    }

    func testBothExportSizesStayAt1080WithTextAndMusicSettings() {
        let portrait = AlbumVideoSettings(secondsPerPhoto: 3.0, size: .portrait1080, titleText: "Title", endCardText: "End", audioURL: URL(fileURLWithPath: "/tmp/track.m4a"), musicVolume: 0.5, beatTimes: [1.0, 2.0])
        let square = AlbumVideoSettings(secondsPerPhoto: 3.0, size: .square1080, titleText: "Title", endCardText: "End", audioURL: URL(fileURLWithPath: "/tmp/track.m4a"), musicVolume: 0.5, beatTimes: [1.0, 2.0])
        XCTAssertEqual(portrait.size.width, 1080)
        XCTAssertEqual(portrait.size.height, 1920)
        XCTAssertEqual(square.size.width, 1080)
        XCTAssertEqual(square.size.height, 1080)
        XCTAssertEqual(portrait.safeSecondsPerPhoto, 3.0)
        XCTAssertEqual(square.safeSecondsPerPhoto, 3.0)
        XCTAssertEqual(portrait.musicFadeIn, AlbumVideoSettings.defaultFadeInSeconds)
        XCTAssertEqual(portrait.musicFadeOut, AlbumVideoSettings.defaultFadeOutSeconds)
        XCTAssertTrue(portrait.hasAudio)
        XCTAssertFalse(AlbumVideoSettings().hasAudio)
    }
}
