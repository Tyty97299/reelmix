import Foundation

/// Hard and soft rules for one album request. Only real records from the index are used.
struct AlbumRules: Sendable {
    var parse: AlbumPromptParse
    var quantity: AlbumQuantity
    var orientation: AlbumOrientation

    var targetUpper: Int { quantity.upper }
    var targetLower: Int { quantity.lower }
}

/// What one album build produced.
struct AlbumSelectionResult: Sendable {
    var photos: [AlbumPhoto]
    var matchedCount: Int
    var targetCount: Int
    /// One plain line that explains why the set is the closest set when there were not enough matches.
    var fallbackLine: String?
}

enum AlbumSelector {
    /// True when an image is a saved graphic: no camera metadata and a synthetic look
    /// (PNG, big flat colour areas, illustration or logo labels, screenshot-like, meme text,
    /// or no faces with a simple flat look). Saved logos, app icons, wallpapers and memes
    /// are never photos and never enter an album.
    static func isSyntheticGraphic(_ record: AssetRecord) -> Bool {
        if record.isScreenshot || record.isDocument { return true }
        guard let tags = record.tags else { return false }
        if tags.isGraphic == true { return true }
        if tags.subject == .screenshot || tags.subject == .document || tags.isScreenRecording || tags.isVideo { return true }
        guard let camera = tags.hasCameraMetadata else { return false }
        if camera { return false }
        let flat = tags.flatColorShare ?? 0
        if tags.isPNG == true { return true }
        if tags.subject == .screenshot { return true }
        if flat >= 0.55 { return true }
        let hasPerson = record.hasFace || record.hasPerson || (tags.faces ?? 0) > 0 || tags.subjects.contains(.person) || tags.subjects.contains(.group) || tags.subjects.contains(.selfie)
        if flat >= 0.34 && !hasPerson { return true }
        return false
    }

    /// True when a scene tag (beach, city, landscape, nature, travel) comes from a real
    /// camera photo: the file has camera metadata and is not a graphic.
    static func hasRealPhotoEvidence(_ record: AssetRecord) -> Bool {
        guard !isSyntheticGraphic(record) else { return false }
        guard let tags = record.tags else { return false }
        return tags.hasCameraMetadata == true
    }

    /// Photos only: videos, screen recordings, screenshots, documents, utility images
    /// and saved graphics never go into an album.
    static func isPhotoOnly(_ record: AssetRecord) -> Bool {
        if record.isVideo { return false }
        if let tags = record.tags {
            if tags.isVideo || tags.isScreenRecording { return false }
            if tags.subject == .video || tags.subject == .screenRecording { return false }
        }
        if record.isScreenshot || record.isDocument || record.isUtility { return false }
        if record.tags?.subject == .screenshot || record.tags?.subject == .document { return false }
        if isSyntheticGraphic(record) { return false }
        return record.pixelWidth > 0 && record.pixelHeight > 0
    }

    // MARK: - Hard filters

    static func passesDate(_ record: AssetRecord, start: Date?, end: Date?) -> Bool {
        if start == nil && end == nil { return true }
        guard let date = record.creationDate else { return false }
        if let start, date < start { return false }
        if let end, date >= end { return false }
        return true
    }

    static func passesPlace(_ record: AssetRecord, place: String?) -> Bool {
        PlaceResolver.matches(record: record, place: place)
    }

    static func isSelfie(_ record: AssetRecord) -> Bool {
        record.tags?.subject == .selfie || record.tags?.subjects.contains(.selfie) == true
    }

    static func isBlurry(_ record: AssetRecord) -> Bool {
        guard let tags = record.tags else { return false }
        if tags.quality.contains(.blurry) || tags.quality.contains(.motionBlur) { return true }
        if tags.motionBlur == true { return true }
        if let sharpness = tags.sharpness, sharpness < 0.28 { return true }
        return false
    }

    /// Hard negative filters: an excluded kind can never appear in the result.
    static func passesExcludedKinds(_ record: AssetRecord, parse: AlbumPromptParse) -> Bool {
        for kind in parse.excludedKinds {
            switch kind {
            case "selfie":
                if isSelfie(record) { return false }
            case "screenshot":
                if record.isScreenshot || record.tags?.subject == .screenshot || record.tags?.subjects.contains(.screenshot) == true { return false }
            case "graphic":
                if isSyntheticGraphic(record) || record.tags?.isGraphic == true { return false }
            case "blurry":
                if isBlurry(record) { return false }
            default:
                break
            }
        }
        return true
    }

