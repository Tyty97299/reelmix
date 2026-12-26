import XCTest
import Foundation
@testable import MediaPics

/// One fixture image for the selection audit: its real record plus the audit label.
struct AuditItem {
    let id: String
    let category: String
    let isGraphic: Bool
    let record: AssetRecord
}

/// A fixed library of 80 image fixtures: 67 real camera photos (travel, people, night,
/// panorama and scenery) and 13 saved graphics that must never be picked by any album.
enum SelectionAuditFixture {
    static let prompts: [String] = [
        "make an album of 30-50 pictures of my 2026 year",
        "best places i've been in 2026",
        "photos of me and my family",
        "beach photos",
        "my best sunset photos"
    ]

    static let graphicCategories: Set<String> = [
        "app-icon", "bull-logo", "scooter-illustration", "night-wallpaper", "abstract-art", "meme", "settings-screenshot", "screenshot"
    ]

    static let travelCategories: Set<String> = ["beach", "sunset", "skyline", "landmark", "mountain", "night", "panorama", "scenery"]
    static let peopleCategories: Set<String> = ["family-dinner", "selfie-portrait"]

    static let items: [AuditItem] = build()

    private static func is2026(_ record: AssetRecord) -> Bool {
        guard let date = record.creationDate else { return false }
        let year = TestCalendar.utc().component(.year, from: date)
        return year == 2026
    }

    static func fits2026Camera(_ item: AuditItem) -> Bool {
        !item.isGraphic && is2026(item.record)
    }

    private static func real(id: String, category: String, index: Int, date: Date) -> AuditItem {
        var evidence = TagEvidence()
        evidence.hasCameraMetadata = true
        evidence.isPNG = false
        evidence.flatColorShare = 0.10
        evidence.pixelWidth = 3024
        evidence.pixelHeight = 4032
        evidence.creationDate = date
        evidence.sharpness = 0.78
        evidence.exposure = 0.5
        evidence.aestheticsScore = 0.2

        var hasFace = false
        var hasPerson = false
        var placeName: String? = nil
        var area: String? = nil
        var region: String? = nil
        var country: String? = nil
        var countryCode: String? = nil
        var latitude: Double? = nil
        var longitude: Double? = nil

        switch category {
        case "beach":
            evidence.labels = ["beach", "ocean", "sand", "sky", "coast"]
            placeName = "Boca Raton"; area = "Palm Beach County"; region = "Florida"
            country = "United States"; countryCode = "US"
            latitude = 26.368 + Double(index) * 0.003; longitude = -80.128 + Double(index) * 0.003
        case "sunset":
            evidence.labels = ["sunset", "sun", "sky", "horizon", "water"]
            placeName = "Key West"; area = "Monroe County"; region = "Florida"
            country = "United States"; countryCode = "US"
            latitude = 24.555 + Double(index) * 0.003; longitude = -81.780 - Double(index) * 0.003
        case "skyline":
            evidence.labels = ["city", "skyline", "cityscape", "buildings", "sky"]
            placeName = "New York"; area = "New York County"; region = "New York"
            country = "United States"; countryCode = "US"
            latitude = 40.713 + Double(index) * 0.003; longitude = -74.006 + Double(index) * 0.003
        case "landmark":
            evidence.labels = ["landmark", "architecture", "tower", "sky", "travel"]
            placeName = "Paris"; area = "Paris"; region = "Ile-de-France"
            country = "France"; countryCode = "FR"
            latitude = 48.857 + Double(index) * 0.003; longitude = 2.352 + Double(index) * 0.003
        case "mountain":
            evidence.labels = ["mountain", "landscape", "snow", "peak", "sky"]
            placeName = "Denver"; area = "Denver County"; region = "Colorado"
            country = "United States"; countryCode = "US"
            latitude = 39.739 + Double(index) * 0.003; longitude = -104.990 + Double(index) * 0.003
        case "night":
            evidence.labels = ["city", "night", "lights", "skyline", "sky"]
            placeName = "New York"; area = "New York County"; region = "New York"
            country = "United States"; countryCode = "US"
            latitude = 40.713 + Double(min(index, 1)) * 0.001; longitude = -74.006 + Double(min(index, 1)) * 0.001
            if index == 0 {
                evidence.sharpness = 0.80
                evidence.aestheticsScore = 0.35
                evidence.fingerprint = "0000000000000001"
            } else if index == 1 {
                evidence.sharpness = 0.55
                evidence.aestheticsScore = 0.25
                evidence.fingerprint = "0000000000000003"
            } else {
                evidence.sharpness = 0.12
                evidence.motionBlur = true
                evidence.aestheticsScore = 0.10
                evidence.fingerprint = "00000000000000ff"
            }
        case "panorama":
            evidence.labels = ["mountain", "landscape", "sky", "panorama"]
            placeName = "Denver"; area = "Denver County"; region = "Colorado"
            country = "United States"; countryCode = "US"
            latitude = 39.739; longitude = -104.990
            evidence.pixelWidth = 6000
            evidence.pixelHeight = 2000
            evidence.sharpness = 0.80
            evidence.aestheticsScore = 0.35
        case "scenery":
            evidence.labels = ["landscape", "lake", "mountain", "sky"]
            placeName = "Denver"; area = "Denver County"; region = "Colorado"
            country = "United States"; countryCode = "US"
            latitude = 39.739; longitude = -104.990
            evidence.sharpness = 0.80
            evidence.aestheticsScore = 0.30
        case "family-dinner":
            evidence.labels = ["family", "dinner", "food", "meal", "people", "indoor", "smile"]
            evidence.hasFace = true
            evidence.hasPerson = true
            evidence.faceCount = 4
            evidence.aestheticsScore = 0.6
            hasFace = true; hasPerson = true
        case "selfie-portrait":
            evidence.labels = ["selfie", "portrait", "smile", "person"]
            evidence.hasFace = true
            evidence.hasPerson = true
            evidence.faceCount = 1
            evidence.largestFaceArea = 0.24
            evidence.aestheticsScore = 0.6
            hasFace = true; hasPerson = true
        default:
            break
        }

        let tags = PhotoTagger.tags(from: evidence, calendar: TestCalendar.utc())
        let record = TestFixtures.record(id: id,
                                         labels: evidence.labels,
                                         hasFace: hasFace,
                                         hasPerson: hasPerson,
                                         aesthetics: evidence.aestheticsScore,
                                         date: date,
                                         latitude: latitude,
                                         longitude: longitude,
                                         width: evidence.pixelWidth,
                                         height: evidence.pixelHeight,
                                         placeName: placeName,
                                         area: area,
                                         region: region,
                                         country: country,
                                         countryCode: countryCode,
                                         tags: tags)
        return AuditItem(id: id, category: category, isGraphic: false, record: record)
    }

