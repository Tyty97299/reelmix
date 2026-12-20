import XCTest
import Foundation
@testable import ReelMix

final class BeatGridTests: XCTestCase {
    func testTemplateBeatGridIsARealTempo() {
        for template in TemplateLibrary.all {
            let bpm = template.beatBPM
            XCTAssertGreaterThanOrEqual(bpm, BeatGrid.minimumBPM, template.id)
            XCTAssertLessThanOrEqual(bpm, BeatGrid.maximumBPM, template.id)
            XCTAssertNotNil(BeatGrid.templateGrid(for: template), template.id)
            XCTAssertEqual(template.beatBPM, 60.0 / template.shotSeconds, accuracy: 0.6, "one default shot is one beat")
        }
        XCTAssertEqual(TemplateLibrary.goldenHour.beatBPM, 69, accuracy: 1.0)
        XCTAssertEqual(TemplateLibrary.hypeCut.beatBPM, 120, accuracy: 1.0)
    }

    func testBeatTimesFallOnTheGrid() {
        let grid = BeatGrid(bpm: 120, firstBeat: 0, duration: 2.0)
        XCTAssertEqual(grid?.beatSeconds ?? 0, 0.5, accuracy: 0.0001)
        let times = grid?.beatTimes ?? []
        XCTAssertEqual(times.count, 5)
        XCTAssertEqual(times[0], 0, accuracy: 0.0001)
        XCTAssertEqual(times[4], 2.0, accuracy: 0.0001)
    }

    func testInvalidTempoIsRejected() {
        XCTAssertNil(BeatGrid(bpm: 20, duration: 5))
        XCTAssertNil(BeatGrid(bpm: 400, duration: 5))
        XCTAssertNotNil(BeatGrid(bpm: 120, duration: 5), "the default first beat is 0")
    }

    func testSnapMovesCutsOntoTheNearestBeat() {
        // 100 BPM = a beat every 0.6 s. Cuts at 0.62 and 1.20 snap to 0.6 and 1.2.
        let snapped = BeatGrid.snap(durations: [0.62, 0.58, 1.20], bpm: 100, tolerance: 0.12)
        XCTAssertEqual(snapped[0], 0.6, accuracy: 0.001)
        XCTAssertEqual(snapped[1], 0.6, accuracy: 0.001)
        XCTAssertEqual(snapped[2], 1.2, accuracy: 0.001)
        var cursor = 0.0
        for duration in snapped.dropLast() {
            cursor += duration
            let beats = cursor / 0.6
            XCTAssertEqual(beats, beats.rounded(), accuracy: 0.001, "cut at \(cursor) lands on a beat")
        }
    }

    func testSnapLeavesCutsThatAreFarFromABeatAlone() {
        let durations = [0.40, 0.40, 1.0]
        let snapped = BeatGrid.snap(durations: durations, bpm: 100, tolerance: 0.06)
        XCTAssertEqual(snapped, durations)
    }

    func testSnapNeverMakesAShotShorterThanTheMinimum() {
        let snapped = BeatGrid.snap(durations: [0.30, 0.30, 1.0], bpm: 100, tolerance: 0.35, minimum: 0.28)
        XCTAssertEqual(snapped.count, 3)
        for duration in snapped {
            XCTAssertGreaterThanOrEqual(duration, 0.28)
        }
    }

    func testSnapLeavesASingleShotAlone() {
        XCTAssertEqual(BeatGrid.snap(durations: [2.0], bpm: 120), [2.0])
        XCTAssertEqual(BeatGrid.snap(durations: [0.8, 0.8], bpm: 30), [0.8, 0.8], "an out-of-range tempo changes nothing")
    }