    static func passesPeople(_ record: AssetRecord, parse: AlbumPromptParse) -> Bool {
        let hasPerson = LabelCatalog.containsPerson(record) || record.hasFace
        if parse.noPeople && hasPerson { return false }
        if parse.noFaces && LabelCatalog.containsFace(record) { return false }
        if parse.noSelfies && isSelfie(record) { return false }
        if parse.onlySelfie {
            guard record.hasFace else { return false }
            let faceArea = record.tags?.faces ?? record.faceCount
            return faceArea >= 1
        }
        if parse.onlyGroup {
            if let count = record.tags?.peopleCount ?? (record.hasFace ? record.faceCount : nil), count >= 2 { return true }
            return LabelCatalog.matches(record, groupID: "people") && (record.faceCount >= 2)
        }
        if parse.onlyPeople {
            return hasPerson
        }
        return true
    }

    /// Several subject words in one prompt mean any of those scenes ("beach and food"),
    /// while any excluded word always removes a photo.
    static func passesGroups(_ record: AssetRecord, groups: [String], excluded: [String]) -> Bool {
        if !groups.isEmpty && !groups.contains(where: { matchesGroup(record, group: $0) }) { return false }
        for group in excluded where matchesGroup(record, group: group) { return false }
        return true
    }

    /// Matches a scene word against real tags first, then Vision labels and flags.
    /// A landscape, city, beach or travel tag needs real photo evidence: the file must
    /// carry camera metadata and must not be a graphic. Vision labels alone never match
    /// a saved logo, app icon, wallpaper, cartoon or meme.
    static func matchesGroup(_ record: AssetRecord, group: String) -> Bool {
        if isSyntheticGraphic(record) { return false }
        let realPhoto = hasRealPhotoEvidence(record)
        if let tags = record.tags, tags.tagVersion >= PhotoTagger.version {
            guard realPhoto else { return false }
            switch group {
            case "beach": if tags.subjects.contains(.beach) { return true }
            case "food": if tags.subjects.contains(.food) { return true }
            case "pets", "dogs", "cats", "animals":
                if tags.subjects.contains(.animal) {
                    if group == "pets" || group == "animals" { return true }
                    let labels = record.labels.map { LabelCatalog.canonical($0) }
                    if group == "dogs" && labels.contains(where: { $0.contains("dog") || $0.contains("pupp") || $0.contains("canine") }) { return true }
                    if group == "cats" && labels.contains(where: { $0.contains("cat") || $0.contains("kitten") || $0.contains("feline") }) { return true }
                }
            case "night": if tags.subjects.contains(.night) || tags.timeOfDay == .night || tags.timeOfDay == .dusk { return true }
            case "landscape":
                if tags.subjects.contains(.landscape) || tags.subjects.contains(.nature) || tags.subjects.contains(.beach) || tags.subjects.contains(.city) { return true }
            case "nature":
                if tags.subjects.contains(.nature) || tags.subjects.contains(.landscape) || tags.subjects.contains(.beach) { return true }
            case "travel":
                // Real travel evidence: a known place (stored name or GPS coordinates), or a
                // real camera photo whose tags show a place to be: city, beach, landscape,
                // nature, mountains or a known building. Vision's "city" or "landscape" label
                // on its own is not enough without camera metadata.
                let knownPlace = tags.placeName?.isEmpty == false || tags.area?.isEmpty == false || tags.region?.isEmpty == false || tags.country?.isEmpty == false || record.placeName?.isEmpty == false || record.area?.isEmpty == false || record.region?.isEmpty == false || record.hasLocation
                let placeScene = tags.subjects.contains(.city) || tags.subjects.contains(.beach) || tags.subjects.contains(.landscape)
                    || tags.subjects.contains(.nature) || tags.subjects.contains(.night)
                let landmark = LabelCatalog.matches(record, groupID: "architecture")
                    || LabelCatalog.matches(record, groupID: "travel")
                if knownPlace { return true }
                if placeScene || landmark { return true }
            case "architecture":
                if LabelCatalog.matches(record, groupID: "architecture") { return true }
            case "sunset":
                return tags.timeOfDay == .sunset || tags.timeOfDay == .goldenHour || tags.mood == .warm
            case "mountains":
                if LabelCatalog.matches(record, groupID: "mountains") { return true }
            case "minimal":
                if LabelCatalog.matches(record, groupID: "minimal") { return true }
            case "action":
                if tags.mood == .energetic || LabelCatalog.matches(record, groupID: "action") { return true }
            default: break
            }
        }
        // Tag sets from an older scan or no tags: scene groups still need real camera evidence.
        if record.tags != nil && !realPhoto { return false }
        if LabelCatalog.group(id: group) != nil { return LabelCatalog.matches(record, groupID: group) }
        if group == "pets" { return LabelCatalog.matches(record, groupID: "animals") }
        if group == "travel", let tags = record.tags, tags.hasCameraMetadata == true {
            return LabelCatalog.matches(record, groupID: "travel")
        }
        return false
    }

