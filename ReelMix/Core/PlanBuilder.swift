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

        // v1.4.0 editing rules: beat grid labels, Ken Burns alternation, speed ramp bursts and
        // a calm transition on the beat drop.
        let bpm = music?.bpm ?? template.beatBPM
        let firstBeat = music?.firstBeat ?? 0
        let timing = BeatTiming.measure(durations: durations, bpm: bpm, firstBeat: firstBeat)
        let transitions = TransitionPolicy.resolve(template: template, count: photos.count, timing: timing)
        let recordList = photos.map { $0.record }
        let ramped = SpeedRampPlanner.rampedIndices(count: photos.count, template: template) { index in
            recordList.indices.contains(index) && MotionPlanner.isMotionClip(recordList[index])
        }

        var shots: [ReelShot] = []
        for (index, photo) in photos.enumerated() {
            let caption: String? = template.isYearRecap ? photo.suggestedCaption : template.lowerCaption
            var reason = photo.reason
            if let timing {
                reason += " · \(timing.cutLabel(forShot: index))"
            }
            if ramped.contains(index) {
                reason += " · \(SpeedRamp.actionBurst.label)"
            }
            let beatStart = timing.flatMap { $0.starts.indices.contains(index) ? $0.starts[index] : nil }
            let beatLength = timing.flatMap { $0.beats.indices.contains(index) ? $0.beats[index] : nil }
            shots.append(ReelShot(assetID: photo.record.id,
                                  duration: durations[index],
                                  motion: MotionPlanner.motion(forShot: index, record: photo.record),
                                  transitionOut: transitions.indices.contains(index) ? transitions[index] : template.transition(after: index),
                                  preferredFrame: template.preferredFrame(at: index),
                                  frame: .auto,
                                  cropX: 0,
                                  cropY: 0,
                                  zoom: 1,
                                  lowerCaption: caption,
                                  reason: reason,
                                  selectedLabels: Array(photo.record.labels.prefix(4)),
                                  isUserPicked: false,
                                  beatStart: beatStart,
                                  beatLength: beatLength,
                                  speedRamp: ramped.contains(index) ? .actionBurst : nil))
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

    // MARK: - Beat timing after edits (v1.4.0)

    /// The reason text without the beat and speed ramp parts, so they can be re-applied cleanly.
    static func baseReason(_ reason: String) -> String {
        let parts = reason.components(separatedBy: " · ")
        let kept = parts.filter { part in
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("cut "), trimmed.contains(", beat ") { return false }
            if trimmed.hasPrefix("speed ramp ") { return false }
            return true
        }
        return kept.joined(separator: " · ")
    }

    /// Recomputes beat positions, cut labels, transitions, Ken Burns motion and speed ramps
    /// from the current shot lengths. Durations are never changed here.
    static func applyBeatTiming(to plan: inout ReelPlan, records: [String: AssetRecord] = [:]) {
        let template = plan.template
        let bpm = plan.music?.bpm ?? template.beatBPM
        let firstBeat = plan.music?.firstBeat ?? 0
        let durations = plan.shots.map { $0.duration }
        let timing = BeatTiming.measure(durations: durations, bpm: bpm, firstBeat: firstBeat)
        let transitions = TransitionPolicy.resolve(template: template, count: plan.shots.count, timing: timing)
        let ramped = SpeedRampPlanner.rampedIndices(count: plan.shots.count, template: template) { index in
            guard plan.shots.indices.contains(index) else { return false }
            return MotionPlanner.isMotionClip(records[plan.shots[index].assetID])
        }
        for index in plan.shots.indices {
            plan.shots[index].beatStart = timing.flatMap { $0.starts.indices.contains(index) ? $0.starts[index] : nil }
            plan.shots[index].beatLength = timing.flatMap { $0.beats.indices.contains(index) ? $0.beats[index] : nil }
            if transitions.indices.contains(index) {
                plan.shots[index].transitionOut = transitions[index]
            }
            plan.shots[index].speedRamp = ramped.contains(index) ? .actionBurst : nil
            if let record = records[plan.shots[index].assetID] {
                plan.shots[index].motion = MotionPlanner.motion(forShot: index, record: record)
            }
            if let timing {
                var reason = "\(baseReason(plan.shots[index].reason)) · \(timing.cutLabel(forShot: index))"
                if ramped.contains(index) {
                    reason += " · \(SpeedRamp.actionBurst.label)"
                }
                plan.shots[index].reason = reason
            }
        }
    }

    /// Arrangement B for the Editor A/B toggle: the same photos and shot lengths in the
    /// opposite order, re-timed and re-labelled on the beat grid.
    static func alternateArrangement(of plan: ReelPlan, records: [String: AssetRecord] = [:]) -> ReelPlan {
        var copy = plan
        copy.shots.reverse()
        applyBeatTiming(to: &copy, records: records)
        return copy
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
