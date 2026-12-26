import XCTest
import Foundation
@testable import MediaPics

/// v1.0.7 pass: hard negative and numeric album filters, local named people,
/// live albums with the "N new" chip, and the 80-image fixture library.
final class AlbumV107Tests: XCTestCase {
    private let calendar = TestCalendar.utc()
    private let now = TestCalendar.date(2026, 12, 26)

    private func build(prompt: String,
                       records: [String: AssetRecord],
                       quantity: AlbumQuantity? = nil) -> (Album, [AlbumPhoto], AlbumPromptParse)? {
        let parse = AlbumPromptParser.parse(prompt, now: now, calendar: calendar)
        let chosen = quantity ?? parse.quantity ?? AlbumQuantity(lower: 30, upper: 30)
        let outcome = AlbumBuilder.build(prompt: prompt,
                                         parse: parse,
                                         quantity: chosen,
                                         orientation: .any,
                                         records: records,
                                         progress: TestFixtures.progress(total: records.count, tagged: records.count),
                                         now: now,
                                         calendar: calendar)
        guard case .built(let album, let photos) = outcome else { return nil }
        return (album, photos, parse)
    }

    private func fixtureSnapshot() -> [String: AssetRecord] {
        TestFixtures.snapshot(SelectionAuditFixture.items.map(\.record))
    }

