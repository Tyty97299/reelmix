import Foundation

struct SelectionRequest: Sendable {
    var template: ReelTemplate
    var filters: FilterRules
    var dateStart: Date? = nil
    var dateEnd: Date? = nil
    var count: Int
    var tripAssetIDs: Set<String>? = nil
    var tripName: String? = nil
    var year: Int? = nil
    var reference: ReferenceAnalysis? = nil
    var preferredGroups: [String] = []
    var calendar: Calendar = .current
    /// Soft tag wishes from the request words. They rank photos by real tags and never relax a hard rule.
    var tagWish: TagWish? = nil
}

struct SelectedPhoto: Hashable, Identifiable, Sendable {
    var record: AssetRecord
    var reason: String
    var score: Double
    var suggestedCaption: String?

    var id: String { record.id }
}

/// Ranks and picks photos without any invented numbers. Hard rules are never relaxed.
enum PhotoSelector {
    static let nearDuplicateThreshold: Float = 0.30
    static let referenceZeroDistance: Float = 1.2

    // MARK: - Hard filters

    static func normalizedFilters(_ filters: FilterRules) -> FilterRules {
        var copy = filters
        copy.normalize()
        return copy
    }

    /// True only when a photo breaks no hard rule in the request.
    static func isEligible(_ record: AssetRecord, request: SelectionRequest) -> Bool {
        let filters = normalizedFilters(request.filters)
        guard !record.isVideo else { return false }
        guard record.pixelWidth > 0, record.pixelHeight > 0 else { return false }
        guard !record.isScreenshot, !record.isDocument else { return false }
        if let allowed = request.tripAssetIDs, !allowed.contains(record.id) { return false }
        if filters.excludePeople && LabelCatalog.containsPerson(record) { return false }
        if filters.excludeFaces && LabelCatalog.containsFace(record) { return false }
        if filters.onlyPeople && !LabelCatalog.containsPerson(record) { return false }
        if filters.onlySelfies && !LabelCatalog.containsFace(record) { return false }
        for group in filters.requireGroups where !LabelCatalog.matches(record, groupID: group) { return false }
        for group in filters.excludeGroups where LabelCatalog.matches(record, groupID: group) { return false }
        if let start = request.dateStart {
            guard let date = record.creationDate, date >= start else { return false }
        }
        if let end = request.dateEnd {
            guard let date = record.creationDate, date < end else { return false }
        }
        return true
    }

    static func filterEligible(_ records: [AssetRecord], request: SelectionRequest) -> [AssetRecord] {
        records.filter { isEligible($0, request: request) }
    }

    // MARK: - Scoring

    private struct Scored {
        let record: AssetRecord
        let score: Double
        let templateFit: Double
        let referenceSimilarity: Double?
        let matchedGroups: [String]
    }

    static func featureDistance(_ lhs: [Float], _ rhs: [Float]) -> Float? {
        guard !lhs.isEmpty, lhs.count == rhs.count else { return nil }
        var sum: Float = 0
        for index in 0..<lhs.count {
            let diff = lhs[index] - rhs[index]
            sum += diff * diff
        }
        return sqrt(sum)
    }

    static func referenceSimilarity(vector: [Float], keyVectors: [[Float]]) -> Double? {
        guard !keyVectors.isEmpty, !vector.isEmpty else { return nil }
        var best: Float?
        for key in keyVectors {
            if let dist = featureDistance(vector, key) {
                if best == nil || dist < best! { best = dist }
            }
        }
        guard let best else { return nil }
        return max(0, min(1, Double(1 - best / referenceZeroDistance)))
    }

