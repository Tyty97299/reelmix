import Foundation
import AVFoundation

// MARK: - v1.4.0 audio import: beat grid, ducking and fades

/// The plain kinds of audio a user can import from Files.
enum AudioImportKind: String, CaseIterable, Identifiable, Sendable {
    case track = "track"
    case voiceMemo = "voice memo"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .track: return "Track I own"
        case .voiceMemo: return "Voice memo"
        }
    }

    var symbol: String {
        switch self {
        case .track: return "music.note"
        case .voiceMemo: return "waveform"
        }
    }
}

/// A stretch of time where the voice memo speaks.
struct VoiceInterval: Hashable, Sendable {
    var start: Double
    var end: Double
}

/// The mix plan for an imported audio file. ReelMix keeps the reel file silent: the plan is
/// honest bookkeeping of how the user's own audio would sit with the reel (fades in and out,
/// and the music ducked under the voice).
struct AudioMixPlan: Hashable, Sendable {
    var duration: Double
    var fadeIn: Double = AudioMixPlan.defaultFadeIn
    var fadeOut: Double = AudioMixPlan.defaultFadeOut
    var musicLevel: Double = AudioMixPlan.defaultMusicLevel
    var duckedLevel: Double = AudioMixPlan.defaultDuckedLevel
    var voiceIntervals: [VoiceInterval] = []
    var rampSeconds: Double = 0.12

    static let defaultFadeIn = 0.15
    static let defaultFadeOut = 0.45
    static let defaultMusicLevel = 0.30
    static let defaultDuckedLevel = 0.10

    /// Fade in at the start and fade out at the end, smooth at both ends, 0...1.
    func fadeGain(at time: Double) -> Double {
        guard duration > 0 else { return 0 }
        let t = max(0, min(duration, time))
        var gain = 1.0
        if fadeIn > 0 && t < fadeIn {
            let x = t / fadeIn
            gain *= x * x * (3 - 2 * x)
        }
        if fadeOut > 0 && t > duration - fadeOut {
            let x = max(0, (duration - t) / fadeOut)
            gain *= x * x * (3 - 2 * x)
        }
        return gain
    }

    /// How much of the music is let through at a time: the full music level outside the voice
    /// and the ducked level while the voice speaks, with a short smooth ramp at each edge.
    func duckGain(at time: Double) -> Double {
        let t = max(0, min(duration, time))
        let ramp = max(0.001, rampSeconds)
        var amount = 0.0
        for interval in voiceIntervals {
            let start = interval.start
            let end = interval.end
            if end <= start { continue }
            if t >= start + ramp && t <= end - ramp {
                amount = max(amount, 1)
            } else if t > start - ramp && t < start + ramp && start < end {
                let x = max(0, min(1, (t - (start - ramp)) / (2 * ramp)))
                amount = max(amount, x * x * (3 - 2 * x))
            } else if t > end - ramp && t < end + ramp {
                let x = max(0, min(1, ((end + ramp) - t) / (2 * ramp)))
                amount = max(amount, x * x * (3 - 2 * x))
            } else if t >= start && t <= end {
                amount = max(amount, 1)
            }
        }
        amount = max(0, min(1, amount))
        return musicLevel + (duckedLevel - musicLevel) * amount
    }

    /// Music gain at a time: ducking times the fade.
    func musicGain(at time: Double) -> Double { duckGain(at: time) * fadeGain(at: time) }

    /// Voice gain at a time: the fade only.
    func voiceGain(at time: Double) -> Double { fadeGain(at: time) }

    /// True when the music is lowered by at least 3 dB somewhere under the voice.
    var ducksMusic: Bool {
        guard musicLevel > 0, !voiceIntervals.isEmpty else { return false }
        let ratio = duckedLevel / musicLevel
        return ratio < 0.75
    }
}

// MARK: - Beat detection from audio

struct AudioBeatEstimate: Hashable, Sendable {
    var bpm: Double
    var firstBeat: Double
    var confidence: Double
    var onsetTimes: [Double]
}

enum AudioBeatDetector {
    /// Onset strength from an RMS envelope: only the rises count.
    static func onsetStrength(envelope: [Double]) -> [Double] {
        guard envelope.count > 1 else { return envelope.isEmpty ? [] : [0] }
        var out = [Double](repeating: 0, count: envelope.count)
        for index in 1..<envelope.count {
            out[index] = max(0, envelope[index] - envelope[index - 1])
        }
        return out
    }

