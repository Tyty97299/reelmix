import Foundation

/// The last saved tagging progress, so a second launch shows the real progress line
/// and time left at once and does not tag the whole library again.
struct TagCacheSnapshot: Codable, Equatable, Sendable {
    var total: Int
    var tagged: Int
    var pendingAtStart: Int
    var updatedAt: Date

    var isComplete: Bool { total > 0 && tagged >= total }

    var scanUpdate: ScanUpdate {
        ScanUpdate(total: total,
                   tagged: min(max(0, tagged), max(0, total)),
                   scannedThisRun: 0,
                   pendingAtStart: max(0, pendingAtStart),
                   isDone: isComplete,
                   wasCancelled: false)
    }
}

/// Small on-device cache for the tagging progress snapshot.
final class TagCacheStore {
    static let key = "mediapics.tagCacheSnapshot"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> TagCacheSnapshot? {
        guard let data = defaults.data(forKey: Self.key) else { return nil }
        return try? JSONDecoder().decode(TagCacheSnapshot.self, from: data)
    }

    func save(_ snapshot: TagCacheSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: Self.key)
    }

    func save(total: Int, tagged: Int, pendingAtStart: Int? = nil, at date: Date = Date()) {
        let safeTotal = max(0, total)
        let safeTagged = min(safeTotal, max(0, tagged))
        let snapshot = TagCacheSnapshot(total: safeTotal,
                                        tagged: safeTagged,
                                        pendingAtStart: max(0, pendingAtStart ?? (safeTotal - safeTagged)),
                                        updatedAt: date)
        save(snapshot)
    }

    func clear() {
        defaults.removeObject(forKey: Self.key)
    }
}

/// Builds the progress line and time left from the cached snapshot and the saved speed,
/// so closing and reopening the app keeps the numbers correct before the scan resumes.
enum TagCache {
    static func progress(snapshot: TagCacheSnapshot?, photosPerSecond: Double?, isScanning: Bool) -> TaggingProgress? {
        guard let snapshot else { return nil }
        let total = max(0, snapshot.total)
        let tagged = min(total, max(0, snapshot.tagged))
        let remaining = max(0, total - tagged)
        var eta: Double? = nil
        if let photosPerSecond, photosPerSecond > 0, remaining > 0 {
            eta = Double(remaining) / photosPerSecond
        }
        return TaggingProgress(total: total,
                               tagged: tagged,
                               isScanning: isScanning,
                               photosPerSecond: photosPerSecond,
                               etaSeconds: eta)
    }
}
