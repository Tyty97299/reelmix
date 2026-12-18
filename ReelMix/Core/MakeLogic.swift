import Foundation

/// Pure rules shared by the Make screen and its tests.
enum MakeLogic {
    /// True when the prompt itself points to a particular style, so a reference video should not override it.
    static func hasSpecificTemplateIntent(_ intent: BuildIntent) -> Bool {
        if intent.templateID != "golden-hour" { return true }
        if intent.year != nil { return true }
        if let trip = intent.tripQuery, !trip.isEmpty { return true }
        if !intent.filters.requireGroups.isEmpty { return true }
        if intent.filters.onlyPeople || intent.filters.onlySelfies { return true }
        if !intent.filters.preferredGroups.isEmpty { return true }
        return false
    }

    static func effectiveTemplate(prompt: String,
                                  intent: BuildIntent,
                                  templateOverride: String?,
                                  referenceMatch: TemplateMatch?) -> ReelTemplate {
        if let templateOverride, let template = TemplateLibrary.template(id: templateOverride) {
            return template
        }
        if RebuildMerger.containsTemplateName(prompt), let template = TemplateLibrary.template(id: intent.templateID) {
            return template
        }
        if !hasSpecificTemplateIntent(intent), let match = referenceMatch, let template = TemplateLibrary.template(id: match.templateID) {
            return template
        }
        return TemplateLibrary.template(id: intent.templateID) ?? TemplateLibrary.fallback
    }

    static func maxCount(template: ReelTemplate, referenceMatch: TemplateMatch?) -> Int {
        if referenceMatch != nil { return 15 }
        return max(3, min(15, template.maxCount))
    }

    static func effectiveCount(intent: BuildIntent,
                               template: ReelTemplate,
                               referenceMatch: TemplateMatch?,
                               countOverride: Int?) -> Int {
        let maximum = maxCount(template: template, referenceMatch: referenceMatch)
        let base = countOverride ?? referenceMatch?.slotCount ?? intent.count ?? template.shotCount
        return max(3, min(maximum, base))
    }
}