    // MARK: - Named people

    /// Display names for the recurring face ids on a photo, in the same order as `knownPeople`.
    static func personDisplayNames(_ record: AssetRecord) -> [String] {
        guard let tags = record.tags else { return [] }
        let ids = tags.knownPeople
        let names = tags.knownPersonNames ?? []
        return ids.enumerated().map { index, id in
            if index < names.count, !names[index].isEmpty { return names[index] }
            return id
        }
    }

    /// The local display name when a prompt asks for a named person, or nil when the
    /// person is not known. An unnamed face group is never guessed by name.
    static func matchingPersonName(for record: AssetRecord, query: String?) -> String? {
        guard let query = query?.trimmingCharacters(in: .whitespacesAndNewlines), !query.isEmpty else { return nil }
        let needle = query.lowercased()
        let ids = record.tags?.knownPeople ?? []
        let names = personDisplayNames(record)
        for (index, id) in ids.enumerated() {
            let display = index < names.count ? names[index] : id
            let idMatch = id.lowercased() == needle || id.lowercased().contains(needle) || needle.contains(id.lowercased())
            let nameMatch = !display.isEmpty && (display.lowercased() == needle || display.lowercased().contains(needle) || needle.contains(display.lowercased()))
            if idMatch || nameMatch { return display.isEmpty ? id : display }
        }
        for name in names where !name.isEmpty && (name.lowercased().contains(needle) || needle.contains(name.lowercased())) {
            return name
        }
        return nil
    }

    // MARK: - Scoring

