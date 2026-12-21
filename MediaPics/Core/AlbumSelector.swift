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
    /// Photos only: videos, screen recordings, screenshots, documents and utility images
    /// never go into an album.
    static func isPhotoOnly(_ record: AssetRecord) -> Bool {
        if record.isVideo { return false }
        if let tags = record.tags {
            if tags.isVideo || tags.isScreenRecording { return false }
            if tags.subject == .video || tags.subject == .screenRecording { return false }
        }
        if record.isScreenshot || record.isDocument || record.isUtility { return false }
        if record.tags?.subject == .screenshot || record.tags?.subject == .document { return false }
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
        guard let place = place?.trimmingCharacters(in: .whitespacesAndNewlines), !place.isEmpty else { return true }
        let needle = place.lowercased()
        let candidates = [record.placeName, record.country, record.tags?.placeName, record.tags?.country].compactMap { $0?.lowercased() }
        for candidate in candidates where candidate.contains(needle) || needle.contains(candidate) {
            if !candidate.isEmpty { return true }
        }
        return false
    }

    static func passesPeople(_ record: AssetRecord, parse: AlbumPromptParse) -> Bool {
        let hasPerson = LabelCatalog.containsPerson(record) || record.hasFace
        if parse.noPeople && hasPerson { return false }
        if parse.noFaces && LabelCatalog.containsFace(record) { return false }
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

    static func passesGroups(_ record: AssetRecord, groups: [String], excluded: [String]) -> Bool {
        for group in groups where !matchesGroup(record, group: group) { return false }
        for group in excluded where matchesGroup(record, group: group) { return false }
        return true
    }

    /// Matches a scene word against real tags first, then Vision labels and flags.
    static func matchesGroup(_ record: AssetRecord, group: String) -> Bool {
        if let tags = record.tags, tags.tagVersion >= PhotoTagger.version {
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
                if tags.subjects.contains(.city) || tags.subjects.contains(.beach) || tags.subjects.contains(.landscape) { return true }
            case "architecture":
                if LabelCatalog.matches(record, groupID: "architecture") { return true }
            case "sunset":
                if tags.timeOfDay == .sunset || tags.timeOfDay == .goldenHour || tags.mood == .warm { return true }
            case "mountains":
                if LabelCatalog.matches(record, groupID: "mountains") { return true }
            case "minimal":
                if LabelCatalog.matches(record, groupID: "minimal") { return true }
            case "action":
                if tags.mood == .energetic || LabelCatalog.matches(record, groupID: "action") { return true }
            default: break
            }
        }
        if LabelCatalog.group(id: group) != nil { return LabelCatalog.matches(record, groupID: group) }
        if group == "pets" { return LabelCatalog.matches(record, groupID: "animals") }
        return false
    }

    // MARK: - Scoring

    static func score(_ record: AssetRecord, parse: AlbumPromptParse, groups: [String]) -> Double {
        let aesthetics = max(0, min(1, (Double(record.aestheticsScore) + 1.0) / 2.0))
        var value = aesthetics * 0.40
        let tags = record.tags
        if let tags, tags.tagVersion >= PhotoTagger.version {
            if let sharpness = tags.sharpness { value += (sharpness - 0.5) * 0.10 }
            if tags.quality.contains(.blurry) { value -= 0.08 }
            if tags.quality.contains(.sharp) { value += 0.04 }
            if tags.quality.contains(.lowResolution) { value -= 0.05 }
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
            return Array(parts.prefix(4)).joined(separator: ", ")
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
        return Array(parts.prefix(3)).joined(separator: ", ")
    }

    // MARK: - Selection

    private static func unique(_ values: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for value in values where seen.insert(value).inserted { result.append(value) }
        return result
    }

    private struct Candidate {
        var record: AssetRecord
        var score: Double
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

    private static func isNearDuplicate(_ candidate: AssetRecord, picked: [AssetRecord], vectors: [String: [Float]]) -> Bool {
        if let a = candidate.tags?.fingerprint, let va = candidate.featureFile, !va.isEmpty {
            _ = a
        }
        if let fingerprint = candidate.tags?.fingerprint {
            for other in picked {
                if let otherFingerprint = other.tags?.fingerprint, otherFingerprint != fingerprint {
                    if let distance = ImageQuality.hamming(fingerprint, otherFingerprint), distance <= 4 { return true }
                }
            }
        }
        guard let candidateVector = vectors[candidate.id], !candidateVector.isEmpty else { return false }
        for other in picked {
            guard let otherVector = vectors[other.id], let distance = PhotoSelectorMath.featureDistance(candidateVector, otherVector) else { continue }
            if distance < 0.22 { return true }
        }
        return false
    }

    private static func pick(_ candidates: [Candidate], limit: Int, parse: AlbumPromptParse, vectors: [String: [Float]]) -> [AssetRecord] {
        var picked: [AssetRecord] = []
        for candidate in candidates where picked.count < limit {
            if isNearDuplicate(candidate.record, picked: picked, vectors: vectors) { continue }
            picked.append(candidate.record)
        }
        if picked.count < limit {
            let pickedIDs = Set(picked.map(\.id))
            for candidate in candidates where picked.count < limit && !pickedIDs.contains(candidate.record.id) {
                picked.append(candidate.record)
            }
        }
        return picked
    }

    /// Runs the rules. Hard filters are tried first; if there are too few photos, soft
    /// wishes are dropped one at a time and the closest set is returned with one plain line.
    static func select(records: [AssetRecord], rules: AlbumRules, featureVectors: [String: [Float]] = [:]) -> AlbumSelectionResult {
        let parse = rules.parse
        let photoRecords = records.filter { isPhotoOnly($0) }
        let groups = parse.subjectGroups
        let excluded = parse.excludedGroups

        struct Stage {
            var name: String
            var useGroups: Bool
            var usePlace: Bool
            var useDate: Bool
            var usePeople: Bool
            var useOrientation: Bool
        }
        let stages: [Stage] = [
            Stage(name: "all rules", useGroups: true, usePlace: true, useDate: true, usePeople: true, useOrientation: true),
            Stage(name: "scene", useGroups: false, usePlace: true, useDate: true, usePeople: true, useOrientation: true),
            Stage(name: "place", useGroups: false, usePlace: false, useDate: true, usePeople: true, useOrientation: true),
            Stage(name: "date", useGroups: false, usePlace: false, useDate: false, usePeople: true, useOrientation: true),
            Stage(name: "people", useGroups: false, usePlace: false, useDate: false, usePeople: false, useOrientation: true),
            Stage(name: "orientation", useGroups: false, usePlace: false, useDate: false, usePeople: false, useOrientation: false)
        ]

        var chosenStage: Stage = stages[0]
        var pool: [AssetRecord] = []
        var strictCount = 0
        for (index, stage) in stages.enumerated() {
            pool = photoRecords.filter { record in
                if stage.useOrientation && !rules.orientation.matches(record) { return false }
                if stage.useDate && !passesDate(record, start: parse.dateStart, end: parse.dateEnd) { return false }
                if stage.usePlace && !passesPlace(record, place: parse.place) { return false }
                if stage.usePeople && !passesPeople(record, parse: parse) { return false }
                if stage.useGroups && !passesGroups(record, groups: groups, excluded: excluded) { return false }
                return true
            }
            if index == 0 { strictCount = pool.count }
            chosenStage = stage
            if pool.count >= rules.targetLower { break }
        }

        let sorted = ranked(pool, parse: parse, groups: chosenStage.useGroups ? groups : [])
        let target = min(rules.targetUpper, sorted.count)
        let picked = pick(sorted, limit: target, parse: parse, vectors: featureVectors)

        var fallbackLine: String? = nil
        if strictCount < rules.targetLower {
            if strictCount == 0 {
                fallbackLine = "No photos match \(requestWords(rules)) yet, so this is the closest set from your library."
            } else {
                fallbackLine = "Only \(strictCount) of \(rules.targetLower) photos match \(requestWords(rules)), so this is the closest set from your library."
            }
        }
        let ordered = order(picked, parse: parse)
        let photos = ordered.map { AlbumPhoto(record: $0, reason: reason(for: $0, parse: parse), score: score($0, parse: parse, groups: groups)) }
        return AlbumSelectionResult(photos: photos, matchedCount: sorted.count, targetCount: target, fallbackLine: fallbackLine)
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

    /// Story order: chronologically for date recaps, otherwise an instant-read opener,
    /// variety between neighbours and a calm or warm closing photo.
    static func order(_ records: [AssetRecord], parse: AlbumPromptParse) -> [AssetRecord] {
        guard records.count > 1 else { return records }
        if parse.chronological {
            return records.sorted { lhs, rhs in
                let l = lhs.creationDate ?? .distantFuture
                let r = rhs.creationDate ?? .distantFuture
                if l != r { return l < r }
                return lhs.id < rhs.id
            }
        }
        let scored = ranked(records, parse: parse, groups: parse.subjectGroups)
        guard let opener = scored.first else { return records }
        var remaining = Array(scored.dropFirst().map(\.record))
        var result: [AssetRecord] = [opener.record]
        // A closing photo that reads warm or calm, when the library has one.
        var closing: AssetRecord? = nil
        if remaining.count >= 3 {
            let index = remaining.lastIndex(where: { candidate in
                let mood = candidate.tags?.mood
                return mood == .warm || mood == .romantic
            }) ?? remaining.lastIndex(where: { candidate in
                candidate.tags?.mood == .calm
            })
            if let index { closing = remaining.remove(at: index) }
        }
        var lastSubject = opener.record.tags?.subject
        while !remaining.isEmpty {
            var bestIndex = 0
            if let lastSubject {
                if let varied = remaining.firstIndex(where: { candidate in
                    let subject = candidate.tags?.subject
                    return subject != nil && subject != lastSubject
                }) {
                    bestIndex = varied
                }
            }
            let next = remaining.remove(at: bestIndex)
            result.append(next)
            lastSubject = next.tags?.subject
        }
        if let closing {
            if result.count > 2 { result.removeLast() }
            result.append(closing)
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
