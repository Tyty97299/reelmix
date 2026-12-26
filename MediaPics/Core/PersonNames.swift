import Foundation

/// One recurring face group from the local photo index. A group is never a name until
/// the owner types one; names stay on this iPhone and are never uploaded.
struct PersonGroup: Identifiable, Hashable, Sendable {
    let id: String
    let name: String?
    let photoCount: Int

    var displayName: String { name ?? id }
}

/// Applies local person names to records and lists the face groups for the People section.
enum PersonNameBook {
    /// Writes display names into `tags.knownPersonNames` in the same order as `tags.knownPeople`.
    /// Unnamed groups keep their stable id ("Person 1") so they are never guessed by name.
    static func applying(names: [String: String], to record: AssetRecord) -> AssetRecord {
        guard let tags = record.tags, !tags.knownPeople.isEmpty else { return record }
        let resolved = tags.knownPeople.map { id in
            let trimmed = names[id]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? id : trimmed
        }
        if tags.knownPersonNames == resolved { return record }
        var copy = record
        var updated = tags
        updated.knownPersonNames = resolved
        copy.tags = updated
        return copy
    }

    static func applying(names: [String: String], to records: [AssetRecord]) -> [AssetRecord] {
        records.map { applying(names: names, to: $0) }
    }

    static func applying(names: [String: String], to records: [String: AssetRecord]) -> [String: AssetRecord] {
        var result: [String: AssetRecord] = [:]
        for (id, record) in records {
            result[id] = applying(names: names, to: record)
        }
        return result
    }

    /// Face groups the app already made, sorted by their stable id, with photo counts.
    static func groups(records: [AssetRecord], names: [String: String]) -> [PersonGroup] {
        var counts: [String: Int] = [:]
        for record in records {
            for id in record.tags?.knownPeople ?? [] {
                counts[id, default: 0] += 1
            }
        }
        return counts.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map { id in
            let trimmed = names[id]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return PersonGroup(id: id, name: trimmed.isEmpty ? nil : trimmed, photoCount: counts[id] ?? 0)
        }
    }
}

/// Local-only storage for person names in Application Support/MediaPics/people.json.
/// There is no network code in this store: names never leave the device.
actor PersonNameStore {
    nonisolated let fileURL: URL
    private var saved: [String: String]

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
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            saved = decoded
        } else {
            saved = [:]
        }
    }

    func names() -> [String: String] { saved }

    func setName(_ name: String, for personID: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            saved.removeValue(forKey: personID)
            persist()
            return
        }
        saved[personID] = trimmed
        persist()
    }

    func removeName(for personID: String) {
        guard saved.removeValue(forKey: personID) != nil else { return }
        persist()
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(saved)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // Keep the in-memory name for this session if the local write fails.
        }
    }
}