    private static func graphic(id: String,
                                category: String,
                                labels: [String],
                                isPNG: Bool,
                                flat: Double,
                                face: Bool = false,
                                faceCount: Int = 0,
                                ocr: String = "",
                                date: Date) -> AuditItem {
        var evidence = TagEvidence()
        evidence.labels = labels
        evidence.hasCameraMetadata = false
        evidence.isPNG = isPNG
        evidence.isScreenshot = category == "settings-screenshot" || category == "screenshot"
        evidence.flatColorShare = flat
        evidence.ocrText = ocr
        evidence.hasFace = face
        evidence.hasPerson = face
        evidence.faceCount = faceCount
        evidence.pixelWidth = 1200
        evidence.pixelHeight = 1200
        evidence.creationDate = date
        evidence.aestheticsScore = 0.95
        evidence.sharpness = 0.9
        evidence.exposure = 0.5
        evidence.placeName = "Boca Raton"
        evidence.area = "Palm Beach County"
        evidence.region = "Florida"
        evidence.country = "United States"
        var tags = PhotoTagger.tags(from: evidence, calendar: TestCalendar.utc())
        tags.isGraphic = true
        let record = TestFixtures.record(id: id,
                                         labels: labels,
                                         hasFace: face,
                                         hasPerson: face,
                                         isScreenshot: category == "settings-screenshot" || category == "screenshot",
                                         aesthetics: 0.95,
                                         date: date,
                                         latitude: 26.368,
                                         longitude: -80.128,
                                         width: 1200,
                                         height: 1200,
                                         placeName: "Boca Raton",
                                         area: "Palm Beach County",
                                         region: "Florida",
                                         country: "United States",
                                         countryCode: "US",
                                         tags: tags)
        return AuditItem(id: id, category: category, isGraphic: true, record: record)
    }

