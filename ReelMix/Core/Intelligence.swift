import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The real state of Apple's on-device language model. Never guessed or faked.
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
        case .available: "Apple Intelligence is ready"
        case .notEnabled: "Apple Intelligence is not enabled on this iPhone"
        case .deviceNotEligible: "This iPhone does not support Apple Intelligence"
        case .modelNotReady: "Apple Intelligence is still getting ready"
        case .needsIOS26: "Apple Intelligence needs iOS 26"
        case .unknown: "Apple Intelligence is not available right now"
        }
    }

    var detail: String {
        switch self {
        case .available:
            "ReelMix uses Apple's on-device model to understand your request and choose a template. Photo understanding always comes from Vision on this iPhone."
        case .notEnabled:
            "Turn on Apple Intelligence in Settings to use it. ReelMix works fully with on-device rules instead."
        case .deviceNotEligible:
            "Apple Intelligence needs iPhone 15 Pro or later. ReelMix works fully with on-device rules instead."
        case .modelNotReady:
            "The on-device model is downloading or busy. ReelMix uses on-device rules until it is ready."
        case .needsIOS26:
            "This iPhone can use ReelMix with on-device rules. Update to iOS 26, turn on Apple Intelligence, and use an iPhone 15 Pro or later to use the model."
        case .unknown:
            "ReelMix works fully with on-device rules instead."
        }
    }

    var symbol: String {
        switch self {
        case .available: "checkmark.seal.fill"
        case .notEnabled: "sparkles"
        case .deviceNotEligible: "iphone"
        case .modelNotReady: "hourglass"
        case .needsIOS26: "arrow.down.circle"
        case .unknown: "questionmark.circle"
        }
    }
}

struct IntelligenceOutcome: Sendable {
    var intent: BuildIntent
    var note: String?
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct ReelMixAIDraft {
    @Guide(description: "One template id from the list: golden-hour, wanderlust, year-recap, foodie, pawfect, hype-cut, night-out, clean-canvas, main-character or day-in-life.")
    var templateID: String
    @Guide(description: "Number of photos the user asked for, from 3 to 15. Use 0 when the user did not give a number.")
    var photoCount: Int
    @Guide(description: "Four digit year for a recap or date filter. Use 0 when no year is mentioned.")
    var year: Int
    @Guide(description: "True only when the user says no faces or no selfies.")
    var excludeFaces: Bool
    @Guide(description: "True when the user says no people, no persons, nobody, or nobody in the photos.")
    var excludePeople: Bool
    @Guide(description: "True when the user asks for only landscapes, scenery or nature views. Landscapes have no people.")
    var landscapesOnly: Bool
    @Guide(description: "True when the user asks for only people, friends, portraits or selfies.")
    var onlyPeople: Bool
    @Guide(description: "True when the user asks for only food, meals or restaurants.")
    var onlyFood: Bool
    @Guide(description: "True when the user asks for only pets or animals.")
    var onlyPets: Bool
    @Guide(description: "True when the user asks for no animals or no pets.")
    var excludeAnimals: Bool
    @Guide(description: "True when the user asks for no food.")
    var excludeFood: Bool
    @Guide(description: "Place name if the user names a trip or place, for example Martinique. Use an empty string otherwise.")
    var tripPlace: String
    @Guide(description: "A short title or hook of at most four words if the user gives one. Use an empty string otherwise.")
    var hook: String
}
#endif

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

    /// Understands a plain-language request. Uses Apple Intelligence when it is really ready,
    /// and always falls back to the deterministic on-device rules.
    static func interpret(_ text: String, now: Date = Date(), calendar: Calendar = .current) async -> IntelligenceOutcome {
        let ruleIntent = PromptInterpreter.parse(text, now: now, calendar: calendar)
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), status == .available {
            do {
                let draft = try await requestDraft(for: text)
                return IntelligenceOutcome(intent: merge(rule: ruleIntent, draft: draft, now: now, calendar: calendar), note: nil)
            } catch {
                return IntelligenceOutcome(intent: ruleIntent, note: "Apple Intelligence did not answer, so ReelMix used its on-device rules.")
            }
        }
        #endif
        return IntelligenceOutcome(intent: ruleIntent, note: nil)
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func requestDraft(for text: String) async throws -> ReelMixAIDraft {
        let session = LanguageModelSession(instructions: "You turn a plain-language request for a photo video into one structured recipe. Use only the listed template ids. Never invent places, numbers or rules the user did not ask for.")
        var templateLines: [String] = []
        for template in TemplateLibrary.all {
            templateLines.append("- \(template.id): \(template.name). Best for: \(template.bestFor)")
        }
        let prompt = """
        Templates:
        \(templateLines.joined(separator: "\n"))

        Choose one template and fill the fields from the user's request. If the user asks for a recap or names a year, choose year-recap unless they also ask for a specific subject like food or pets. Default photoCount to 0 when no number is stated.
        User request: "\(text)"
        """
        let response = try await session.respond(to: prompt, generating: ReelMixAIDraft.self)
        return response.content
    }

