import Foundation

// MARK: - Beat timing (v1.4.0)

/// Beat timing for a reel: every shot is a whole or half beat, every cut lands on the beat grid,
/// and the shot section lands on a bar line (4 beats by default).
struct BeatTiming: Hashable, Sendable {
    let bpm: Double
    let firstBeat: Double
    let barBeats: Double
    /// Length of every shot in beats (whole or half beats).
    let beats: [Double]
    /// Start of every shot in beats, counted from the first beat.
    let starts: [Double]
    let totalBeats: Double

    static func beatsText(_ value: Double) -> String {
        let rounded = (value * 2).rounded() / 2
        if abs(rounded - rounded.rounded()) < 0.001 { return String(Int(rounded.rounded())) }
        return String(format: "%.1f", rounded)
    }

    /// 1-based beat position where a shot starts, for example "beat 9" or "beat 9.5".
    func beatLabel(forShot index: Int) -> String {
        guard starts.indices.contains(index) else { return "" }
        return "beat \(BeatTiming.beatsText(starts[index] + 1))"
    }

    /// The plain position shown in a slot's reason line, for example "cut 3, beat 9".
    func cutLabel(forShot index: Int) -> String {
        let beat = beatLabel(forShot: index)
        return beat.isEmpty ? "cut \(index + 1)" : "cut \(index + 1), \(beat)"
    }

    func durationSeconds(forShot index: Int) -> Double {
        guard beats.indices.contains(index) else { return 0 }
        return beats[index] * 60.0 / bpm
    }

    var durationsSeconds: [Double] { beats.indices.map { durationSeconds(forShot: $0) } }
    var totalSeconds: Double { totalBeats * 60.0 / bpm }

    /// True when the total is a whole number of bars.
    var barAligned: Bool {
        guard barBeats > 0 else { return false }
        return abs(totalBeats - (totalBeats / barBeats).rounded() * barBeats) < 0.001
    }

    /// Length of the reel section in bars.
    var bars: Double { barBeats > 0 ? totalBeats / barBeats : 0 }

    /// 0-based beat position where the beat drop lands: the first beat of the final bar.
    var dropStartBeat: Double { max(0, totalBeats - barBeats) }

    func startsOnDrop(_ index: Int) -> Bool {
        guard starts.indices.contains(index) else { return false }
        return abs(starts[index] - dropStartBeat) < 0.001
    }

    /// True when every boundary sits on a whole or half beat.
    var everyCutOnHalfBeat: Bool {
        let all = starts + [totalBeats]
        return all.allSatisfy { abs($0 * 2 - ($0 * 2).rounded()) < 0.001 }
    }

    /// Measures existing durations on the grid without changing them: every cut is placed on the
    /// nearest half beat, so labels and the drop rule match the real timeline.
    static func measure(durations: [Double], bpm: Double, firstBeat: Double = 0, barBeats: Double = 4) -> BeatTiming? {
        guard !durations.isEmpty, let grid = BeatGrid(bpm: bpm, firstBeat: firstBeat, duration: durations.reduce(0, +) + 1) else { return nil }
        let beat = grid.beatSeconds
        var bounds: [Double] = [0]
        var cursor = 0.0
        for duration in durations {
            cursor += duration / beat
            bounds.append((cursor * 2).rounded() / 2)
        }
        let starts = Array(bounds.dropLast())
        var beats: [Double] = []
        for index in starts.indices {
            beats.append(max(0.5, bounds[index + 1] - starts[index]))
        }
        let total = max(0.5, bounds.last ?? 0.5)
        return BeatTiming(bpm: bpm, firstBeat: max(0, firstBeat), barBeats: max(1, barBeats), beats: beats, starts: starts, totalBeats: total)
    }
}