    func testDefaultTemplateDurationsAlreadyLandOnTheTemplateGrid() {
        for template in TemplateLibrary.all {
            let bpm = template.beatBPM
            let base = template.slotDurations(count: template.shotCount)
            let snapped = BeatGrid.snap(durations: base, bpm: bpm, tolerance: 0.09)
            XCTAssertEqual(snapped.count, base.count, template.id)
            XCTAssertEqual(snapped.reduce(0, +), base.reduce(0, +), accuracy: 0.15, template.id)
            for duration in snapped {
                XCTAssertGreaterThanOrEqual(duration, 0.28, template.id)
            }
        }
    }

    func testSpotifyLinkParsing() {
        let track = SpotifyLink.parse("https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT?si=abc123")
        XCTAssertEqual(track?.kind, "track")
        XCTAssertEqual(track?.id, "4cOdK2wGLETKBW3PvgPWqT")
        let uri = SpotifyLink.parse("spotify:track:4cOdK2wGLETKBW3PvgPWqT")
        XCTAssertEqual(uri?.kind, "track")
        XCTAssertEqual(uri?.id, "4cOdK2wGLETKBW3PvgPWqT")
        let playlist = SpotifyLink.parse("https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M")
        XCTAssertEqual(playlist?.kind, "playlist")
        XCTAssertNil(SpotifyLink.parse("https://example.com/track/4cOdK2wGLETKBW3PvgPWqT"))
        XCTAssertNil(SpotifyLink.parse("just a song name"))
        XCTAssertNil(SpotifyLink.parse(""))
        XCTAssertTrue(SpotifyLink.isSpotify("spotify:album:1DFixLWuPkv3KT3TnV35m3"))
        XCTAssertFalse(SpotifyLink.isSpotify("Golden Hour by JVKE"))
        XCTAssertTrue(SpotifyLink.displayName(for: "https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT").hasPrefix("Spotify track"))
        XCTAssertEqual(SpotifyLink.displayName(for: "Golden Hour by JVKE"), "Golden Hour by JVKE")
    }

    func testMusicSettingsSummaryIsHonest() {
        let grid = MusicSettings(bpm: 120, source: "template beat grid")
        XCTAssertEqual(grid.summaryLine, "120 BPM · template beat grid")
        XCTAssertTrue(grid.isEmpty == false)
        let link = MusicSettings(linkOrTrack: "https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT", trackName: "Spotify track 4cOdK2", spotifyKind: "track", spotifyID: "4cOdK2wGLETKBW3PvgPWqT", bpm: 128, source: "reference video tempo")
        XCTAssertTrue(link.summaryLine.contains("128 BPM"))
        XCTAssertTrue(link.summaryLine.contains("Spotify track 4cOdK2"))
        XCTAssertFalse(MusicSettings().summaryLine.isEmpty)
    }

    func testOldAssetRecordJSONWithoutTagsStillDecodes() throws {
        let record = TestFixtures.record(id: "old", labels: ["beach"], date: TestCalendar.date(2026, 5, 1))
        let data = try JSONEncoder().encode(record)
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        object.removeValue(forKey: "tags")
        let stripped = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(AssetRecord.self, from: stripped)
        XCTAssertNil(decoded.tags)
        XCTAssertEqual(decoded.labels, ["beach"])
        var newer = record
        var tags = PhotoTags()
        tags.subject = .beach
        tags.tagVersion = PhotoTagger.version
        newer.tags = tags
        let round = try JSONDecoder().decode(AssetRecord.self, from: try JSONEncoder().encode(newer))
        XCTAssertEqual(round.tags?.subject, .beach)
        XCTAssertEqual(AssetRecord.currentScannerVersion, 2)
    }

    func testOldBuildIntentJSONWithoutTagWishStillDecodes() throws {
        let intent = BuildIntent(rawText: "beach reel", templateID: "golden-hour", count: 6, filters: FilterRules(), year: nil, dateStart: nil, dateEnd: nil, tripQuery: nil, customHook: nil, engine: .rules)
        let data = try JSONEncoder().encode(intent)
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        object.removeValue(forKey: "tagWish")
        let stripped = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(BuildIntent.self, from: stripped)
        XCTAssertNil(decoded.tagWish)
    }
}