    static func score(_ record: AssetRecord, parse: AlbumPromptParse, groups: [String]) -> Double {
        let aesthetics = max(0, min(1, (Double(record.aestheticsScore) + 1.0) / 2.0))
        var value = aesthetics * 0.40
        let tags = record.tags
        if let tags, tags.tagVersion >= PhotoTagger.version {
            // Score every candidate photo for real quality: sharpness, exposure, faces
            // with eyes open, no motion blur and no heavy text overlay.
            value += PhotoScorer.qualityScore(record) * 0.22
            if let mood = parse.mood {
                if tags.mood == mood { value += 0.16 }
                else if tags.mood == .warm && mood == .calm { value += 0.06 }
            }
            var hits = 0
            for group in groups where matchesGroup(record, group: group) { hits += 1 }
            if !groups.isEmpty { value += 0.22 * Double(hits) / Double(groups.count) }
            if parse.onlySelfie && tags.subject == .selfie { value += 0.12 }
            if parse.onlyGroup && tags.subject == .group { value += 0.12 }
            if parse.onlyPeople && (tags.subjects.contains(.person) || tags.subjects.contains(.group) || tags.subjects.contains(.selfie)) { value += 0.08 }
        } else {
            var hits = 0
            for group in groups where matchesGroup(record, group: group) { hits += 1 }
            if !groups.isEmpty { value += 0.22 * Double(hits) / Double(groups.count) }
        }
        // A prompt about me, my family, my friends or a named person ranks real photos of
        // people above empty scenery. A named person whose id is known ranks highest.
        let peoplePrompt = parse.peopleFocus || parse.personQuery != nil || parse.onlyPeople || parse.onlySelfie || parse.onlyGroup
        if peoplePrompt {
            let tags = record.tags
            let personSubject = tags?.subject == .person || tags?.subject == .group || tags?.subject == .selfie
                || tags?.subjects.contains(.person) == true || tags?.subjects.contains(.group) == true || tags?.subjects.contains(.selfie) == true
            let realPerson = !isSyntheticGraphic(record) && (record.hasFace || record.hasPerson || personSubject || (tags?.peopleCount ?? 0) > 0)
            if realPerson { value += 0.55 } else { value -= 0.15 }
            if matchingPersonName(for: record, query: parse.personQuery) != nil {
                value += 0.25
            }
        }
        // A places or travel prompt ranks outdoor scenes, sunlight, water and skylines high
        // and portraits, people and baby photos lower.
        if groups.contains("travel") || groups.contains("places") {
            let labels = record.labels.map { LabelCatalog.canonical($0) }
            let sceneWords = ["skyline", "landmark", "waterfront", "sunset", "sunrise", "water", "ocean", "sea", "beach", "mountain", "cityscape", "sky", "coast", "harbor", "bridge"]
            var bonus = 0.0
            if let tags {
                if tags.subjects.contains(.beach) || tags.subjects.contains(.city) || tags.subjects.contains(.landscape) { bonus += 0.10 }
                if tags.subjects.contains(.nature) { bonus += 0.06 }
                if tags.timeOfDay == .sunset || tags.timeOfDay == .goldenHour || tags.timeOfDay == .dawn { bonus += 0.08 }
                if tags.weather == .indoor || tags.subject == .indoor { bonus -= 0.08 }
                if tags.subject == .selfie || tags.subject == .group || tags.subjects.contains(.person) { bonus -= 0.14 }
                if tags.subjects.contains(.food) { bonus -= 0.05 }
            }
            if labels.contains(where: { label in sceneWords.contains(where: { label.contains($0) }) }) { bonus += 0.06 }
            let peopleWords = ["portrait", "person", "people", "baby", "toddler", "child", "kid", "family", "selfie", "face", "smile", "bride", "groom"]
            if labels.contains(where: { label in peopleWords.contains(where: { label.contains($0) }) }) { bonus -= 0.10 }
            if record.hasFace || record.hasPerson { bonus -= 0.10 }
            value += bonus
        }
        return value
    }

