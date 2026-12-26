import XCTest
import Foundation
@testable import MediaPics

/// v1.0.8 pass: merging face groups, multi-select album edits, album video looks,
/// per-photo length and export settings, and the 1 / 20 / 200 photo video timeline.
final class AlbumV108Tests: XCTestCase {
    private let calendar = TestCalendar.utc()
    private let now = TestCalendar.date(2026, 12, 26)

    private func personPhoto(id: String, date: Date, person: String, subject: SubjectKind = .selfie, aesthetics: Float = 0.4) -> AssetRecord {
        let labels = subject == .group ? ["family", "dinner", "people", "smile"] : ["selfie", "portrait", "person", "smile"]
        let subjects: [SubjectKind] = subject == .group ? [.group, .person] : [.selfie, .person]
        return TestFixtures.record(id: id,
                                   labels: labels,
                                   hasFace: true,
                                   hasPerson: true,
                                   aesthetics: aesthetics,
                                   date: date,
                                   tags: TestFixtures.tags(subject: subject,
                                                          subjects: subjects,
                                                          peopleCount: subject == .group ? 3 : 1,
                                                          knownPeople: [person],
                                                          faces: subject == .group ? 3 : 1))
    }

    private func scenery(id: String, date: Date) -> AssetRecord {
        TestFixtures.record(id: id,
                            labels: ["landscape", "lake", "sky"],
                            aesthetics: 0.2,
                            date: date,
                            tags: TestFixtures.tags(subject: .landscape, peopleCount: 0))
    }

    private func build(prompt: String, records: [String: AssetRecord], quantity: AlbumQuantity) -> (Album, [AlbumPhoto])? {
        let parse = AlbumPromptParser.parse(prompt, now: now, calendar: calendar)
        let outcome = AlbumBuilder.build(prompt: prompt,
                                         parse: parse,
                                         quantity: quantity,
                                         orientation: .any,
                                         records: records,
                                         progress: TestFixtures.progress(total: records.count, tagged: records.count),
                                         now: now,
                                         calendar: calendar)
        guard case .built(let album, let photos) = outcome else { return nil }
        return (album, photos)
    }

    // MARK: - 1. People merge

