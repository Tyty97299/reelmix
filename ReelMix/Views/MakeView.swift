import SwiftUI
import UIKit

struct MakeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var promptFocused: Bool

    @State private var prompt: String
    @State private var outcome: IntelligenceOutcome?
    @State private var isInterpreting = false
    @State private var templateOverride: String?
    @State private var countOverride: Int?
    @State private var datesCustomized = false
    @State private var useDateLimit = false
    @State private var uiStartDate: Date = Calendar.current.date(byAdding: .month, value: -11, to: Date()) ?? Date()
    @State private var uiEndDate: Date = Date()
    @State private var reference: ReferenceAnalysis?
    @State private var referenceSummary: String?
    @State private var referenceMatch: TemplateMatch?
    @State private var referenceError: String?
    @State private var isAnalyzingReference = false

    init(initialPrompt: String) {
        _prompt = State(initialValue: initialPrompt)
    }

    var body: some View {
        ZStack {
            Theme.softBackground.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.medium) {
                    header
                    promptCard
                    chipsRow
                    understoodSection
                    if let query = currentTripQuery {
                        tripSection(query: query)
                    }
                    if let outcome, outcomeMatchesPrompt {
                        MakeAdjustSection(outcome: outcome,
                                          prompt: prompt,
                                          referenceMatch: referenceMatch,
                                          templateOverride: $templateOverride,
                                          countOverride: $countOverride,
                                          datesCustomized: $datesCustomized,
                                          useDateLimit: $useDateLimit,
                                          uiStartDate: $uiStartDate,
                                          uiEndDate: $uiEndDate)
                    }
                    ReferenceSection(reference: $reference,
                                     referenceSummary: $referenceSummary,
                                     referenceMatch: $referenceMatch,
                                     referenceError: $referenceError,
                                     isAnalyzing: $isAnalyzingReference)
                    footerNote
                }
                .padding(.horizontal, Theme.Space.screen)
                .padding(.top, Theme.Space.medium)
                .padding(.bottom, 28)
                .frame(maxWidth: Theme.Layout.maxContentWidth)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.immediately)
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }

            if let progress = model.buildProgress {
                BuildProgressView(progress: progress, onCancel: { model.cancelBuild() })
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .animation(Theme.Motion.spring, value: model.buildProgress != nil)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    promptFocused = false
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
        .task(id: prompt) { await interpretPrompt() }
        .alert("Couldn't make that reel", isPresented: model.alertBinding) {
            Button("OK", role: .cancel) { model.alertMessage = nil }
        } message: {
            Text(model.alertMessage ?? "")
        }
    }

    // MARK: - Header and prompt

    private var header: some View {
        HStack(alignment: .top, spacing: Theme.Space.small) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Make a reel")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("Say it in plain words. ReelMix picks, cuts and renders.")
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            IconButton(systemName: "xmark", label: "Close") { dismiss() }
        }
    }

    private var promptBinding: Binding<String> {
        Binding(get: { prompt }, set: { newValue in
            guard newValue != prompt else { return }
            prompt = newValue
            resetOverrides()
        })
    }

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            HStack {
                Text("What do you want to make?")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                if !prompt.isEmpty {
                    Button {
                        setPrompt("")
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: Theme.Space.tap, height: Theme.Space.tap)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear request")
                }
            }
            TextField("2026 recap, only landscapes, from my Martinique trip...", text: promptBinding, axis: .vertical)
                .font(Theme.TypeScale.body)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2...5)
                .focused($promptFocused)
                .submitLabel(.done)
                .onSubmit { promptFocused = false }
                .accessibilityLabel("Describe your reel")
                .padding(Theme.Space.small)
                .chipSurface(cornerRadius: Theme.Radius.control)
            Text("Write it like you would say it. Hard rules like “no people” are never broken.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card, tint: Theme.accent)
    }

    private var chipsRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Quick ideas · tap to build right away")
                .font(Theme.TypeScale.label)
                .foregroundStyle(Theme.textSecondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Space.tight) {
                    ForEach(PromptInterpreter.chips, id: \.self) { chip in
                        GlassChip(title: chip, systemImage: chipSymbol(chip), isSelected: prompt == chip) {
                            startChip(chip)
                        }
                    }
                }
            }
        }
    }

    private func chipSymbol(_ chip: String) -> String {
        switch chip {
        case "2026 recap": return "calendar"
        case "only landscapes": return "mountain.2.fill"
        case "only people": return "person.2.fill"
        case "best of my trip": return "airplane"
        case "no people": return "person.fill.xmark"
        case "only food": return "fork.knife"
        case "only pets": return "pawprint.fill"
        case "12 photos": return "square.stack.3d.up.fill"
        default: return "sparkles"
        }
    }

    // MARK: - Understanding

    @ViewBuilder
    private var understoodSection: some View {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.tight) {
                HStack(spacing: Theme.Space.tight) {
                    Image(systemName: "lightbulb.fill")
                        .foregroundStyle(Theme.accent)
                    Text("Try something like")
                        .font(Theme.TypeScale.headline)
                        .foregroundStyle(Theme.textPrimary)
                }
                Text("“2026 recap” · “only landscapes” · “from my Martinique trip” · “8 photos of my dog”")
                    .font(Theme.TypeScale.body)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Theme.Space.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .solidCard()
        } else if let outcome, outcomeMatchesPrompt {
            understoodCard(outcome)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                SkeletonBlock(height: 12, cornerRadius: 6).frame(width: 110)
                SkeletonBlock(height: 20, cornerRadius: 8)
                SkeletonBlock(height: 20, cornerRadius: 8).frame(width: 230)
            }
            .padding(Theme.Space.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .solidCard()
            .accessibilityLabel("Reading your request")
        }
    }

    private func understoodCard(_ outcome: IntelligenceOutcome) -> some View {
        let request = buildRequest(from: outcome)
        let intent = request.intent
        return VStack(alignment: .leading, spacing: Theme.Space.tight) {
            HStack(alignment: .center, spacing: Theme.Space.tight) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.accent)
                    Text("Understood")
                        .font(Theme.TypeScale.label)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 8)
                BadgePill(text: intent.engine.label,
                          systemImage: intent.engine == .appleIntelligence ? "sparkles" : "cpu",
                          tint: Theme.accent)
            }
            Text(intent.understoodLine())
                .font(Theme.TypeScale.bodyMedium)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let note = outcome.note, !note.isEmpty {
                Text(note)
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if referenceMatch != nil {
                Text(referenceMatchApplied ? "Pacing of \(request.intent.resolvedCount) shots comes from your reference video." : "Reference pacing and similarity are used for picking and timing.")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card, shadow: false)
    }

    // MARK: - Trips

    private var currentTripQuery: String? {
        guard outcomeMatchesPrompt, let query = outcome?.intent.tripQuery, !query.isEmpty else { return nil }
        return query
    }

    private func tripSection(query: String) -> some View {
        let match = Gazetteer.matchTrips(query: query, trips: model.trips)
        return VStack(alignment: .leading, spacing: Theme.Space.tight) {
            HStack(spacing: Theme.Space.tight) {
                Image(systemName: match.isMatch ? "airplane.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(match.isMatch ? Theme.accent : Theme.warning)
                Text(match.isMatch ? "Trip matched" : "No trip found for “\(query)”")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if match.isMatch {
                Text(match.matchedTrips.prefix(2).map { "\($0.displayName) · \($0.dateRangeText) · \($0.assetIDs.count) photos" }.joined(separator: "\n"))
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if match.closestTrips.isEmpty {
                Text("No trips are in your library yet. ReelMix finds trips after a scan from photos whose locations are away from home.")
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Closest trips in your library")
                    .font(Theme.TypeScale.secondaryMedium)
                    .foregroundStyle(Theme.textPrimary)
                ForEach(match.closestTrips.prefix(3)) { trip in
                    HStack(spacing: Theme.Space.tight) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(trip.displayName)
                                .font(Theme.TypeScale.secondaryMedium)
                                .foregroundStyle(Theme.textPrimary)
                            Text("\(trip.dateRangeText) · \(trip.assetIDs.count) photos")
                                .font(Theme.TypeScale.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer(minLength: 8)
                        GlassChip(title: "Use", systemImage: "arrow.up.left") {
                            setPrompt("from my \(trip.placeName) trip")
                        }
                    }
                }
                Text("Edit the request, or tap Use on a closest trip.")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    // MARK: - Bottom bar

    private var bottomBar: some View {
        VStack(spacing: 6) {
            PrimaryButton(title: model.buildProgress != nil ? "Building..." : "Build my reel", systemImage: "sparkles", isEnabled: buildEnabled) {
                promptFocused = false
                guard let outcome else { return }
                model.startNewBuild(request: buildRequest(from: outcome))
            }
            Text(bottomCaption)
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Theme.Space.screen)
        .padding(.top, Theme.Space.small)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    private var footerNote: some View {
        HStack(alignment: .top, spacing: Theme.Space.tight) {
            Image(systemName: "lock.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.accent)
            Text("Nothing leaves this iPhone. Photos are picked and the video is rendered entirely on device.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
    }

    // MARK: - State helpers

    private var promptTrimmed: String {
        prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var outcomeMatchesPrompt: Bool {
        guard let outcome else { return false }
        return outcome.intent.rawText.trimmingCharacters(in: .whitespacesAndNewlines) == promptTrimmed
    }

    private var buildEnabled: Bool {
        guard model.buildProgress == nil, !isInterpreting, !isAnalyzingReference else { return false }
        guard !promptTrimmed.isEmpty, outcomeMatchesPrompt, let outcome else { return false }
        return tripIsOK(for: outcome)
    }

    private var bottomCaption: String {
        if model.buildProgress != nil { return "Building on this iPhone. Keep ReelMix open." }
        if promptTrimmed.isEmpty { return "Type what you want, or tap a quick idea to build right away." }
        if !outcomeMatchesPrompt || isInterpreting { return "Reading your request..." }
        if isAnalyzingReference { return "Reading the reference video..." }
        if let outcome, !tripIsOK(for: outcome) {
            return "No trip matches “\(outcome.intent.tripQuery ?? "")”. Edit the request or pick a closest trip."
        }
        return "1080×1920 · 30 fps · silent · rendered on this iPhone"
    }

    private func tripIsOK(for outcome: IntelligenceOutcome) -> Bool {
        guard let query = outcome.intent.tripQuery, !query.isEmpty else { return true }
        return Gazetteer.matchTrips(query: query, trips: model.trips).isMatch
    }

    private var referenceMatchApplied: Bool {
        guard let outcome else { return false }
        return MakeLogic.effectiveTemplate(prompt: prompt, intent: outcome.intent, templateOverride: templateOverride, referenceMatch: referenceMatch).id == referenceMatch?.templateID
    }

    private func resetOverrides() {
        templateOverride = nil
        countOverride = nil
        datesCustomized = false
    }

    private func setPrompt(_ newValue: String) {
        guard newValue != prompt else { return }
        prompt = newValue
        resetOverrides()
    }

    private func applyDateDefaults(from intent: BuildIntent) {
        if let start = intent.dateStart, let end = intent.dateEnd {
            useDateLimit = true
            uiStartDate = start
            let lastDay = Calendar.current.date(byAdding: .day, value: -1, to: end) ?? end
            uiEndDate = max(start, lastDay)
        } else {
            useDateLimit = false
            uiStartDate = Calendar.current.date(byAdding: .month, value: -11, to: Date()) ?? Date()
            uiEndDate = Date()
        }
    }

    // MARK: - Interpretation and build requests

    @MainActor
    private func interpretPrompt() async {
        let text = promptTrimmed
        guard !text.isEmpty else {
            outcome = nil
            isInterpreting = false
            return
        }
        isInterpreting = true
        do {
            try await Task.sleep(nanoseconds: 240_000_000)
        } catch {
            return
        }
        if Task.isCancelled { return }
        let result = await LocalIntelligence.interpret(text)
        if Task.isCancelled { return }
        outcome = result
        isInterpreting = false
        if !datesCustomized { applyDateDefaults(from: result.intent) }
    }

    private func startChip(_ chip: String) {
        guard model.buildProgress == nil else { return }
        promptFocused = false
        if prompt != chip { prompt = chip }
        resetOverrides()
        Task { @MainActor in
            let result = await LocalIntelligence.interpret(chip)
            guard prompt == chip else { return }
            outcome = result
            isInterpreting = false
            applyDateDefaults(from: result.intent)
            guard !chip.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, tripIsOK(for: result) else { return }
            model.startNewBuild(request: buildRequest(from: result))
        }
    }

    private func buildRequest(from outcome: IntelligenceOutcome) -> ReelBuildRequest {
        let template = MakeLogic.effectiveTemplate(prompt: prompt, intent: outcome.intent, templateOverride: templateOverride, referenceMatch: referenceMatch)
        var intent = outcome.intent
        intent.templateID = template.id
        intent.count = MakeLogic.effectiveCount(intent: outcome.intent, template: template, referenceMatch: referenceMatch, countOverride: countOverride)
        if datesCustomized {
            if useDateLimit {
                let calendar = Calendar.current
                let start = calendar.startOfDay(for: uiStartDate)
                let endDay = calendar.startOfDay(for: max(uiStartDate, uiEndDate))
                intent.dateStart = start
                intent.dateEnd = calendar.date(byAdding: .day, value: 1, to: endDay) ?? endDay
            } else {
                intent.dateStart = nil
                intent.dateEnd = nil
            }
        }
        if template.isYearRecap {
            let year = intent.year ?? Calendar.current.component(.year, from: Date())
            intent.year = year
            if intent.dateStart == nil || intent.dateEnd == nil {
                if !datesCustomized || useDateLimit {
                    intent.dateStart = Calendar.current.date(from: DateComponents(year: year, month: 1, day: 1))
                    intent.dateEnd = Calendar.current.date(from: DateComponents(year: year + 1, month: 1, day: 1))
                }
            }
        }
        intent.filters = PhotoSelector.normalizedFilters(intent.filters)
        let summary = referenceSummary ?? reference?.summaryLine
        let meanSeconds = reference != nil ? referenceMatch?.meanShotSeconds : nil
        return ReelBuildRequest(prompt: promptTrimmed, intent: intent, reference: reference, referenceSummary: summary, meanShotSeconds: meanSeconds)
    }
}
