import Foundation

// MARK: - Filters

/// Hard rules from a plain-language request. A photo that breaks any rule is never picked.
struct FilterRules: Codable, Hashable, Sendable {
    var excludeFaces: Bool = false
    var excludePeople: Bool = false
    var onlyPeople: Bool = false
    var onlySelfies: Bool = false
    var requireGroups: [String] = []
    var excludeGroups: [String] = []
    var preferredGroups: [String] = []
    var excludeDocuments: Bool = true

    var hasAnyRule: Bool {
        excludeFaces || excludePeople || onlyPeople || onlySelfies || !requireGroups.isEmpty || !excludeGroups.isEmpty
    }

    /// Exclusions win over positive requirements, so a rule can never be broken by a conflict.
    mutating func normalize() {
        if excludePeople { excludeFaces = true }
        if excludePeople || excludeFaces {
            onlyPeople = false
            onlySelfies = false
            requireGroups.removeAll { $0 == "people" || $0 == "faces" }
        }
        if !excludePeople && onlyPeople {
            onlySelfies = false
        }
        if onlySelfies {
            onlyPeople = true
            excludeFaces = false
        }
        if requireGroups.contains("landscape") || requireGroups.contains("nature") {
            excludePeople = true
            excludeFaces = true
            onlyPeople = false
            onlySelfies = false
        }
        requireGroups = Array(NSOrderedSet(array: requireGroups)) as? [String] ?? requireGroups
        excludeGroups = Array(NSOrderedSet(array: excludeGroups)) as? [String] ?? excludeGroups
        preferredGroups = Array(NSOrderedSet(array: preferredGroups)) as? [String] ?? preferredGroups
        excludeGroups.removeAll { excludePeople && ($0 == "people" || $0 == "faces") }
    }

    /// Short plain words for the understood summary, for example "no people, landscapes only".
    var summaryWords: [String] {
        var words: [String] = []
        if excludePeople { words.append("no people") }
        else if excludeFaces { words.append("no faces") }
        for group in requireGroups {
            switch group {
            case "landscape": words.append("landscapes only")
            case "people": words.append("only people")
            case "faces": words.append("faces only")
            case "food": words.append("only food")
            case "pets": words.append("only pets")
            case "animals": words.append("only animals")
            case "night": words.append("night photos only")
            case "action": words.append("action only")
            default: words.append("\(group) only")
            }
        }
        for group in excludeGroups { words.append("no \(LabelCatalog.displayName(for: group))" ) }
        return words
    }
}

// MARK: - Intent and engine

enum IntelligenceEngine: String, Codable, Hashable, Sendable {
    case appleIntelligence
    case rules

    var label: String {
        switch self {
        case .appleIntelligence: "Apple Intelligence"
        case .rules: "On-device rules"
        }
    }
}

/// The structured result of understanding a plain-language request.
struct BuildIntent: Codable, Hashable, Sendable {
    var rawText: String
    var templateID: String
    var count: Int?
    var filters: FilterRules
    var year: Int?
    var dateStart: Date?
    var dateEnd: Date?
    var tripQuery: String?
    var customHook: String?
    var engine: IntelligenceEngine
    /// Soft tag wishes parsed from the request words. Optional so older intents still decode.
    var tagWish: TagWish? = nil

    var template: ReelTemplate { TemplateLibrary.template(id: templateID) ?? TemplateLibrary.fallback }
    var resolvedCount: Int { count ?? template.shotCount }

    func understoodLine(calendar: Calendar = .current) -> String {
        var parts: [String] = []
        let label: String
        if let year {
            label = "\(year) recap"
        } else if let tripQuery, !tripQuery.isEmpty {
            label = "\(tripQuery) trip"
        } else {
            label = template.name
        }
        if let dateStart, let dateEnd {
            parts.append(dateRangeText(start: dateStart, end: dateEnd, calendar: calendar))
        }
        parts.append("\(resolvedCount) photos")
        let words = filters.summaryWords
        if !words.isEmpty { parts.append(words.joined(separator: ", ")) }
        if let wishWords = tagWish?.summaryWords, !wishWords.isEmpty {
            parts.append("looking for " + wishWords.joined(separator: ", "))
        }
        return "\(label): " + parts.joined(separator: " · ")
    }

    func dateRangeText(start: Date, end: Date, calendar: Calendar = .current) -> String {
        let last = calendar.date(byAdding: .day, value: -1, to: end) ?? end
        let sameYear = calendar.component(.year, from: start) == calendar.component(.year, from: last)
        let startText = start.formatted(.dateTime.month(.abbreviated).day())
        let endText = last.formatted(.dateTime.month(.abbreviated).day().year())
        if sameYear {
            let startWithYear = start.formatted(.dateTime.month(.abbreviated).day().year())
            if calendar.isDate(start, inSameDayAs: last) { return startWithYear }
            return "\(startText) to \(endText)"
        }
        return "\(start.formatted(.dateTime.month(.abbreviated).day().year())) to \(endText)"
    }
}

// MARK: - Trips

struct Trip: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var placeName: String
    var country: String
    var countryCode: String
    var region: String?
    var startDate: Date
    var endDate: Date
    var assetIDs: [String]
    var latitude: Double
    var longitude: Double
    var coverAssetID: String?

    var displayName: String {
        if placeName.isEmpty || placeName.caseInsensitiveCompare(country) == .orderedSame { return country }
        return "\(placeName), \(country)"
    }

    var dateRangeText: String {
        let start = startDate.formatted(.dateTime.month(.abbreviated).day())
        let end = endDate.formatted(.dateTime.month(.abbreviated).day())
        return start == end ? start : "\(start) to \(end)"
    }
}

