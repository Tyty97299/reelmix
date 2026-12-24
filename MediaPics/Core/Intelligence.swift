import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The real state of Apple Intelligence on this iPhone. Never guessed or faked.
enum AppleIntelligenceStatus: Equatable, Sendable {
    case available
    case notEnabled
    case deviceNotEligible
    case modelNotReady
    case needsIOS26
    case unknown

    var isAvailable: Bool { self == .available }

    var title: String {
        switch self {
        case .available: return "Apple Intelligence is ready"
        case .notEnabled: return "Apple Intelligence is not enabled on this iPhone"
        case .deviceNotEligible: return "This iPhone does not support Apple Intelligence"
        case .modelNotReady: return "Apple Intelligence is still getting ready"
        case .needsIOS26: return "Apple Intelligence needs iOS 26"
        case .unknown: return "Apple Intelligence is not available right now"
        }
    }

    var detail: String {
        switch self {
        case .available:
            return "Media Pics uses Apple's on-device model to read your prompt. Photo tags always come from Vision on this iPhone."
        case .notEnabled:
            return "Turn on Apple Intelligence in Settings to use it. Media Pics works fully with its on-device rules instead."
        case .deviceNotEligible:
            return "Apple Intelligence needs iPhone 15 Pro or later. Media Pics works fully with its on-device rules instead."
        case .modelNotReady:
            return "The on-device model is downloading or busy. Media Pics uses its on-device rules until it is ready."
        case .needsIOS26:
            return "This iPhone can use Media Pics with on-device rules. Update to iOS 26, turn on Apple Intelligence, and use an iPhone 15 Pro or later to use the model."
        case .unknown:
            return "Media Pics works fully with its on-device rules instead."
        }
    }

    var symbol: String {
        switch self {
        case .available: return "checkmark.seal.fill"
        case .notEnabled: return "sparkles"
        case .deviceNotEligible: return "iphone"
        case .modelNotReady: return "hourglass"
        case .needsIOS26: return "arrow.down.circle"
        case .unknown: return "questionmark.circle"
        }
    }
}

/// Apple's key-free cloud model (Private Cloud Compute) is not in the iOS 26 SDK.
/// Media Pics never fakes a cloud answer: the on-device model and the rules do the work
/// now, and the cloud model joins when a build runs with the newer SDK.
enum CloudModelStatus: Equatable, Sendable {
    case needsNewerSDK
    case ready

    var title: String {
        switch self {
        case .needsNewerSDK: return "Apple's cloud model needs iOS 27"
        case .ready: return "Apple's cloud model is ready"
        }
    }

    var detail: String {
        switch self {
        case .needsNewerSDK:
            return "Apple's key-free cloud model (Private Cloud Compute) needs iOS 27 and the newer Xcode SDK. This build uses the on-device model when available, plus on-device rules, and makes no network calls of its own."
        case .ready:
            return "Media Pics can send prompt words to Apple's key-free cloud model for a richer reading. It never uploads photos."
        }
    }
}