extension BeatGrid {
    /// Quantizes every shot to whole or half beats so every cut lands on the nearest beat or
    /// half-beat, then nudges the tail in half-beat steps so the reel lands on a bar line.
    /// The total never drops below one bar.
    static func quantize(durations: [Double],
                         bpm: Double,
                         firstBeat: Double = 0,
                         barBeats: Double = 4,
                         minimumBeats: Double = 0.5,
                         maximumBeats: Double = 12) -> BeatTiming? {
        guard !durations.isEmpty,
              let grid = BeatGrid(bpm: bpm, firstBeat: firstBeat, duration: durations.reduce(0, +) + 1),
              barBeats >= 1 else { return nil }
        let beat = grid.beatSeconds
        let bar = max(0.5, (barBeats * 2).rounded() / 2)
        var beats: [Double] = durations.map { duration in
            let raw = duration / beat
            let half = max(minimumBeats, (raw * 2).rounded() / 2)
            return min(maximumBeats, half)
        }
        let total = beats.reduce(0, +)
        let target = max(bar, (total / bar).rounded() * bar)
        var cursor = total
        var adjustIndex = beats.count - 1
        var steps = 0
        while abs(target - cursor) > 0.001 && steps < 48 {
            let delta = target - cursor
            let step = delta > 0 ? min(0.5, delta) : max(-0.5, delta)
            if beats[adjustIndex] + step >= minimumBeats && beats[adjustIndex] + step <= maximumBeats {
                beats[adjustIndex] += step
                cursor += step
            } else if adjustIndex > 0 {
                adjustIndex -= 1
            } else {
                break
            }
            steps += 1
        }
        var starts: [Double] = []
        var position = 0.0
        for value in beats {
            starts.append(position)
            position += value
        }
        return BeatTiming(bpm: bpm, firstBeat: max(0, firstBeat), barBeats: bar, beats: beats, starts: starts, totalBeats: position)
    }
}

// MARK: - Transition rule on the drop

/// The beat drop is the first beat of the final bar. A flashy transition is never placed on it.
enum TransitionPolicy {
    static let flashy: Set<TransitionKind> = [.flash, .whipPan, .zoomPunch, .lightLeak, .zoomBlur]

    static func isFlashy(_ kind: TransitionKind) -> Bool { flashy.contains(kind) }

    static func calmTransition(for kind: TransitionKind, template: ReelTemplate) -> TransitionKind {
        guard isFlashy(kind) else { return kind }
        if template.transitionPattern.contains(.matchCut), template.energy < 0.85 { return .matchCut }
        return .cut
    }

    /// One outgoing transition per shot. A cut that starts on the beat drop gets a calm transition.
    static func resolve(template: ReelTemplate, count: Int, timing: BeatTiming?) -> [TransitionKind] {
        (0..<count).map { index in
            let kind = template.transition(after: index)
            if let timing, timing.startsOnDrop(index), isFlashy(kind) {
                return calmTransition(for: kind, template: template)
            }
            return kind
        }
    }

    /// True when a transition is never picked for the drop.
    static func dropSafeKinds(template: ReelTemplate) -> [TransitionKind] {
        [.cut, .slide, .matchCut].filter { template.transitionPattern.contains($0) || $0 == .cut }
    }
}

// MARK: - Still-image motion

/// Gentle Ken Burns motion for still photos. Photos that are already a motion clip get none.
enum MotionPlanner {
    /// A clip that already moves: a video or a screen recording.
    static func isMotionClip(_ record: AssetRecord?) -> Bool {
        guard let record else { return false }
        if record.isVideo { return true }
        if let tags = record.tags {
            if tags.isVideo || tags.isScreenRecording { return true }
            if tags.subject == .video || tags.subject == .screenRecording { return true }
        }
        return false
    }

    /// Push on even shots, pull on odd shots, so the direction alternates between neighbours.
    static func motion(forShot index: Int, record: AssetRecord?) -> MotionKind {
        if isMotionClip(record) { return .still }
        return index % 2 == 0 ? .kenBurns : .kenBurnsOut
    }

    /// Slow at both ends, faster in the middle: the eased progress used by every motion.
    static func ease(_ u: Double) -> Double {
        let t = max(0, min(1, u))
        return t * t * (3 - 2 * t)
    }
}

// MARK: - Speed ramps

/// A short speed ramp on an action burst: 1x to 0.5x and back to 1x.
enum SpeedRamp: String, Codable, CaseIterable, Sendable {
    case actionBurst = "1x to 0.5x and back"

    var label: String { "speed ramp \(rawValue)" }