    static func reason(for record: AssetRecord, parse: AlbumPromptParse) -> String {
        if let tags = record.tags, tags.tagVersion >= PhotoTagger.version {
            var parts: [String] = []
            if tags.subject != .unknown && tags.subject != .other {
                parts.append(tags.subject.label)
            } else if let label = LabelCatalog.readableLabels(record, limit: 1).first {
                parts.append(label)
            } else {
                parts.append("photo")
            }
            if tags.timeOfDay != .unknown && tags.timeOfDay != .midday { parts.append(tags.timeOfDay.label) }
            if let sharpness = tags.sharpnessWord { parts.append(sharpness) }
            if let people = tags.peopleCount {
                if people == 0 { parts.append("no people") }
                else if people == 1 { parts.append("1 person") }
                else { parts.append("\(people) people") }
            }
            if parts.count == 1 { parts.append("clear photo") }
            var reasonParts = Array(parts.prefix(4))
            if let name = matchingPersonName(for: record, query: parse.personQuery), !reasonParts.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
                reasonParts.insert(name, at: 0)
                reasonParts = Array(reasonParts.prefix(4))
            }
            return reasonParts.joined(separator: ", ")
        }
        var parts: [String] = []
        if let label = LabelCatalog.readableLabels(record, limit: 1).first { parts.append(label) }
        else if record.hasFace { parts.append("portrait") }
        else if record.hasPerson { parts.append("people") }
        else if record.hasAnimal { parts.append("pet") }
        else { parts.append("photo") }
        if let people = record.tags?.peopleCount {
            parts.append(people == 0 ? "no people" : (people == 1 ? "1 person" : "\(people) people"))
        }
        var reasonParts = Array(parts.prefix(3))
        if let name = matchingPersonName(for: record, query: parse.personQuery), !reasonParts.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            reasonParts.insert(name, at: 0)
            reasonParts = Array(reasonParts.prefix(3))
        }
        return reasonParts.joined(separator: ", ")
    }

    // MARK: - Selection

    private static func unique(_ values: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for value in values where seen.insert(value).inserted { result.append(value) }
        return result
    }

    struct Candidate {
        var record: AssetRecord
        var score: Double
    }

    /// Records ranked by the full score (prompt fit plus photo quality), best first.
    static func rankedCandidates(_ records: [AssetRecord], parse: AlbumPromptParse, groups: [String]) -> [AssetRecord] {
        ranked(records, parse: parse, groups: groups).map(\.record)
    }

    private static func ranked(_ records: [AssetRecord], parse: AlbumPromptParse, groups: [String]) -> [Candidate] {
        records.map { Candidate(record: $0, score: score($0, parse: parse, groups: groups)) }
            .sorted { lhs, rhs in
                if abs(lhs.score - rhs.score) > 0.000_001 { return lhs.score > rhs.score }
                let lDate = lhs.record.creationDate ?? .distantPast
                let rDate = rhs.record.creationDate ?? .distantPast
                if lDate != rDate { return lDate > rDate }
                return lhs.record.id < rhs.record.id
            }
    }

    /// True when two photos are a burst pair or near-identical frames: an almost identical
    /// fingerprint at any time, or close in time with a similar fingerprint or the same spot.
    static func isBurstOrNearDuplicate(_ lhs: AssetRecord, _ rhs: AssetRecord, vectors: [String: [Float]]) -> Bool {
        let lPrint = lhs.tags?.fingerprint
        let rPrint = rhs.tags?.fingerprint
        let printDistance: Int? = {
            guard let lPrint, let rPrint, lPrint != rPrint else { return nil }
            return ImageQuality.hamming(lPrint, rPrint)
        }()
        // Near-identical frames: an almost identical 64-bit fingerprint. Distinct scenes,
        // and photos taken with a fast shutter in the same second, stay separate.
        if let printDistance, printDistance <= 4 { return true }
        // Burst: close in time AND visually close (or the same spot), so different scenes
        // imported at the same moment are never collapsed into one.
        if let lDate = lhs.creationDate, let rDate = rhs.creationDate, abs(lDate.timeIntervalSince(rDate)) <= 3.0 {
            if let printDistance, printDistance <= 10 { return true }
            let lVector = vectors[lhs.id]
            let rVector = vectors[rhs.id]
            if let lVector, let rVector,
               let vectorDistance = PhotoSelectorMath.featureDistance(lVector, rVector),
               let printDistance, printDistance <= 16, vectorDistance < 0.25 {
                return true
            }
            if lhs.hasLocation && rhs.hasLocation,
               let lc = lhs.coordinate, let rc = rhs.coordinate,
               abs(lc.latitude - rc.latitude) < 0.001, abs(lc.longitude - rc.longitude) < 0.001 {
                return true
            }
        }
        return false
    }

    /// Collapses burst and near-identical shots into one, keeping the highest scoring photo.
    static func collapseBursts(_ sorted: [AssetRecord], existing: [AssetRecord] = [], vectors: [String: [Float]]) -> [AssetRecord] {
        var kept: [AssetRecord] = []
        func isDuplicate(_ candidate: AssetRecord) -> Bool {
            for other in existing where isBurstOrNearDuplicate(candidate, other, vectors: vectors) { return true }
            for other in kept where isBurstOrNearDuplicate(candidate, other, vectors: vectors) { return true }
            return false
        }
        for candidate in sorted where !isDuplicate(candidate) {
            kept.append(candidate)
        }
        return kept
    }

    /// Collapses bursts, then keeps the highest scoring photos up to the limit.
    static func collapseAndPick(_ candidates: [AssetRecord], limit: Int, existing: [AssetRecord] = [], vectors: [String: [Float]]) -> [AssetRecord] {
        let unique = collapseBursts(candidates, existing: existing, vectors: vectors)
        return Array(unique.prefix(max(0, limit)))
    }

    /// Highest scoring photos for a follow-up prompt, excluding the album's current photos.
    static func extraPhotos(matching records: [AssetRecord], parse: AlbumPromptParse, groups: [String], limit: Int, existing: [AssetRecord], vectors: [String: [Float]]) -> [AssetRecord] {
        let rankedRecords = ranked(records, parse: parse, groups: groups).map(\.record)
        return collapseAndPick(rankedRecords, limit: limit, existing: existing, vectors: vectors)
    }

    private static func pick(_ candidates: [Candidate], limit: Int, parse: AlbumPromptParse, vectors: [String: [Float]]) -> [AssetRecord] {
        collapseAndPick(candidates.map(\.record), limit: limit, vectors: vectors)
    }

    /// All records that pass every hard filter and duplicate rule. Used by album build
    /// and by the live album refresh so both apply the same negative and numeric filters.
    static func matchingRecords(records: [AssetRecord], rules: AlbumRules, featureVectors: [String: [Float]] = [:]) -> [AssetRecord] {
        let parse = rules.parse
        let groups = parse.subjectGroups
        let excluded = parse.excludedGroups
        // Sort by id first so the result never depends on dictionary order.
        let photoRecords = records.filter { isPhotoOnly($0) }.sorted { $0.id < $1.id }
        let passing = photoRecords.filter { record in
            if !rules.orientation.matches(record) { return false }
            if !passesDate(record, start: parse.dateStart, end: parse.dateEnd) { return false }
            if !passesPlace(record, place: parse.place) { return false }
            if !passesPeople(record, parse: parse) { return false }
            if !passesExcludedKinds(record, parse: parse) { return false }
            if !passesGroups(record, groups: groups, excluded: excluded) { return false }
            return true
        }
        if parse.excludedKinds.contains("duplicate") {
            let rankedRecords = ranked(passing, parse: parse, groups: groups).map(\.record)
            let kept = collapseBursts(rankedRecords, vectors: featureVectors)
            let keepIDs = Set(kept.map(\.id))
            return passing.filter { keepIDs.contains($0.id) }
        }
        return passing
    }

    /// Runs the rules. Every filter is a hard rule: the album holds only matching photos.
    /// When fewer photos match than the requested lower bound, the matches are returned as
    /// the closest set with one plain line that says why.
    static func select(records: [AssetRecord], rules: AlbumRules, featureVectors: [String: [Float]] = [:]) -> AlbumSelectionResult {
        let parse = rules.parse
        let groups = parse.subjectGroups
        let excluded = parse.excludedGroups

        _ = groups
        _ = excluded
        let matching = matchingRecords(records: records, rules: rules, featureVectors: featureVectors)

        // Every filter is a hard rule: the album holds only photos that pass them. A filter
        // with zero matches gives an empty album with one plain line, never unrelated photos.
        let sorted = ranked(matching, parse: parse, groups: groups)
        let target = min(rules.targetUpper, sorted.count)
        let picked = pick(sorted, limit: target, parse: parse, vectors: featureVectors)
        let ordered = order(picked, parse: parse)
        let photos = ordered.enumerated().map { offset, record in
            AlbumPhoto(record: record,
                       reason: reason(for: record, parse: parse),
                       score: score(record, parse: parse, groups: groups),
                       caption: captionLine(for: record, parse: parse, albumRecords: ordered, index: offset))
        }
        // The header count, the stored count, the fallback line and the photo list all use
        // the same number: the photos that are actually in the album.
        let count = photos.count
        var fallbackLine: String? = nil
        if count == 0 {
            fallbackLine = "No photos match \(requestWords(rules)) yet, so this album is empty. Try a different prompt."
        } else if count < rules.targetLower {
            fallbackLine = "Only \(count) of \(rules.targetLower) photos match \(requestWords(rules)), so this is the closest set: the \(count) matching photos."
        }
        return AlbumSelectionResult(photos: photos, matchedCount: sorted.count, targetCount: count, fallbackLine: fallbackLine)
    }

    private static func requestWords(_ rules: AlbumRules) -> String {
        var parts: [String] = []
        let parse = rules.parse
        if !parse.dateWords.isEmpty { parts.append(parse.dateWords.joined(separator: " ")) }
        if let place = parse.place, !place.isEmpty { parts.append(place) }
        if !parse.subjectWords.isEmpty { parts.append(parse.subjectWords.joined(separator: ", ")) }
        if let moodWord = parse.moodWord, !moodWord.isEmpty { parts.append("\(moodWord) mood") }
        if rules.orientation != .any { parts.append("\(rules.orientation.label.lowercased()) photos") }
        if parts.isEmpty { return "the prompt" }
        return "your request (" + parts.joined(separator: " · ") + ")"
    }

    /// Day and place key used to group photos in the default order.
    static func placeKey(_ record: AssetRecord) -> String {
        let name = (record.placeName ?? record.tags?.placeName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let country = (record.country ?? record.tags?.country ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let combined = [name, country].filter { !$0.isEmpty }.joined(separator: ", ")
        return combined.isEmpty ? "no place" : combined.lowercased()
    }

    /// Default order: group photos from the same day and place together. Groups run in
    /// date order; inside a group the highest scoring photo comes first. The highest
    /// scoring photo overall is used as the cover.
    static func order(_ records: [AssetRecord], parse: AlbumPromptParse, calendar: Calendar = .current) -> [AssetRecord] {
        guard records.count > 1 else { return records }
        let scored = ranked(records, parse: parse, groups: parse.subjectGroups)
        struct GroupKey: Hashable {
            var day: Date
            var place: String
        }
        var groups: [GroupKey: [Candidate]] = [:]
        for candidate in scored {
            let day: Date
            if let date = candidate.record.creationDate {
                day = calendar.startOfDay(for: date)
            } else {
                day = Date.distantFuture
            }
            let key = GroupKey(day: day, place: placeKey(candidate.record))
            groups[key, default: []].append(candidate)
        }
        let sortedKeys = groups.keys.sorted { lhs, rhs in
            if lhs.day != rhs.day { return lhs.day < rhs.day }
            return lhs.place < rhs.place
        }
        var result: [AssetRecord] = []
        for key in sortedKeys {
            guard var items = groups[key] else { continue }
            items.sort { lhs, rhs in
                if abs(lhs.score - rhs.score) > 0.000_001 { return lhs.score > rhs.score }
                let lDate = lhs.record.creationDate ?? .distantPast
                let rDate = rhs.record.creationDate ?? .distantPast
                if lDate != rDate { return lDate < rDate }
                return lhs.record.id < rhs.record.id
            }
            result.append(contentsOf: items.map(\.record))
        }
        return result
    }

    // MARK: - Naming and cover

    static func albumName(for parse: AlbumPromptParse, orientation: AlbumOrientation, now: Date = Date(), calendar: Calendar = .current) -> String {
        if let explicit = parse.explicitName, !explicit.isEmpty { return explicit }
        let year = parse.year ?? calendar.component(.year, from: now)
        if let month = parse.month {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "MMMM"
            if let date = calendar.date(from: DateComponents(year: year, month: month, day: 1)) {
                return "\(formatter.string(from: date)) \(year)"
            }
        }
        if let season = parse.season {
            return "\(season.prefix(1).uppercased() + season.dropFirst()) \(year)"
        }
        if parse.year != nil {
            return "\(year) in Photos"
        }
        if let place = parse.place, !place.isEmpty {
            return "\(place) Days"
        }
        if let moodWord = parse.moodWord, !moodWord.isEmpty {
            return "\(moodWord.prefix(1).uppercased() + moodWord.dropFirst()) Moments"
        }
        if let first = parse.subjectWords.first, !first.isEmpty {
            switch first {
            case "beach": return "Beach Days"
            case "food": return "Food Favorites"
            case "pets", "dogs", "cats": return "Pet Days"
            case "night": return "Night Lights"
            case "city", "travel": return "City Days"
            case "landscape", "nature", "mountains", "sunset": return "Nature Days"
            case "architecture": return "Lines and Light"
            default: return "\(first.prefix(1).uppercased() + first.dropFirst()) Photos"
            }
        }
        if parse.onlySelfie { return "Selfie Story" }
        if parse.onlyPeople { return "People I Love" }
        if parse.onlyGroup { return "Together" }
        if !parse.dateWords.isEmpty { return parse.dateWords.joined(separator: " ") }
        if orientation != .any { return "\(orientation.label) Photos" }
        return "Best of My Photos"
    }

    static func coverID(for photos: [AlbumPhoto], parse: AlbumPromptParse) -> String? {
        guard !photos.isEmpty else { return nil }
        if let best = photos.max(by: { lhs, rhs in
            if abs(lhs.score - rhs.score) > 0.000_001 { return lhs.score < rhs.score }
            return lhs.record.id > rhs.record.id
        }) {
            return best.record.id
        }
        return photos.first?.record.id
    }
}

/// Small vector helpers kept separate from the old video selector.
enum PhotoSelectorMath {
    static func featureDistance(_ lhs: [Float], _ rhs: [Float]) -> Float? {
        guard !lhs.isEmpty, lhs.count == rhs.count else { return nil }
        var sum: Float = 0
        for index in 0..<lhs.count {
            let diff = lhs[index] - rhs[index]
            sum += diff * diff
        }
        return sqrt(sum)
    }
}
