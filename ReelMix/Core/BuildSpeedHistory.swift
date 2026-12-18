import Foundation

struct BuildSpeedSample: Codable, Hashable, Sendable {
    var date: Date
    var secondsPerFrame: Double
    var frames: Int
    var width: Int
    var height: Int
}

enum BuildETA {
    static func secondsRemaining(remainingFrames: Int, secondsPerFrame: Double?) -> Double? {
        guard let secondsPerFrame, secondsPerFrame > 0, remainingFrames > 0 else { return nil }
        return Double(remainingFrames) * secondsPerFrame
    }

    /// With no earlier build on this iPhone there is no measured speed, so the app says so.
    static func text(seconds: Double?) -> String {
        guard let seconds else { return "Estimating..." }
        if seconds <= 1.2 { return "Almost done" }
        if seconds < 60 { return "About \(Int(seconds.rounded())) s left" }
        let minutes = Int((seconds / 60).rounded(.up))
        return "About \(minutes) min left"
    }
}

/// Stores the seconds per rendered frame of past builds on this iPhone.
/// The next build estimates its remaining time from the median of the last five builds.
final class BuildSpeedHistory {
    private let fileURL: URL
    private(set) var samples: [BuildSpeedSample] = []
    static let shared = BuildSpeedHistory()

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        load()
    }

    static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("ReelMix", isDirectory: true).appendingPathComponent("build-speed.json")
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([BuildSpeedSample].self, from: data) else {
            samples = []
            return
        }
        samples = decoded
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(samples)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // A missing speed history only means the next ETA says Estimating...
        }
    }

    func record(secondsPerFrame: Double, frames: Int, width: Int = 1080, height: Int = 1920, date: Date = Date()) {
        guard secondsPerFrame.isFinite, secondsPerFrame > 0, frames > 0 else { return }
        samples.append(BuildSpeedSample(date: date, secondsPerFrame: secondsPerFrame, frames: frames, width: width, height: height))
        if samples.count > 40 { samples.removeFirst(samples.count - 40) }
        save()
    }

    var recentSamples: [BuildSpeedSample] { Array(samples.suffix(5)) }

    var medianSecondsPerFrame: Double? {
        let values = recentSamples.map(\.secondsPerFrame).filter { $0.isFinite && $0 > 0 }
        return Self.median(values)
    }

    func secondsRemaining(forRemainingFrames remaining: Int) -> Double? {
        BuildETA.secondsRemaining(remainingFrames: remaining, secondsPerFrame: medianSecondsPerFrame)
    }

    func clear() {
        samples = []
        save()
    }

    static func median(_ values: [Double]) -> Double? {
        let sorted = values.filter { $0.isFinite }.sorted()
        guard !sorted.isEmpty else { return nil }
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2.0
    }
}