enum LocalIntelligence {
    static var status: AppleIntelligenceStatus {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .available
            case .unavailable(.deviceNotEligible):
                return .deviceNotEligible
            case .unavailable(.appleIntelligenceNotEnabled):
                return .notEnabled
            case .unavailable(.modelNotReady):
                return .modelNotReady
            case .unavailable:
                return .unknown
            @unknown default:
                return .unknown
            }
        }
        #endif
        return .needsIOS26
    }

    static var cloudStatus: CloudModelStatus { .needsNewerSDK }

    /// Reads a prompt. The on-device rules always run first; when Apple's on-device model
    /// is really ready its reading is merged in. The rules stay the fallback that always works.
    static func interpret(_ text: String, now: Date = Date(), calendar: Calendar = .current) async -> (parse: AlbumPromptParse, note: String?) {
        let ruleParse = AlbumPromptParser.parse(text, now: now, calendar: calendar)
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), status == .available {
            do {
                let draft = try await requestDraft(for: text)
                return (merge(rule: ruleParse, draft: draft, now: now, calendar: calendar), nil)
            } catch {
                return (ruleParse, "Apple Intelligence did not answer, so Media Pics used its on-device rules.")
            }
        }
        #endif
        return (ruleParse, nil)
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    @Generable
    struct MediaPicsAIDraft {
        @Guide(description: "Smallest photo count the user asked for. Use 0 when no number is stated.")
        var quantityLower: Int
        @Guide(description: "Largest photo count the user asked for. Use 0 when no number is stated.")
        var quantityUpper: Int
        @Guide(description: "One of: any, portrait, landscape, square.")
        var orientation: String
        @Guide(description: "Four digit year for a date filter. Use 0 when no year is mentioned.")
        var year: Int
        @Guide(description: "Place name if the user names a place or trip. Use an empty string otherwise.")
        var place: String
        @Guide(description: "True when the user says no people, nobody or no persons.")
        var noPeople: Bool
        @Guide(description: "True when the user asks for only people, friends, portraits or selfies.")
        var onlyPeople: Bool
        @Guide(description: "Comma separated subject words from: beach, food, pets, dogs, cats, night, city, travel, landscape, nature, mountains, sunset, architecture, minimal, action. Empty when none.")
        var subjects: String
        @Guide(description: "One mood word from: calm, warm, energetic, moody, playful, romantic. Empty when none.")
        var mood: String
        @Guide(description: "A short album name of at most four words if the user gives one. Use an empty string otherwise.")
        var albumName: String
    }

    @available(iOS 26.0, *)
    private static func requestDraft(for text: String) async throws -> MediaPicsAIDraft {
        let session = LanguageModelSession(instructions: "You turn a plain-language request for a photo album into one structured request. Never invent places, counts, dates or people the user did not ask for. Never choose or describe photos.")
        let prompt = "User request: \"\(text)\""
        let response = try await session.respond(to: prompt, generating: MediaPicsAIDraft.self)
        return response.content
    }

    @available(iOS 26.0, *)
    static func merge(rule: AlbumPromptParse, draft: MediaPicsAIDraft, now: Date = Date(), calendar: Calendar = .current) -> AlbumPromptParse {
        var parse = rule
        let currentYear = calendar.component(.year, from: now)

        if draft.quantityLower >= 1, draft.quantityUpper >= 1, draft.quantityLower <= 500, draft.quantityUpper <= 500 {
            let low = min(draft.quantityLower, draft.quantityUpper)
            let high = max(draft.quantityLower, draft.quantityUpper)
            parse.quantity = AlbumQuantity(lower: low, upper: high)
        }
        if let orientation = AlbumOrientation(rawValue: draft.orientation.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) {
            parse.orientation = orientation
        }
        if draft.year >= 2000, draft.year <= currentYear + 1, parse.year == nil {
            parse.year = draft.year
            parse.dateStart = calendar.date(from: DateComponents(year: draft.year, month: 1, day: 1))
            parse.dateEnd = calendar.date(from: DateComponents(year: draft.year + 1, month: 1, day: 1))
            if !parse.dateWords.contains("\(draft.year)") { parse.dateWords.append("\(draft.year)") }
        }
        let place = draft.place.trimmingCharacters(in: .whitespacesAndNewlines)
        let generic: Set<String> = ["none", "null", "trip", "vacation", "holiday", "my trip", "photo", "photos", "landscape", "portrait", "square", "any", "any orientation", "landscape orientation", "portrait orientation", "square orientation", "beach", "beaches", "ocean", "sea", "seaside", "coast", "shore", "food", "meal", "meals", "dish", "dishes", "sunset", "sunrise", "sunrises", "city", "street", "streets", "urban", "skyline", "nature", "scenery", "mountains", "mountain", "night", "party", "parties", "architecture", "building", "buildings", "flowers", "trees", "forest", "garden", "gardens", "dogs", "cats", "pets", "animals", "people", "portraits", "selfie", "selfies"]
        let placeKey = place.lowercased()
        let mentioned = rule.text.lowercased().contains(placeKey)
        if parse.place == nil, !place.isEmpty, place.count <= 40, mentioned, !generic.contains(placeKey) {
            parse.place = place
        }
        if draft.noPeople && !parse.noPeople {
            parse.noPeople = true
            parse.onlyPeople = false
            parse.onlySelfie = false
            parse.onlyGroup = false
        }
        if draft.onlyPeople && !parse.noPeople && !parse.noFaces && !parse.onlyPeople && !parse.onlySelfie {
            parse.onlyPeople = true
        }
        let subjects = draft.subjects.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.filter { !$0.isEmpty }
        let knownSubjects: Set<String> = ["beach", "food", "pets", "dogs", "cats", "night", "city", "travel", "landscape", "nature", "mountains", "sunset", "architecture", "minimal", "action"]
        for subject in subjects where knownSubjects.contains(subject) {
            if subject == "landscape" && rule.orientation == .landscape && !rule.subjectGroups.contains("landscape") { continue }
            if !parse.subjectGroups.contains(subject) { parse.subjectGroups.append(subject) }
            if !parse.subjectWords.contains(subject) { parse.subjectWords.append(subject) }
        }
        if let mood = MoodTag(rawValue: draft.mood.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()), mood != .unknown, parse.mood == nil {
            parse.mood = mood
            parse.moodWord = mood.label
        }
        let name = draft.albumName.trimmingCharacters(in: .whitespacesAndNewlines)
        if parse.explicitName == nil, !name.isEmpty, name.count <= 40 {
            parse.explicitName = name
        }
        return parse
    }
    #endif
}