    private static func score(_ record: AssetRecord, request: SelectionRequest, featureVectors: [String: [Float]]) -> Scored {
        let template = request.template
        let filters = normalizedFilters(request.filters)
        let sceneGroups = template.sceneGroups.filter { $0 != "any" }
        let matchedScene = sceneGroups.filter { LabelCatalog.matches(record, groupID: $0) }
        let templateFit: Double = sceneGroups.isEmpty ? 0.45 : Double(matchedScene.count) / Double(sceneGroups.count)

        let preferred = unique(request.preferredGroups + filters.preferredGroups)
        let matchedPreferred = preferred.filter { LabelCatalog.matches(record, groupID: $0) }
        let preferredFit: Double = preferred.isEmpty ? 0 : Double(matchedPreferred.count) / Double(preferred.count)

        let aesthetics = max(0, min(1, (Double(record.aestheticsScore) + 1.0) / 2.0))
        let vector = featureVectors[record.id]
        let refSim: Double? = {
            guard let reference = request.reference, let vector else { return nil }
            return referenceSimilarity(vector: vector, keyVectors: reference.keyVectors)
        }()
        let lookFit = refSim ?? templateFit

        let labels = Set(LabelCatalog.canonicalLabels(for: record))
        let directHits = template.preferredLabels.filter { labels.contains(LabelCatalog.canonical($0)) }.count
        let directFit = min(1.0, Double(directHits) / 3.0)

        var value = aesthetics * 0.30 + templateFit * 0.25 + lookFit * 0.30 + preferredFit * 0.08 + directFit * 0.07
        if record.isUtility { value -= 0.20 }
        if record.shortSide < 720 { value -= 0.18 }
        else if record.shortSide < 1080 { value -= 0.06 }
        // Tag-aware quality and wishes, only for photos that carry a real tag set.
        if let tags = record.tags, tags.tagVersion >= PhotoTagger.version {
            if let sharpness = tags.sharpness { value += (sharpness - 0.5) * 0.06 }
            if tags.quality.contains(.blurry) { value -= 0.08 }
            else if tags.quality.contains(.sharp) { value += 0.03 }
            if tags.quality.contains(.lowResolution) { value -= 0.06 }
            if let wish = request.tagWish, let match = wish.matchScore(record) {
                value = value * 0.62 + match * 0.38
            }
        }
        let groups = unique(matchedScene + matchedPreferred + matchedPreferred)
        return Scored(record: record, score: value, templateFit: templateFit, referenceSimilarity: refSim, matchedGroups: groups)
    }

    static func reason(for record: AssetRecord, request: SelectionRequest, referenceUsed: Bool) -> String {
        let filters = normalizedFilters(request.filters)
        let tripName = request.tripName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let yearOrTrip: String? = !tripName.isEmpty
            ? "from your \(tripName) trip"
            : (request.template.isYearRecap ? request.year.map { "from \($0)" } : nil)

        // Tag-based reason: one plain line from the real tags, for example "beach, golden hour, sharp, no people".
        if let tags = record.tags, tags.tagVersion >= PhotoTagger.version {
            var parts: [String] = []
            if tags.subject != .unknown && tags.subject != .other {
                parts.append(tags.subject.label)
            } else if let label = LabelCatalog.readableLabels(record, limit: 1).first {
                parts.append(label)
            } else if record.hasFace {
                parts.append("portrait")
            } else if record.hasPerson {
                parts.append("people")
            } else if record.hasAnimal {
                parts.append("pet")
            } else {
                parts.append("photo")
            }
            if let yearOrTrip { parts.append(yearOrTrip) }
            if tags.timeOfDay != .unknown && tags.timeOfDay != .midday { parts.append(tags.timeOfDay.label) }
            if let sharpWord = tags.sharpnessWord { parts.append(sharpWord) }
            if let people = tags.peopleCount {
                if people == 0 { parts.append("no people") }
                else if people == 1 { parts.append("1 person") }
                else { parts.append("\(people) people") }
            }
            if filters.excludePeople && !parts.contains("no people") { parts.append("no people") }
            else if filters.excludeFaces && !parts.contains("no faces") && !parts.contains("no people") { parts.append("no faces") }
            if let wish = request.tagWish, wish.asksForKind, !wish.matchesKind(record) { parts.append("best available") }
            if referenceUsed { parts.append("matches the reference look") }
            if parts.count == 1 { parts.append("fits \(request.template.name)") }
            return parts.prefix(4).joined(separator: ", ")
        }

        var parts: [String] = []
        if let label = LabelCatalog.readableLabels(record, limit: 1).first {
            parts.append(label)
        } else if LabelCatalog.containsFace(record) {
            parts.append("portrait")
        } else if LabelCatalog.containsPerson(record) {
            parts.append("people")
        } else if LabelCatalog.containsAnimal(record) {
            parts.append("pet")
        } else {
            parts.append("photo")
        }

        if record.aestheticsScore >= 0.45 { parts.append("high aesthetics") }
        else if record.aestheticsScore >= 0.0 { parts.append("good aesthetics") }

        if filters.excludePeople { parts.append("no people") }
        else if filters.excludeFaces { parts.append("no faces") }
        else if filters.onlySelfies { parts.append("face in frame") }
        else if filters.onlyPeople { parts.append("person in frame") }

        if let tripName = request.tripName, !tripName.isEmpty {
            parts.append("from your \(tripName) trip")
        } else if request.template.isYearRecap, let year = request.year {
            parts.append("from \(year)")
        }
        if referenceUsed { parts.append("matches the reference look") }
        if parts.count == 1 { parts.append("fits \(request.template.name)") }
        return parts.prefix(4).joined(separator: ", ")
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for value in values where seen.insert(value).inserted { result.append(value) }
        return result
    }