    /// Playback speed at progress p (0...1): 1x at both ends and 0.5x at the peak in the middle.
    func speed(at p: Double) -> Double {
        let t = max(0, min(1, p))
        let bump = sin(Double.pi * t)
        return 1.0 - 0.5 * bump * bump
    }

    /// Normalised time warp (the integral of speed divided by its total), so timeWarp(0) = 0 and
    /// timeWarp(1) = 1. The shot keeps its beat-timed length, so the beat still lands.
    func timeWarp(at p: Double) -> Double {
        let t = max(0, min(1, p))
        let raw = t - 0.5 * (t / 2 - sin(2 * Double.pi * t) / (4 * Double.pi))
        return max(0, min(1, raw / 0.75))
    }
}

enum SpeedRampPlanner {
    static let actionEnergyThreshold = 0.8
    static let maximumRampedShots = 2

    /// At most two consecutive shots in the middle of an action template (never the first or
    /// the last shot, never a motion clip). Other templates get no ramp.
    static func rampedIndices(count: Int, template: ReelTemplate, isMotionClip: (Int) -> Bool) -> Set<Int> {
        guard count >= 6, template.energy >= actionEnergyThreshold else { return [] }
        let middle = count / 2
        var chosen: [Int] = []
        for candidate in [middle, middle - 1] {
            guard chosen.count < maximumRampedShots else { break }
            guard candidate > 0, candidate < count - 1, !isMotionClip(candidate) else { continue }
            if let last = chosen.last, abs(last - candidate) != 1 { continue }
            chosen.append(candidate)
        }
        return Set(chosen)
    }
}

// MARK: - Colour matching

/// The template's colour look. All looks stay subtle.
enum ColourLook: String, Codable, CaseIterable, Sendable {
    case warmFilm, coolClean, highContrast, natural

    var label: String {
        switch self {
        case .warmFilm: return "warm film"
        case .coolClean: return "cool clean"
        case .highContrast: return "high contrast"
        case .natural: return "natural"
        }
    }

    /// Small red gain shift for the look.
    var rShift: Double {
        switch self {
        case .warmFilm: return 0.014
        case .coolClean: return -0.008
        case .highContrast: return 0.004
        case .natural: return 0.003
        }
    }

    var gShift: Double {
        switch self {
        case .warmFilm: return 0.003
        case .coolClean: return 0.002
        case .highContrast: return 0.0
        case .natural: return 0.0
        }
    }

    /// Small blue gain shift for the look.
    var bShift: Double {
        switch self {
        case .warmFilm: return -0.014
        case .coolClean: return 0.012
        case .highContrast: return -0.006
        case .natural: return 0.0
        }
    }

    var brightnessShift: Double {
        switch self {
        case .warmFilm: return 0.004
        case .coolClean: return 0.008
        case .highContrast: return -0.004
        case .natural: return 0.002
        }
    }

    var titleScale: Double {
        switch self {
        case .warmFilm: return 1.0
        case .coolClean: return 0.95
        case .highContrast: return 1.08
        case .natural: return 1.0
        }
    }

    var lowerThirdScale: Double {
        switch self {
        case .warmFilm: return 0.98
        case .coolClean: return 0.94
        case .highContrast: return 1.06
        case .natural: return 1.0
        }
    }

    var trackingBonus: Double {
        switch self {
        case .warmFilm: return 0.6
        case .coolClean: return 1.2
        case .highContrast: return 0.0
        case .natural: return 0.3
        }
    }
}

extension ReelTemplate {
    /// The template's colour look, taken from its own grade name.
    var look: ColourLook {
        switch grade.name {
        case "warm golden", "film warm": return .warmFilm
        case "cool travel", "clean": return .coolClean
        case "punchy", "neon night": return .highContrast
        default: return .natural
        }
    }
}

/// A small per-shot colour correction applied before the template grade.
struct ColourAdjustment: Hashable, Sendable {
    var rGain: Double = 1
    var gGain: Double = 1
    var bGain: Double = 1
    var brightness: Double = 0

    static let neutral = ColourAdjustment()

    var isNeutral: Bool {
        abs(rGain - 1) < 0.0005 && abs(gGain - 1) < 0.0005 && abs(bGain - 1) < 0.0005 && abs(brightness) < 0.0005
    }