    /// Tempo from the autocorrelation of the onset envelope (60 to 180 BPM), then the first beat
    /// from the strongest phase alignment. `rate` is the envelope samples per second.
    static func estimate(envelope: [Double], rate: Double, minimumBPM: Double = 60, maximumBPM: Double = 180) -> AudioBeatEstimate? {
        guard rate > 0, envelope.count >= 8 else { return nil }
        let onsets = onsetStrength(envelope: envelope)
        let mean = onsets.reduce(0, +) / Double(onsets.count)
        let centered = onsets.map { $0 - mean }
        let variance = centered.reduce(0) { $0 + $1 * $1 } / Double(centered.count)
        guard variance > 0.000_000_01 else { return nil }
        let minLag = max(1, Int((60.0 / maximumBPM * rate).rounded()))
        let maxLag = max(minLag + 1, Int((60.0 / minimumBPM * rate).rounded()))
        var scores: [Int: Double] = [:]
        var bestLag = minLag
        var bestScore = -Double.greatestFiniteMagnitude
        for lag in minLag...maxLag where lag < centered.count {
            var sum = 0.0
            for index in 0..<(centered.count - lag) {
                sum += centered[index] * centered[index + lag]
            }
            let score = sum / Double(centered.count - lag)
            scores[lag] = score
            if score > bestScore {
                bestScore = score
                bestLag = lag
            }
        }
        guard bestScore > 0 else { return nil }
        // Avoid half tempo: when half the lag (double tempo) is nearly as strong, take it.
        var chosenLag = bestLag
        let doubleTempoLag = bestLag / 2
        if doubleTempoLag >= minLag, let fast = scores[doubleTempoLag], fast >= bestScore * 0.85 {
            chosenLag = doubleTempoLag
        }
        let bpm = 60.0 * rate / Double(chosenLag)
        guard bpm >= BeatGrid.minimumBPM, bpm <= BeatGrid.maximumBPM else { return nil }
        // Phase: the offset inside one beat that collects the strongest onsets.
        var bestPhase = 0
        var bestPhaseScore = -Double.greatestFiniteMagnitude
        for phase in 0..<chosenLag {
            var sum = 0.0
            var index = phase
            while index < onsets.count {
                sum += onsets[index]
                index += chosenLag
            }
            if sum > bestPhaseScore {
                bestPhaseScore = sum
                bestPhase = phase
            }
        }
        let firstBeat = Double(bestPhase) / rate
        let confidence = max(0, min(1, bestScore / variance))
        var peaks: [Double] = []
        let onsetMean = onsets.reduce(0, +) / Double(onsets.count)
        let onsetVariance = onsets.reduce(0) { $0 + ($1 - onsetMean) * ($1 - onsetMean) } / Double(onsets.count)
        let threshold = onsetMean + max(0.0001, onsetVariance.squareRoot() * 0.8)
        let minGap = max(1, Int(Double(chosenLag) * 0.5))
        var lastPeak = -minGap
        for index in 1..<onsets.count where onsets[index] >= threshold {
            if index - lastPeak >= minGap {
                peaks.append(Double(index) / rate)
                lastPeak = index
            }
        }
        return AudioBeatEstimate(bpm: bpm, firstBeat: firstBeat, confidence: confidence, onsetTimes: peaks)
    }
}

/// Reads an audio file from the device (voice memo or a track the user owns) and measures its
/// real beat grid. No network and no third-party library.
enum AudioFileAnalyzer {
    static let envelopeRate = 100.0
    static let maximumAnalysisSeconds = 60.0

    struct Result: Sendable {
        var duration: Double
        var bpm: Double?
        var firstBeat: Double
        var confidence: Double
        var onsetCount: Int
    }

    /// RMS envelope of the first 60 seconds at 100 samples per second, mixed to mono.
    static func envelope(url: URL) throws -> [Double] {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let sampleRate = format.sampleRate
        guard sampleRate > 0, file.length > 0 else { return [] }
        let maxFrames = Int64(maximumAnalysisSeconds * sampleRate)
        let frameCount = AVAudioFrameCount(min(file.length, maxFrames))
        guard frameCount > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return [] }
        try file.read(into: buffer, frameCount: frameCount)
        guard let channels = buffer.floatChannelData else { return [] }
        let count = Int(buffer.frameLength)
        let channelCount = max(1, Int(format.channelCount))
        let hop = max(1, Int(sampleRate / envelopeRate))
        var values: [Double] = []
        var index = 0
        while index < count {
            let upper = min(count, index + hop)
            var sum = 0.0
            for frame in index..<upper {
                var mixed = 0.0
                for channel in 0..<channelCount {
                    mixed += Double(channels[channel][frame])
                }
                mixed /= Double(channelCount)
                sum += mixed * mixed
            }
            let n = max(1, upper - index)
            values.append((sum / Double(n)).squareRoot())
            index += hop
        }
        return values
    }

    static func analyze(url: URL) throws -> Result {
        let file = try AVAudioFile(forReading: url)
        let sampleRate = file.processingFormat.sampleRate
        let duration = sampleRate > 0 ? Double(file.length) / sampleRate : 0
        let env = try envelope(url: url)
        let estimate = AudioBeatDetector.estimate(envelope: env, rate: envelopeRate)
        return Result(duration: duration,
                      bpm: estimate?.bpm,
                      firstBeat: estimate?.firstBeat ?? 0,
                      confidence: estimate?.confidence ?? 0,
                      onsetCount: estimate?.onsetTimes.count ?? 0)
    }
}

/// Copies a file the user picked in Files into the app's own Audio folder.
enum AudioLibrary {
    static func directory() -> URL {
        let manager = FileManager.default
        let base = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? manager.temporaryDirectory
        return base.appendingPathComponent("ReelMix", isDirectory: true).appendingPathComponent("Audio", isDirectory: true)
    }

    static func url(for fileName: String) -> URL {
        directory().appendingPathComponent((fileName as NSString).lastPathComponent)
    }

    /// Imports one audio file from Files. Returns the local copy's URL and its file name.
    static func importFile(from source: URL) throws -> (url: URL, fileName: String) {
        let directory = self.directory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = source.lastPathComponent.isEmpty ? "audio-\(UUID().uuidString.prefix(6)).m4a" : source.lastPathComponent
        let destination = directory.appendingPathComponent((name as NSString).lastPathComponent)
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: source, to: destination)
        return (destination, destination.lastPathComponent)
    }
}