    // MARK: - Selection

    private static func isNearDuplicate(of candidate: AssetRecord, picked: [SelectedPhoto], vectors: [String: [Float]], threshold: Float) -> Bool {
        guard let candidateVector = vectors[candidate.id], !candidateVector.isEmpty else { return false }
        for other in picked {
            guard let otherVector = vectors[other.record.id], let distance = featureDistance(candidateVector, otherVector) else { continue }
            if distance < threshold { return true }
        }
        return false
    }

    private static func sortedByScore(_ records: [AssetRecord], request: SelectionRequest, featureVectors: [String: [Float]]) -> [Scored] {
        let scored = records.map { score($0, request: request, featureVectors: featureVectors) }
        return scored.sorted { lhs, rhs in
            if abs(lhs.score - rhs.score) > 0.000_001 { return lhs.score > rhs.score }
            let lDate = lhs.record.creationDate ?? .distantPast
            let rDate = rhs.record.creationDate ?? .distantPast
            if lDate != rDate { return lDate > rDate }
            return lhs.record.id < rhs.record.id
        }
    }

    /// Picks up to request.count photos. Never returns a photo that breaks a hard rule.
    static func select(records: [AssetRecord], request: SelectionRequest, featureVectors: [String: [Float]] = [:]) -> [SelectedPhoto] {
        let eligible = filterEligible(records, request: request)
        guard !eligible.isEmpty else { return [] }
        let target = max(1, min(request.count, eligible.count))

        if request.template.isYearRecap && request.year != nil {
            return selectYearRecap(eligible: eligible, request: request, featureVectors: featureVectors, target: target)
        }

        let ranked = sortedByScore(eligible, request: request, featureVectors: featureVectors)
        let referenceUsed = !(request.reference?.keyVectors.isEmpty ?? true)
        var picked: [SelectedPhoto] = []
        for candidate in ranked where picked.count < target {
            if isNearDuplicate(of: candidate.record, picked: picked, vectors: featureVectors, threshold: nearDuplicateThreshold) { continue }
            picked.append(SelectedPhoto(record: candidate.record,
                                        reason: reason(for: candidate.record, request: request, referenceUsed: referenceUsed && candidate.referenceSimilarity != nil),
                                        score: candidate.score,
                                        suggestedCaption: nil))
        }

        if request.template.ordering == .chronological {
            picked.sort { ($0.record.creationDate ?? .distantFuture) < ($1.record.creationDate ?? .distantFuture) }
        }
        return picked
    }

    /// Ranked alternatives for one slot. Used photos are never offered again.
    static func alternatives(records: [AssetRecord], request: SelectionRequest, excludingIDs: Set<String>, featureVectors: [String: [Float]] = [:], limit: Int = 24) -> [SelectedPhoto] {
        let eligible = filterEligible(records, request: request).filter { !excludingIDs.contains($0.id) }
        let ranked = sortedByScore(eligible, request: request, featureVectors: featureVectors)
        let referenceUsed = !(request.reference?.keyVectors.isEmpty ?? true)
        return ranked.prefix(limit).map { candidate in
            SelectedPhoto(record: candidate.record,
                          reason: reason(for: candidate.record, request: request, referenceUsed: referenceUsed && candidate.referenceSimilarity != nil),
                          score: candidate.score,
                          suggestedCaption: nil)
        }
    }