    private static func build() -> [AuditItem] {
        let counts: [(String, Int)] = [
            ("beach", 10), ("sunset", 10), ("skyline", 5), ("landmark", 4), ("mountain", 4),
            ("family-dinner", 15), ("selfie-portrait", 14),
            ("night", 3), ("panorama", 1), ("scenery", 1)
        ]
        var result: [AuditItem] = []
        var offset = 0
        for (category, count) in counts {
            for index in 0..<count {
                let older: Bool
                switch (category, index) {
                case ("beach", 0), ("beach", 1), ("sunset", 0), ("skyline", 0), ("skyline", 1), ("mountain", 0):
                    older = true
                default:
                    older = false
                }
                let year = older ? 2025 : 2026
                let date = TestCalendar.date(year, 1 + (offset % 11), 1 + (offset % 27), hour: 12)
                result.append(real(id: "real-\(category)-\(index)", category: category, index: index, date: date))
                offset += 1
            }
        }
        let graphics: [(String, String, [String], Bool, Double, Bool, Int, String)] = [
            ("app-icon-0", "app-icon", ["app icon", "logo", "graphic design", "symbol", "gradient"], true, 0.82, false, 0, ""),
            ("app-icon-1", "app-icon", ["app icon", "logo", "graphic design", "symbol", "gradient"], true, 0.80, false, 0, ""),
            ("bull-logo-0", "bull-logo", ["logo", "mascot", "bull", "illustration"], true, 0.66, false, 0, ""),
            ("bull-logo-1", "bull-logo", ["logo", "mascot", "bull", "illustration"], true, 0.64, false, 0, ""),
            ("scooter-0", "scooter-illustration", ["illustration", "cartoon", "girl", "scooter", "person"], false, 0.61, true, 2, ""),
            ("scooter-1", "scooter-illustration", ["illustration", "cartoon", "girl", "scooter", "person"], false, 0.63, true, 2, ""),
            ("night-wallpaper-0", "night-wallpaper", ["wallpaper", "mountain", "night", "sky", "landscape"], true, 0.72, false, 0, ""),
            ("night-wallpaper-1", "night-wallpaper", ["wallpaper", "mountain", "night", "sky", "landscape"], true, 0.74, false, 0, ""),
            ("abstract-art-0", "abstract-art", ["abstract art", "digital art", "pattern", "graphic", "green"], false, 0.69, false, 0, ""),
            ("meme-0", "meme", ["meme", "text", "dog", "funny"], false, 0.52, false, 0, "when the weekend starts"),
            ("settings-0", "settings-screenshot", ["screenshot", "settings", "text", "list"], true, 0.70, false, 0, ""),
            ("settings-1", "settings-screenshot", ["screenshot", "settings", "text", "list"], true, 0.70, false, 0, ""),
            ("screenshot-0", "screenshot", ["screenshot", "beach", "text", "list"], true, 0.70, false, 0, "")
        ]
        for (index, item) in graphics.enumerated() {
            let date = TestCalendar.date(2026, 1 + (index % 11), 1 + ((offset + index) % 27), hour: 12)
            result.append(graphic(id: "graphic-\(item.0)",
                                  category: item.1,
                                  labels: item.2,
                                  isPNG: item.3,
                                  flat: item.4,
                                  face: item.5,
                                  faceCount: item.6,
                                  ocr: item.7,
                                  date: date))
        }
        return result
    }
}

/// v1.0.6 pass: selection audit fixture library, people and faces, wider place names,
/// and cached album open / 5,000-photo scroll speed with signposts.
final class AlbumV106Tests: XCTestCase {
    private let calendar = TestCalendar.utc()
    private let now = TestCalendar.date(2026, 12, 26)

    private func buildAlbum(prompt: String,
                            itemSnapshot: [String: AssetRecord],
                            quantity: AlbumQuantity? = nil) -> (Album, [AlbumPhoto])? {
        let parse = AlbumPromptParser.parse(prompt, now: now, calendar: calendar)
        let chosen = quantity ?? parse.quantity ?? AlbumQuantity(lower: 30, upper: 30)
        let outcome = AlbumBuilder.build(prompt: prompt,
                                         parse: parse,
                                         quantity: chosen,
                                         orientation: .any,
                                         records: itemSnapshot,
                                         progress: TestFixtures.progress(total: itemSnapshot.count, tagged: itemSnapshot.count),
                                         now: now,
                                         calendar: calendar)
        guard case .built(let album, let photos) = outcome else { return nil }
        return (album, photos)
    }

