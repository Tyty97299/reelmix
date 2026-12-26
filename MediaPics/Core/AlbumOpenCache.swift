import Foundation
import os

/// The result of opening one album, from the in-memory cache or freshly computed.
struct AlbumOpenResult: Sendable {
    var photos: [AlbumPhoto]
    var usedCache: Bool
    var milliseconds: Double
}

/// Keeps the resolved photo list for an open album in memory, keyed by the album state
/// and the current tags of its photo IDs. Opening the same album again is a cache hit:
/// no prompt parsing, no reason lines and no tag pass. Any edit, remix or re-tag changes
/// the signature and the cache recomputes once.
final class AlbumOpenCache {
    static let signposter = OSSignposter(subsystem: "com.tyty97299.reelmix", category: "AlbumOpen")

    private struct Entry {
        var signature: String
        var photos: [AlbumPhoto]
    }

    private var entries: [String: Entry] = [:]
    private(set) var hits = 0
    private(set) var misses = 0

    init() {}

    func invalidate() {
        entries.removeAll()
    }

    func invalidate(albumID: String) {
        entries.removeValue(forKey: albumID)
    }

    private func signature(for album: Album, records: [String: AssetRecord]) -> String {
        var parts: [String] = [
            album.id,
            album.prompt,
            String(album.createdAt.timeIntervalSince1970),
            String(album.updatedAt.timeIntervalSince1970),
            album.orientation.rawValue
        ]
        for id in album.assetIDs {
            if let record = records[id] {
                let version = record.tags?.tagVersion ?? 0
                let modified = record.modificationDate?.timeIntervalSince1970 ?? 0
                let print = record.tags?.fingerprint ?? ""
                parts.append("\(id):\(version):\(modified):\(print)")
            } else {
                parts.append("\(id):missing")
            }
        }
        return parts.joined(separator: "|")
    }

    private static func nowMilliseconds() -> Double {
        Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000.0
    }

    /// Opens an album: resolves its live photo IDs in order with the short reason and
    /// caption lines. The second and later opens return the cached list straight away.
    func photos(for album: Album, records: [String: AssetRecord], calendar: Calendar = .current) -> AlbumOpenResult {
        let started = Self.nowMilliseconds()
        let key = signature(for: album, records: records)
        if let entry = entries[album.id], entry.signature == key {
            hits += 1
            Self.signposter.emitEvent("AlbumOpenCacheHit")
            return AlbumOpenResult(photos: entry.photos, usedCache: true, milliseconds: Self.nowMilliseconds() - started)
        }
        misses += 1
        let state = Self.signposter.beginInterval("AlbumOpen")
        let parse = AlbumPromptParser.parse(album.prompt, now: album.createdAt, calendar: calendar)
        let ordered = album.assetIDs.compactMap { records[$0] }
        var photos: [AlbumPhoto] = []
        photos.reserveCapacity(ordered.count)
        for (index, record) in ordered.enumerated() {
            photos.append(AlbumPhoto(record: record,
                                     reason: AlbumSelector.reason(for: record, parse: parse),
                                     score: 0,
                                     caption: AlbumSelector.captionLine(for: record, parse: parse, albumRecords: ordered, index: index, calendar: calendar)))
        }
        Self.signposter.endInterval("AlbumOpen", state)
        entries[album.id] = Entry(signature: key, photos: photos)
        return AlbumOpenResult(photos: photos, usedCache: false, milliseconds: Self.nowMilliseconds() - started)
    }
}

/// A lightweight, sorted list of photo IDs for a large library grid. The grid asks only
/// for the small window of rows that is on screen, so a 5,000-photo library never builds
/// thousands of cells at once.
struct AlbumScrollPlan: Sendable {
    let orderedIDs: [String]

    init(records: [AssetRecord]) {
        orderedIDs = records.sorted { lhs, rhs in
            let l = lhs.creationDate ?? .distantPast
            let r = rhs.creationDate ?? .distantPast
            if l != r { return l > r }
            return lhs.id < rhs.id
        }.map(\.id)
    }

    func visibleIDs(offset: Int, window: Int) -> [String] {
        guard !orderedIDs.isEmpty, window > 0 else { return [] }
        let start = max(0, min(offset, orderedIDs.count))
        let end = min(orderedIDs.count, start + window)
        guard start < end else { return [] }
        return Array(orderedIDs[start..<end])
    }
}

/// Measured scroll cost for a large library, with signposts around the work.
struct ScrollMeasurement: Sendable {
    var libraryCount: Int
    var frames: Int
    var visiblePerFrame: Int
    var totalMilliseconds: Double
    var maxFrameMilliseconds: Double
}

enum AlbumPerformance {
    static let signposter = OSSignposter(subsystem: "com.tyty97299.reelmix", category: "LibraryScroll")

    static func measureScroll(records: [AssetRecord], frames: Int = 120, window: Int = 18, step: Int = 24) -> (plan: AlbumScrollPlan, measurement: ScrollMeasurement) {
        let state = signposter.beginInterval("LibraryScroll")
        let started = Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000.0
        let plan = AlbumScrollPlan(records: records)
        var maxFrame = 0.0
        if frames > 0 {
            for index in 0..<frames {
                let frameStart = Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000.0
                let offset = (index * step) % max(1, plan.orderedIDs.count)
                _ = plan.visibleIDs(offset: offset, window: window)
                let frameMs = Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000.0 - frameStart
                if frameMs > maxFrame { maxFrame = frameMs }
            }
        }
        let total = Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000.0 - started
        signposter.endInterval("LibraryScroll", state)
        let measurement = ScrollMeasurement(libraryCount: records.count,
                                            frames: frames,
                                            visiblePerFrame: window,
                                            totalMilliseconds: total,
                                            maxFrameMilliseconds: maxFrame)
        return (plan, measurement)
    }
}
