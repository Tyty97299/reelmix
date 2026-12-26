import Foundation

/// What a photo is, from on-device Vision analysis plus on-device rules.
/// Every field can stay unknown: MediaPics never invents a tag it is not sure about.
enum SubjectKind: String, Codable, CaseIterable, Sendable {
    case landscape, person, group, selfie, food, animal, city, beach, nature, indoor, night
    case document, screenshot, screenRecording, video, other, unknown

    var label: String {
        switch self {
        case .landscape: return "landscape"
        case .person: return "person"
        case .group: return "group photo"
        case .selfie: return "selfie"
        case .food: return "food"
        case .animal: return "animal"
        case .city: return "city"
        case .beach: return "beach"
        case .nature: return "nature"
        case .indoor: return "indoor"
        case .night: return "night"
        case .document: return "document"
        case .screenshot: return "screenshot"
        case .screenRecording: return "screen recording"
        case .video: return "video"
        case .other: return "photo"
        case .unknown: return "unknown"
        }
    }

    var symbolName: String {
        switch self {
        case .landscape: return "mountain.2.fill"
        case .person: return "person.fill"
        case .group: return "person.3.fill"
        case .selfie: return "person.crop.square.fill"
        case .food: return "fork.knife"
        case .animal: return "pawprint.fill"
        case .city: return "building.2.fill"
        case .beach: return "beach.umbrella.fill"
        case .nature: return "leaf.fill"
        case .indoor: return "house.fill"
        case .night: return "moon.stars.fill"
        case .document: return "doc.text.fill"
        case .screenshot: return "iphone"
        case .screenRecording: return "record.circle"
        case .video: return "video.fill"
        case .other: return "photo.fill"
        case .unknown: return "questionmark.circle"
        }
    }
}

enum TimeOfDay: String, Codable, CaseIterable, Sendable {
    case dawn, morning, midday, goldenHour, sunset, dusk, night, unknown

    var label: String {
        switch self {
        case .dawn: return "dawn"
        case .morning: return "morning"
        case .midday: return "midday"
        case .goldenHour: return "golden hour"
        case .sunset: return "sunset light"
        case .dusk: return "dusk"
        case .night: return "night"
        case .unknown: return "unknown"
        }
    }
}

enum SeasonTag: String, Codable, CaseIterable, Sendable {
    case winter, spring, summer, autumn, unknown

    var label: String {
        switch self {
        case .winter: return "winter"
        case .spring: return "spring"
        case .summer: return "summer"
        case .autumn: return "autumn"
        case .unknown: return "unknown"
        }
    }
}

enum WeatherLook: String, Codable, CaseIterable, Sendable {
    case sunny, cloudy, rain, snow, fog, indoor, unknown

    var label: String {
        switch self {
        case .sunny: return "sunny look"
        case .cloudy: return "cloudy look"
        case .rain: return "rain look"
        case .snow: return "snow look"
        case .fog: return "fog look"
        case .indoor: return "indoor"
        case .unknown: return "unknown"
        }
    }
}

enum MoodTag: String, Codable, CaseIterable, Sendable {
    case calm, warm, energetic, moody, playful, romantic, unknown

    var label: String {
        switch self {
        case .calm: return "calm"
        case .warm: return "warm"
        case .energetic: return "energetic"
        case .moody: return "moody"
        case .playful: return "playful"
        case .romantic: return "romantic"
        case .unknown: return "unknown"
        }
    }
}

enum QualityFlag: String, Codable, CaseIterable, Sendable {
    case sharp, soft, blurry, dark, bright, lowResolution, motionBlur, heavyText, closedEyes

    var label: String {
        switch self {
        case .sharp: return "sharp"
        case .soft: return "slightly soft"
        case .blurry: return "blurry"
        case .dark: return "dark"
        case .bright: return "very bright"
        case .lowResolution: return "low resolution"
        case .motionBlur: return "motion blur"
        case .heavyText: return "heavy text overlay"
        case .closedEyes: return "eyes closed"
        }
    }
}

/// The real tag set for one asset. Stored with the AssetRecord in the local index.
struct PhotoTags: Codable, Hashable, Sendable {
    var subject: SubjectKind = .unknown
    var subjects: [SubjectKind] = []
    var peopleCount: Int? = nil
    var knownPeople: [String] = []
    /// Local display names for `knownPeople`, in the same order. Names live only on this iPhone.
    var knownPersonNames: [String]? = nil
    var placeName: String? = nil
    var area: String? = nil
    var region: String? = nil
    var country: String? = nil
    var timeOfDay: TimeOfDay = .unknown
    var season: SeasonTag = .unknown
    var weather: WeatherLook = .unknown
    var colors: [String] = []
    var mood: MoodTag = .unknown
    var sharpness: Double? = nil
    var exposure: Double? = nil
    var quality: [QualityFlag] = []
    var orientation: String = ""
    var fingerprint: String? = nil
    var isVideo: Bool = false
    var isScreenRecording: Bool = false
    var dominantHex: String? = nil
    var faces: Int? = nil
    /// True when the file carries real camera metadata (EXIF make, model, lens, shutter or focal length).
    var hasCameraMetadata: Bool? = nil
    /// True when the stored file is a PNG.
    var isPNG: Bool? = nil
    /// Share of pixels in the single most common brightness band (0...1). Flat graphics score high.
    var flatColorShare: Double? = nil
    /// True when the image has no camera metadata and looks synthetic: PNG, big flat areas,
    /// illustration, logo, cartoon, game art, screenshot-like or a meme with embedded text.
    var isGraphic: Bool? = nil
    /// True when the pixels show directional motion blur rather than simple softness.
    var motionBlur: Bool? = nil
    /// Share of the image covered by detected text boxes (0...1). Heavy overlays score low.
    var textOverlayShare: Double? = nil
    /// Number of detected faces whose eyes look closed.
    var closedEyes: Int? = nil
    /// Average Vision face capture quality (0...1), which reflects lighting, blur and focus.
    var faceCaptureQuality: Double? = nil
    var tagVersion: Int = PhotoTagger.version

