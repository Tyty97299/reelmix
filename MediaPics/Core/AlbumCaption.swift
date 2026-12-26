import Foundation

extension AlbumSelector {
    /// One short line on a photo in the album view: a plain sentence that names the real
    /// reason the photo is in this album, plus a position reason when there is one.
    /// Example: "Sunset over the water, 2026, and it is the sharpest of the three near-identical shots".
    /// Returns nil when no honest reason is known.
    static func captionLine(for record: AssetRecord,
                            parse: AlbumPromptParse,
                            calendar: Calendar = .current) -> String? {
        captionLine(for: record, parse: parse, albumRecords: [], index: nil, calendar: calendar)
    }

    /// Full form with the other photos in the album and this photo's position, so the
    /// sentence can say why this shot holds this place in the story.
    static func captionLine(for record: AssetRecord,
                            parse: AlbumPromptParse,
                            albumRecords: [AssetRecord],
                            index: Int?,
                            calendar: Calendar = .current) -> String? {
        guard let base = captionBase(for: record, parse: parse, calendar: calendar) else { return nil }
        if let clause = captionPositionClause(for: record, in: albumRecords, index: index, calendar: calendar) {
            return base + ", and " + clause
        }
        return base
    }

    private static func captionBase(for record: AssetRecord, parse: AlbumPromptParse, calendar: Calendar) -> String? {
        var subjectWord: String? = nil
        if !parse.subjectGroups.isEmpty {
            for (index, group) in parse.subjectGroups.enumerated() where matchesGroup(record, group: group) {
                if index < parse.subjectWords.count, !parse.subjectWords[index].isEmpty {
                    subjectWord = parse.subjectWords[index].lowercased()
                } else {
                    subjectWord = captionWord(forGroup: group)
                }
                break
            }
        }
        let tags = record.tags
        if subjectWord == nil, let tags, tags.subject != .unknown, tags.subject != .other {
            subjectWord = tags.subject.label.lowercased()
        }
        let placeName = (record.placeName ?? tags?.placeName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let dateText = captionDate(for: record, calendar: calendar)
        var subjectPhrase: String? = nil
        if let subjectWord, !subjectWord.isEmpty {
            if subjectWord == "sunset", hasWaterEvidence(record) {
                subjectPhrase = "Sunset over the water"
            } else if subjectWord == "places" {
                subjectPhrase = "Travel photo"
            } else {
                subjectPhrase = capitalizeFirst(subjectWord) + " photo"
            }
        }
        var tail: [String] = []
        if !placeName.isEmpty, placeName.lowercased() != (subjectWord ?? "") { tail.append(placeName) }
        let facts = tail + (dateText.map { [$0] } ?? [])
        if let subjectPhrase, !facts.isEmpty {
            return subjectPhrase + " from " + facts.joined(separator: ", ")
        }
        if let subjectPhrase {
            return subjectPhrase
        }
        if !facts.isEmpty {
            return "Photo from " + facts.joined(separator: ", ")
        }
        // No subject, place or date: there is no honest reason to show.
        return nil
    }

    private static func captionPositionClause(for record: AssetRecord,
                                              in albumRecords: [AssetRecord],
                                              index: Int?,
                                              calendar: Calendar) -> String? {
        guard albumRecords.count > 1, let myIndex = albumRecords.firstIndex(where: { $0.id == record.id }) else {
            return captionIndexClause(index: index, total: albumRecords.count)
        }
        let peers = albumRecords.filter { peer in
            guard peer.id != record.id else { return false }
            guard let a = record.creationDate, let b = peer.creationDate else { return false }
            guard calendar.isDate(a, inSameDayAs: b) else { return false }
            return placeKey(record) == placeKey(peer)
        }
        guard !peers.isEmpty else {
            return captionIndexClause(index: index, total: albumRecords.count)
        }
        let near = peers.filter { areNearIdentical(record, $0) }
        if !near.isEmpty {
            let group = [record] + near
            let count = group.count
            let word = numberWord(count)
            let scores = group.map { ($0.qualityScoreForCaption, $0.id) }.sorted { lhs, rhs in
                if abs(lhs.0 - rhs.0) > 0.000_001 { return lhs.0 > rhs.0 }
                return lhs.1 < rhs.1
            }
            let best = scores.first
            let uniqueBest = scores.count > 1 && abs((best?.0 ?? 0) - scores[1].0) > 0.000_001
            let isBest = best?.1 == record.id && uniqueBest
            if isBest {
                if count == 2 { return "it is the sharper of the two near-identical shots" }
                return "it is the sharpest of the \(word) near-identical shots"
            }
            if count == 2 { return "it is the softer of the two near-identical shots" }
            let rank = (scores.firstIndex(where: { $0.1 == record.id }) ?? 0) + 1
            return "it is shot \(rank) of the \(word) near-identical shots"
        }
        // Same day and place, not near-identical: say the actual rank or story position.
        let group = [record] + peers
        let count = group.count
        let word = numberWord(count)
        let scores = group.map { ($0.qualityScoreForCaption, $0.id) }.sorted { lhs, rhs in
            if abs(lhs.0 - rhs.0) > 0.000_001 { return lhs.0 > rhs.0 }
            return lhs.1 < rhs.1
        }
        let best = scores.first
        let uniqueBest = scores.count > 1 && abs((best?.0 ?? 0) - scores[1].0) > 0.000_001
        if best?.1 == record.id && uniqueBest {
            return "it is the strongest of the \(word) shots from that day and place"
        }
        if myIndex == 0 { return "it opens the story" }
        if myIndex == albumRecords.count - 1 { return "it closes the story" }
        let rank = (scores.firstIndex(where: { $0.1 == record.id }) ?? 0) + 1
        return "it is shot \(rank) of the \(word) from that day and place"
    }

    private static func captionIndexClause(index: Int?, total: Int) -> String? {
        guard total > 1, let index else { return nil }
        if index == 0 { return "it opens the story" }
        if index == total - 1 { return "it closes the story" }
        return nil
    }

    private static func areNearIdentical(_ lhs: AssetRecord, _ rhs: AssetRecord) -> Bool {
        if let a = lhs.tags?.fingerprint, let b = rhs.tags?.fingerprint, !a.isEmpty, !b.isEmpty {
            let ca = Array(a), cb = Array(b)
            let n = min(ca.count, cb.count)
            var diff = abs(ca.count - cb.count)
            if n > 0 {
                for i in 0..<n where ca[i] != cb[i] { diff += 1 }
            }
            if diff <= max(2, n / 8) { return true }
        }
        if let a = lhs.creationDate, let b = rhs.creationDate {
            return abs(a.timeIntervalSince(b)) <= 3
        }
        return false
    }

    private static func hasWaterEvidence(_ record: AssetRecord) -> Bool {
        let tags = record.tags
        if tags?.subjects.contains(.beach) == true { return true }
        let labels = record.labels.map { LabelCatalog.canonical($0) }
        return labels.contains { label in
            ["water", "ocean", "sea", "beach", "coast", "harbor", "lake", "river", "bay"].contains { label.contains($0) }
        }
    }

    private static func captionDate(for record: AssetRecord, calendar: Calendar) -> String? {
        guard let date = record.creationDate else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.dateFormat = "MMMM yyyy"
        let text = formatter.string(from: date)
        return text.isEmpty ? nil : text
    }

    private static func capitalizeFirst(_ word: String) -> String {
        guard let first = word.first else { return word }
        return String(first).uppercased() + word.dropFirst()
    }

    private static func numberWord(_ value: Int) -> String {
        switch value {
        case 0: return "zero"
        case 1: return "one"
        case 2: return "two"
        case 3: return "three"
        case 4: return "four"
        case 5: return "five"
        case 6: return "six"
        case 7: return "seven"
        case 8: return "eight"
        case 9: return "nine"
        case 10: return "ten"
        default: return String(value)
        }
    }

    private static func captionWord(forGroup group: String) -> String {
        switch group {
        case "places", "travel": return "travel"
        case "pets", "dogs", "cats", "animals": return "pet"
        case "sunset": return "sunset"
        case "mountains": return "mountain"
        default: return group
        }
    }
}

private extension AssetRecord {
    /// Quality used only to word the caption: real sharpness first, then the measured quality score.
    var qualityScoreForCaption: Double {
        let quality = PhotoScorer.qualityScore(self)
        let sharpness = tags?.sharpness ?? 0
        return sharpness * 10 + quality
    }
}

extension Album {
    /// Exclusion list without optional noise.
    var excludedPhotoIDs: [String] { excludedIDs ?? [] }
    /// Hand-added photo IDs.
    var pinnedPhotoIDs: [String] { pinnedIDs ?? [] }
}
