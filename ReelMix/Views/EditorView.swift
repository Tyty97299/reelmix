import SwiftUI
import Photos
import UIKit

enum EditorRoute: Identifiable {
    case slot(shotID: UUID)
    case add

    var id: String {
        switch self {
        case .slot(let id): return "slot-\(id.uuidString)"
        case .add: return "add"
        }
    }
}

struct EditorView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let session: EditorSession

    @State private var plan: ReelPlan
    @State private var videoURL: URL
    @State private var baseRequest: ReelBuildRequest
    @State private var isDirty = false
    @State private var instruction = ""
    @State private var activeRoute: EditorRoute?
    @State private var assetMap: [String: PHAsset] = [:]
    @State private var isExporting = false
    @State private var savedMessage: String?
    @State private var shareItem: ShareItem?
    @State private var editorMessage = ""
    @State private var showEditorAlert = false
    @State private var musicInput = ""
    @FocusState private var instructionFocused: Bool

    init(session: EditorSession) {
        self.session = session
        _plan = State(initialValue: session.plan)
        _videoURL = State(initialValue: session.videoURL)
        _baseRequest = State(initialValue: session.extras.request)
    }

    var body: some View {
        ZStack {
            Theme.softBackground.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.medium) {
                    topBar
                    previewCard
                    shotStrip
                    instructionCard
                    templateCard
                    captionCard
                    previewActionCard
                    exportCard
                    musicCard
                }
                .padding(.horizontal, Theme.Space.screen)
                .padding(.top, Theme.Space.small)
                .padding(.bottom, 40)
                .frame(maxWidth: Theme.Layout.maxContentWidth)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)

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
                    instructionFocused = false
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
        .task(id: assetKey) {
            assetMap = PhotoLibraryService.fetchAssetMap(ids: plan.shots.map { $0.assetID })
        }
        .sheet(item: $activeRoute) { route in
            switch route {
            case .slot(let shotID):
                SlotEditorView(plan: $plan, shotID: shotID, extras: EditorExtras(request: baseRequest), onChanged: markDirty)
                    .environmentObject(model)
            case .add:
                AddShotView(plan: $plan, extras: EditorExtras(request: baseRequest), onChanged: markDirty)
                    .environmentObject(model)
            }
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url])
        }
        .alert("ReelMix", isPresented: $showEditorAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(editorMessage)
        }
        .onAppear {
            saveProjectIfNeeded()
        }
        .onDisappear {
            model.cancelBuild()
        }
    }

    private var assetKey: String {
        plan.shots.map { $0.assetID }.joined(separator: "|")
    }

    private var canAddShot: Bool {
        plan.shots.count < 15 && (15.0 - plan.template.endCardDuration - plan.slotDuration) >= 0.4
    }

    private var instructionTrimmed: String {
        instruction.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func markDirty() {
        isDirty = true
        savedMessage = nil
    }

    private func saveProjectIfNeeded() {
        guard !ProjectLibrary.shared.hasSavedProject(id: plan.id) else { return }
        _ = ProjectLibrary.shared.save(plan: plan, videoURL: videoURL)
    }

    // MARK: - Top bar and preview

    private var topBar: some View {
        HStack(alignment: .center, spacing: Theme.Space.small) {
            IconButton(systemName: "xmark", label: "Close editor") { dismiss() }
            VStack(alignment: .leading, spacing: 1) {
                Text("Editor")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("\(plan.template.name) · \(plan.shots.count) shot\(plan.shots.count == 1 ? "" : "s")")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 8)
            BadgePill(text: "9:16 · 30 fps", tint: Theme.accent)
        }
    }

    private var previewCard: some View {
        VStack(spacing: Theme.Space.small) {
            HStack {
                Spacer(minLength: 0)
                LoopingPlayerView(url: videoURL)
                    .frame(width: 226, height: 402)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.nested, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.nested, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.18), radius: 18, x: 0, y: 10)
                    .accessibilityLabel("Video preview")
                Spacer(minLength: 0)
            }
            HStack(alignment: .center, spacing: Theme.Space.tight) {
                Text("\(FormatText.duration(plan.totalDuration)) · silent")
                    .font(Theme.TypeScale.secondaryMedium)
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 8)
                if isDirty {
                    BadgePill(text: "Preview needs update", systemImage: "exclamationmark.circle.fill", tint: Theme.warning)
                } else {
                    BadgePill(text: "Preview up to date", systemImage: "checkmark.circle.fill", tint: Theme.success)
                }
            }
        }
        .padding(Theme.Space.medium)
        .frame(maxWidth: .infinity)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    // MARK: - Shots

    private var shotStrip: some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            HStack(alignment: .firstTextBaseline) {
                Text("Shots")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("Tap a shot to frame, swap or remove it.")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: Theme.Space.small) {
                    ForEach(Array(plan.shots.enumerated()), id: \.element.id) { pair in
                        ShotStripCell(index: pair.offset, shot: pair.element, asset: assetMap[pair.element.assetID]) {
                            activeRoute = .slot(shotID: pair.element.id)
                        }
                    }
                    if canAddShot {
                        HapticButton(action: { activeRoute = .add }) {
                            VStack(spacing: 6) {
                                Image(systemName: "plus")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundStyle(Theme.accent)
                                Text("Add")
                                    .font(Theme.TypeScale.label)
                                    .foregroundStyle(Theme.accent)
                            }
                            .frame(width: 96, height: 128)
                            .background(RoundedRectangle(cornerRadius: Theme.Radius.thumbnail, style: .continuous).fill(Theme.accentSoft))
                            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.thumbnail, style: .continuous).strokeBorder(Theme.accent.opacity(0.35), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])))
                        }
                        .accessibilityLabel("Add a photo")
                    }
                }
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    // MARK: - Rebuild with words

    private var instructionCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            Text("Change it with words")
                .font(Theme.TypeScale.headline)
                .foregroundStyle(Theme.textPrimary)
            Text("Tell ReelMix what to change. It keeps your rules and picks photos again.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("e.g. only landscapes, 8 photos, use Hype Cut...", text: $instruction, axis: .vertical)
                .font(Theme.TypeScale.body)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...3)
                .focused($instructionFocused)
                .submitLabel(.done)
                .onSubmit { instructionFocused = false }
                .accessibilityLabel("Describe your changes")
                .padding(Theme.Space.small)
                .chipSurface(cornerRadius: Theme.Radius.control)
            SecondaryButton(title: model.buildProgress != nil ? "Rebuilding..." : "Rebuild with this",
                            systemImage: "arrow.triangle.2.circlepath",
                            isEnabled: !instructionTrimmed.isEmpty && model.buildProgress == nil) {
                rebuildFromInstruction()
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    // MARK: - Template switch

    private var templateCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            HStack(alignment: .firstTextBaseline) {
                Text("Template")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(plan.template.name)
                    .font(Theme.TypeScale.label)
                    .foregroundStyle(Theme.accent)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Space.tight) {
                    ForEach(TemplateLibrary.all) { item in
                        GlassChip(title: item.name, systemImage: item.symbol, isSelected: item.id == plan.templateID) {
                            switchTemplate(to: item)
                        }
                    }
                }
            }
            Text("Switching changes motion, transitions, grade and text slots. Your framing choices stay.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    // MARK: - Caption style

    private var captionCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            HStack(alignment: .firstTextBaseline) {
                Text("Caption style")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(plan.captionStyle.name)
                    .font(Theme.TypeScale.label)
                    .foregroundStyle(Theme.accent)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Space.tight) {
                    ForEach(CaptionStyle.allCases) { style in
                        GlassChip(title: style.name, systemImage: style.symbol, isSelected: plan.captionStyle == style) {
                            guard plan.captionStyle != style else { return }
                            plan.captionStyle = style
                            markDirty()
                        }
                    }
                }
            }
            Text(plan.captionStyle.blurb)
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Changes the type on the hook, shot captions and end card. Still silent, with no stickers or sound.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    // MARK: - Preview update and export

    private var previewActionCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            Text("Preview")
                .font(Theme.TypeScale.headline)
                .foregroundStyle(Theme.textPrimary)
            Text(isDirty ? "You changed the reel. Update the preview to see your edits and export." : "The preview matches your current shots.")
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryButton(title: model.buildProgress != nil ? "Updating..." : "Update preview",
                          systemImage: "play.rectangle.fill",
                          isEnabled: isDirty && model.buildProgress == nil) {
                updatePreview()
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    private var exportCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            Text("Export")
                .font(Theme.TypeScale.headline)
                .foregroundStyle(Theme.textPrimary)
            Text(isDirty ? "Update the preview first. Export uses the last rendered video." : "Save the silent 1080×1920 video to Photos, then share the same file.")
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(isDirty ? Theme.warning : Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryButton(title: isExporting ? "Saving to Photos..." : "Save to Photos & Share",
                          systemImage: isExporting ? "arrow.down.circle" : "square.and.arrow.up",
                          isEnabled: !isDirty && !isExporting && model.buildProgress == nil) {
                exportVideo()
            }
            if isExporting {
                HStack(spacing: Theme.Space.tight) {
                    ProgressView().tint(Theme.accent)
                    Text("Saving the video to Photos...")
                        .font(Theme.TypeScale.secondary)
                        .foregroundStyle(Theme.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
            if let savedMessage {
                HStack(spacing: Theme.Space.tight) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.success)
                    Text(savedMessage)
                        .font(Theme.TypeScale.secondaryMedium)
                        .foregroundStyle(Theme.textPrimary)
                    Spacer(minLength: 8)
                    GlassChip(title: "Share again", systemImage: "square.and.arrow.up") {
                        shareItem = ShareItem(url: videoURL)
                    }
                }
                .padding(10)
                .chipSurface(cornerRadius: Theme.Radius.control)
            }
            Text("Videos are silent. ReelMix adds no music and no watermark.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    // MARK: - Music and beat

    private var musicCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            HStack(alignment: .firstTextBaseline) {
                Text("Music and beat")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                if let bpm = plan.music?.bpm, bpm > 0 {
                    BadgePill(text: "\(Int(bpm.rounded())) BPM", systemImage: "metronome.fill", tint: Theme.accent)
                }
            }
            Text("ReelMix does not download or stream Spotify audio. A Spotify link or track name is saved with this reel so you can find it in TikTok or Spotify when you add the sound. The cuts are timed to the beat grid so the track lines up.")
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("Paste a Spotify link or type a track name", text: $musicInput)
                .font(Theme.TypeScale.bodyMedium)
                .foregroundStyle(Theme.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { applyMusic() }
                .padding(12)
                .chipSurface(cornerRadius: Theme.Radius.control)
                .accessibilityLabel("Music link or track name")
            HStack(spacing: Theme.Space.small) {
                SecondaryButton(title: "Save music", systemImage: "music.note", isEnabled: !musicInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                    applyMusic()
                }
                SecondaryButton(title: "Clear music", systemImage: "xmark", isEnabled: plan.music?.trackName.isEmpty == false || plan.music?.spotifyID != nil) {
                    clearMusic()
                }
            }
            if let music = plan.music, !music.trackName.isEmpty || music.spotifyID != nil {
                Text(musicSummary(music))
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Music summary")
            }
            Text("The reel file stays silent. Cut timing uses \(beatWord).")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    private func musicSummary(_ music: MusicSettings) -> String {
        var parts: [String] = []
        if !music.trackName.isEmpty { parts.append(music.trackName) }
        if let bpm = music.bpm, bpm > 0 { parts.append("\(Int(bpm.rounded())) BPM") }
        parts.append(music.source)
        if music.spotifyID != nil { parts.append("Spotify \(music.spotifyKind ?? "link") saved, audio not downloaded") }
        return parts.joined(separator: " · ")
    }

    private var beatWord: String {
        if let bpm = plan.music?.bpm, bpm > 0 { return "the \(Int(bpm.rounded())) BPM beat grid" }
        return "the \(Int(plan.template.beatBPM.rounded())) BPM template grid"
    }

    private func applyMusic() {
        let text = musicInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        var music = plan.music ?? MusicSettings(bpm: plan.template.beatBPM, source: "template beat grid")
        if let parsed = SpotifyLink.parse(text) {
            music.linkOrTrack = text
            music.spotifyKind = parsed.kind
            music.spotifyID = parsed.id
            music.trackName = SpotifyLink.displayName(for: text)
        } else {
            music.linkOrTrack = ""
            music.spotifyKind = nil
            music.spotifyID = nil
            music.trackName = text
        }
        plan.music = music
        musicInput = ""
        saveProjectIfNeeded()
    }

    private func clearMusic() {
        guard var music = plan.music else { return }
        music.linkOrTrack = ""
        music.trackName = ""
        music.spotifyKind = nil
        music.spotifyID = nil
        plan.music = music
        saveProjectIfNeeded()
    }

    // MARK: - Actions

    private func switchTemplate(to template: ReelTemplate) {
        guard template.id != plan.templateID else { return }
        var updated = plan
        updated.templateID = template.id
        let count = max(1, updated.shots.count)
        let maxMean = max(0.3, (15.0 - template.endCardDuration) / Double(count))
        let mean = min(updated.meanShotSeconds ?? template.shotSeconds, maxMean)
        let durations = template.slotDurations(count: count, meanSeconds: mean)
        for index in updated.shots.indices {
            if index < durations.count { updated.shots[index].duration = durations[index] }
            updated.shots[index].motion = template.motion(at: index)
            updated.shots[index].transitionOut = template.transition(after: index)
            updated.shots[index].preferredFrame = template.preferredFrame(at: index)
            updated.shots[index].lowerCaption = template.isYearRecap ? updated.shots[index].lowerCaption : template.lowerCaption
        }
        if template.isYearRecap {
            PlanBuilder.refreshYearRecap(&updated, recordsByID: model.records)
        } else {
            updated.hookText = template.hook.uppercased()
            updated.lowerCaption = template.lowerCaption
            updated.endTitle = template.endTitle
            updated.endSubtitle = template.endSubtitle
        }
        updated.meanShotSeconds = mean
        plan = updated
        markDirty()
    }

    private func updatePreview() {
        guard isDirty, model.buildProgress == nil else { return }
        let snapshot = plan
        savedMessage = nil
        Task { @MainActor in
            let result = await model.renderExistingPlan(snapshot)
            switch result {
            case .success(let newPlan, let url, _):
                plan = newPlan
                videoURL = url
                isDirty = false
                savedMessage = nil
                _ = ProjectLibrary.shared.save(plan: newPlan, videoURL: url)
            case .failure(let message):
                editorMessage = message
                showEditorAlert = true
            case .cancelled:
                break
            }
        }
    }

    private func rebuildFromInstruction() {
        let text = instructionTrimmed
        guard !text.isEmpty, model.buildProgress == nil else { return }
        let base = baseRequest
        savedMessage = nil
        Task { @MainActor in
            let merged = await RebuildMerger.mergedRequest(base: base, instruction: text)
            let result = await model.performBuild(request: merged, rebuilding: plan)
            switch result {
            case .success(let newPlan, let url, _):
                plan = newPlan
                videoURL = url
                baseRequest = merged
                instruction = ""
                isDirty = false
                savedMessage = nil
                _ = ProjectLibrary.shared.save(plan: newPlan, videoURL: url)
            case .failure(let message):
                editorMessage = message
                showEditorAlert = true
            case .cancelled:
                break
            }
        }
    }

    private func exportVideo() {
        guard !isDirty, !isExporting, model.buildProgress == nil else { return }
        isExporting = true
        savedMessage = nil
        let url = videoURL
        Task { @MainActor in
            defer { isExporting = false }
            var status = PhotoLibraryService.addStatus
            if status == .notDetermined {
                status = await PhotoLibraryService.requestAddAccess()
            }
            guard status == .authorized || status == .limited else {
                editorMessage = "ReelMix needs permission to add videos to Photos. Turn on Photos access in Settings, then try again."
                showEditorAlert = true
                return
            }
            do {
                try await PhotoLibraryService.saveVideo(at: url)
                savedMessage = "Saved to Photos"
                shareItem = ShareItem(url: url)
            } catch {
                editorMessage = error.localizedDescription
                showEditorAlert = true
            }
        }
    }
}
