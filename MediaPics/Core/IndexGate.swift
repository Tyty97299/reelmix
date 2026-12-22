import Foundation

/// Real tagging progress for the index gate. Every number comes from the index or the
/// measured tagging speed, never from a guess.
struct TaggingProgress: Equatable, Sendable {
    var total: Int
    var tagged: Int
    var isScanning: Bool
    var photosPerSecond: Double?
    var etaSeconds: Double?

    var isComplete: Bool { total > 0 && tagged >= total }
    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, Double(tagged) / Double(total)))
    }

    /// For example "1,204 of 3,500 photos tagged".
    var progressLine: String {
        "\(IndexGate.grouped(tagged)) of \(IndexGate.grouped(total)) photos tagged"
    }

    /// The time left, only from the measured tagging speed.
    var etaLine: String? {
        guard !isComplete, total > 0 else { return nil }
        guard let etaSeconds else {
            return isScanning ? "Measuring tagging speed" : nil
        }
        return IndexGate.etaText(etaSeconds)
    }
}

/// The indexing gate. The AI album button stays disabled until every photo is tagged,
/// and the album builder calls the same guard at the model level so no screen can
/// bypass it.
enum IndexGate {
    static func allowsAlbumCreation(total: Int, tagged: Int) -> Bool {
        total > 0 && tagged >= total
    }

    /// Plain reason why the gate is closed, or nil when it is open.
    static func blockReason(total: Int, tagged: Int) -> String? {
        if total <= 0 {
            return "No photos are in your library yet. Add photos, then tag them to make an album."
        }
        if tagged >= total { return nil }
        let left = max(0, total - tagged)
        return "Tagging is not finished yet: \(grouped(tagged)) of \(grouped(total)) photos tagged. \(grouped(left)) photos still need tags before an album can be made."
    }

    static func grouped(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// "About 12 min left", "About 40 s left" or "Almost done".
    static func etaText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "Almost done" }
        if seconds <= 1.2 { return "Almost done" }
        if seconds < 60 { return "About \(Int(seconds.rounded())) s left" }
        let minutes = Int((seconds / 60).rounded(.up))
        if minutes < 60 { return "About \(minutes) min left" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "About \(hours) h left" : "About \(hours) h \(rest) min left"
    }

    /// True when a record carries a current tag set from the tagger.
    static func isTagged(_ record: AssetRecord?) -> Bool {
        guard let tags = record?.tags else { return false }
        return tags.tagVersion >= PhotoTagger.version
    }

    /// Counts the tagged photos in an index snapshot for the given photo IDs.
    static func taggedCount(records: [String: AssetRecord], photoIDs: [String]) -> Int {
        var count = 0
        for id in photoIDs where isTagged(records[id]) { count += 1 }
        return count
    }

    /// True when a record has a current tag set that also matches the photo's modification date.
    static func isCurrentTagged(_ record: AssetRecord?, modified: Date?) -> Bool {
        guard let record, isTagged(record) else { return false }
        return record.isCurrent(forModificationDate: modified)
    }

    /// Counts tagged photos whose tag set is current for the photo's modification date.
    /// A photo that changed in Photos is not counted until it is tagged again.
    static func taggedCount(records: [String: AssetRecord], photoIDs: [String], modificationDates: [String: Date?]) -> Int {
        var count = 0
        for id in photoIDs {
            let modified: Date? = modificationDates[id] ?? nil
            if isCurrentTagged(records[id], modified: modified) { count += 1 }
        }
        return count
    }
}

/// Measures the real tagging speed from progress samples and derives the time left.
/// The rate is an exponential moving average of samples, so the estimate reacts to
/// the current device and library without jumping on one slow photo.
final class TaggingSpeedEstimator {
    private static let storageKey = "mediapics.secondsPerPhoto"

    private var lastTagged: Int?
    private var lastTime: Date?
    private var secondsPerPhoto: Double?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let stored = defaults.object(forKey: Self.storageKey) as? Double, stored > 0, stored.isFinite {
            secondsPerPhoto = stored
        }
    }

    private let defaults: UserDefaults

    var measuredSecondsPerPhoto: Double? { secondsPerPhoto }

    var photosPerSecond: Double? {
        guard let secondsPerPhoto, secondsPerPhoto > 0 else { return nil }
        return 1.0 / secondsPerPhoto
    }

    func reset() {
        lastTagged = nil
        lastTime = nil
        secondsPerPhoto = nil
        defaults.removeObject(forKey: Self.storageKey)
    }

    /// Feeds one progress sample. Samples that do not advance the tagged count are ignored.
    func record(tagged: Int, at time: Date = Date()) {
        guard let previousTagged = lastTagged, let previousTime = lastTime else {
            lastTagged = tagged
            lastTime = time
            return
        }
        let deltaCount = tagged - previousTagged
        let deltaTime = time.timeIntervalSince(previousTime)
        guard deltaCount > 0, deltaTime > 0.05 else { return }
        let sample = deltaTime / Double(deltaCount)
        if let current = secondsPerPhoto {
            secondsPerPhoto = current * 0.65 + sample * 0.35
        } else {
            secondsPerPhoto = sample
        }
        defaults.set(secondsPerPhoto, forKey: Self.storageKey)
        lastTagged = tagged
        lastTime = time
    }

    /// Estimated seconds left for the remaining photos, from the measured speed.
    func etaSeconds(remaining: Int) -> Double? {
        guard remaining > 0, let secondsPerPhoto else { return nil }
        return Double(remaining) * secondsPerPhoto
    }
}
