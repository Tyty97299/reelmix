import Foundation

/// Live album edits: remove one photo, add photos from the library, choose the cover,
/// drag to reorder the story and remix with a follow-up prompt ("more sunsets").
/// An album stores only photo IDs and small per-album lists; every edit resolves IDs
/// against the live index and never copies photos.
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

    /// Applies the saved drag order when there is one, then any new photos.
    static func orderedIDs(_ ids: [String], album: Album) -> [String] {
        guard let manual = album.manualOrder, !manual.isEmpty else { return ids }
        let present = Set(ids)
        var result = manual.filter { present.contains($0) }
        for id in ids where !result.contains(id) { result.append(id) }
        return result
    }

    private static func updated(_ album: Album, assetIDs: [String], records: [String: AssetRecord], parse: AlbumPromptParse, now: Date) -> Album {
        let live = assetIDs.filter { records[$0] != nil }
        var result = album
        result.assetIDs = orderedIDs(live, album: album)
        result.targetCount = result.assetIDs.count
        if let manual = result.manualCoverID, result.assetIDs.contains(manual) {
            result.coverID = manual
        } else {
            result.manualCoverID = nil
            result.coverID = coverID(for: result.assetIDs, records: records, parse: parse)
        }
        result.fallbackLine = fallbackLine(count: result.assetIDs.count, lower: album.quantityLower)
        let pins = Set(result.assetIDs)
        if let pinned = result.pinnedIDs {
            let kept = pinned.filter { pins.contains($0) }
            result.pinnedIDs = kept.isEmpty ? nil : kept
        }
        if let excluded = result.excludedIDs {
            result.excludedIDs = excluded.isEmpty ? nil : excluded
        }
        if let order = result.manualOrder {
            result.manualOrder = order.isEmpty ? nil : order
        }
        result.updatedAt = now
        return result
    }

    /// Removes one photo from the album and stores it as a per-album exclusion, so it
    /// stays out after reload and after a remix. Counts, cover and fallback line update together.
    static func removing(album: Album, photoID: String, records: [String: AssetRecord], now: Date = Date()) -> Album {
        guard album.assetIDs.contains(photoID) else { return album }
        let parse = AlbumPromptParser.parse(album.prompt, now: album.createdAt, calendar: .current)
        let kept = album.assetIDs.filter { $0 != photoID }
        var result = album
        result.undoHistory = album.pushedUndoSnapshot()
        if !result.excludedPhotoIDs.contains(photoID) {
            result.excludedIDs = result.excludedPhotoIDs + [photoID]
        }
        if let pinned = result.pinnedIDs {
            let left = pinned.filter { $0 != photoID }
            result.pinnedIDs = left.isEmpty ? nil : left
        }
        if let order = result.manualOrder {
            let left = order.filter { $0 != photoID }
            result.manualOrder = left.isEmpty ? nil : left
        }
        if result.manualCoverID == photoID { result.manualCoverID = nil }
        return updated(result, assetIDs: kept, records: records, parse: parse, now: now)
    }

    /// Adds chosen photos from the library to the album. Every hand-picked photo is
    /// pinned, so it always stays even when it would not score high enough on its own.
    static func adding(album: Album, photoIDs: [String], records: [String: AssetRecord], now: Date = Date()) -> Album {
        let parse = AlbumPromptParser.parse(album.prompt, now: album.createdAt, calendar: .current)
        var ids = album.assetIDs
        var pinned = album.pinnedPhotoIDs
        var excluded = album.excludedPhotoIDs
        var changed = false
        for id in photoIDs {
            guard let record = records[id], AlbumSelector.isPhotoOnly(record) else { continue }
            if !ids.contains(id) {
                ids.append(id)
                changed = true
                if ids.count >= 500 { break }
            }
            if excluded.contains(id) {
                excluded.removeAll { $0 == id }
                changed = true
            }
            if !pinned.contains(id) {
                pinned.append(id)
                changed = true
            }
        }
        guard changed else { return album }
        var result = album
        result.undoHistory = album.pushedUndoSnapshot()
        result.pinnedIDs = pinned.isEmpty ? nil : pinned
        result.excludedIDs = excluded.isEmpty ? nil : excluded
        return updated(result, assetIDs: ids, records: records, parse: parse, now: now)
    }

    /// Sets the cover chosen by the owner. The choice sticks across reload and remix.
    static func settingCover(album: Album, photoID: String, records: [String: AssetRecord], now: Date = Date()) -> Album {
        guard album.assetIDs.contains(photoID), records[photoID] != nil else { return album }
        guard album.manualCoverID != photoID || album.coverID != photoID else { return album }
        var result = album
        result.undoHistory = album.pushedUndoSnapshot()
        result.manualCoverID = photoID
        result.coverID = photoID
        result.updatedAt = now
        return result
    }

    /// Moves one photo to a new story position (drag to reorder) and saves the explicit order.
    static func moving(album: Album, photoID: String, toIndex: Int, records: [String: AssetRecord], now: Date = Date()) -> Album {
        let current = orderedIDs(album.assetIDs, album: album)
        guard let from = current.firstIndex(of: photoID) else { return album }
        var reordered = current
        reordered.remove(at: from)
        let target = max(0, min(reordered.count, toIndex))
        reordered.insert(photoID, at: target)
        guard reordered != current else { return album }
        var result = album
        result.undoHistory = album.pushedUndoSnapshot()
        result.manualOrder = reordered
        let parse = AlbumPromptParser.parse(album.prompt, now: album.createdAt, calendar: .current)
        return updated(result, assetIDs: reordered, records: records, parse: parse, now: now)
    }

    /// Undoes the last album edit (remove, add, cover, reorder or restore removed).
    /// The history is saved in the album, so Undo still works after a relaunch.
    static func undoing(album: Album, now: Date = Date()) -> Album {
        guard var history = album.undoHistory, let last = history.popLast() else { return album }
        var result = album
        result.assetIDs = last.assetIDs
        result.coverID = last.coverID
        result.targetCount = last.targetCount
        result.fallbackLine = last.fallbackLine
        result.excludedIDs = last.excludedIDs
        result.pinnedIDs = last.pinnedIDs
        result.manualOrder = last.manualOrder
        result.manualCoverID = last.manualCoverID
        result.updatedAt = now
        result.undoHistory = history.isEmpty ? nil : history
        return result
    }

    /// Brings every photo removed from this album back into the story. The removed
    /// IDs leave the exclusion list, so they stay in the album across reload and remix.
    static func restoringRemoved(album: Album, records: [String: AssetRecord], now: Date = Date()) -> Album {
        let parse = AlbumPromptParser.parse(album.prompt, now: album.createdAt, calendar: .current)
        let removed = album.excludedPhotoIDs.filter { id in
            guard let record = records[id] else { return false }
            return AlbumSelector.isPhotoOnly(record)
        }
        guard !removed.isEmpty else { return album }
        var ids = orderedIDs(album.assetIDs, album: album)
        let sorted = removed.sorted { lhs, rhs in
            let l = records[lhs]?.creationDate ?? .distantPast
            let r = records[rhs]?.creationDate ?? .distantPast
            if l != r { return l < r }
            return lhs < rhs
        }
        for id in sorted where !ids.contains(id) { ids.append(id) }
        let restored = Set(sorted)
        let left = album.excludedPhotoIDs.filter { !restored.contains($0) }
        var result = album
        result.undoHistory = album.pushedUndoSnapshot()
        result.excludedIDs = left.isEmpty ? nil : left
        return updated(result, assetIDs: ids, records: records, parse: parse, now: now)
    }

    /// Every photo in the library that is not in the album yet, so the owner can add any
    /// photo by hand. Matching photos come first, best score first; the rest follow by date.
    static func candidateIDs(for album: Album, records: [String: AssetRecord], limit: Int = 300) -> [String] {
        let parse = AlbumPromptParser.parse(album.prompt, now: album.createdAt, calendar: .current)
        let existing = Set(album.assetIDs)
        let pool = records.values.filter { AlbumSelector.isPhotoOnly($0) && !existing.contains($0.id) }
        let matching = pool.filter { record in
            guard album.orientation.matches(record) else { return false }
            guard AlbumSelector.passesDate(record, start: parse.dateStart, end: parse.dateEnd) else { return false }
            guard AlbumSelector.passesPlace(record, place: parse.place) else { return false }
            guard AlbumSelector.passesPeople(record, parse: parse) else { return false }
            guard AlbumSelector.passesGroups(record, groups: parse.subjectGroups, excluded: parse.excludedGroups) else { return false }
            return true
        }
        let ranked = AlbumSelector.rankedCandidates(matching, parse: parse, groups: parse.subjectGroups).map(\.id)
        let rankedSet = Set(ranked)
        let others = pool.filter { !rankedSet.contains($0.id) }.sorted { lhs, rhs in
            let l = lhs.creationDate ?? .distantPast
            let r = rhs.creationDate ?? .distantPast
            if l != r { return l > r }
            return lhs.id < rhs.id
        }.map(\.id)
        return Array((ranked + others).prefix(max(0, limit)))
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
        let excludedSet = Set(album.excludedPhotoIDs)
        let groups = extraParse.subjectGroups.isEmpty ? baseParse.subjectGroups : extraParse.subjectGroups
        let excluded = baseParse.excludedGroups + extraParse.excludedGroups
        let startDate = baseParse.dateStart ?? extraParse.dateStart
        let endDate = baseParse.dateEnd ?? extraParse.dateEnd
        let place = baseParse.place ?? extraParse.place
        let pool = records.values.filter { record in
            guard AlbumSelector.isPhotoOnly(record), !existingSet.contains(record.id), !excludedSet.contains(record.id) else { return false }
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
        let baseIDs = result.manualOrder == nil ? ordered : combinedIDs
        result = updated(result, assetIDs: baseIDs, records: records, parse: scoringParse, now: now)
        result.remixCount += 1
        if extras.isEmpty && result.fallbackLine == nil {
            result.fallbackLine = "No more photos match “\(followUp.trimmingCharacters(in: .whitespacesAndNewlines))” yet. Try a different follow-up."
        }
        let resultRecords = result.assetIDs.compactMap { records[$0] }
        let photos = resultRecords.enumerated().map { offset, record in
            AlbumPhoto(record: record,
                       reason: AlbumSelector.reason(for: record, parse: scoringParse),
                       score: AlbumSelector.score(record, parse: scoringParse, groups: groups),
                       caption: AlbumSelector.captionLine(for: record, parse: scoringParse, albumRecords: resultRecords, index: offset))
        }
        return .built(album: result, photos: photos)
    }
}

extension Album {
    fileprivate func editSnapshot() -> AlbumEditSnapshot {
        AlbumEditSnapshot(assetIDs: assetIDs,
                          coverID: coverID,
                          targetCount: targetCount,
                          fallbackLine: fallbackLine,
                          excludedIDs: excludedIDs,
                          pinnedIDs: pinnedIDs,
                          manualOrder: manualOrder,
                          manualCoverID: manualCoverID,
                          updatedAt: updatedAt)
    }

    fileprivate func pushedUndoSnapshot(limit: Int = 20) -> [AlbumEditSnapshot] {
        var list = undoHistory ?? []
        list.append(editSnapshot())
        if list.count > limit { list.removeFirst(list.count - limit) }
        return list
    }

    /// True when the owner can undo an edit in this album.
    var canUndoEdit: Bool { !(undoHistory ?? []).isEmpty }
    /// How many removed photos can be restored in this album.
    var removedCount: Int { excludedPhotoIDs.count }
}
