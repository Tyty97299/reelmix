import Foundation
import CryptoKit

struct IndexManifest: Codable, Sendable {
    var records: [String: AssetRecord] = [:]
    var lastScanDate: Date? = nil
}

/// Keeps scanned metadata in one JSON manifest and feature-print vectors in small binary files.
/// It lives in Application Support on this iPhone and is saved in atomic writes so a scan can resume.
actor AssetIndexStore {
    nonisolated let directoryURL: URL
    nonisolated let metadataURL: URL
    nonisolated let printsURL: URL
    private var manifest: IndexManifest

    init(directoryURL: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let root = directoryURL ?? base.appendingPathComponent("MediaPics", isDirectory: true).appendingPathComponent("index", isDirectory: true)
        self.directoryURL = root
        self.metadataURL = root.appendingPathComponent("metadata.json")
        self.printsURL = root.appendingPathComponent("prints", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: printsURL, withIntermediateDirectories: true)
        self.manifest = Self.readManifest(at: metadataURL)
    }

    private static func readManifest(at url: URL) -> IndexManifest {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(IndexManifest.self, from: data) else { return IndexManifest() }
        return decoded
    }

    // MARK: - Records

    func allRecords() -> [AssetRecord] {
        Array(manifest.records.values)
    }

    func recordCount() -> Int { manifest.records.count }

    func record(for id: String) -> AssetRecord? { manifest.records[id] }

    func lastScanDate() -> Date? { manifest.lastScanDate }

    func upsert(_ record: AssetRecord) {
        manifest.records[record.id] = record
    }

    func completeScan(at date: Date = Date()) {
        manifest.lastScanDate = date
        save()
    }

    func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(manifest) else { return }
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            try data.write(to: metadataURL, options: [.atomic])
        } catch {
            // The next save retries. The in-memory index is still valid for this run.
        }
    }

    func clear() {
        manifest = IndexManifest()
        try? FileManager.default.removeItem(at: metadataURL)
        if let files = try? FileManager.default.contentsOfDirectory(at: printsURL, includingPropertiesForKeys: nil) {
            for file in files { try? FileManager.default.removeItem(at: file) }
        }
    }

    /// Real size of the index on disk, in bytes.
    func indexSizeBytes() -> Int64 {
        var total: Int64 = 0
        if let size = try? FileManager.default.attributesOfItem(atPath: metadataURL.path)[.size] as? NSNumber {
            total += size.int64Value
        }
        if let files = try? FileManager.default.contentsOfDirectory(at: printsURL, includingPropertiesForKeys: [.fileSizeKey]) {
            for file in files {
                if let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    total += Int64(size)
                }
            }
        }
        return total
    }

    // MARK: - Feature prints

    nonisolated func featureFileName(for id: String) -> String {
        let digest = SHA256.hash(data: Data(id.utf8))
        return digest.prefix(16).map { String(format: "%02x", $0) }.joined() + ".f32"
    }

    /// Stores raw Float32 values. Returns the file name used by the AssetRecord.
    func saveFeatureVector(_ vector: [Float], for id: String) -> String? {
        guard !vector.isEmpty else { return nil }
        let name = featureFileName(for: id)
        let url = printsURL.appendingPathComponent(name)
        let data = vector.withUnsafeBufferPointer { buffer in
            Data(buffer: buffer)
        }
        do {
            try FileManager.default.createDirectory(at: printsURL, withIntermediateDirectories: true)
            try data.write(to: url, options: [.atomic])
            return name
        } catch {
            return nil
        }
    }

    func featureVector(for record: AssetRecord) -> [Float]? {
        guard let file = record.featureFile else { return nil }
        return Self.readVector(at: printsURL.appendingPathComponent(file))
    }

    func featureVectors(for records: [AssetRecord]) -> [String: [Float]] {
        var result: [String: [Float]] = [:]
        for record in records {
            if let vector = featureVector(for: record) { result[record.id] = vector }
        }
        return result
    }

    // MARK: - Face prints

    /// Deterministic file name for the face vector of one asset, next to the photo feature print.
    nonisolated func faceFileName(for id: String) -> String {
        "face-" + featureFileName(for: id)
    }

    func saveFaceVector(_ vector: [Float], for id: String) -> String? {
        guard !vector.isEmpty else { return nil }
        let name = faceFileName(for: id)
        let url = printsURL.appendingPathComponent(name)
        let data = vector.withUnsafeBufferPointer { buffer in Data(buffer: buffer) }
        do {
            try FileManager.default.createDirectory(at: printsURL, withIntermediateDirectories: true)
            try data.write(to: url, options: [.atomic])
            return name
        } catch {
            return nil
        }
    }

    func faceVectors(for ids: [String]) -> [String: [Float]] {
        var result: [String: [Float]] = [:]
        for id in ids {
            let url = printsURL.appendingPathComponent(faceFileName(for: id))
            if let vector = Self.readVector(at: url) { result[id] = vector }
        }
        return result
    }

    private nonisolated static func readVector(at url: URL) -> [Float]? {
        guard let data = try? Data(contentsOf: url), data.count >= 4, data.count % 4 == 0 else { return nil }
        var vector = [Float](repeating: 0, count: data.count / 4)
        _ = vector.withUnsafeMutableBytes { data.copyBytes(to: $0) }
        return vector
    }
}
