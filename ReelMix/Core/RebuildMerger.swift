import Foundation

/// Everything the build pipeline needs for one reel.
struct ReelBuildRequest: Sendable {
    var prompt: String
    var intent: BuildIntent
    var reference: ReferenceAnalysis? = nil
    var referenceSummary: String? = nil
    var meanShotSeconds: Double? = nil
}

/// Keeps the current recipe and applies a plain-language change from the Editor.
enum RebuildMerger {
    static func mergedRequest(base: ReelBuildRequest, instruction: String, now: Date = Date(), calendar: Calendar = .current) async -> ReelBuildRequest {
        let trimmed = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return base }
        let outcome = await LocalIntelligence.interpret(trimmed, now: now, calendar: calendar)
        return merge(base: base, delta: outcome, instruction: trimmed, calendar: calendar)
    }

    static func merge(base: ReelBuildRequest, delta: IntelligenceOutcome, instruction: String, calendar: Calendar = .current) -> ReelBuildRequest {
        let deltaIntent = delta.intent
        let deltaFilters = deltaIntent.filters
        var intent = base.intent
        var changedTemplate = false
        let defaultTemplate = "golden-hour"
        if deltaIntent.templateID != defaultTemplate || containsTemplateName(instruction) {
            if deltaIntent.templateID != intent.templateID {
                changedTemplate = true
                intent.templateID = deltaIntent.templateID
                intent.customHook = deltaIntent.customHook
            }
        }

        // Hard filters: the new instruction wins, older rules stay when still compatible.
        var filters = intent.filters
        if !deltaFilters.requireGroups.isEmpty {
            filters.requireGroups = deltaFilters.requireGroups
            filters.preferredGroups = deltaFilters.preferredGroups
            filters.onlyPeople = deltaFilters.onlyPeople
            filters.onlySelfies = deltaFilters.onlySelfies
            filters.excludeGroups.removeAll { deltaFilters.requireGroups.contains($0) }
            if deltaFilters.onlyPeople || deltaFilters.onlySelfies {
                filters.excludePeople = false
                filters.excludeFaces = false
            }
        }
        if deltaFilters.onlyPeople || deltaFilters.onlySelfies {
            filters.onlyPeople = true
            filters.onlySelfies = deltaFilters.onlySelfies
            filters.excludePeople = false
            filters.excludeFaces = false
        }
        if deltaFilters.excludePeople {
            filters.excludePeople = true
            filters.excludeFaces = true
            filters.onlyPeople = false
            filters.onlySelfies = false
            filters.requireGroups.removeAll { $0 == "people" || $0 == "faces" }
            filters.excludeGroups.removeAll { $0 == "people" || $0 == "faces" }
        } else if deltaFilters.excludeFaces {
            filters.excludeFaces = true
            filters.onlySelfies = false
            filters.requireGroups.removeAll { $0 == "faces" }
        }
        for group in deltaFilters.excludeGroups where !filters.excludeGroups.contains(group) {
            filters.excludeGroups.append(group)
        }
        if !deltaFilters.excludeGroups.isEmpty {
            filters.requireGroups.removeAll { deltaFilters.excludeGroups.contains($0) }
        }
        if !deltaFilters.preferredGroups.isEmpty && deltaFilters.requireGroups.isEmpty {
            filters.preferredGroups = deltaFilters.preferredGroups
        }
        filters.normalize()
        intent.filters = filters

        if let count = deltaIntent.count { intent.count = count }
        if let year = deltaIntent.year { intent.year = year }
        if deltaIntent.dateStart != nil || deltaIntent.dateEnd != nil {
            intent.dateStart = deltaIntent.dateStart
            intent.dateEnd = deltaIntent.dateEnd
        }
        if let trip = deltaIntent.tripQuery { intent.tripQuery = trip }

        if intent.templateID == "year-recap" {
            let year = intent.year ?? calendar.component(.year, from: Date())
            intent.year = year
            if intent.dateStart == nil || intent.dateEnd == nil {
                intent.dateStart = calendar.date(from: DateComponents(year: year, month: 1, day: 1))
                intent.dateEnd = calendar.date(from: DateComponents(year: year + 1, month: 1, day: 1))
            }
        } else if changedTemplate {
            intent.year = deltaIntent.year
        }

        intent.engine = deltaIntent.engine
        let combined = [base.prompt, instruction]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        intent.rawText = combined
        let wish = TagWishParser.parse(combined, filters: intent.filters)
        intent.tagWish = wish.isEmpty ? nil : wish
        var request = base
        request.prompt = combined
        request.intent = intent
        return request
    }

    static func containsTemplateName(_ text: String) -> Bool {
        let normalized = PromptInterpreter.normalize(text)
        guard !normalized.isEmpty else { return false }
        for template in TemplateLibrary.all {
            let name = PromptInterpreter.normalize(template.name)
            let idWords = template.id.replacingOccurrences(of: "-", with: " ")
            if normalized.contains(name) || normalized.contains(idWords) { return true }
        }
        return false
    }
}
