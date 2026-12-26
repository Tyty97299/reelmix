import Foundation

/// One recurring face group from the local photo index. A group is never a name until
/// the owner types one; names stay on this iPhone and are never uploaded.
struct PersonGroup: Identifiable, Hashable, Sendable {
    let id: String
    let name: String?
    let photoCount: Int

    var displayName: String { name ?? id }
}

/// Applies local person names and merges to records and lists the face groups for the
/// People section. A merge joins two face groups that are the same person under one
/// canonical id and one name. Everything stays on this iPhone.
enum PersonNameBook {
    private static func trimmed(_ value: String?) -> String? {
        guard let value else { return nil }
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? nil : clean
    }

    /// Follows merge links to the canonical person id, guarding against cycles.
    static func canonicalID(_ id: String, merges: [String: String]) -> String {
        var current = id
        var seen: Set<String> = []
        while let next = merges[current], next != current, !seen.contains(current) {
            seen.insert(current)
            current = next
        }
        return current
    }

    /// Merges two groups into one canonical group with one name. When no new name is
    /// given, an existing name is kept so a merge never loses a name. Any earlier
    /// aliases of the secondary group move to the primary canonical id too.
    static func merged(names: [String: String],
                       merges: [String: String],
                       primaryID: String,
                       secondaryID: String,
                       name: String? = nil) -> (names: [String: String], merges: [String: String]) {
        let primary = canonicalID(primaryID, merges: merges)
        let secondary = canonicalID(secondaryID, merges: merges)
        guard primary != secondary else { return (names, merges) }

        var newMerges = merges
        for (alias, target) in merges where canonicalID(target, merges: merges) == secondary {
            newMerges[alias] = primary
        }
        newMerges[secondary] = primary
        newMerges.removeValue(forKey: primary)

        let explicit = trimmed(name)
        let chosen = explicit ?? trimmed(names[primary]) ?? trimmed(names[secondary]) ?? ""
        var newNames = names
        var secondaryMembers: Set<String> = [secondary]
        for (alias, target) in merges where canonicalID(target, merges: merges) == secondary {
            secondaryMembers.insert(alias)
        }
        for id in secondaryMembers {
            newNames.removeValue(forKey: id)
        }
        if chosen.isEmpty {
            newNames.removeValue(forKey: primary)
        } else {
            newNames[primary] = chosen
        }
        return (newNames, newMerges)
    }

    /// Writes display names into `tags.knownPersonNames` in the same order as `tags.knownPeople`.
    /// Merge aliases become their canonical id first, duplicates are removed, and unnamed
    /// groups keep their stable id ("Person 1") so they are never guessed by name.
    static func applying(names: [String: String], merges: [String: String] = [:], to record: AssetRecord) -> AssetRecord {
        guard let tags = record.tags, !tags.knownPeople.isEmpty else { return record }
        var people: [String] = []
        for id in tags.knownPeople {
            let canonical = canonicalID(id, merges: merges)
            if !people.contains(canonical) { people.append(canonical) }
        }
        let resolved = people.map { id in
            trimmed(names[id]) ?? id
        }
        if tags.knownPeople == people && tags.knownPersonNames == resolved { return record }
        var copy = record
        var updated = tags
        updated.knownPeople = people
        updated.knownPersonNames = resolved
        copy.tags = updated
        return copy
    }

    static func applying(names: [String: String], merges: [String: String] = [:], to records: [AssetRecord]) -> [AssetRecord] {
        records.map { applying(names: names, merges: merges, to: $0) }
    }

    static func applying(names: [String: String], merges: [String: String] = [:], to records: [String: AssetRecord]) -> [String: AssetRecord] {
        var result: [String: AssetRecord] = [:]
        for (id, record) in records {
            result[id] = applying(names: names, merges: merges, to: record)
        }
        return result
    }

    /// Face groups the app already made, sorted by their stable id, with photo counts.
    /// Merged groups appear once under their canonical id.
    static func groups(records: [AssetRecord], names: [String: String], merges: [String: String] = [:]) -> [PersonGroup] {
        var counts: [String: Int] = [:]
        for record in records {
            var seen: Set<String> = []
            for id in record.tags?.knownPeople ?? [] {
                let canonical = canonicalID(id, merges: merges)
                if seen.insert(canonical).inserted {
                    counts[canonical, default: 0] += 1
                }
            }
        }
        return counts.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map { id in
            PersonGroup(id: id, name: trimmed(names[id]), photoCount: counts[id] ?? 0)
        }
    }
}

/// The local people book stored in Application Support/MediaPics/people.json: local
/// display names plus merge links. It also reads the older v1.0.7 name-only dictionary.
struct PersonBook: Codable, Equatable, Sendable {
    var names: [String: String] = [:]
    var merges: [String: String] = [:]
}

/// Local-only storage for person names and merges in Application Support/MediaPics/people.json.
/// There is no network code in this store: names and merges never leave the device.
actor PersonNameStore {
    nonisolated let fileURL: URL
    private var saved: PersonBook

    init(directoryURL: URL? = nil) {
        let directory: URL
        if let directoryURL {
            directory = directoryURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            directory = base.appendingPathComponent("MediaPics", isDirectory: true)
        }
        fileURL = directory.appendingPathComponent("people.json")
        if let data = try? Data(contentsOf: fileURL) {
            if let book = try? JSONDecoder().decode(PersonBook.self, from: data) {
                saved = book
            } else if let old = try? JSONDecoder().decode([String: String].self, from: data) {
                saved = PersonBook(names: old, merges: [:])
            } else {
                saved = PersonBook()
            }
        } else {
            saved = PersonBook()
        }
    }

    func names() -> [String: String] { saved.names }
    func merges() -> [String: String] { saved.merges }
    func book() -> PersonBook { saved }

    func setName(_ name: String, for personID: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            saved.names.removeValue(forKey: personID)
            persist()
            return
        }
        saved.names[personID] = trimmed
        persist()
    }

    func removeName(for personID: String) {
        guard saved.names.removeValue(forKey: personID) != nil else { return }
        persist()
    }

    func merge(primaryID: String, secondaryID: String, name: String? = nil) {
        let updated = PersonNameBook.merged(names: saved.names,
                                            merges: saved.merges,
                                            primaryID: primaryID,
                                            secondaryID: secondaryID,
                                            name: name)
        saved.names = updated.names
        saved.merges = updated.merges
        persist()
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(saved)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // Keep the in-memory names and merges for this session if the local write fails.
        }
    }
}