    // MARK: - Year recap

    static func monthNumber(_ date: Date, calendar: Calendar) -> Int { calendar.component(.month, from: date) }

    static func monthCaption(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "MMM"
        return formatter.string(from: date).uppercased()
    }

    static func seasonCaption(_ date: Date, calendar: Calendar) -> String {
        switch calendar.component(.month, from: date) {
        case 12, 1, 2: return "WINTER"
        case 3, 4, 5: return "SPRING"
        case 6, 7, 8: return "SUMMER"
        default: return "AUTUMN"
        }
    }

    private static func selectYearRecap(eligible: [AssetRecord], request: SelectionRequest, featureVectors: [String: [Float]], target: Int) -> [SelectedPhoto] {
        let calendar = request.calendar
        let ranked = sortedByScore(eligible, request: request, featureVectors: featureVectors)
        let referenceUsed = !(request.reference?.keyVectors.isEmpty ?? true)
        var picked: [SelectedPhoto] = []
        var pickedIDs: Set<String> = []

        func makeSelected(_ candidate: Scored) -> SelectedPhoto {
            SelectedPhoto(record: candidate.record,
                          reason: reason(for: candidate.record, request: request, referenceUsed: referenceUsed && candidate.referenceSimilarity != nil),
                          score: candidate.score,
                          suggestedCaption: nil)
        }

        // One best photo for each evenly spaced month across the year.
        for slot in 0..<target {
            let preferredMonth = (Int((Double(slot) * 12.0 / Double(target)).rounded()) % 12) + 1
            var chosen: Scored?
            for offset in [0, -1, 1, -2, 2] {
                let month = ((preferredMonth - 1 + offset + 12) % 12) + 1
                let inMonth = ranked.filter { candidate in
                    guard !pickedIDs.contains(candidate.record.id), let date = candidate.record.creationDate else { return false }
                    return monthNumber(date, calendar: calendar) == month
                }
                if let candidate = inMonth.first(where: { !isNearDuplicate(of: $0.record, picked: picked, vectors: featureVectors, threshold: nearDuplicateThreshold) }) {
                    chosen = candidate
                    break
                }
            }
            if let chosen {
                picked.append(makeSelected(chosen))
                pickedIDs.insert(chosen.record.id)
            }
        }

        // Top up any gaps with the best unused photos, still respecting duplicate suppression.
        if picked.count < target {
            for candidate in ranked where picked.count < target {
                guard !pickedIDs.contains(candidate.record.id) else { continue }
                if isNearDuplicate(of: candidate.record, picked: picked, vectors: featureVectors, threshold: nearDuplicateThreshold) { continue }
                picked.append(makeSelected(candidate))
                pickedIDs.insert(candidate.record.id)
            }
        }

        picked.sort { ($0.record.creationDate ?? .distantFuture) < ($1.record.creationDate ?? .distantFuture) }
        let monthMode = target >= 12
        return picked.map { photo in
            var copy = photo
            if let date = photo.record.creationDate {
                copy.suggestedCaption = monthMode ? monthCaption(date, calendar: calendar) : seasonCaption(date, calendar: calendar)
            } else {
                copy.suggestedCaption = monthMode ? "THIS YEAR" : "THIS SEASON"
            }
            return copy
        }
    }
}

/// Overload so `[Place].mostCommon` is available even when compactMap removes optionals.
extension Array where Element == Place {
    var mostCommon: Place? {
        var counts: [String: (Place, Int)] = [:]
        for place in self {
            let key = "\(place.countryCode)|\(place.name)"
            counts[key] = (place, (counts[key]?.1 ?? 0) + 1)
        }
        return counts.values.max { $0.1 < $1.1 }?.0
    }
}