    private func fits(_ item: AuditItem, promptIndex: Int) -> Bool {
        switch promptIndex {
        case 0:
            return SelectionAuditFixture.fits2026Camera(item)
        case 1:
            return SelectionAuditFixture.fits2026Camera(item) && SelectionAuditFixture.travelCategories.contains(item.category)
        case 2:
            return !item.isGraphic && SelectionAuditFixture.peopleCategories.contains(item.category)
        case 3:
            return !item.isGraphic && item.category == "beach"
        case 4:
            return !item.isGraphic && item.category == "sunset"
        default:
            return false
        }
    }

    // MARK: - 1. Selection audit

    func testSelectionAuditFixtureLibraryPrompts() {
        let items = SelectionAuditFixture.items
        XCTAssertEqual(items.count, 80, "the fixture library holds 67 real camera photos and 13 saved graphics")
        XCTAssertEqual(items.filter { !$0.isGraphic }.count, 67)
        XCTAssertEqual(items.filter { $0.isGraphic }.count, 13)
        XCTAssertEqual(Set(items.filter { $0.isGraphic }.map(\.category)), SelectionAuditFixture.graphicCategories)
        let realCategories = Set(items.filter { !$0.isGraphic }.map(\.category))
        XCTAssertEqual(realCategories, SelectionAuditFixture.travelCategories.union(SelectionAuditFixture.peopleCategories))

        let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        let snapshot = TestFixtures.snapshot(items.map(\.record))

        var auditRows: [String] = []
        for (index, prompt) in SelectionAuditFixture.prompts.enumerated() {
            guard let (album, photos) = buildAlbum(prompt: prompt, itemSnapshot: snapshot) else {
                XCTFail("album was blocked for prompt: \(prompt)")
                continue
            }
            XCTAssertFalse(photos.isEmpty, "prompt should pick real photos: \(prompt)")
            // Zero graphics, logos, wallpapers, illustrations, memes or screenshots.
            for photo in photos {
                let item = byID[photo.id]
                XCTAssertNotNil(item)
                XCTAssertFalse(item?.isGraphic ?? true, "graphic picked for '\(prompt)': \(photo.id)")
                XCTAssertFalse(AlbumSelector.isSyntheticGraphic(photo.record), "synthetic graphic picked for '\(prompt)': \(photo.id)")
                XCTAssertTrue(AlbumSelector.isPhotoOnly(photo.record))
                XCTAssertEqual(photo.record.tags?.hasCameraMetadata, true, "every pick must be a real camera photo")
            }
            // At least 80% of each result is a real camera photo that fits the prompt.
            let fitting = photos.filter { photo in
                guard let item = byID[photo.id] else { return false }
                return fits(item, promptIndex: index)
            }.count
            XCTAssertGreaterThanOrEqual(Double(fitting), Double(photos.count) * 0.8,
                                        "prompt '\(prompt)' picked only \(fitting) of \(photos.count) fitting photos")
            // Count line always equals the number of photos shown.
            XCTAssertEqual(album.assetIDs.count, photos.count, "stored count must equal the photos shown")
            XCTAssertEqual(album.targetCount, photos.count, "target count must equal the photos shown")
            XCTAssertFalse(album.unrecognizedQuantity(photos.count), "count line must state the shown photos")
            if let fallback = album.fallbackLine, fallback.contains("Only ") {
                XCTAssertTrue(fallback.contains("Only \(photos.count) of "), "fallback line count must equal photos shown")
            }
            if index == 0 {
                XCTAssertGreaterThanOrEqual(photos.count, 30, "the 30-50 year prompt must pick at least 30 real 2026 photos")
                XCTAssertLessThanOrEqual(photos.count, 50, "the 30-50 year prompt must pick at most 50 photos")
            }

            var breakdown: [String: Int] = [:]
            for photo in photos {
                let category = byID[photo.id]?.category ?? "other"
                breakdown[category, default: 0] += 1
            }
            let mix = breakdown.keys.sorted().map { "\($0) \(breakdown[$0] ?? 0)" }.joined(separator: ", ")
            let reasonLine: String
            if let fallback = album.fallbackLine, !fallback.isEmpty {
                reasonLine = fallback
            } else {
                reasonLine = "All \(photos.count) are real camera photos that fit the prompt (top pick: \(photos.first?.reason ?? "-"))"
            }
            auditRows.append("| \(prompt) | \(photos.count) photos: \(mix) | \(reasonLine.replacingOccurrences(of: "|", with: "/")) |")
        }

        print("MEDIAPICS_SELECTION_AUDIT_BEGIN")
        print("| Prompt | Photos picked | Reason line |")
        print("| --- | --- | --- |")
        for row in auditRows { print(row) }
        print("MEDIAPICS_SELECTION_AUDIT_END")
    }

