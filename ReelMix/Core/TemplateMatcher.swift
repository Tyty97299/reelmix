import Foundation

/// Maps the measured shape of a reference video to the closest template, then adjusts
/// the slot count and shot length so the final edit matches the reference pacing.
enum TemplateMatcher {
    static func energyEstimate(for analysis: ReferenceAnalysis) -> Double {
        let cutEnergy = max(0, min(1, analysis.cutRate / 2.0))
        let audioEnergy = analysis.hasAudio ? max(0, min(1, analysis.energy * 3.5)) : cutEnergy
        let mixed = analysis.hasAudio ? (0.65 * cutEnergy + 0.35 * audioEnergy) : cutEnergy
        let brightnessLift = max(0, min(0.15, (analysis.brightness - 0.5) * 0.3))
        return max(0, min(1, mixed + brightnessLift))
    }

    static func referenceRecord(for analysis: ReferenceAnalysis) -> AssetRecord {
        var labels = analysis.labels.map(LabelCatalog.canonical)
        let joined = labels.joined(separator: " ")
        if joined.contains("person") || joined.contains("portrait") || joined.contains("selfie") || joined.contains("face") {
            labels.append("person")
        }
        if joined.contains("dog") || joined.contains("cat") || joined.contains("animal") || joined.contains("pet") {
            labels.append("animal")
        }
        return AssetRecord(id: "reference", labels: labels, hasFace: labels.contains("face"), hasPerson: labels.contains("person"), hasAnimal: labels.contains("animal"))
    }

    static func match(_ analysis: ReferenceAnalysis) -> TemplateMatch {
        let safeDuration = max(0.5, analysis.duration)
        let targetDuration = max(6.0, min(15.0, safeDuration))
        let averageShot = max(0.25, analysis.averageShotLength)
        let roughCount = max(3, min(15, Int((targetDuration / averageShot).rounded())))
        let referenceEnergy = energyEstimate(for: analysis)
        let refRecord = referenceRecord(for: analysis)
        let refLabels = Set(analysis.labels.map(LabelCatalog.canonical))

        var best: (template: ReelTemplate, score: Double)? = nil
        for template in TemplateLibrary.all {
            let endCard = template.endCardDuration
            let preliminaryMean = max(0.3, min(2.0, (targetDuration - endCard) / Double(roughCount)))
            let durationPenalty = 1.0 * abs(log(template.defaultDuration / targetDuration))
            let pacingPenalty = 1.2 * abs(log(template.shotSeconds / preliminaryMean))
            let energyPenalty = 1.5 * abs(template.energy - referenceEnergy)

            var sceneBonus = 0.0
            for group in template.sceneGroups where group != "any" {
                if LabelCatalog.matches(refRecord, groupID: group) { sceneBonus += 0.9 }
            }
            let directHits = template.preferredLabels.filter { refLabels.contains(LabelCatalog.canonical($0)) }.count
            let directBonus = min(0.45, Double(directHits) * 0.09)
            let score = sceneBonus + directBonus - durationPenalty - pacingPenalty - energyPenalty
            if best == nil || score > (best?.score ?? -.infinity) {
                best = (template, score)
            }
        }

        let template = best?.template ?? TemplateLibrary.fallback
        let slotCount = max(3, min(template.maxCount, roughCount))
        let meanSeconds = max(0.3, min(2.0, (targetDuration - template.endCardDuration) / Double(slotCount)))
        let total = Double(slotCount) * meanSeconds + template.endCardDuration
        let reason = String(format: "%d shot%@ in %.1f s (%.1f cuts/s) — closest to %@.",
                            analysis.shotCount, analysis.shotCount == 1 ? "" : "s", safeDuration, analysis.cutRate, template.name)
        return TemplateMatch(templateID: template.id,
                             slotCount: slotCount,
                             meanShotSeconds: meanSeconds,
                             totalDuration: total,
                             score: best?.score ?? 0,
                             reason: reason)
    }
}