    var summary: String {
        String(format: "exposure %+.3f, red %.3f, green %.3f, blue %.3f", brightness, rGain, gGain, bGain)
    }
}

/// Matches exposure and white balance across the shots so neighbouring photos do not flicker.
/// Skin tones are protected: photos with people take a smaller correction and are never made cooler.
enum ColourMatcher {
    static let maximumBrightnessShift = 0.085
    static let maximumWhiteBalanceShift = 0.035
    static let exposurePull = 0.40
    static let whiteBalancePull = 0.18
    /// Photos with people keep only this share of the exposure and white balance change.
    static let skinToneLimit = 0.45
    /// A warm photo with skin is never cooled by more than this share of the shift.
    static let skinWarmProtection = 0.60
    static let targetExposureFloor = 0.28
    static let targetExposureCeiling = 0.78

    static func hasSkin(_ record: AssetRecord?) -> Bool {
        guard let record else { return false }
        if record.hasFace || record.hasPerson || record.faceCount > 0 { return true }
        if let tags = record.tags {
            if tags.subject == .person || tags.subject == .group || tags.subject == .selfie { return true }
            if let people = tags.peopleCount, people > 0 { return true }
            if let faces = tags.faces, faces > 0 { return true }
        }
        return record.labels.contains { label in
            ["person", "face", "people", "portrait", "selfie", "smile"].contains(label.lowercased())
        }
    }

    /// Warmth from -1 (cool blue) to 1 (warm orange) of one record, when a colour was measured.
    static func warmth(of record: AssetRecord?) -> Double? {
        if let color = record?.averageColor ?? record?.dominantColor { return color.warmth }
        if let hex = record?.tags?.dominantHex { return warmth(fromHex: hex) }
        return nil
    }

    static func warmth(fromHex hex: String) -> Double? {
        let text = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return r - b
    }

    /// One adjustment per shot. Photos without measurements get only the template look.
    static func adjustments(records: [AssetRecord?], look: ColourLook) -> [ColourAdjustment] {
        let exposures: [Double?] = records.map { record in
            guard let value = record?.tags?.exposure, value.isFinite else { return nil }
            return value
        }
        let knownExposures = exposures.compactMap { $0 }
        let targetExposure = knownExposures.isEmpty ? nil : knownExposures.reduce(0, +) / Double(knownExposures.count)
        let warmths: [Double?] = records.map { record in
            guard let value = warmth(of: record), value.isFinite else { return nil }
            return value
        }
        let knownWarmths = warmths.compactMap { $0 }
        let targetWarmth = knownWarmths.isEmpty ? nil : knownWarmths.reduce(0, +) / Double(knownWarmths.count)

        return records.indices.map { index in
            let record = records[index]
            let skin = hasSkin(record)
            let caution = skin ? skinToneLimit : 1.0
            var adjustment = ColourAdjustment()
            if let targetExposure, let exposure = exposures[index] {
                let clamped = max(targetExposureFloor, min(targetExposureCeiling, targetExposure))
                let raw = max(-maximumBrightnessShift, min(maximumBrightnessShift, (clamped - exposure) * exposurePull))
                adjustment.brightness += raw * caution
            }
            if let targetWarmth, let warmth = warmths[index] {
                var shift = max(-maximumWhiteBalanceShift, min(maximumWhiteBalanceShift, (targetWarmth - warmth) * whiteBalancePull))
                shift *= caution
                if skin && shift < 0 { shift *= skinWarmProtection }
                adjustment.rGain += shift
                adjustment.bGain -= shift
            }
            adjustment.rGain += look.rShift
            adjustment.gGain += look.gShift
            adjustment.bGain += look.bShift
            adjustment.brightness += look.brightnessShift
            return adjustment
        }
    }
}

// MARK: - TikTok safe zones

/// TikTok overlays its top bar, the caption bar at the bottom and the buttons on the right.
/// Every word ReelMix draws stays inside this box.
struct SafeZone: Hashable, Sendable {
    let left: Double
    let top: Double
    let right: Double
    let bottom: Double

    func contains(x: Double, y: Double, width: Double, height: Double) -> Bool {
        x >= left - 0.5 && y >= top - 0.5 && x + width <= right + 0.5 && y + height <= bottom + 0.5
    }
}
