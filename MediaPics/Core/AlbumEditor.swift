import Foundation

/// Live album edits: remove one photo, add more photos and remix with a follow-up prompt
/// ("more sunsets"). An album still stores only photo IDs; every edit resolves IDs against
/// the live index and never copies photos.
enum AlbumEditor {
    static let followUpMaxExtra = 10

    /// True when the words are a follow-up that adds to the current album instead of
    /// replacing it: "more sunsets", "add sunsets", "also beach", "plus food".
    static func isFollowUp(_ prompt: String) -> Bool {
        let lowered = AlbumPromptParser.normalize(prompt)
        guard !lowered.isEmpty else { return false }
        for prefix in ["more ", "add ", "also ", "plus ", "and more "] where lowered.hasPrefix(prefix) {
            return true
        }
        return false
    }

    static func placeKey(_ record: AssetRecord) -> String {
        let name = (record.placeName ?? record.tags?.placeName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let country = (record.country ?? record.tags?.country ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let combined = [name, country].filter { !$0.isEmpty }.joined(separator: ", ")
        return combined.isEmpty ? "no place" : combined.lowercased()
    }

    static func coverID(for assetIDs: [String], records: [String: AssetRecord], parse: AlbumPromptParse) -> String? {
        var best: (id: String, score: Double)? = nil
        for id in assetIDs {
            guard let record = records[id] else { continue }
            let score = AlbumSelector.score(record, parse: parse, groups: parse.subjectGroups)
            if let current = best {
                let higher = score > current.score + 0.000_001
                let tie = abs(score - current.score) <= 0.000_001 && id < current.id
                if higher || tie { best = (id, score) }
            } else {
                best = (id, score)
            }
        }
        return best?.id
    }

    static func fallbackLine(count: Int, lower: Int) -> String? {
        if count == 0 {
            return "No photos match your request yet, so this album is empty. Try a different prompt."
        }
        if count < lower {
            return "Only \(count) of \(lower) photos match your request, so this is the closest set: the \(count) matching photos."
        }
        return nil
    }

    private static func updated(_ album: Album, assetIDs: [String], records: [String: AssetRecord], parse: AlbumPromptParse, now: Date) -> Album {
        let live = assetIDs.filter { records[$0] != nil }
        var result = album
        result.assetIDs = live
        result.targetCount = live.count
        result.coverID = coverID(for: live, records: records, parse: parse)
        result.fallbackLine = fallbackLine(count: live.count, lower: album.quantityLower)
        result.updatedAt = now
        return result
    }

    /// Removes one photo from the album. Counts, cover and fallback line update together.
    static func removing(album: Album, photoID: String, records: [String: AssetRecord], now: Date = Date()) -> Album {
        let parse = AlbumPromptParser.parse(album.prompt, now: album.createdAt, calendar: .current)
        let kept = album.assetIDs.filter { $0 != photoID }
        return updated(album, assetIDs: kept, records: records, parse: parse, now: now)
    }

    /// Adds chosen photos to the album and keeps the album order (date and place groups).
    static func adding(album: Album, photoIDs: [String], records: [String: AssetRecord], now: Date = Date()) -> Album {
        let parse = AlbumPromptParser.parse(album.prompt, now: album.createdAt, calendar: .current)
        var ids = album.assetIDs
        for id in photoIDs where !ids.contains(id) {
            guard let record = records[id], AlbumSelector.isPhotoOnly(record) else { continue }
            ids.append(id)
            if ids.count >= 500 { break }
        }
        let ordered = AlbumSelector.order(ids.compactMap { records[$0] }, parse: parse).map(\.id)
        return updated(album, assetIDs: ordered, records: records, parse: parse, now: now)
    }

    /// Photos in the index that match the album request and are not in the album yet,
    /// best score first. Used by the Add photos sheet.
    static func candidateIDs(for album: Album, records: [String: AssetRecord], limit: Int = 120) -> [String] {
        let parse = AlbumPromptParser.parse(album.prompt, now: album.createdAt, calendar: .current)
        let existing = Set(album.assetIDs)
        let pool = records.values.filter { record in
            guard AlbumSelector.isPhotoOnly(record), !existing.contains(record.id) else { return false }
            guard album.orientation.matches(record) else { return false }
            guard AlbumSelector.passesDate(record, start: parse.dateStart, end: parse.dateEnd) else { return false }
            guard AlbumSelector.passesPlace(record, place: parse.place) else { return false }
            guard AlbumSelector.passesPeople(record, parse: parse) else { return false }
            guard AlbumSelector.passesGroups(record, groups: parse.subjectGroups, excluded: parse.excludedGroups) else { return false }
            return true
        }
        let sorted = AlbumSelector.rankedCandidates(pool, parse: parse, groups: parse.subjectGroups)
        return Array(sorted.prefix(max(0, limit))).map(\.id)
    }

    /// Follow-up remix ("more sunsets"): keeps the album's current photos and adds the
    /// highest scoring photos that answer the follow-up, without copying any photo.
    static func more(album: Album,
                     followUp: String,
                     records: [String: AssetRecord],
                     featureVectors: [String: [Float]] = [:],
                     now: Date = Date(),
                     calendar: Calendar = .current) -> AlbumBuildOutcome {
        let baseParse = AlbumPromptParser.parse(album.prompt, now: album.createdAt, calendar: calendar)
        let extraParse = AlbumPromptParser.parse(followUp, now: now, calendar: calendar)
        let existingIDs = album.assetIDs.filter { records[$0] != nil }
        let existingSet = Set(existingIDs)
        let groups = extraParse.subjectGroups.isEmpty ? baseParse.subjectGroups : extraParse.subjectGroups
        let excluded = baseParse.excludedGroups + extraParse.excludedGroups
        let startDate = baseParse.dateStart ?? extraParse.dateStart
        let endDate = baseParse.dateEnd ?? extraParse.dateEnd
        let place = baseParse.place ?? extraParse.place
        let pool = records.values.filter { record in
            guard AlbumSelector.isPhotoOnly(record), !existingSet.contains(record.id) else { return false }
            guard album.orientation.matches(record) else { return false }
            guard AlbumSelector.passesDate(record, start: startDate, end: endDate) else { return false }
            guard AlbumSelector.passesPlace(record, place: place) else { return false }
            guard AlbumSelector.passesPeople(record, parse: baseParse) else { return false }
            guard AlbumSelector.passesGroups(record, groups: groups, excluded: excluded) else { return false }
            return true
        }
        var scoringParse = baseParse
        scoringParse.subjectGroups = groups
        scoringParse.subjectWords = baseParse.subjectWords + extraParse.subjectWords
        scoringParse.mood = extraParse.mood ?? baseParse.mood
        scoringParse.moodWord = extraParse.moodWord ?? baseParse.moodWord
        scoringParse.noPeople = baseParse.noPeople || extraParse.noPeople
        scoringParse.noFaces = baseParse.noFaces || extraParse.noFaces
        scoringParse.onlySelfie = baseParse.onlySelfie
        scoringParse.onlyGroup = baseParse.onlyGroup
        scoringParse.onlyPeople = baseParse.onlyPeople
        let limit = min(500, max(album.assetIDs.count + followUpMaxExtra, album.quantityUpper))
        let slots = max(0, limit - existingIDs.count)
        let existingRecords = existingIDs.compactMap { records[$0] }
        let extras = AlbumSelector.extraPhotos(matching: pool,
                                              parse: scoringParse,
                                              groups: groups,
                                              limit: slots,
                                              existing: existingRecords,
                                              vectors: featureVectors)
        let combinedIDs = existingIDs + extras.map(\.id)
        let ordered = AlbumSelector.order(combinedIDs.compactMap { records[$0] }, parse: scoringParse, calendar: calendar).map(\.id)
        var result = album
        result.prompt = album.prompt + "; " + followUp.trimmingCharacters(in: .whitespacesAndNewlines)
        result.understoodLine = AlbumBuilder.understoodLine(parse: scoringParse, quantity: album.quantity, orientation: album.orientation)
        result = updated(result, assetIDs: ordered, records: records, parse: scoringParse, now: now)
        result.remixCount += 1
        if extras.isEmpty && result.fallbackLine == nil {
            result.fallbackLine = "No more photos match “\(followUp.trimmingCharacters(in: .whitespacesAndNewlines))” yet. Try a different follow-up."
        }
        let photos = result.assetIDs.compactMap { id -> AlbumPhoto? in
            guard let record = records[id] else { return nil }
            return AlbumPhoto(record: record,
                              reason: AlbumSelector.reason(for: record, parse: scoringParse),
                              score: AlbumSelector.score(record, parse: scoringParse, groups: groups))
        }
        return .built(album: result, photos: photos)
    }
}
