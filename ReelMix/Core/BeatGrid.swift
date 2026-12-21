import Foundation

/// Music settings kept on a reel plan. ReelMix never downloads or streams Spotify audio:
/// a Spotify link or track name is saved with the plan, and the cut timing uses a real beat grid.
struct MusicSettings: Codable, Hashable, Sendable {
    var linkOrTrack: String = ""
    var trackName: String = ""
    var spotifyKind: String? = nil
    var spotifyID: String? = nil
    var bpm: Double? = nil
    var source: String = "template grid"
    // MARK: v1.4.0 audio import (all optional so older reels still decode)
    /// File name of the user's own track imported from Files.
    var audioFileName: String? = nil
    /// File name of the user's own voice memo imported from Files.
    var voiceFileName: String? = nil
    var voiceDuration: Double? = nil
    var audioDuration: Double? = nil
    /// "voice memo" or "track".
    var audioKind: String? = nil
    /// Time of the first beat in the imported audio, in seconds.
    var firstBeat: Double? = nil
    /// Fade in and fade out lengths for the audio plan, in seconds.
    var fadeIn: Double? = nil
    var fadeOut: Double? = nil
    /// True when the music is ducked while the voice memo plays.
    var duckUnderVoice: Bool? = nil
    var musicLevel: Double? = nil
    var duckedLevel: Double? = nil
    /// Detected tempo confidence of the imported audio, 0...1.
    var audioConfidence: Double? = nil

    var isEmpty: Bool { linkOrTrack.isEmpty && trackName.isEmpty && bpm == nil && audioFileName == nil && voiceFileName == nil }

    /// True when the user imported their own audio file from Files.
    var hasImportedAudio: Bool { audioFileName != nil || voiceFileName != nil }

    /// The plain line shown in the Editor and the saved reel.
    var summaryLine: String {
        var parts: [String] = []
        if let bpm, bpm > 0 { parts.append("\(Int(bpm.rounded())) BPM") }
        parts.append(source)
        if !trackName.isEmpty { parts.append(trackName) }
        if let audioFileName { parts.append("imported audio \(audioFileName)") }
        return parts.joined(separator: " · ")
    }
}

/// Reads the Spotify links a user can paste, without any network call.
enum SpotifyLink {
    /// Returns the kind ("track", "album", "playlist", "episode", "artist") and the Spotify ID.
    static func parse(_ text: String) -> (kind: String, id: String)? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let kinds = ["track", "album", "playlist", "episode", "artist"]
        // spotify:track:ID
        if trimmed.lowercased().hasPrefix("spotify:") {
            let parts = trimmed.split(separator: ":").map(String.init)
            if parts.count >= 3, kinds.contains(parts[1].lowercased()) {
                let id = parts[2].split(separator: "?").first.map(String.init) ?? parts[2]
                if id.count >= 10 { return (parts[1].lowercased(), id) }
            }
            return nil
        }
        // https://open.spotify.com/track/ID?si=...
        guard let url = URL(string: trimmed), let host = url.host?.lowercased(), host.hasSuffix("spotify.com") else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        if parts.count >= 2, kinds.contains(parts[0].lowercased()) {
            let id = parts[1]
            if id.count >= 10 { return (parts[0].lowercased(), id) }
        }
        return nil
    }

    /// True when the text is a Spotify link or URI.
    static func isSpotify(_ text: String) -> Bool {
        parse(text) != nil
    }

    /// A clean human name for a pasted link when no track name is given.
    static func displayName(for text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = parse(trimmed) else { return trimmed }
        return "Spotify \(parsed.kind) \(parsed.id.prefix(6))…"
    }
}

/// A real beat grid: beat times in seconds from a tempo and a first beat.
struct BeatGrid: Hashable, Sendable {
    let bpm: Double
    let firstBeat: Double
    let duration: Double

    static let minimumBPM = 55.0
    static let maximumBPM = 200.0

    init?(bpm: Double, firstBeat: Double = 0, duration: Double) {
        guard bpm.isFinite, bpm >= BeatGrid.minimumBPM, bpm <= BeatGrid.maximumBPM else { return nil }
        self.bpm = bpm
        self.firstBeat = max(0, firstBeat)
        self.duration = max(0, duration)
    }

    var beatSeconds: Double { 60.0 / bpm }

    /// Beat times that fall inside the reel, in seconds.
    var beatTimes: [Double] {
        guard duration > 0 else { return [] }
        var times: [Double] = []
        var time = firstBeat
        while time <= duration + 0.0001 && times.count < 400 {
            times.append(time)
            time += beatSeconds
        }
        return times
    }

    /// The template's own beat grid: one default shot is one beat.
    static func templateBPM(for template: ReelTemplate) -> Double {
        let raw = 60.0 / max(0.3, template.shotSeconds)
        return max(minimumBPM, min(maximumBPM, raw.rounded()))
    }

    static func templateGrid(for template: ReelTemplate) -> BeatGrid? {
        BeatGrid(bpm: templateBPM(for: template), duration: template.defaultDuration)
    }

    /// Moves each cut to the nearest beat when it is within tolerance, so cuts land on the grid.
    /// Durations never drop below `minimum`, so the rhythm stays usable.
    static func snap(durations: [Double], bpm: Double, firstBeat: Double = 0, tolerance: Double = 0.09, minimum: Double = 0.28) -> [Double] {
        guard durations.count >= 2, let grid = BeatGrid(bpm: bpm, firstBeat: firstBeat, duration: durations.reduce(0, +) + 1) else { return durations }
        let beat = grid.beatSeconds
        var boundaries: [Double] = []
        var cursor = 0.0
        for duration in durations.dropLast() {
            cursor += duration
            let index = ((cursor - firstBeat) / beat).rounded()
            let candidate = firstBeat + index * beat
            if abs(candidate - cursor) <= tolerance + 0.000_001 {
                boundaries.append(max(0.0001, candidate))
            } else {
                boundaries.append(cursor)
            }
        }
        let total = durations.reduce(0, +)
        boundaries.append(total)
        var result: [Double] = []
        var previous = 0.0
        for boundary in boundaries {
            let duration = max(minimum, boundary - previous)
            result.append(duration)
            previous = previous + duration
        }
        return result
    }
}