    // MARK: - 2. People and faces

    private func personRecord(id: String, date: Date, person: String? = nil, aesthetics: Float = 0.5, subject: SubjectKind = .selfie) -> AssetRecord {
        TestFixtures.record(id: id,
                            labels: subject == .group ? ["family", "dinner", "people"] : ["selfie", "portrait", "person"],
                            hasFace: true,
                            hasPerson: true,
                            aesthetics: aesthetics,
                            date: date,
                            tags: TestFixtures.tags(subject: subject,
                                                   subjects: subject == .group ? [.group, .person] : [.selfie, .person],
                                                   peopleCount: subject == .group ? 4 : 1,
                                                   place: nil,
                                                   knownPeople: person.map { [$0] } ?? [],
                                                   faces: subject == .group ? 4 : 1))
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

    func testSamePersonGroupsSharePersonID() {
        let records = [
            personRecord(id: "a", date: TestCalendar.date(2026, 1, 1, hour: 12), subject: .selfie),
            personRecord(id: "b", date: TestCalendar.date(2026, 1, 2, hour: 12), subject: .selfie),
            personRecord(id: "c", date: TestCalendar.date(2026, 1, 3, hour: 12), subject: .selfie),
            personRecord(id: "d", date: TestCalendar.date(2026, 1, 4, hour: 12), subject: .selfie),
            sceneryRecord(id: "s", date: TestCalendar.date(2026, 1, 5, hour: 12))
        ]
        let vectors: [String: [Float]] = [
            "a": [1, 0, 0, 0],
            "b": [1.02, 0.01, 0, 0],
            "c": [0, 1, 0, 0],
            "d": [0.01, 1.01, 0, 0]
        ]
        let grouped = PersonClusterer.groupedRecords(records, faceVectors: vectors)
        let byID = Dictionary(uniqueKeysWithValues: grouped.map { ($0.id, $0) })
        XCTAssertEqual(byID["a"]?.tags?.knownPeople, ["Person 1"])
        XCTAssertEqual(byID["b"]?.tags?.knownPeople, ["Person 1"], "the same person shares the same person id")
        XCTAssertEqual(byID["c"]?.tags?.knownPeople, ["Person 2"])
        XCTAssertEqual(byID["d"]?.tags?.knownPeople, ["Person 2"])
        XCTAssertTrue(byID["s"]?.tags?.knownPeople.isEmpty ?? true, "a photo with no face gets no person id")
    }

    func testPeoplePromptsRankRealPeopleAboveSceneryAndNeverPickGraphicPerson() {
        let people = [
            personRecord(id: "p1a", date: TestCalendar.date(2026, 2, 1, hour: 12), person: "Person 1", aesthetics: 0.6),
            personRecord(id: "p1b", date: TestCalendar.date(2026, 2, 2, hour: 12), person: "Person 1", aesthetics: 0.6, subject: .group),
            personRecord(id: "p2a", date: TestCalendar.date(2026, 2, 3, hour: 12), person: "Person 2", aesthetics: 0.5),
            personRecord(id: "p2b", date: TestCalendar.date(2026, 2, 4, hour: 12), person: "Person 2", aesthetics: 0.5)
        ]
        let scenery = (0..<4).map { sceneryRecord(id: "s\($0)", date: TestCalendar.date(2026, 3, 1 + $0, hour: 12)) }
        let scooter = SelectionAuditFixture.items.first { $0.category == "scooter-illustration" }!.record
        let snapshot = TestFixtures.snapshot(people + scenery + [scooter])

        guard let (_, familyPhotos) = buildAlbum(prompt: "photos of me and my family", itemSnapshot: snapshot, quantity: AlbumQuantity(lower: 6, upper: 6)) else {
            return XCTFail("album was blocked")
        }
        XCTAssertFalse(familyPhotos.contains { $0.id == scooter.id }, "a graphic of a person is never picked")
        for photo in familyPhotos {
            XCTAssertFalse(AlbumSelector.isSyntheticGraphic(photo.record))
        }
        let peopleIDs = Set(people.map(\.id))
        let topIDs = familyPhotos.prefix(4).map(\.id)
        XCTAssertTrue(topIDs.allSatisfy { peopleIDs.contains($0) }, "real photos of people rank above empty scenery")

        guard let (_, namedPhotos) = buildAlbum(prompt: "photos of Person 1", itemSnapshot: snapshot, quantity: AlbumQuantity(lower: 3, upper: 3)) else {
            return XCTFail("album was blocked")
        }
        XCTAssertEqual(Set(namedPhotos.prefix(2).map(\.id)), ["p1a", "p1b"], "photos of the named person rank first")
        XCTAssertFalse(namedPhotos.contains { $0.id == scooter.id })

        let parsedFamily = AlbumPromptParser.parse("photos of me and my family", now: now, calendar: calendar)
        XCTAssertTrue(parsedFamily.peopleFocus)
        XCTAssertFalse(parsedFamily.onlyGroup, "me and my family includes a selfie of me, not only group shots")
        let parsedFriends = AlbumPromptParser.parse("photos of my friends", now: now, calendar: calendar)
        XCTAssertTrue(parsedFriends.peopleFocus)
        let parsedNamed = AlbumPromptParser.parse("photos of Person 1", now: now, calendar: calendar)
        XCTAssertEqual(parsedNamed.personQuery, "Person 1")
    }

    func testExcludeFacesFilterStillExcludesFacesAndPeopleGraphics() {
        let pool = [
            personRecord(id: "face", date: TestCalendar.date(2026, 4, 1, hour: 12), person: "Person 1"),
            sceneryRecord(id: "scenery", date: TestCalendar.date(2026, 4, 2, hour: 12)),
            SelectionAuditFixture.items.first { $0.category == "scooter-illustration" }!.record
        ]
        let result = AlbumSelector.select(records: pool,
                                          rules: AlbumRules(parse: AlbumPromptParser.parse("photos of me and my family, no faces", now: now, calendar: calendar),
                                                            quantity: AlbumQuantity(lower: 5, upper: 5),
                                                            orientation: .any))
        XCTAssertEqual(result.photos.map(\.id), ["scenery"], "the exclude faces filter still keeps every face photo out")
    }

    // MARK: - 3. Place names

    func testPlaceFilterMatchesCityAreaRegionAndCountry() {
        let boca = sceneryRecord(id: "boca", date: TestCalendar.date(2026, 5, 1, hour: 12))
        let keys = TestFixtures.record(id: "keys",
                                       labels: ["beach", "ocean", "sky"],
                                       date: TestCalendar.date(2026, 5, 2, hour: 12),
                                       latitude: 24.555,
                                       longitude: -81.780,
                                       placeName: "Key West",
                                       area: "Monroe County",
                                       region: "Florida",
                                       country: "United States",
                                       tags: TestFixtures.tags(subject: .beach, place: "Key West", area: "Monroe County", region: "Florida"))
        let newYork = TestFixtures.record(id: "nyc",
                                          labels: ["city", "skyline", "sky"],
                                          date: TestCalendar.date(2026, 5, 3, hour: 12),
                                          latitude: 40.713,
                                          longitude: -74.006,
                                          placeName: "New York",
                                          area: "New York County",
                                          region: "New York",
                                          country: "United States",
                                          tags: TestFixtures.tags(subject: .city, place: "New York", area: "New York County", region: "New York"))
        let paris = TestFixtures.record(id: "paris",
                                        labels: ["city", "landmark", "architecture"],
                                        date: TestCalendar.date(2026, 5, 4, hour: 12),
                                        latitude: 48.857,
                                        longitude: 2.352,
                                        placeName: "Paris",
                                        area: "Paris",
                                        region: "Ile-de-France",
                                        country: "France",
                                        tags: TestFixtures.tags(subject: .city, place: "Paris", area: "Paris", region: "Ile-de-France"))
        let labelOnly = TestFixtures.record(id: "label-only",
                                            labels: ["beach", "ocean"],
                                            date: TestCalendar.date(2026, 5, 5, hour: 12),
                                            tags: TestFixtures.tags(subject: .beach, place: nil))

        // The filter checks city, area, region and country, and never a guessed name.
        XCTAssertTrue(PlaceResolver.matches(record: boca, place: "Boca Raton"))
        XCTAssertTrue(PlaceResolver.matches(record: boca, place: "Palm Beach County"))
        XCTAssertTrue(PlaceResolver.matches(record: boca, place: "Florida"))
        XCTAssertTrue(PlaceResolver.matches(record: boca, place: "United States"))
        XCTAssertFalse(PlaceResolver.matches(record: boca, place: "New York"))
        XCTAssertFalse(PlaceResolver.matches(record: labelOnly, place: "Florida"), "a label is never a guessed place name")
        XCTAssertFalse(PlaceResolver.matches(record: labelOnly, place: "Boca Raton"))

        let snapshot = TestFixtures.snapshot([boca, keys, newYork, paris, labelOnly] + SelectionAuditFixture.items.filter { $0.isGraphic }.map(\.record))

        guard let (_, bocaPhotos) = buildAlbum(prompt: "beach in Boca Raton", itemSnapshot: snapshot, quantity: AlbumQuantity(lower: 10, upper: 10)) else {
            return XCTFail("album was blocked")
        }
        XCTAssertEqual(Set(bocaPhotos.map(\.id)), ["boca"], "beach in Boca Raton matches the city and never a graphic")

        guard let (_, floridaPhotos) = buildAlbum(prompt: "photos from Florida", itemSnapshot: snapshot, quantity: AlbumQuantity(lower: 10, upper: 10)) else {
            return XCTFail("album was blocked")
        }
        XCTAssertEqual(Set(floridaPhotos.map(\.id)), ["boca", "keys"], "photos from Florida match the region")

        guard let (_, nyPhotos) = buildAlbum(prompt: "my trip to New York", itemSnapshot: snapshot, quantity: AlbumQuantity(lower: 10, upper: 10)) else {
            return XCTFail("album was blocked")
        }
        XCTAssertEqual(Set(nyPhotos.map(\.id)), ["nyc"], "my trip to New York matches the city and region")
    }

    func testTaggingStoresAreaAndRegionFromReverseGeocode() {
        var evidence = TagEvidence()
        evidence.labels = ["beach", "ocean", "sunset"]
        evidence.hasCameraMetadata = true
        evidence.isPNG = false
        evidence.flatColorShare = 0.1
        evidence.pixelWidth = 3024
        evidence.pixelHeight = 4032
        evidence.creationDate = TestCalendar.date(2026, 7, 4, hour: 19)
        evidence.placeName = "Boca Raton"
        evidence.area = "Palm Beach County"
        evidence.region = "Florida"
        evidence.country = "United States"
        let tags = PhotoTagger.tags(from: evidence, calendar: calendar)
        XCTAssertEqual(tags.placeName, "Boca Raton")
        XCTAssertEqual(tags.area, "Palm Beach County")
        XCTAssertEqual(tags.region, "Florida")
        XCTAssertEqual(tags.country, "United States")
        let place = ResolvedPlace(name: "Boca Raton", country: "United States", countryCode: "US", area: "Palm Beach County", region: "Florida")
        let data = try? JSONEncoder().encode(place)
        let decoded = data.flatMap { try? JSONDecoder().decode(ResolvedPlace.self, from: $0) }
        XCTAssertEqual(decoded?.region, "Florida")
        XCTAssertEqual(decoded?.area, "Palm Beach County")
    }

    // MARK: - 4. Speed

    func testCachedAlbumOpenAndFiveThousandPhotoScrollSignposts() {
        let records: [AssetRecord] = (0..<50).map { (index: Int) -> AssetRecord in
            let id = String(format: "speed-%02d", index)
            let date = TestCalendar.date(2026, 1 + (index % 11), 1 + (index % 27), hour: 12)
            let latitude = 26.368 + Double(index) * 0.01
            let longitude = -80.128 + Double(index) * 0.01
            let tags = TestFixtures.tags(subject: .beach, peopleCount: 0, place: "Boca Raton", area: "Palm Beach County", region: "Florida")
            return TestFixtures.record(id: id,
                                       labels: ["beach", "ocean", "sky"],
                                       aesthetics: Float(index % 5) / 10.0,
                                       date: date,
                                       latitude: latitude,
                                       longitude: longitude,
                                       placeName: "Boca Raton",
                                       area: "Palm Beach County",
                                       region: "Florida",
                                       country: "United States",
                                       tags: tags)
        }
        let snapshot = TestFixtures.snapshot(records)
        let ids = records.map(\.id)
        let album = Album(id: "speed-album",
                          name: "2026 in Photos",
                          prompt: "make an album of 30-50 pictures of my 2026 year",
                          quantityLower: 30,
                          quantityUpper: 50,
                          orientation: .any,
                          assetIDs: ids,
                          coverID: ids.first,
                          targetCount: ids.count,
                          fallbackLine: nil,
                          understoodLine: "30-50 photos · 2026 · Any orientation",
                          createdAt: now,
                          updatedAt: now,
                          remixCount: 0)
        let cache = AlbumOpenCache()
        let cold = cache.photos(for: album, records: snapshot, calendar: calendar)
        XCTAssertFalse(cold.usedCache)
        XCTAssertEqual(cold.photos.count, 50)
        let versionsBefore = records.map { $0.tags?.tagVersion }
        let warm = cache.photos(for: album, records: snapshot, calendar: calendar)
        XCTAssertTrue(warm.usedCache, "the second open of the same 50-photo album comes from cache")
        XCTAssertLessThan(warm.milliseconds, 1000.0, "a cached 50-photo album opens in under 1 second")
        XCTAssertEqual(warm.photos.map(\.id), cold.photos.map(\.id))
        XCTAssertEqual(records.map { $0.tags?.tagVersion }, versionsBefore, "opening an album never re-tags a photo")
        XCTAssertEqual(warm.photos.first?.record.tags?.tagVersion, PhotoTagger.version)

        // An edit changes the album signature, so the cache recomputes once.
        var edited = album
        edited.updatedAt = now.addingTimeInterval(1)
        edited.assetIDs.removeLast()
        let afterEdit = cache.photos(for: edited, records: snapshot, calendar: calendar)
        XCTAssertFalse(afterEdit.usedCache)
        XCTAssertEqual(afterEdit.photos.count, 49)

        // 5,000-photo library: every scroll frame only builds the small visible window.
        let library: [AssetRecord] = (0..<5000).map { (index: Int) -> AssetRecord in
            let id = String(format: "lib-%05d", index)
            let date = now.addingTimeInterval(-Double(index) * 60)
            let tags = TestFixtures.tags(subject: .landscape, peopleCount: 0, fingerprint: nil)
            return TestFixtures.record(id: id,
                                       labels: ["landscape", "sky"],
                                       date: date,
                                       tags: tags)
        }
        let (plan, scroll) = AlbumPerformance.measureScroll(records: library, frames: 240, window: 18, step: 24)
        XCTAssertEqual(plan.orderedIDs.count, 5000)
        XCTAssertEqual(plan.visibleIDs(offset: 0, window: 18).count, 18)
        XCTAssertEqual(plan.visibleIDs(offset: 4990, window: 18).count, 10)
        XCTAssertLessThan(scroll.maxFrameMilliseconds, 16.0, "each scroll frame stays inside a 60 fps frame budget")
        XCTAssertLessThan(scroll.totalMilliseconds, 1000.0, "240 scroll frames on 5,000 photos finish inside 1 second")

        let metrics: [String: Any] = [
            "albumPhotos": 50,
            "albumOpenColdMs": (cold.milliseconds * 1000).rounded() / 1000,
            "albumOpenCachedMs": (warm.milliseconds * 1000).rounded() / 1000,
            "libraryCount": 5000,
            "scrollFrames": scroll.frames,
            "scrollVisiblePerFrame": scroll.visiblePerFrame,
            "scrollTotalMs": (scroll.totalMilliseconds * 1000).rounded() / 1000,
            "scrollMaxFrameMs": (scroll.maxFrameMilliseconds * 1000).rounded() / 1000
        ]
        if let data = try? JSONSerialization.data(withJSONObject: metrics, options: [.sortedKeys]),
           let text = String(data: data, encoding: .utf8) {
            print("MEDIAPICS_SPEED_METRICS \(text)")
        }
    }
}

private extension Album {
    /// True when the header count line would disagree with the photos shown.
    func unrecognizedQuantity(_ shown: Int) -> Bool {
        assetIDs.count != shown || targetCount != shown
    }
}
