import Foundation

/// Saves albums as small JSON records in Application Support. An album holds only
/// photo IDs from the index, never image data.
actor AlbumStore {
    nonisolated let fileURL: URL
    private var saved: [Album]

    init(directoryURL: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let root = directoryURL ?? base.appendingPathComponent("MediaPics", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        self.fileURL = root.appendingPathComponent("albums.json")
        self.saved = Self.read(at: fileURL)
    }

    private static func read(at url: URL) -> [Album] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        if let albums = try? JSONDecoder().decode([Album].self, from: data) { return albums }
        return []
    }

    func albums() -> [Album] { saved }

    func save(_ albums: [Album]) {
        saved = albums
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(albums) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }
}
