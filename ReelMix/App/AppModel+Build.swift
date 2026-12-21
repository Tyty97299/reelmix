import Foundation
import SwiftUI

private enum BuildPipelineError: Error {
    case message(String)
}

extension AppModel {
    var alertBinding: Binding<Bool> {
        Binding(get: { self.alertMessage != nil }, set: { if !$0 { self.alertMessage = nil } })
    }

    // MARK: - Entry points

    func startNewBuild(request: ReelBuildRequest) {
        guard buildProgress == nil else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let outcome = await self.performBuild(request: request, rebuilding: nil)
            switch outcome {
            case .success(let plan, let url, _):
                let session = EditorSession(plan: plan, videoURL: url, extras: EditorExtras(request: request))
                if self.showMake {
                    self.pendingEditorSession = session
                    self.showMake = false
                } else {
                    self.editorSession = session
                }
            case .failure(let message):
                self.alertMessage = message
            case .cancelled:
                break
            }
        }
    }

    func cancelBuild() {
        buildTask?.cancel()
    }

    func performBuild(request: ReelBuildRequest, rebuilding: ReelPlan?) async -> BuildOutcome {
        guard buildProgress == nil else { return .failure("A reel is still building. Wait for it to finish first.") }
        buildProgress = BuildProgressState(phase: .scanReady,
                                           phaseFraction: 0,
                                           operationTitle: rebuilding == nil ? "Making your reel" : "Updating your reel",
                                           detail: "Checking your library")
        let task = Task { @MainActor [weak self] in
            guard let self else { return BuildOutcome.cancelled }
            return await self.runBuildPipeline(request: request, rebuilding: rebuilding)
        }
        buildTask = task
        let outcome = await task.value
        buildTask = nil
        buildProgress = nil
        return outcome
    }

    /// Renders an already edited plan again (framing, swaps, templates) without picking new photos.
    func renderExistingPlan(_ plan: ReelPlan) async -> BuildOutcome {
        guard buildProgress == nil else { return .failure("A reel is still building. Wait for it to finish first.") }
        let total = ReelRenderer.makeSchedule(for: plan).totalFrames
        buildProgress = BuildProgressState(phase: .rendering,
                                           phaseFraction: 0,
                                           renderedFrames: 0,
                                           totalFrames: total,
                                           etaSeconds: speedHistory.secondsRemaining(forRemainingFrames: total),
                                           operationTitle: "Updating your reel",
                                           detail: "Preparing frames")
        let task = Task { @MainActor [weak self] in
            guard let self else { return BuildOutcome.cancelled }
            return await self.runExistingPlanRender(plan)
        }
        buildTask = task
        let outcome = await task.value
        buildTask = nil
        buildProgress = nil
        return outcome
    }

    // MARK: - Selection helpers for the Editor

    func selectionRequest(for plan: ReelPlan, extras: EditorExtras, count: Int? = nil) -> SelectionRequest {
        let template = plan.template
        var tripIDs: Set<String>? = nil
        var tripName: String? = nil
        if let query = plan.tripQuery, !query.isEmpty {
            let match = Gazetteer.matchTrips(query: query, trips: trips)
            if !match.matchedTrips.isEmpty {
                tripIDs = Set(match.matchedTrips.flatMap { $0.assetIDs })
                tripName = match.matchedTrips.first?.displayName
            }
        } else if let tripID = plan.tripID, let trip = trips.first(where: { $0.id == tripID }) {
            tripIDs = Set(trip.assetIDs)
            tripName = trip.displayName
        }
        return SelectionRequest(template: template,
                                filters: plan.filters,
                                dateStart: plan.dateStart,
                                dateEnd: plan.dateEnd,
                                count: count ?? max(1, plan.shots.count),
                                tripAssetIDs: tripIDs,
                                tripName: tripName,
                                year: template.isYearRecap ? (plan.year ?? Calendar.current.component(.year, from: Date())) : plan.year,
                                reference: extras.request.reference,
                                preferredGroups: plan.filters.preferredGroups,
                                calendar: .current,
                                tagWish: TagWishParser.parse(plan.prompt, filters: plan.filters))
    }

    func alternatives(for plan: ReelPlan, extras: EditorExtras, excludingIDs: Set<String>) async -> [SelectedPhoto] {
        let all = await store.allRecords()
        let request = selectionRequest(for: plan, extras: extras)
        let eligible = PhotoSelector.filterEligible(all, request: request)
        let vectors = await store.featureVectors(for: eligible)
        return PhotoSelector.alternatives(records: all, request: request, excludingIDs: excludingIDs, featureVectors: vectors, limit: 30)
    }

    // MARK: - Create pipeline

    private func runBuildPipeline(request: ReelBuildRequest, rebuilding: ReelPlan?) async -> BuildOutcome {
        do {
            let status = PhotoLibraryService.readStatus
            authStatus = status
            guard status == .authorized || status == .limited else {
                let message = (status == .denied || status == .restricted)
                    ? "ReelMix needs access to your photos. Allow it in Settings, then try again."
                    : "Allow photo access from the Library tab first, then try again."
                throw BuildPipelineError.message(message)
            }
            try Task.checkCancellation()

            // 1. Scan check (real progress, resumable, only processes new or changed assets).
            setProgress(.scanReady, 0.02, detail: "Checking your library")
            let scanOutcome = await ScanEngine.shared.scan(store: store) { [weak self] update in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.apply(scanUpdate: update)
                    if var progress = self.buildProgress, progress.phase == .scanReady {
                        progress.phaseFraction = update.total > 0 ? Double(update.indexed) / Double(update.total) : 1
                        progress.scanScanned = update.indexed
                        progress.scanTotal = update.total
                        progress.detail = "\(update.indexed) of \(update.total) photos scanned"
                        self.buildProgress = progress
                    }
                }
            }
            try Task.checkCancellation()
            isScanning = false
            scanUpdate = ScanUpdate(total: scanOutcome.total,
                                    indexed: scanOutcome.indexed,
                                    scannedThisRun: scanOutcome.scanned,
                                    pendingAtStart: scanOutcome.scanned,
                                    isDone: !scanOutcome.cancelled && scanOutcome.indexed >= scanOutcome.total,
                                    wasCancelled: scanOutcome.cancelled)
            await refreshFromStore()
            setProgress(.scanReady, 1.0, detail: "\(scanOutcome.indexed) of \(scanOutcome.total) photos ready")
            try Task.checkCancellation()

            // 2. Understanding is already interpreted; show the honest engine that was used.
            setProgress(.understanding, 0.35, detail: "Reading your request")
            let engineWord = request.intent.engine == .appleIntelligence ? "Apple Intelligence" : "On-device rules"
            setProgress(.understanding, 1.0, detail: "\(engineWord) understood your request")
            try Task.checkCancellation()

            // 3. Pick photos under hard rules.
            setProgress(.picking, 0.1, detail: "Matching your rules")
            let allRecords = await store.allRecords()
            var recordMap: [String: AssetRecord] = [:]
            for record in allRecords { recordMap[record.id] = record }
            if !allRecords.isEmpty {
                records = recordMap
                trips = TripDetector.detectTrips(records: allRecords)
            }
            let template = TemplateLibrary.template(id: request.intent.templateID) ?? TemplateLibrary.fallback
            var intent = request.intent
            intent.filters = PhotoSelector.normalizedFilters(intent.filters)
            var count = intent.count ?? template.shotCount
            count = PromptInterpreter.clampCount(count)
            var meanShotSeconds = request.meanShotSeconds
            if let mean = meanShotSeconds {
                let maxMean = max(0.3, (15.0 - template.endCardDuration) / Double(max(1, count)))
                meanShotSeconds = min(mean, maxMean)
            } else {
                count = min(count, max(3, template.maxCount))
            }
            intent.count = count

            var tripAssetIDs: Set<String>? = nil
            var tripName: String? = nil
            var tripID: String? = nil
            if let query = intent.tripQuery, !query.isEmpty {
                let match = Gazetteer.matchTrips(query: query, trips: trips)
                guard !match.matchedTrips.isEmpty else {
                    var message = "I could not find a trip matching “\(query)”."
                    if match.closestTrips.isEmpty {
                        message += " No trips have been found in your library yet. Trips appear after photos taken away from home are scanned."
                    } else {
                        let names = match.closestTrips.prefix(3).map { "\($0.displayName) (\($0.dateRangeText))" }.joined(separator: ", ")
                        message += " Closest trips in your library: \(names)."
                    }
                    throw BuildPipelineError.message(message)
                }
                tripAssetIDs = Set(match.matchedTrips.flatMap { $0.assetIDs })
                tripID = match.matchedTrips.first?.id
                tripName = match.matchedTrips.count == 1 ? match.matchedTrips[0].displayName : "\(match.matchedTrips[0].placeName) trips"
            }

            let calendar = Calendar.current
            let wish = TagWishParser.parse(intent.rawText, filters: intent.filters)
            let requestForSelection = SelectionRequest(template: template,
                                                       filters: intent.filters,
                                                       dateStart: intent.dateStart,
                                                       dateEnd: intent.dateEnd,
                                                       count: count,
                                                       tripAssetIDs: tripAssetIDs,
                                                       tripName: tripName,
                                                       year: template.isYearRecap ? (intent.year ?? calendar.component(.year, from: Date())) : intent.year,
                                                       reference: request.reference,
                                                       preferredGroups: intent.filters.preferredGroups,
                                                       calendar: calendar,
                                                       tagWish: wish)
            let eligible = PhotoSelector.filterEligible(allRecords, request: requestForSelection)
            guard !eligible.isEmpty else {
                throw BuildPipelineError.message(noPhotosMessage(intent: intent, template: template, tripName: tripName, libraryCount: allRecords.count, dateFiltered: intent.dateStart != nil || intent.dateEnd != nil))
            }
            setProgress(.picking, 0.45, detail: "\(eligible.count) photos match your rules")
            let featureVectors = await store.featureVectors(for: eligible)
            try Task.checkCancellation()
            let picked = PhotoSelector.select(records: allRecords, request: requestForSelection, featureVectors: featureVectors)
            guard !picked.isEmpty else {
                throw BuildPipelineError.message(noPhotosMessage(intent: intent, template: template, tripName: tripName, libraryCount: allRecords.count, dateFiltered: intent.dateStart != nil || intent.dateEnd != nil))
            }
            // Real arrangement: strong opener, variety between neighbours, no near-identical neighbours, warm close.
            setProgress(.picking, 0.65, detail: "Arranging: strong opener, variety, warm close")
            try Task.checkCancellation()
            let arranged = Arranger.arrange(photos: picked,
                                            records: recordMap,
                                            vectors: featureVectors,
                                            template: template,
                                            meanSeconds: meanShotSeconds,
                                            calendar: calendar)
            // Real beat grid: the reference video tempo when there is one, otherwise the template grid.
            // v1.4.0: every shot becomes a whole or half beat and the reel lands on a bar line.
            let referenceBPM = request.reference?.bpm
            let bpm = referenceBPM ?? BeatGrid.templateBPM(for: template)
            let timing = BeatGrid.quantize(durations: arranged.durations, bpm: bpm)
            let snapped = timing?.durationsSeconds ?? BeatGrid.snap(durations: arranged.durations, bpm: bpm)
            let music = MusicSettings(linkOrTrack: "", trackName: "", spotifyKind: nil, spotifyID: nil, bpm: bpm, source: referenceBPM != nil ? "reference video tempo" : "template beat grid", firstBeat: 0)
            setProgress(.picking, 0.85, detail: "Timing cuts to the \(Int(bpm.rounded())) BPM beat grid, landing on the bar")
            try Task.checkCancellation()
            let pickedAll = arranged.photos
            setProgress(.picking, 1.0, detail: "\(pickedAll.count) photos picked, arranged and timed")
            intent.count = pickedAll.count
            let referenceSummary = request.referenceSummary ?? request.reference?.summaryLine
            guard let plan = PlanBuilder.makePlan(intent: intent,
                                                  template: template,
                                                  photos: pickedAll,
                                                  tripID: tripID,
                                                  referenceSummary: referenceSummary,
                                                  meanShotSeconds: meanShotSeconds,
                                                  calendar: calendar,
                                                  durations: snapped,
                                                  music: music) else {
                throw BuildPipelineError.message("ReelMix could not put a plan together from those photos. Try a different request.")
            }
            try Task.checkCancellation()

            // 4. Render with real frame progress and honest ETA from earlier builds on this iPhone.
            let schedule = ReelRenderer.makeSchedule(for: plan)
            let initialETA = speedHistory.secondsRemaining(forRemainingFrames: schedule.totalFrames)
            setProgress(.rendering, 0, detail: "Rendering frame 0 of \(schedule.totalFrames)", renderedFrames: 0, totalFrames: schedule.totalFrames, etaSeconds: initialETA)
            let outputURL = makeExportURL()
            let start = Date()
            let rendered = try await ReelRenderer.render(plan: plan, records: recordMap, outputURL: outputURL) { [weak self] frames, total in
                Task { @MainActor [weak self] in
                    self?.updateRenderProgress(frames: frames, total: total, operationTitle: rebuilding == nil ? "Making your reel" : "Updating your reel")
                }
            }
            recordSpeed(elapsed: Date().timeIntervalSince(start), frames: rendered.totalFrames)
            return .success(plan: plan, url: rendered.url, missingImages: rendered.missingImages)
        } catch is CancellationError {
            return .cancelled
        } catch let error as BuildPipelineError {
            switch error {
            case .message(let text): return .failure(text)
            }
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    // MARK: - Re-render after editing

    private func runExistingPlanRender(_ plan: ReelPlan) async -> BuildOutcome {
        do {
            guard !plan.shots.isEmpty else { return .failure("Add at least one photo before updating the preview.") }
            var recordMap = records
            if recordMap.isEmpty {
                let all = await store.allRecords()
                for record in all { recordMap[record.id] = record }
                records = recordMap
            }
            let schedule = ReelRenderer.makeSchedule(for: plan)
            setProgress(.rendering, 0, detail: "Rendering frame 0 of \(schedule.totalFrames)", renderedFrames: 0, totalFrames: schedule.totalFrames, etaSeconds: speedHistory.secondsRemaining(forRemainingFrames: schedule.totalFrames))
            try Task.checkCancellation()
            let outputURL = makeExportURL()
            let start = Date()
            let rendered = try await ReelRenderer.render(plan: plan, records: recordMap, outputURL: outputURL) { [weak self] frames, total in
                Task { @MainActor [weak self] in
                    self?.updateRenderProgress(frames: frames, total: total, operationTitle: "Updating your reel")
                }
            }
            recordSpeed(elapsed: Date().timeIntervalSince(start), frames: rendered.totalFrames)
            return .success(plan: plan, url: rendered.url, missingImages: rendered.missingImages)
        } catch is CancellationError {
            return .cancelled
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    // MARK: - Shared helpers

    private func setProgress(_ phase: BuildPhase, _ phaseFraction: Double, detail: String, renderedFrames: Int? = nil, totalFrames: Int? = nil, etaSeconds: Double? = nil) {
        var progress = buildProgress ?? BuildProgressState()
        progress.phase = phase
        progress.phaseFraction = phaseFraction
        progress.detail = detail
        if let renderedFrames { progress.renderedFrames = renderedFrames }
        if let totalFrames { progress.totalFrames = totalFrames }
        progress.etaSeconds = etaSeconds
        buildProgress = progress
    }

    private func updateRenderProgress(frames: Int, total: Int, operationTitle: String) {
        guard var progress = buildProgress, progress.phase == .rendering else { return }
        let remaining = max(0, total - frames)
        progress.phaseFraction = total > 0 ? Double(frames) / Double(total) : 0
        progress.renderedFrames = frames
        progress.totalFrames = total
        progress.etaSeconds = BuildETA.secondsRemaining(remainingFrames: remaining, secondsPerFrame: speedHistory.medianSecondsPerFrame)
        progress.detail = "Frame \(frames) of \(total)"
        progress.operationTitle = operationTitle
        buildProgress = progress
    }

    private func recordSpeed(elapsed: TimeInterval, frames: Int) {
        guard frames > 0, elapsed.isFinite, elapsed > 0.05 else { return }
        speedHistory.record(secondsPerFrame: elapsed / Double(frames), frames: frames, width: ReelTemplate.outputWidth, height: ReelTemplate.outputHeight)
    }

    private func noPhotosMessage(intent: BuildIntent, template: ReelTemplate, tripName: String?, libraryCount: Int, dateFiltered: Bool) -> String {
        if libraryCount == 0 {
            return "Your photo library has no photos to pick from yet. Add some photos to Photos, then scan again."
        }
        if let tripName {
            return "No photos from your \(tripName) trip match this request. Try a different request for that trip."
        }
        let rules = intent.filters.summaryWords
        if !rules.isEmpty {
            return "No photos match all of these rules: \(rules.joined(separator: ", ")). Try removing one rule."
        }
        if dateFiltered || intent.year != nil {
            return "No photos match that request in those dates. Widen the date range or choose another template."
        }
        return "No photos match that request. Try a different request or add more photos."
    }

    private func makeExportURL() -> URL {
        let manager = FileManager.default
        let base = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? manager.temporaryDirectory
        let directory = base.appendingPathComponent("ReelMix", isDirectory: true).appendingPathComponent("Exports", isDirectory: true)
        try? manager.createDirectory(at: directory, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = "ReelMix-\(formatter.string(from: Date()))-\(UUID().uuidString.prefix(6)).mp4"
        return directory.appendingPathComponent(name)
    }
}