    @available(iOS 26.0, *)
    static func merge(rule: BuildIntent, draft: ReelMixAIDraft, now: Date = Date(), calendar: Calendar = .current) -> BuildIntent {
        var intent = rule
        intent.engine = .appleIntelligence
        let currentYear = calendar.component(.year, from: now)

        // Template: only accept a real id or name from the library.
        let rawTemplate = draft.templateID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let template = TemplateLibrary.template(id: rawTemplate) {
            intent.templateID = template.id
        } else if let template = TemplateLibrary.template(named: draft.templateID.trimmingCharacters(in: .whitespacesAndNewlines)) {
            intent.templateID = template.id
        }

        // Count: 3...15 when stated; otherwise keep the rule count or nil (template default).
        if draft.photoCount >= 1 && draft.photoCount <= 99 {
            intent.count = PromptInterpreter.clampCount(draft.photoCount)
        }

        // Year and date range.
        var aiYear: Int? = nil
        if draft.year >= 2000 && draft.year <= currentYear + 1 { aiYear = draft.year }
        if let aiYear {
            intent.year = aiYear
            if intent.dateStart == nil || intent.dateEnd == nil {
                intent.dateStart = calendar.date(from: DateComponents(year: aiYear, month: 1, day: 1))
                intent.dateEnd = calendar.date(from: DateComponents(year: aiYear + 1, month: 1, day: 1))
            }
        }
        let chosenTemplate = intent.template
        if chosenTemplate.isYearRecap {
            if intent.year == nil {
                intent.year = aiYear ?? rule.year ?? currentYear
            }
            let year = intent.year ?? currentYear
            if intent.dateStart == nil || intent.dateEnd == nil {
                intent.dateStart = calendar.date(from: DateComponents(year: year, month: 1, day: 1))
                intent.dateEnd = calendar.date(from: DateComponents(year: year + 1, month: 1, day: 1))
            }
            intent.customHook = "\(year) IN PHOTOS"
        }

        // Hard filters. Exclusions always win. The rule parser's rules are kept too.
        var filters = intent.filters
        if draft.excludePeople || draft.landscapesOnly {
            filters.excludePeople = true
            filters.excludeFaces = true
            filters.onlyPeople = false
            filters.onlySelfies = false
        }
        if draft.excludeFaces { filters.excludeFaces = true }
        if draft.landscapesOnly {
            if !filters.requireGroups.contains("landscape") { filters.requireGroups.append("landscape") }
            filters.requireGroups.removeAll { $0 == "people" || $0 == "faces" }
        }
        if draft.onlyPeople && !filters.excludePeople && !filters.excludeFaces {
            filters.onlyPeople = true
            filters.onlySelfies = false
        }
        if draft.onlyFood && !filters.excludeGroups.contains("food") {
            if !filters.requireGroups.contains("food") { filters.requireGroups.append("food") }
        }
        if draft.onlyPets && !filters.excludeGroups.contains("animals") && !draft.excludeAnimals {
            filters.requireGroups.removeAll { ["food", "people"].contains($0) }
            if !filters.requireGroups.contains("pets") { filters.requireGroups.append("pets") }
        }
        if draft.excludeAnimals {
            if !filters.excludeGroups.contains("animals") { filters.excludeGroups.append("animals") }
            filters.requireGroups.removeAll { ["pets", "animals", "dogs", "cats"].contains($0) }
        }
        if draft.excludeFood {
            if !filters.excludeGroups.contains("food") { filters.excludeGroups.append("food") }
            filters.requireGroups.removeAll { $0 == "food" }
        }
        filters.normalize()
        intent.filters = filters

        // Trip place.
        if intent.tripQuery == nil {
            let place = draft.tripPlace.trimmingCharacters(in: .whitespacesAndNewlines)
            let generic: Set<String> = ["trip", "vacation", "holiday", "best of my trip", "my trip", "none", "null"]
            if !place.isEmpty, place.count <= 40, !generic.contains(place.lowercased()) {
                intent.tripQuery = place.capitalized
            }
        }

        // Hook from the model, cleaned up.
        let hook = draft.hook.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if !hook.isEmpty, hook.count <= 36 {
            intent.customHook = hook
        } else if intent.customHook == nil {
            intent.customHook = rule.customHook
        }

        // Tag wishes follow the final merged filters: a people wish is dropped when people are excluded.
        let wish = TagWishParser.parse(intent.rawText, filters: intent.filters)
        intent.tagWish = wish.isEmpty ? nil : wish
        return intent
    }
    #endif
}