    var isTagged: Bool { tagVersion >= PhotoTagger.version && subject != .unknown }

    var sharpnessWord: String? {
        guard let sharpness else { return nil }
        if sharpness >= 0.50 { return "sharp" }
        if sharpness >= 0.28 { return "slightly soft" }
        return "blurry"
    }

    /// One short plain line: "beach · 2 people · golden hour · sharp".
    var oneLine: String {
        var parts: [String] = []
        if subject != .unknown { parts.append(subject.label) }
        if let peopleCount {
            if peopleCount == 1 { parts.append("1 person") }
            else if peopleCount > 1 { parts.append("\(peopleCount) people") }
        }
        if timeOfDay != .unknown { parts.append(timeOfDay.label) }
        if let sharpnessWord { parts.append(sharpnessWord) }
        if parts.isEmpty { parts.append(weather != .unknown ? weather.label : "untagged") }
        return parts.joined(separator: " · ")
    }

    /// Every real tag as plain words, for the photo detail screen.
    var allWords: [String] {
        var words: [String] = []
        for item in subjects where item != .unknown { words.append(item.label) }
        if let peopleCount, peopleCount > 0 {
            words.append(peopleCount == 1 ? "1 person" : "\(peopleCount) people")
        } else if peopleCount == 0 {
            words.append("no people")
        }
        for person in knownPeople { words.append(person.lowercased()) }
        if let placeName, !placeName.isEmpty {
            var placeParts = [placeName]
            if let area, !area.isEmpty, area.caseInsensitiveCompare(placeName) != .orderedSame { placeParts.append(area) }
            if let region, !region.isEmpty, region.caseInsensitiveCompare(placeName) != .orderedSame, region.caseInsensitiveCompare(area ?? "") != .orderedSame { placeParts.append(region) }
            if let country, !country.isEmpty, country.caseInsensitiveCompare(placeName) != .orderedSame { placeParts.append(country) }
            words.append(placeParts.joined(separator: ", "))
        } else if let region, !region.isEmpty {
            if let country, !country.isEmpty, country.caseInsensitiveCompare(region) != .orderedSame {
                words.append("\(region), \(country)")
            } else {
                words.append(region)
            }
        }
        if timeOfDay != .unknown { words.append(timeOfDay.label) }
        if season != .unknown { words.append(season.label) }
        if weather != .unknown { words.append(weather.label) }
        for color in colors { words.append(color) }
        if mood != .unknown { words.append("\(mood.label) mood") }
        for flag in quality { words.append(flag.label) }
        if orientation.isEmpty == false { words.append(orientation.lowercased()) }
        if isVideo && !isScreenRecording { words.append("video") }
        return words
    }
}

/// Groups recurring faces in the library by a Vision feature print of the biggest face.
/// A group is a real cluster in the user's library, not a name: "Person 1", "Person 2"...
enum PersonClusterer {
    static let maxDistance: Float = 0.55
    static let maxPeople = 24

    private struct Cluster {
        var name: String
        var representative: [Float]
    }

    /// Deterministic: oldest photo first, then by id. A photo joins the closest face group within maxDistance, or starts a new one.
    static func assign(records: [AssetRecord], faceVectors: [String: [Float]], maxDistance: Float = PersonClusterer.maxDistance) -> [String: [String]] {
        let sorted = records.filter { record in
            guard let vector = faceVectors[record.id], !vector.isEmpty else { return false }
            return true
        }.sorted { lhs, rhs in
            let l = lhs.creationDate ?? .distantPast
            let r = rhs.creationDate ?? .distantPast
            if l != r { return l < r }
            return lhs.id < rhs.id
        }
        var clusters: [Cluster] = []
        var result: [String: [String]] = [:]
        for record in sorted {
            guard let vector = faceVectors[record.id] else { continue }
            var bestIndex: Int? = nil
            var bestDistance = Float.greatestFiniteMagnitude
            for (index, cluster) in clusters.enumerated() {
                guard let distance = PhotoSelectorMath.featureDistance(vector, cluster.representative) else { continue }
                if distance < bestDistance {
                    bestDistance = distance
                    bestIndex = index
                }
            }
            if let bestIndex, bestDistance <= maxDistance {
                result[record.id] = [clusters[bestIndex].name]
            } else if clusters.count < maxPeople {
                let name = "Person \(clusters.count + 1)"
                clusters.append(Cluster(name: name, representative: vector))
                result[record.id] = [name]
            }
        }
        return result
    }

    /// Returns copies of the records with the stable person ids written into `tags.knownPeople`.
    /// Photos of the same face share the same id, for example "Person 1".
    static func groupedRecords(_ records: [AssetRecord], faceVectors: [String: [Float]], maxDistance: Float = PersonClusterer.maxDistance) -> [AssetRecord] {
        let groups = assign(records: records, faceVectors: faceVectors, maxDistance: maxDistance)
        guard !groups.isEmpty else { return records }
        return records.map { record in
            guard let people = groups[record.id], !people.isEmpty else { return record }
            var copy = record
            var tags = copy.tags ?? PhotoTags()
            tags.knownPeople = people
            copy.tags = tags
            return copy
        }
    }
}
