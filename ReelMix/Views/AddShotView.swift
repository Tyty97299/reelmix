import SwiftUI
import Photos

/// Picks one more photo that still follows the reel's hard rules.
struct AddShotView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Binding var plan: ReelPlan
    let extras: EditorExtras
    let onChanged: () -> Void

    @State private var alternatives: [SelectedPhoto] = []
    @State private var altAssets: [String: PHAsset] = [:]
    @State private var isLoading = true
    @State private var message: String?

    private let columns = [
        GridItem(.flexible(), spacing: Theme.Space.small),
        GridItem(.flexible(), spacing: Theme.Space.small)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.softBackground.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.medium) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(capacityLine)
                                .font(Theme.TypeScale.secondary)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if let message {
                                Text(message)
                                    .font(Theme.TypeScale.captionMedium)
                                    .foregroundStyle(Theme.warning)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        if isLoading {
                            LazyVGrid(columns: columns, spacing: Theme.Space.small) {
                                ForEach(0..<6, id: \.self) { _ in
                                    SkeletonBlock(cornerRadius: Theme.Radius.nested).frame(height: 252)
                                }
                            }
                            .accessibilityLabel("Loading photos")
                        } else if alternatives.isEmpty {
                            EmptyStateView(symbol: "photo.on.rectangle",
                                           sentence: "No more photos match the rules of this reel.",
                                           buttonTitle: "Done") {
                                dismiss()
                            }
                            .solidCard()
                        } else {
                            LazyVGrid(columns: columns, spacing: Theme.Space.small) {
                                ForEach(alternatives) { alt in
                                    AlternativeCard(alt: alt,
                                                    asset: altAssets[alt.record.id],
                                                    actionTitle: "Add") {
                                        add(alt)
                                    }
                                }
                            }
                        }
                    }
                    .padding(Theme.Space.screen)
                    .frame(maxWidth: Theme.Layout.maxContentWidth)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 20)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Add a photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(Theme.TypeScale.headline)
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .task { await load() }
    }

    private var remaining: Double {
        max(0, 15.0 - plan.template.endCardDuration - plan.slotDuration)
    }

    private var shotDuration: Double {
        min(plan.meanShotSeconds ?? plan.template.shotSeconds, max(0.3, remaining))
    }

    private var capacityLine: String {
        if plan.shots.count >= 15 { return "This reel already has 15 photos." }
        if remaining < 0.35 { return "This reel is already 15 seconds long. Remove a shot before adding another." }
        return "Adds one shot of about \(String(format: "%.1f", shotDuration)) s. A reel holds up to 15 photos and stays at 15 seconds or less."
    }

    @MainActor
    private func load() async {
        isLoading = true
        let excluded = Set(plan.shots.map { $0.assetID })
        let found = await model.alternatives(for: plan, extras: extras, excludingIDs: excluded)
        alternatives = found
        altAssets = PhotoLibraryService.fetchAssetMap(ids: found.map { $0.record.id })
        isLoading = false
    }

    private func add(_ alt: SelectedPhoto) {
        guard plan.shots.count < 15 else {
            message = "A reel can hold up to 15 photos."
            return
        }
        let remainingNow = max(0, 15.0 - plan.template.endCardDuration - plan.slotDuration)
        let duration = min(plan.meanShotSeconds ?? plan.template.shotSeconds, remainingNow)
        guard duration >= 0.35 else {
            message = "The reel is already 15 seconds long. Remove a shot before adding another."
            return
        }
        let template = plan.template
        let index = plan.shots.count
        let shot = ReelShot(assetID: alt.record.id,
                            duration: duration,
                            motion: template.motion(at: index),
                            transitionOut: template.transition(after: index),
                            preferredFrame: template.preferredFrame(at: index),
                            frame: .auto,
                            cropX: 0,
                            cropY: 0,
                            zoom: 1,
                            lowerCaption: template.isYearRecap ? nil : template.lowerCaption,
                            reason: alt.reason,
                            selectedLabels: Array(alt.record.labels.prefix(4)),
                            isUserPicked: true)
        plan.shots.append(shot)
        if let timing = BeatGrid.quantize(durations: plan.shots.map { $0.duration }, bpm: plan.music?.bpm ?? template.beatBPM, firstBeat: plan.music?.firstBeat ?? 0),
           timing.durationsSeconds.count == plan.shots.count {
            let newDurations = timing.durationsSeconds
            for i in plan.shots.indices { plan.shots[i].duration = newDurations[i] }
        }
        PlanBuilder.applyBeatTiming(to: &plan, records: model.records)
        PlanBuilder.refreshYearRecap(&plan, recordsByID: model.records)
        onChanged()
        dismiss()
    }
}
