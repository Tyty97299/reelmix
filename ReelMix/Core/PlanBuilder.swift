import Foundation

/// Builds the renderable ReelPlan and keeps year-recap captions in sync after edits.
enum PlanBuilder {
    static func makePlan(intent: BuildIntent,
                         template: ReelTemplate,
                         photos: [SelectedPhoto],
                         tripID: String? = nil,
                         referenceSummary: String? = nil,
                         meanShotSeconds: Double? = nil,
                         calendar: Calendar = .current,
                         now: Date = Date(),
                         durations: [Double]? = nil,
                         music: MusicSettings? = nil) -> ReelPlan? {
        guard !photos.isEmpty else { return nil }
        let durations = durations ?? template.slotDurations(count: photos.count, meanSeconds: meanShotSeconds)
        guard durations.count == photos.count else { return nil }

        let year = template.isYearRecap ? (intent.year ?? calendar.component(.year, from: now)) : intent.year
        let hook: String
        let endTitle: String
        let endSubtitle: String
        if template.isYearRecap {
            let resolvedYear = year ?? calendar.component(.year, from: now)
            let custom = intent.customHook?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            hook = custom.isEmpty ? "\(resolvedYear) IN PHOTOS" : custom.uppercased()
            endTitle = "MY \(resolvedYear)"
            endSubtitle = "\(photos.count) moment\(photos.count == 1 ? "" : "s"), kept close"
        } else {
            let custom = intent.customHook?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            hook = (custom.isEmpty ? template.hook : custom).uppercased()
            endTitle = template.endTitle
            endSubtitle = template.endSubtitle
        }

        var shots: [ReelShot] = []
        for (index, photo) in photos.enumerated() {
            let caption: String? = template.isYearRecap ? photo.suggestedCaption : template.lowerCaption
            shots.append(ReelShot(assetID: photo.record.id,
                                  duration: durations[index],
                                  motion: template.motion(at: index),
                                  transitionOut: template.transition(after: index),
                                  preferredFrame: template.preferredFrame(at: index),
                                  frame: .auto,
                                  cropX: 0,
                                  cropY: 0,
                                  zoom: 1,
                                  lowerCaption: caption,
                                  reason: photo.reason,
                                  selectedLabels: Array(photo.record.labels.prefix(4)),
                                  isUserPicked: false))
        }

        return ReelPlan(templateID: template.id,
                        prompt: intent.rawText,
                        engine: intent.engine,
                        filters: intent.filters,
                        dateStart: intent.dateStart,
                        dateEnd: intent.dateEnd,
                        year: year,
                        tripQuery: intent.tripQuery,
                        tripID: tripID,
                        referenceSummary: referenceSummary,
                        meanShotSeconds: meanShotSeconds,
                        hookText: hook,
                        lowerCaption: template.lowerCaption,
                        endTitle: endTitle,
                        endSubtitle: endSubtitle,
                        shots: shots,
                        createdAt: now,
                        music: music)
    }

    /// Updates year-recap captions, hook and end card after a swap, delete or add.
    static func refreshYearRecap(_ plan: inout ReelPlan, recordsByID: [String: AssetRecord], calendar: Calendar = .current, now: Date = Date()) {
        let template = plan.template
        guard template.isYearRecap else { return }
        let year = plan.year ?? calendar.component(.year, from: now)
        plan.year = year
        if plan.hookText.trimmingCharacters(in: .whitespaces).isEmpty || plan.hookText.uppercased().contains("IN PHOTOS") {
            plan.hookText = "\(year) IN PHOTOS"
        }
        plan.endTitle = "MY \(year)"
        plan.endSubtitle = "\(plan.shots.count) moment\(plan.shots.count == 1 ? "" : "s"), kept close"
        let monthMode = plan.shots.count >= 12
        for index in plan.shots.indices {
            if let date = recordsByID[plan.shots[index].assetID]?.creationDate {
                plan.shots[index].lowerCaption = monthMode ? PhotoSelector.monthCaption(date, calendar: calendar) : PhotoSelector.seasonCaption(date, calendar: calendar)
            } else {
                plan.shots[index].lowerCaption = monthMode ? "THIS YEAR" : "THIS SEASON"
            }
        }
    }
}
