import Foundation

/// The result of ordering picked photos into a story: photos in final order and their slot lengths.
struct Arrangement: Hashable, Sendable {
    var photos: [SelectedPhoto]
    var durations: [Double]
    var openingID: String?
    var bestID: String?
    var closingID: String?
}

/// Real story arrangement: a strong opener, variety between neighbours, no near-identical neighbours,
/// the best shot held longest and a warm closing shot before the ending collage.
enum Arranger {
    static let openingTagBonusSharp = 0.08
    static let openingTagBonusKnownSubject = 0.05
    static let openingPenaltyLowQuality = 0.12
    static let closingWarmBonus = 0.12
    static let closingLightBonus = 0.08
    static let closingSceneBonus = 0.06
    static let closingWeight = 0.85
    static let adjacencyNearDuplicatePenalty = 0.60
    static let adjacencySameSubjectPenalty = 0.18
    static let adjacencySameOrientationPenalty = 0.04
    static let bestShotBoost = 0.22
    static let maximumBestShotBonus = 0.25
    static let minimumShotSeconds = 0.22

    /// Orders the photos and adjusts durations. Deterministic for the same inputs.
    static func arrange(photos: [SelectedPhoto],
                        records: [String: AssetRecord],
                        vectors: [String: [Float]],
                        template: ReelTemplate,
                        meanSeconds: Double? = nil,
                        calendar: Calendar = .current) -> Arrangement {
        let count = photos.count
        var durations = template.slotDurations(count: count, meanSeconds: meanSeconds)
        guard count > 1 else {
            return Arrangement(photos: photos,
                               durations: durations,
                               openingID: photos.first?.id,
                               bestID: photos.first?.id,
                               closingID: photos.first?.id)
        }
        let recordFor: (SelectedPhoto) -> AssetRecord = { records[$0.id] ?? $0.record }

        let ordered: [SelectedPhoto]
        var closingID: String? = nil
        if template.ordering == .chronological {
            ordered = photos.sorted { lhs, rhs in
                let l = lhs.record.creationDate ?? .distantFuture
                let r = rhs.record.creationDate ?? .distantFuture
                if l != r { return l < r }
                return lhs.id < rhs.id
            }
            closingID = ordered.last?.id
        } else {
            let opening = best(of: photos) { openingScore($0.record, score: $0.score) }
            var remaining = photos.filter { $0.id != opening.id }
            var sequence: [SelectedPhoto] = [opening]
            var reserved: SelectedPhoto? = nil
            if remaining.count >= 2 {
                reserved = best(of: remaining) { closingScore($0.record, score: $0.score, template: template) }
                remaining.removeAll { $0.id == reserved?.id }
            }
            while !remaining.isEmpty {
                let previous = sequence[sequence.count - 1]
                let next = best(of: remaining) { candidate in
                    transitionScore(candidate: candidate, previous: previous, recordFor: recordFor, vectors: vectors)
                }
                remaining.removeAll { $0.id == next.id }
                sequence.append(next)
            }
            if let reserved {
                sequence.append(reserved)
                closingID = reserved.id
            }
            ordered = sequence
        }

        let best = best(of: ordered) { $0.score }
        if let bestIndex = ordered.firstIndex(where: { $0.id == best.id }) {
            durations = emphasise(index: bestIndex, durations: durations)
        }
        return Arrangement(photos: ordered,
                           durations: durations,
                           openingID: ordered.first?.id,
                           bestID: best.id,
                           closingID: closingID ?? ordered.last?.id)
    }

    /// Arrangement B for the A/B toggle: the same photos with their shot lengths in the
    /// opposite order, so the warm closer opens the reel and the strong opener closes it.
    /// Neighbours stay the same pairs (only flipped), so near-duplicates are still not adjacent.
    static func alternate(photos: [SelectedPhoto],
                          records: [String: AssetRecord],
                          vectors: [String: [Float]],
                          template: ReelTemplate,
                          meanSeconds: Double? = nil,
                          calendar: Calendar = .current) -> Arrangement {
        let first = arrange(photos: photos, records: records, vectors: vectors, template: template, meanSeconds: meanSeconds, calendar: calendar)
        guard first.photos.count > 1 else { return first }
        let reversedPhotos = Array(first.photos.reversed())
        let reversedDurations = Array(first.durations.reversed())
        return Arrangement(photos: reversedPhotos,
                           durations: reversedDurations,
                           openingID: reversedPhotos.first?.id,
                           bestID: first.bestID,
                           closingID: reversedPhotos.last?.id)
    }

    // MARK: - Scores

    private static func best(of photos: [SelectedPhoto], by score: (SelectedPhoto) -> Double) -> SelectedPhoto {
        var winner = photos[0]
        var winnerScore = score(winner)
        for photo in photos.dropFirst() {
            let value = score(photo)
            if value > winnerScore + 0.000_001 || (abs(value - winnerScore) <= 0.000_001 && photo.id < winner.id) {
                winner = photo
                winnerScore = value
            }
        }
        return winner
    }

