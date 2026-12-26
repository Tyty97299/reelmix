import Foundation

/// The result of one album build. The gate is checked here, at the model level, so
/// no screen or shortcut can make an album before every photo is tagged.
enum AlbumBuildOutcome: Sendable {
    case blocked(String)
    case built(album: Album, photos: [AlbumPhoto])
}

enum AlbumBuilder {
    /// Builds a new album from plain words and the current index snapshot.
    static func build(prompt: String,
                      quantity: AlbumQuantity,
                      orientation: AlbumOrientation,
                      records: [String: AssetRecord],
                      featureVectors: [String: [Float]] = [:],
                      progress: TaggingProgress,
                      now: Date = Date(),
                      calendar: Calendar = .current) -> AlbumBuildOutcome {
        // Model-level gate: every photo must be tagged first.
        if let reason = IndexGate.blockReason(total: progress.total, tagged: progress.tagged) {
            return .blocked(reason)
        }
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return .blocked("Type what kind of album you want first.")
        }
        let parse = AlbumPromptParser.parse(trimmed, now: now, calendar: calendar)
        return build(prompt: trimmed, parse: parse, quantity: quantity, orientation: orientation, records: records, featureVectors: featureVectors, progress: progress, now: now, calendar: calendar)
    }

    /// Builds an album from an already parsed request. Used by remix and by the first build.
    static func build(prompt: String,
                      parse: AlbumPromptParse,
                      quantity: AlbumQuantity,
                      orientation: AlbumOrientation,
                      records: [String: AssetRecord],
                      featureVectors: [String: [Float]] = [:],
                      progress: TaggingProgress,
                      now: Date = Date(),
                      calendar: Calendar = .current) -> AlbumBuildOutcome {
        if let reason = IndexGate.blockReason(total: progress.total, tagged: progress.tagged) {
            return .blocked(reason)
        }
        let rules = AlbumRules(parse: parse, quantity: quantity, orientation: orientation)
        // select() sorts the records itself, so dictionary order never changes the picks.
        let candidates = Array(records.values)
        let result = AlbumSelector.select(records: candidates, rules: rules, featureVectors: featureVectors)
        let name = AlbumSelector.albumName(for: parse, orientation: orientation, now: now, calendar: calendar)
        let liveIDs = result.photos.map(\.id).filter { records[$0] != nil }
        let album = Album(
            id: UUID().uuidString,
            name: name,
            prompt: prompt,
            quantityLower: quantity.lower,
            quantityUpper: quantity.upper,
            orientation: orientation,
            assetIDs: liveIDs,
            coverID: AlbumSelector.coverID(for: result.photos, parse: parse),
            targetCount: result.targetCount,
            fallbackLine: result.fallbackLine,
            understoodLine: understoodLine(parse: parse, quantity: quantity, orientation: orientation),
            createdAt: now,
            updatedAt: now,
            remixCount: 0
        )
        return .built(album: album, photos: result.photos)
    }

    /// Remixes an existing album with a new prompt, keeping its identity.
    static func remix(album: Album,
                      prompt: String,
                      quantity: AlbumQuantity,
                      orientation: AlbumOrientation,
                      records: [String: AssetRecord],
                      featureVectors: [String: [Float]] = [:],
                      progress: TaggingProgress,
                      now: Date = Date(),
                      calendar: Calendar = .current) -> AlbumBuildOutcome {
        if let reason = IndexGate.blockReason(total: progress.total, tagged: progress.tagged) {
            return .blocked(reason)
        }
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return .blocked("Type what kind of album you want first.")
        }
        // A follow-up such as "more sunsets" keeps the album's photos and adds the
        // highest scoring photos that answer the follow-up.
        if AlbumEditor.isFollowUp(trimmed), !album.assetIDs.isEmpty {
            return AlbumEditor.more(album: album, followUp: trimmed, records: records, featureVectors: featureVectors, now: now, calendar: calendar)
        }
        let parse = AlbumPromptParser.parse(trimmed, now: now, calendar: calendar)
        switch build(prompt: trimmed, parse: parse, quantity: quantity, orientation: orientation, records: records, featureVectors: featureVectors, progress: progress, now: now, calendar: calendar) {
        case .blocked(let reason):
            return .blocked(reason)
        case .built(let fresh, let photos):
            var updated = album
            updated.name = fresh.name
            updated.prompt = fresh.prompt
            updated.quantityLower = fresh.quantityLower
            updated.quantityUpper = fresh.quantityUpper
            updated.orientation = fresh.orientation
            // A removed photo stays out of this album, and a hand-added photo stays in,
            // even after a full remix with a new prompt.
            let excluded = Set(album.excludedPhotoIDs)
            let pinned = album.pinnedPhotoIDs
            var ids = fresh.assetIDs.filter { !excluded.contains($0) }
            for id in pinned where !ids.contains(id) {
                guard let record = records[id], AlbumSelector.isPhotoOnly(record) else { continue }
                ids.append(id)
            }
            let parse = AlbumPromptParser.parse(trimmed, now: now, calendar: calendar)
            if album.manualOrder != nil {
                updated.manualOrder = album.manualOrder
            }
            let ordered = AlbumEditor.orderedIDs(ids, album: updated)
            updated.assetIDs = ordered
            updated.pinnedIDs = album.pinnedIDs
            updated.excludedIDs = album.excludedIDs
            updated.manualCoverID = album.manualCoverID.flatMap { ordered.contains($0) ? $0 : nil }
            if let manualCover = updated.manualCoverID {
                updated.coverID = manualCover
            } else {
                updated.coverID = AlbumEditor.coverID(for: ordered, records: records, parse: parse)
            }
            updated.targetCount = ordered.count
            updated.fallbackLine = AlbumEditor.fallbackLine(count: ordered.count, lower: fresh.quantityLower)
            updated.understoodLine = fresh.understoodLine
            updated.updatedAt = now
            updated.remixCount += 1
            let orderedRecords = ordered.compactMap { records[$0] }
            return .built(album: updated, photos: orderedRecords.enumerated().map { offset, record in
                AlbumPhoto(record: record,
                           reason: AlbumSelector.reason(for: record, parse: parse),
                           score: AlbumSelector.score(record, parse: parse, groups: parse.subjectGroups),
                           caption: AlbumSelector.captionLine(for: record, parse: parse, albumRecords: orderedRecords, index: offset))
            })
        }
    }

    static func understoodLine(parse: AlbumPromptParse, quantity: AlbumQuantity, orientation: AlbumOrientation) -> String {
        var copy = parse
        copy.quantity = quantity
        copy.orientation = orientation
        return copy.understoodLine
    }
}