    func testMergedGroupsKeepNamedPhotosInPromptsAndReasonLines() async throws {
        let raw = [
            personPhoto(id: "p1-a", date: TestCalendar.date(2026, 3, 1), person: "Person 1", subject: .group),
            personPhoto(id: "p1-b", date: TestCalendar.date(2026, 3, 2), person: "Person 1", subject: .selfie),
            personPhoto(id: "p2-a", date: TestCalendar.date(2026, 3, 3), person: "Person 2", subject: .selfie),
            personPhoto(id: "p2-b", date: TestCalendar.date(2026, 3, 4), person: "Person 2", subject: .group),
            personPhoto(id: "p3-a", date: TestCalendar.date(2026, 3, 5), person: "Person 3", subject: .selfie, aesthetics: 0.9),
            scenery(id: "scenery-1", date: TestCalendar.date(2026, 3, 6)),
            scenery(id: "scenery-2", date: TestCalendar.date(2026, 3, 7))
        ]
        let book = PersonNameBook.merged(names: ["Person 1": "Grandma", "Person 2": "Grandma"],
                                         merges: [:],
                                         primaryID: "Person 1",
                                         secondaryID: "Person 2",
                                         name: "Grandma")
        XCTAssertEqual(book.names["Person 1"], "Grandma")
        XCTAssertNil(book.names["Person 2"], "the merged group has one name under the canonical id")
        XCTAssertEqual(book.merges["Person 2"], "Person 1")
        XCTAssertEqual(PersonNameBook.canonicalID("Person 2", merges: book.merges), "Person 1")

        let merged = PersonNameBook.applying(names: book.names, merges: book.merges, to: raw)
        let snapshot = TestFixtures.snapshot(merged)
        let groups = PersonNameBook.groups(records: merged, names: book.names, merges: book.merges)
        let personOne = try XCTUnwrap(groups.first { $0.id == "Person 1" })
        XCTAssertEqual(personOne.name, "Grandma")
        XCTAssertEqual(personOne.photoCount, 4, "both face groups and all their photos join into one group")
        XCTAssertNil(groups.first { $0.id == "Person 2" }, "the merged group appears once")

        let result = try XCTUnwrap(build(prompt: "photos with Grandma", records: snapshot, quantity: AlbumQuantity(lower: 4, upper: 4)))
        let picked = Set(result.1.map(\.id))
        XCTAssertTrue(picked.isSuperset(of: ["p1-a", "p1-b", "p2-a", "p2-b"]), "the merged group's named photos all stay in the prompt result")
        for photo in result.1 where ["p1-a", "p1-b", "p2-a", "p2-b"].contains(photo.id) {
            XCTAssertTrue(photo.reason.contains("Grandma"), "reason line uses the merged name: \(photo.reason)")
            XCTAssertEqual(photo.record.tags?.knownPeople, ["Person 1"], "the record uses the canonical merged id")
            XCTAssertEqual(photo.record.tags?.knownPersonNames, ["Grandma"])
        }
        if let other = result.1.first(where: { $0.id == "p3-a" }) {
            XCTAssertFalse(other.reason.contains("Grandma"), "an unnamed group is never guessed by name")
        }

        // The merged book survives a relaunch from the local people.json file.
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("mediapics-merge-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PersonNameStore(directoryURL: directory)
        await store.setName("Grandma", for: "Person 1")
        await store.setName("Grandma", for: "Person 2")
        await store.merge(primaryID: "Person 1", secondaryID: "Person 2", name: "Grandma")
        let reloaded = PersonNameStore(directoryURL: directory)
        let savedNames = await reloaded.names()
        let savedMerges = await reloaded.merges()
        XCTAssertEqual(savedNames["Person 1"], "Grandma")
        XCTAssertNil(savedNames["Person 2"])
        XCTAssertEqual(savedMerges["Person 2"], "Person 1")
        let reread = PersonNameBook.applying(names: savedNames, merges: savedMerges, to: raw)
        let rereadByID = Dictionary(uniqueKeysWithValues: reread.map { ($0.id, $0) })
        XCTAssertEqual(rereadByID["p2-a"]?.tags?.knownPersonNames, ["Grandma"])
        XCTAssertEqual(rereadByID["p1-a"]?.tags?.knownPersonNames, ["Grandma"])
        XCTAssertTrue(store.fileURL.path.hasPrefix(directory.path))
        XCTAssertEqual(store.fileURL.lastPathComponent, "people.json")
    }

    func testMergeNeverLosesANameWhenOneGroupWasUnnamed() async throws {
        let kept = PersonNameBook.merged(names: ["Person 1": "Grandma"],
                                         merges: [:],
                                         primaryID: "Person 2",
                                         secondaryID: "Person 1",
                                         name: nil)
        XCTAssertEqual(kept.names["Person 2"], "Grandma", "a name on the secondary group moves to the canonical group")
        XCTAssertNil(kept.names["Person 1"])
        XCTAssertEqual(kept.merges["Person 1"], "Person 2")

        let explicit = PersonNameBook.merged(names: ["Person 1": "Grandma", "Person 2": "Nana"],
                                             merges: [:],
                                             primaryID: "Person 1",
                                             secondaryID: "Person 2",
                                             name: "Grandma")
        XCTAssertEqual(explicit.names["Person 1"], "Grandma")
        XCTAssertNil(explicit.names["Person 2"])

        // A second merge follows an existing alias to the canonical group and keeps one name.
        let chained = PersonNameBook.merged(names: ["Person 2": "Grandma", "Person 3": "Great Grandma"],
                                            merges: ["Person 1": "Person 2"],
                                            primaryID: "Person 3",
                                            secondaryID: "Person 1",
                                            name: nil)
        XCTAssertEqual(chained.merges["Person 2"], "Person 3")
        XCTAssertEqual(chained.merges["Person 1"], "Person 3")
        XCTAssertEqual(chained.names["Person 3"], "Great Grandma")
        XCTAssertNil(chained.names["Person 2"])

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("mediapics-merge-name-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PersonNameStore(directoryURL: directory)
        await store.setName("Grandma", for: "Person 1")
        await store.merge(primaryID: "Person 2", secondaryID: "Person 1", name: nil)
        let reloaded = PersonNameStore(directoryURL: directory)
        let names = await reloaded.names()
        let merges = await reloaded.merges()
        XCTAssertEqual(names["Person 2"], "Grandma", "the name is not lost after a relaunch")
        XCTAssertEqual(merges["Person 1"], "Person 2")
    }

    // MARK: - 2. Multi-select add and remix safety

    func testMultiSelectAddPinsEveryChosenPhotoThroughARemix() throws {
        let beachItems = SelectionAuditFixture.items.filter { $0.category == "beach" }.map(\.record)
        let sunsetItems = SelectionAuditFixture.items.filter { $0.category == "sunset" }.map(\.record)
        let snapshot = TestFixtures.snapshot(beachItems + sunsetItems)
        let built = try XCTUnwrap(build(prompt: "3 beach photos", records: snapshot, quantity: AlbumQuantity(lower: 3, upper: 3)))
        var album = built.0
        XCTAssertEqual(album.assetIDs.count, 3)

        // Long-press selection picks two extra photos from the gallery and adds them to this album.
        let chosen = Array(sunsetItems.prefix(2).map(\.id))
        album = AlbumEditor.adding(album: album, photoIDs: chosen, records: snapshot, now: now)
        XCTAssertEqual(Set(album.pinnedIDs ?? []), Set(chosen), "every hand-added selection is pinned")
        for id in chosen { XCTAssertTrue(album.assetIDs.contains(id)) }

        // A later full remix with a different prompt must never drop a hand-added photo.
        let parse = AlbumPromptParser.parse("2 beach photos", now: now, calendar: calendar)
        let outcome = AlbumBuilder.remix(album: album,
                                         prompt: "2 beach photos",
                                         quantity: AlbumQuantity(lower: 2, upper: 2),
                                         orientation: .any,
                                         records: snapshot,
                                         progress: TestFixtures.progress(total: snapshot.count, tagged: snapshot.count),
                                         now: now.addingTimeInterval(10),
                                         calendar: calendar)
        guard case .built(let remixed, let photos) = outcome else {
            return XCTFail("remix was blocked")
        }
        XCTAssertFalse(parse.text.isEmpty)
        for id in chosen {
            XCTAssertTrue(remixed.assetIDs.contains(id), "a hand-added photo must never be dropped by a remix: \(id)")
            XCTAssertTrue(photos.contains { $0.id == id })
            XCTAssertTrue((remixed.pinnedIDs ?? []).contains(id))
        }
        let data = try JSONEncoder().encode(remixed)
        let decoded = try JSONDecoder().decode(Album.self, from: data)
        XCTAssertEqual(Set(decoded.pinnedIDs ?? []), Set(chosen), "pinned hand-added photos survive relaunch")
    }

    // MARK: - 3. Album video settings and timeline

    func testVideoSettingsDefaultsClampLengthAndExportSizes() {
        let defaults = AlbumVideoSettings()
        XCTAssertEqual(defaults.look, .slowZoom)
        XCTAssertEqual(defaults.secondsPerPhoto, 3.0)
        XCTAssertEqual(defaults.size, .portrait1080)
        XCTAssertEqual(AlbumVideoLook.allCases, [.slowZoom, .softCrossfade, .hardCut])
        XCTAssertEqual(AlbumVideoSize.allCases.map(\.label), ["1080 x 1920", "1080 x 1080"])
        XCTAssertEqual(AlbumVideoSize.portrait1080.pixelWidth, 1080)
        XCTAssertEqual(AlbumVideoSize.portrait1080.pixelHeight, 1920)
        XCTAssertEqual(AlbumVideoSize.square1080.pixelWidth, 1080)
        XCTAssertEqual(AlbumVideoSize.square1080.pixelHeight, 1080)

        let tooShort = AlbumVideoSettings(secondsPerPhoto: 0.1)
        XCTAssertEqual(tooShort.secondsPerPhoto, 1.5, "the per-photo length is clamped to 1.5 s at the low end")
        let tooLong = AlbumVideoSettings(secondsPerPhoto: 99)
        XCTAssertEqual(tooLong.secondsPerPhoto, 5.0, "the per-photo length is clamped to 5 s at the high end")
        let exactShort = AlbumVideoSettings(secondsPerPhoto: 1.5)
        let exactLong = AlbumVideoSettings(secondsPerPhoto: 5.0)
        XCTAssertEqual(exactShort.secondsPerPhoto, 1.5)
        XCTAssertEqual(exactLong.secondsPerPhoto, 5.0)

        let square = AlbumVideoSettings(look: .hardCut, secondsPerPhoto: 4.0, size: .square1080)
        let plan = AlbumVideoPlan(assetIDs: ["a", "b", "c"], settings: square)
        XCTAssertEqual(plan.width, 1080)
        XCTAssertEqual(plan.height, 1080)
        XCTAssertEqual(plan.durationSeconds, 12.0)
        XCTAssertEqual(plan.totalFrames, 360)
        XCTAssertEqual(plan.timeline.look, .hardCut)
        XCTAssertEqual(plan.timeline.framesPerSecond, 30)
    }

    func testVideoTimelineWorksForOneTwentyAndTwoHundredFixturePhotos() {
        let fixturePhotos = SelectionAuditFixture.items.filter { !$0.isGraphic }.map(\.record)
        XCTAssertFalse(fixturePhotos.isEmpty)
        let twoHundred: [AssetRecord] = (0..<200).map { index in
            var record = fixturePhotos[index % fixturePhotos.count]
            record.id = String(format: "video-fixture-%03d", index)
            return record
        }
        let settings = AlbumVideoSettings(look: .slowZoom, secondsPerPhoto: 3.0, size: .portrait1080)

        for count in [1, 20, 200] {
            let ids = twoHundred.prefix(count).map(\.id)
            let timeline = AlbumVideoTimeline(photoCount: ids.count, settings: settings)
            XCTAssertEqual(timeline.totalDuration, Double(count) * 3.0, "\(count) photos at 3 s each")
            XCTAssertEqual(timeline.totalFrames, count * 90, "\(count) photos at 30 fps")
            let first = timeline.frameState(atFrame: 0)
            XCTAssertEqual(first.primaryIndex, 0)
            XCTAssertNil(first.secondaryIndex)
            XCTAssertEqual(first.primaryZoom, 1.0, accuracy: 0.0001, "the video starts cleanly at one photo")
            XCTAssertEqual(timeline.frameState(atFrame: timeline.totalFrames - 1).primaryIndex, count - 1)
            let endState = timeline.frameState(atFrame: timeline.totalFrames - 1)
            XCTAssertNil(endState.secondaryIndex, "the video ends cleanly on the last photo")
            XCTAssertGreaterThan(endState.primaryZoom, 1.0, "slow zoom moves smoothly across the last photo")
            XCTAssertLessThanOrEqual(endState.primaryZoom, 1.0 + AlbumVideoSettings.zoomAmount + 0.0001)

            let hardCut = AlbumVideoTimeline(photoCount: ids.count, settings: AlbumVideoSettings(look: .hardCut, secondsPerPhoto: 1.5))
            XCTAssertEqual(hardCut.totalFrames, count * 45)
            if count > 1 {
                let boundary = hardCut.frameState(atFrame: 44)
                XCTAssertNil(boundary.secondaryIndex, "hard cut never blends two photos")
                XCTAssertEqual(hardCut.frameState(atFrame: 45).primaryIndex, 1)
            }
        }

        // Soft crossfade blends the next photo into the last part of the current slot.
        let crossfade = AlbumVideoTimeline(photoCount: 20, settings: AlbumVideoSettings(look: .softCrossfade, secondsPerPhoto: 3.0))
        XCTAssertGreaterThan(crossfade.transitionDuration, 0)
        let blend = crossfade.frameState(atFrame: 89)
        XCTAssertEqual(blend.primaryIndex, 0)
        XCTAssertEqual(blend.secondaryIndex, 1)
        XCTAssertGreaterThan(blend.secondaryAlpha, 0.0)
        XCTAssertLessThanOrEqual(blend.secondaryAlpha, 1.0)
        XCTAssertEqual(crossfade.frameState(atFrame: 90).primaryIndex, 1)
        XCTAssertEqual(crossfade.frameState(atFrame: crossfade.totalFrames - 1).primaryIndex, 19)
        XCTAssertNil(crossfade.frameState(atFrame: crossfade.totalFrames - 1).secondaryIndex)
    }
}