    /// An opener must read instantly: sharp, a known subject and free of quality problems.
    static func openingScore(_ record: AssetRecord, score: Double) -> Double {
        var value = score
        if let tags = record.tags, tags.tagVersion >= PhotoTagger.version {
            if let sharpness = tags.sharpness, sharpness >= 0.50 { value += openingTagBonusSharp }
            if tags.subject != .unknown && tags.subject != .other { value += openingTagBonusKnownSubject }
            if tags.quality.contains(.blurry) || tags.quality.contains(.lowResolution) { value -= openingPenaltyLowQuality }
        }
        if record.shortSide > 0, record.shortSide < 1080 { value -= 0.05 }
        return value
    }

    /// The shot before the ending should feel like a close: warm, golden light, on-theme.
    static func closingScore(_ record: AssetRecord, score: Double, template: ReelTemplate) -> Double {
        var value = score * closingWeight
        if let tags = record.tags, tags.tagVersion >= PhotoTagger.version {
            if tags.mood == .warm || tags.mood == .romantic { value += closingWarmBonus }
            if tags.timeOfDay == .sunset || tags.timeOfDay == .goldenHour || tags.timeOfDay == .dawn { value += closingLightBonus }
            if [.landscape, .beach, .group, .person, .city].contains(tags.subject) { value += closingSceneBonus }
            if tags.quality.contains(.blurry) { value -= 0.10 }
        }
        let sceneGroups = template.sceneGroups.filter { $0 != "any" }
        if sceneGroups.contains(where: { LabelCatalog.matches(record, groupID: $0) }) { value += closingSceneBonus }
        return value
    }

    private static func transitionScore(candidate: SelectedPhoto,
                                        previous: SelectedPhoto,
                                        recordFor: (SelectedPhoto) -> AssetRecord,
                                        vectors: [String: [Float]]) -> Double {
        var value = candidate.score
        let previousRecord = recordFor(previous)
        let candidateRecord = recordFor(candidate)
        if isNearDuplicate(candidateRecord, previousRecord, vectors: vectors) {
            value -= adjacencyNearDuplicatePenalty
        }
        if let a = previousRecord.tags, let b = candidateRecord.tags, a.tagVersion >= PhotoTagger.version, b.tagVersion >= PhotoTagger.version {
            if a.subject != .unknown, a.subject == b.subject, b.subject != .other {
                value -= adjacencySameSubjectPenalty
            }
            if !a.orientation.isEmpty, a.orientation == b.orientation, a.subject == b.subject {
                value -= adjacencySameOrientationPenalty
            }
        }
        return value
    }

    /// Near-identical means a very close Vision feature print or the same pixel fingerprint.
    static func isNearDuplicate(_ lhs: AssetRecord, _ rhs: AssetRecord, vectors: [String: [Float]]) -> Bool {
        if let a = vectors[lhs.id], let b = vectors[rhs.id], let distance = PhotoSelector.featureDistance(a, b) {
            if distance < PhotoSelector.nearDuplicateThreshold { return true }
        }
        if let fa = lhs.tags?.fingerprint, let fb = rhs.tags?.fingerprint, !fa.isEmpty, !fb.isEmpty, fa == fb { return true }
        return false
    }

    // MARK: - Durations

    /// Holds the best shot longest: it gets a real boost (and enough to beat the rhythm's longest slot)
    /// while the same time is taken from the others, so the total stays the same.
    static func emphasise(index: Int, durations: [Double]) -> [Double] {
        guard durations.indices.contains(index), durations.count > 1 else { return durations }
        var result = durations
        let total = durations.reduce(0, +)
        let others = result.indices.filter { $0 != index }
        let longestOther = others.map { result[$0] }.max() ?? 0
        let othersTotal = others.reduce(0.0) { $0 + result[$1] }
        let available = max(0.0, othersTotal - minimumShotSeconds * Double(others.count))
        let boosted = result[index] * (1 + bestShotBoost)
        let neededForLongest = longestOther + 0.04
        let desired = min(max(boosted, neededForLongest), total * 0.45, result[index] + maximumBestShotBonus + 0.20)
        let bonus = min(max(0, desired - result[index]), available)
        guard bonus > 0 else { return durations }
        result[index] += bonus
        let share = bonus / Double(others.count)
        for other in others {
            result[other] = max(minimumShotSeconds, result[other] - share)
        }
        let newTotal = result.reduce(0, +)
        if abs(newTotal - total) > 0.000_1, let adjust = others.min(by: { result[$0] < result[$1] }) {
            result[adjust] = max(minimumShotSeconds, result[adjust] + (total - newTotal))
        }
        return result
    }
}