// MARK: - Plan

struct ReelShot: Codable, Hashable, Identifiable, Sendable {
    var id: UUID = UUID()
    var assetID: String
    var duration: Double
    var motion: MotionKind
    var transitionOut: TransitionKind
    var preferredFrame: FrameStyle
    var frame: FrameStyle = .auto
    var cropX: Double = 0
    var cropY: Double = 0
    var zoom: Double = 1
    var lowerCaption: String?
    var reason: String
    var selectedLabels: [String] = []
    var isUserPicked: Bool = false
    /// Beat position where this shot starts, in beats from the first beat (v1.4.0). Optional so older plans decode.
    var beatStart: Double? = nil
    /// Length of this shot in beats (whole or half beats, v1.4.0).
    var beatLength: Double? = nil
    /// A short speed ramp on an action burst (v1.4.0). Optional so older plans decode.
    var speedRamp: SpeedRamp? = nil
}

struct ReelPlan: Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var templateID: String
    var prompt: String
    var engine: IntelligenceEngine
    var filters: FilterRules
    var dateStart: Date?
    var dateEnd: Date?
    var year: Int?
    var tripQuery: String?
    var tripID: String?
    var referenceSummary: String?
    var meanShotSeconds: Double?
    var hookText: String
    var lowerCaption: String?
    var endTitle: String
    var endSubtitle: String
    var shots: [ReelShot]
    var createdAt: Date = Date()
    var captionStyle: CaptionStyle = .bold
    /// Beat grid and any Spotify link or track the user gave. Optional so older saved reels still decode.
    var music: MusicSettings? = nil

    var template: ReelTemplate { TemplateLibrary.template(id: templateID) ?? TemplateLibrary.fallback }

    var slotDuration: Double { shots.reduce(0) { $0 + $1.duration } }
    var totalDuration: Double { slotDuration + template.endCardDuration }
    var totalFrames: Int { max(1, Int((totalDuration * Double(ReelTemplate.framesPerSecond)).rounded())) }
    var referenceMatched: Bool { referenceSummary != nil }
}

// MARK: - Reference analysis

struct ReferenceAnalysis: Sendable {
    var duration: Double
    var shotCount: Int
    var cutTimes: [Double]
    var cutRate: Double
    var brightness: Double
    var palette: [RGBAColor]
    var labels: [String]
    var ocrText: String
    var bpm: Double?
    var energy: Double
    var hasAudio: Bool
    var keyVectors: [[Float]]

    var averageShotLength: Double {
        guard shotCount > 0 else { return duration }
        return duration / Double(shotCount)
    }

    var summaryLine: String {
        var parts: [String] = []
        parts.append(String(format: "%.1f s", duration))
        parts.append("\(shotCount) shot\(shotCount == 1 ? "" : "s")")
        parts.append(String(format: "%.1f cuts/s", cutRate))
        if let bpm, bpm > 0 { parts.append("\(Int(bpm.rounded())) BPM") }
        return parts.joined(separator: " · ")
    }
}

struct TemplateMatch: Hashable, Sendable {
    var templateID: String
    var slotCount: Int
    var meanShotSeconds: Double
    var totalDuration: Double
    var score: Double
    var reason: String
}

// MARK: - Build progress

enum BuildPhase: String, CaseIterable, Sendable {
    case scanReady
    case understanding
    case picking
    case rendering

    var title: String {
        switch self {
        case .scanReady: "Scan ready"
        case .understanding: "Understanding your request"
        case .picking: "Picking photos"
        case .rendering: "Building the video"
        }
    }

    var activeTitle: String {
        switch self {
        case .scanReady: "Checking your library"
        case .understanding: "Understanding your request"
        case .picking: "Picking photos"
        case .rendering: "Building the video"
        }
    }

    var symbol: String {
        switch self {
        case .scanReady: "photo.stack"
        case .understanding: "text.bubble"
        case .picking: "wand.and.stars"
        case .rendering: "film.stack"
        }
    }
}

enum BuildProgressMath {
    static let weights: [BuildPhase: Double] = [
        .scanReady: 0.08,
        .understanding: 0.04,
        .picking: 0.08,
        .rendering: 0.80
    ]

    static func start(of phase: BuildPhase) -> Double {
        var total = 0.0
        for item in BuildPhase.allCases {
            if item == phase { return total }
            total += weights[item] ?? 0
        }
        return total
    }

    static func overall(phase: BuildPhase, phaseFraction: Double) -> Double {
        let clamped = max(0, min(1, phaseFraction))
        return min(1, start(of: phase) + (weights[phase] ?? 0) * clamped)
    }

    static func percent(phase: BuildPhase, phaseFraction: Double) -> Int {
        Int((overall(phase: phase, phaseFraction: phaseFraction) * 100).rounded())
    }
}

struct BuildProgressState: Equatable, Sendable {
    var phase: BuildPhase = .scanReady
    var phaseFraction: Double = 0
    var renderedFrames: Int = 0
    var totalFrames: Int = 0
    var scanScanned: Int = 0
    var scanTotal: Int = 0
    var etaSeconds: Double? = nil
    var operationTitle: String = "Making your reel"
    var detail: String = ""

    var fraction: Double { BuildProgressMath.overall(phase: phase, phaseFraction: phaseFraction) }
    var percent: Int { Int((fraction * 100).rounded()) }
    var renderedSeconds: Double { Double(renderedFrames) / Double(ReelTemplate.framesPerSecond) }
    var totalSeconds: Double { Double(totalFrames) / Double(ReelTemplate.framesPerSecond) }
}
