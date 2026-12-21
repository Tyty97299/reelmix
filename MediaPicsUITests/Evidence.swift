import XCTest
import UIKit

struct UiSummary: Codable {
    let shard: String
    let screenshots: Int
    let issues: Int
    let seconds: Int
    let issueList: [String]
    let notes: [String]
}

/// Writes screenshots, accessibility trees and a progress log into the UI test
/// runner's Documents/MediaPicsEvidence folder. The host copies that folder out
/// of the simulator container after the test finishes.
final class Evidence {
    static let shared = Evidence()

    let root: URL
    private(set) var shard = "ui"
    private(set) var count = 0
    private(set) var issues: [String] = []
    private(set) var notes: [String] = []
    private var startedAt = Date()

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("MediaPicsEvidence", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        root = dir
    }

    func begin(_ name: String) {
        shard = name
        count = 0
        issues = []
        notes = []
        startedAt = Date()
        if name != "tour" {
            try? FileManager.default.removeItem(at: root.appendingPathComponent("hero", isDirectory: true))
        }
        log("BEGIN \(name) at \(ISO8601DateFormatter().string(from: Date()))")
    }

    func log(_ text: String) {
        let url = root.appendingPathComponent("progress.log")
        let line = text.replacingOccurrences(of: "\n", with: " ") + "\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }

    func issue(_ text: String) {
        issues.append(text)
        log("ISSUE\t" + text)
    }

    func note(_ text: String) {
        notes.append(text)
        log("NOTE\t" + text)
    }

    private func safeName(_ name: String) -> String {
        var out = ""
        var lastDash = false
        for character in name.lowercased() {
            if character.isLetter || character.isNumber {
                out.append(character)
                lastDash = false
            } else if !lastDash {
                out.append("-")
                lastDash = true
            }
        }
        var trimmed = out
        while trimmed.hasPrefix("-") { trimmed.removeFirst() }
        while trimmed.hasSuffix("-") { trimmed.removeLast() }
        if trimmed.isEmpty { trimmed = "shot" }
        return String(trimmed.prefix(60))
    }

    /// Writes a half-size JPEG screenshot and the accessibility tree text for one step.
    func shot(_ name: String, app: XCUIApplication, treeApp: XCUIApplication? = nil, writeTree: Bool = true) {
        count += 1
        let id = String(format: "%05d", count)
        let stem = "\(shard)-\(id)-\(safeName(name))"
        let screenshot = XCUIScreen.main.screenshot()
        if let full = UIImage(data: screenshot.pngRepresentation) {
            let target = CGSize(width: full.size.width * 0.5, height: full.size.height * 0.5)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let renderer = UIGraphicsImageRenderer(size: target, format: format)
            let small = renderer.image { _ in
                full.draw(in: CGRect(origin: .zero, size: target))
            }
            if let data = small.jpegData(compressionQuality: 0.76) {
                try? data.write(to: root.appendingPathComponent(stem + ".jpg"))
            }
        }
        // Scroll steps repeat the same controls. Skip their slow tree snapshots to keep
        // each shard well inside the runner time limit; every other state keeps its tree.
        if writeTree && !name.contains("scroll") {
            let tree = (treeApp ?? app).debugDescription
            try? tree.write(to: root.appendingPathComponent(stem + ".txt"), atomically: true, encoding: .utf8)
        }
        log("SHOT\t" + stem)
    }

    /// Writes a full-resolution PNG used for the release page.
    func hero(_ name: String) {
        let dir = root.appendingPathComponent("hero", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent(name + ".png"))
        log("HERO\t" + name)
    }

    func finish(file: StaticString = #filePath, line: UInt = #line) {
        let seconds = Int(Date().timeIntervalSince(startedAt))
        var report = "# Shard \(shard)\n\n"
        report += "- Screenshots: \(count)\n- Seconds: \(seconds)\n- Issues: \(issues.count)\n\n"
        if issues.isEmpty {
            report += "No blocking UI issues were recorded.\n\n"
        } else {
            report += "## Issues\n\n" + issues.map { "- \($0)" }.joined(separator: "\n") + "\n\n"
        }
        if !notes.isEmpty {
            report += "## Notes\n\n" + notes.map { "- \($0)" }.joined(separator: "\n") + "\n"
        }
        try? report.write(to: root.appendingPathComponent("report-\(shard).md"), atomically: true, encoding: .utf8)
        let summary = UiSummary(shard: shard, screenshots: count, issues: issues.count, seconds: seconds, issueList: issues, notes: notes)
        if let data = try? JSONEncoder().encode(summary) {
            try? data.write(to: root.appendingPathComponent("summary-\(shard).json"))
        }
        log("END \(shard) shots=\(count) issues=\(issues.count) seconds=\(seconds)")
        XCTAssertTrue(issues.isEmpty, "UI issues in shard \(shard):\n" + issues.joined(separator: "\n"), file: file, line: line)
    }
}