    private func personPhoto(id: String,
                             date: Date,
                             knownPeople: [String],
                             subject: SubjectKind = .selfie,
                             peopleCount: Int = 1,
                             aesthetics: Float = 0.4) -> AssetRecord {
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
                                                          peopleCount: peopleCount,
                                                          place: nil,
                                                          knownPeople: knownPeople,
                                                          faces: peopleCount))
    }

    private func beachRecord(id: String, date: Date, knownPeople: [String] = [], hasFace: Bool = false, aesthetics: Float = 0.3) -> AssetRecord {
        TestFixtures.record(id: id,
                            labels: hasFace ? ["beach", "people", "smile", "ocean", "sky"] : ["beach", "ocean", "sand", "sky"],
                            hasFace: hasFace,
                            hasPerson: hasFace,
                            aesthetics: aesthetics,
                            date: date,
                            latitude: 26.368,
                            longitude: -80.128,
                            placeName: "Boca Raton",
                            area: "Palm Beach County",
                            region: "Florida",
                            country: "United States",
                            tags: TestFixtures.tags(subject: .beach,
                                                   subjects: hasFace ? [.beach, .person] : [.beach],
                                                   peopleCount: hasFace ? 1 : 0,
                                                   place: "Boca Raton",
                                                   area: "Palm Beach County",
                                                   region: "Florida",
                                                   knownPeople: knownPeople,
                                                   faces: hasFace ? 1 : 0))
    }

    private func sceneryRecord(id: String, date: Date, aesthetics: Float = 0.2) -> AssetRecord {
        TestFixtures.record(id: id,
                            labels: ["beach", "ocean", "sky"],
                            aesthetics: aesthetics,
                            date: date,
                            latitude: 26.368,
                            longitude: -80.128,
                            placeName: "Boca Raton",
                            area: "Palm Beach County",
                            region: "Florida",
                            country: "United States",
                            tags: TestFixtures.tags(subject: .beach, peopleCount: 0, place: "Boca Raton", area: "Palm Beach County", region: "Florida"))
    }

    // MARK: - 1. Negative and numeric filters

    func testNegativeAndNumericPhrasesParseAsHardFilters() {
        let noSelfies = AlbumPromptParser.parse("photos of me and my family, no selfies", now: now, calendar: calendar)
        XCTAssertTrue(noSelfies.noSelfies)
        XCTAssertFalse(noSelfies.onlySelfie)
        XCTAssertTrue(noSelfies.excludedKinds.contains("selfie"))
        XCTAssertEqual(noSelfies.filterNote, "selfies left out")

        let noScreens = AlbumPromptParser.parse("beach photos without screenshots", now: now, calendar: calendar)
        XCTAssertTrue(noScreens.excludedKinds.contains("screenshot"))
        XCTAssertEqual(noScreens.filterNote, "screenshots left out")

        let onlyPeople = AlbumPromptParser.parse("only photos with people", now: now, calendar: calendar)
        XCTAssertTrue(onlyPeople.onlyPeople)
        XCTAssertEqual(onlyPeople.filterNote, "no-people photos left out")

        let fewer = AlbumPromptParser.parse("fewer than 20, just the best", now: now, calendar: calendar)
        XCTAssertEqual(fewer.quantity, AlbumQuantity(lower: 19, upper: 19), "fewer than 20 means at most 19")

        let atMost = AlbumPromptParser.parse("at most 10 photos", now: now, calendar: calendar)
        XCTAssertEqual(atMost.quantity, AlbumQuantity(lower: 10, upper: 10))

        let noBlur = AlbumPromptParser.parse("night photos, no blurry", now: now, calendar: calendar)
        XCTAssertTrue(noBlur.excludedKinds.contains("blurry"))
        let noDuplicates = AlbumPromptParser.parse("night photos, no duplicates", now: now, calendar: calendar)
        XCTAssertTrue(noDuplicates.excludedKinds.contains("duplicate"))
        let noGraphics = AlbumPromptParser.parse("beach photos, no graphics", now: now, calendar: calendar)
        XCTAssertTrue(noGraphics.excludedKinds.contains("graphic"))
    }

    func testNoSelfiesAndNoPeopleAreHardFilters() throws {
        let snapshot = fixtureSnapshot()
        let selfieIDs = Set(SelectionAuditFixture.items.filter { $0.category == "selfie-portrait" }.map(\.id))
        let noSelfies = try XCTUnwrap(build(prompt: "photos of me and my family, no selfies", records: snapshot, quantity: AlbumQuantity(lower: 10, upper: 10)))
        XCTAssertFalse(noSelfies.1.isEmpty)
        for photo in noSelfies.1 {
            XCTAssertFalse(selfieIDs.contains(photo.id), "an excluded selfie can never appear")
            XCTAssertFalse(AlbumSelector.isSelfie(photo.record))
        }
        XCTAssertFalse(noSelfies.0.assetIDs.contains(where: { selfieIDs.contains($0) }))
        XCTAssertEqual(noSelfies.0.countLine, "\(noSelfies.1.count) photos, selfies left out")
        XCTAssertEqual(noSelfies.0.assetIDs.count, noSelfies.1.count)
        if let fallback = noSelfies.0.fallbackLine, fallback.contains("Only ") {
            XCTAssertTrue(fallback.contains("Only \(noSelfies.1.count) of "))
        }

        let onlyPeople = try XCTUnwrap(build(prompt: "only photos with people", records: snapshot, quantity: AlbumQuantity(lower: 5, upper: 5)))
        XCTAssertFalse(onlyPeople.1.isEmpty)
        for photo in onlyPeople.1 {
            XCTAssertTrue(LabelCatalog.containsPerson(photo.record) || photo.record.hasFace, "only photos with people can appear")
        }
        XCTAssertEqual(onlyPeople.0.countLine, "\(onlyPeople.1.count) photos, no-people photos left out")
        let sceneryIDs = Set(SelectionAuditFixture.items.filter { ["scenery", "panorama", "beach", "sunset", "night", "skyline", "landmark", "mountain"].contains($0.category) }.map(\.id))
        XCTAssertFalse(onlyPeople.1.contains { sceneryIDs.contains($0.id) })
    }

    func testScreenshotsGraphicsBlurryAndDuplicatesAreHardFilters() throws {
        let snapshot = fixtureSnapshot()

        let beachNoScreens = try XCTUnwrap(build(prompt: "beach photos without screenshots", records: snapshot, quantity: AlbumQuantity(lower: 5, upper: 5)))
        XCTAssertFalse(beachNoScreens.1.contains { $0.id == "graphic-screenshot-0" })
        XCTAssertFalse(beachNoScreens.1.contains { $0.record.isScreenshot })
        XCTAssertEqual(beachNoScreens.0.countLine, "\(beachNoScreens.1.count) photos, screenshots left out")

        let beachNoGraphics = try XCTUnwrap(build(prompt: "beach photos, no graphics", records: snapshot, quantity: AlbumQuantity(lower: 5, upper: 5)))
        for photo in beachNoGraphics.1 {
            XCTAssertFalse(AlbumSelector.isSyntheticGraphic(photo.record))
            XCTAssertFalse(photo.record.tags?.isGraphic == true)
        }
        XCTAssertEqual(beachNoGraphics.0.countLine, "\(beachNoGraphics.1.count) photos, graphics left out")

        let nightNoBlurry = try XCTUnwrap(build(prompt: "night photos, no blurry", records: snapshot, quantity: AlbumQuantity(lower: 10, upper: 10)))
        let nightIDs = Set(nightNoBlurry.1.map(\.id))
        XCTAssertFalse(nightIDs.contains("real-night-2"), "the blurry night shot is left out")
        XCTAssertTrue(nightIDs.contains("real-night-0"))
        XCTAssertFalse(nightNoBlurry.1.contains { AlbumSelector.isBlurry($0.record) })
        XCTAssertEqual(nightNoBlurry.0.countLine, "\(nightNoBlurry.1.count) photos, blurry photos left out")

        let nightNoDuplicates = try XCTUnwrap(build(prompt: "night photos, no duplicates", records: snapshot, quantity: AlbumQuantity(lower: 10, upper: 10)))
        let dedupedIDs = Set(nightNoDuplicates.1.map(\.id))
        XCTAssertFalse(dedupedIDs.contains("real-night-1"), "the lower scoring burst frame is left out")
        XCTAssertTrue(dedupedIDs.contains("real-night-0"))
        XCTAssertEqual(nightNoDuplicates.0.countLine, "\(nightNoDuplicates.1.count) photos, duplicates left out")

        let fewer = try XCTUnwrap(build(prompt: "fewer than 20, just the best", records: snapshot))
        XCTAssertEqual(fewer.1.count, 19, "fewer than 20 picks at most 19 photos")
        XCTAssertEqual(fewer.0.countLine, "19 photos")
        for photo in fewer.1 {
            XCTAssertFalse(AlbumSelector.isSyntheticGraphic(photo.record))
            XCTAssertTrue(AlbumSelector.isPhotoOnly(photo.record))
        }
        XCTAssertGreaterThanOrEqual(fewer.1.first?.record.aestheticsScore ?? 0, 0.5, "just the best ranks the strongest photos first")
    }

    // MARK: - 2. Name a person once

    func testNamedPersonPhotosRankFirstAndReasonUsesName() throws {
        let raw = [
            personPhoto(id: "grandma-1", date: TestCalendar.date(2026, 3, 1), knownPeople: ["Person 1"], subject: .group, peopleCount: 3, aesthetics: 0.4),
            personPhoto(id: "grandma-2", date: TestCalendar.date(2026, 3, 2), knownPeople: ["Person 1"], subject: .selfie, aesthetics: 0.4),
            personPhoto(id: "leo-beach", date: TestCalendar.date(2026, 3, 3), knownPeople: ["Person 2"], aesthetics: 0.3),
            beachRecord(id: "leo-beach-real", date: TestCalendar.date(2026, 3, 4), knownPeople: ["Person 2"], hasFace: true, aesthetics: 0.3),
            personPhoto(id: "unnamed", date: TestCalendar.date(2026, 3, 5), knownPeople: ["Person 3"], subject: .selfie, aesthetics: 0.9),
            sceneryRecord(id: "scenery-1", date: TestCalendar.date(2026, 3, 6), aesthetics: 0.2),
            sceneryRecord(id: "scenery-2", date: TestCalendar.date(2026, 3, 7), aesthetics: 0.2),
            sceneryRecord(id: "scenery-3", date: TestCalendar.date(2026, 3, 8), aesthetics: 0.2)
        ]
        let names = ["Person 1": "Grandma", "Person 2": "Leo"]
        let records = PersonNameBook.applying(names: names, to: raw)
        let snapshot = TestFixtures.snapshot(records)

        // "photos with Grandma" matches Grandma's photos and puts the name in the reason line.
        let grandma = try XCTUnwrap(build(prompt: "photos with Grandma", records: snapshot, quantity: AlbumQuantity(lower: 3, upper: 3)))
        XCTAssertEqual(grandma.2.personQuery, "Grandma")
        XCTAssertEqual(Set(grandma.1.prefix(2).map(\.id)), ["grandma-1", "grandma-2"], "named person's photos outrank scenery and other faces")
        for photo in grandma.1.prefix(2) {
            XCTAssertTrue(photo.reason.contains("Grandma"), "reason line uses the name: \(photo.reason)")
        }
        if let unnamed = grandma.1.first(where: { $0.id == "unnamed" }) {
            XCTAssertFalse(unnamed.reason.contains("Grandma"), "an unnamed group is never guessed by name: \(unnamed.reason)")
        }
        let unnamedRecord = try XCTUnwrap(snapshot["unnamed"])
        XCTAssertNil(AlbumSelector.matchingPersonName(for: unnamedRecord, query: "Grandma"))

        // "me and Leo at the beach" matches Leo's beach photo first and uses the name in the reason.
        let leoBeach = try XCTUnwrap(build(prompt: "me and Leo at the beach", records: snapshot, quantity: AlbumQuantity(lower: 2, upper: 2)))
        XCTAssertEqual(leoBeach.2.personQuery, "Leo")
        XCTAssertEqual(leoBeach.1.first?.id, "leo-beach-real", "Leo's photo outranks empty beach scenery")
        XCTAssertTrue(leoBeach.1.first?.reason.contains("Leo") ?? false, "reason line uses the name: \(leoBeach.1.first?.reason ?? "-")")
        XCTAssertFalse(leoBeach.1.contains { $0.id == "unnamed" })

        // Rename and forget update matching at once.
        let renamed = PersonNameBook.applying(names: ["Person 1": "Nana"], to: PersonNameBook.applying(names: names, to: raw))
        let renamedByID = Dictionary(uniqueKeysWithValues: renamed.map { ($0.id, $0) })
        XCTAssertEqual(renamedByID["grandma-1"]?.tags?.knownPersonNames, ["Nana"])
        XCTAssertEqual(AlbumSelector.matchingPersonName(for: renamedByID["grandma-1"]!, query: "Nana"), "Nana")
        XCTAssertNil(AlbumSelector.matchingPersonName(for: renamedByID["grandma-1"]!, query: "Grandma"))
        let forgotten = PersonNameBook.applying(names: [:], to: renamed)
        let forgottenByID = Dictionary(uniqueKeysWithValues: forgotten.map { ($0.id, $0) })
        XCTAssertNil(AlbumSelector.matchingPersonName(for: forgottenByID["grandma-1"]!, query: "Nana"))
        XCTAssertEqual(AlbumSelector.matchingPersonName(for: forgottenByID["grandma-1"]!, query: "Person 1"), "Person 1")
    }

    func testPersonNameStoreIsLocalOnlyAndSupportsRenameAndForget() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("mediapics-people-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PersonNameStore(directoryURL: directory)
        await store.setName("Grandma", for: "Person 1")
        var names = await store.names()
        XCTAssertEqual(names["Person 1"], "Grandma")
        XCTAssertTrue(store.fileURL.path.hasPrefix(directory.path), "names live in a local file on this device")
        let raw = try String(contentsOf: store.fileURL, encoding: .utf8)
        XCTAssertTrue(raw.contains("Grandma"))

        // A fresh store reads the same local file, as after a relaunch.
        let reloaded = PersonNameStore(directoryURL: directory)
        var reloadedNames = await reloaded.names()
        XCTAssertEqual(reloadedNames["Person 1"], "Grandma")
        await reloaded.setName("Nana", for: "Person 1")
        reloadedNames = await reloaded.names()
        XCTAssertEqual(reloadedNames["Person 1"], "Nana")
        await reloaded.removeName(for: "Person 1")
        names = await reloaded.names()
        XCTAssertNil(names["Person 1"])

        // The default store path is inside the app's own MediaPics folder, not a network or shared location.
        let defaultStore = PersonNameStore()
        XCTAssertTrue(defaultStore.fileURL.path.contains("/MediaPics/people.json"))
        XCTAssertEqual(defaultStore.fileURL.pathExtension, "json")
    }

    // MARK: - 3. Albums stay live

    func testLiveAlbumAddsNewMatchingPhotoOnOpenAndDismissRestoresAlbum() throws {
        let beachItems = SelectionAuditFixture.items.filter { $0.category == "beach" }.prefix(3).map(\.record)
        let mapBefore = TestFixtures.snapshot(Array(beachItems))
        let built = try XCTUnwrap(build(prompt: "10 beach photos", records: mapBefore, quantity: AlbumQuantity(lower: 10, upper: 10)))
        var album = built.0
        XCTAssertEqual(album.assetIDs.count, 3)
        XCTAssertEqual(album.countLine, "3 photos")
        let originalIDs = album.assetIDs

        // A new matching photo arrives in Photos after the album was built.
        let newBeach = beachRecord(id: "new-beach", date: TestCalendar.date(2026, 12, 20), aesthetics: 0.4)
        var mapAfter = mapBefore
        mapAfter[newBeach.id] = newBeach
        album = AlbumBuilder.refreshLive(album: album, records: mapAfter, now: now.addingTimeInterval(10), calendar: calendar)
        XCTAssertTrue(album.assetIDs.contains("new-beach"), "the new matching photo appears when the album opens")
        XCTAssertEqual(album.assetIDs.count, 4)
        XCTAssertEqual(album.newPhotoIDs, ["new-beach"], "the album shows a 1 new chip")
        XCTAssertEqual(album.countLine, "4 photos", "the count line updates")
        XCTAssertEqual(album.targetCount, 4)

        // Reopening resolves the new photo through the normal album cache.
        let cache = AlbumOpenCache()
        let opened = cache.photos(for: album, records: mapAfter, calendar: calendar)
        XCTAssertEqual(opened.photos.count, 4)
        XCTAssertEqual(opened.photos.last?.id, "new-beach")

        // Dismissing the chip keeps the album as it was before the new photo.
        let kept = AlbumBuilder.dismissNewPhotos(album: album, records: mapAfter, now: now.addingTimeInterval(20), calendar: calendar)
        XCTAssertEqual(kept.assetIDs, originalIDs)
        XCTAssertNil(kept.newPhotoIDs)
        XCTAssertEqual(kept.dismissedNewIDs, ["new-beach"])
        XCTAssertEqual(kept.countLine, "3 photos")
        XCTAssertEqual(kept.targetCount, 3)
        let data = try JSONEncoder().encode(kept)
        let decoded = try JSONDecoder().decode(Album.self, from: data)
        XCTAssertEqual(decoded.dismissedNewIDs, ["new-beach"], "a dismissed new photo stays dismissed after relaunch")

        // The dismissed photo does not come back on the next open.
        let reopened = AlbumBuilder.refreshLive(album: decoded, records: mapAfter, now: now.addingTimeInterval(30), calendar: calendar)
        XCTAssertEqual(reopened.assetIDs, originalIDs)
        XCTAssertNil(reopened.newPhotoIDs)
        XCTAssertFalse(reopened.assetIDs.contains("new-beach"))
    }
}
