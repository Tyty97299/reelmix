import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// Moves a picked video from Photos into a temporary file for local analysis.
struct VideoTransferable: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { video in
            SentTransferredFile(video.url)
        } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent("reelmix-picked-\(UUID().uuidString).\(ext)")
            if FileManager.default.fileExists(atPath: copy.path) { try? FileManager.default.removeItem(at: copy) }
            try FileManager.default.copyItem(at: received.file, to: copy)
            return VideoTransferable(url: copy)
        }
    }
}

/// Optional reference video. Everything is measured on device with AVFoundation and Vision.
struct ReferenceSection: View {
    @Binding var reference: ReferenceAnalysis?
    @Binding var referenceSummary: String?
    @Binding var referenceMatch: TemplateMatch?
    @Binding var referenceError: String?
    @Binding var isAnalyzing: Bool

    @State private var showPhotosPicker = false
    @State private var showFileImporter = false
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            SectionHeader(title: "Reference video", subtitle: "Optional. ReelMix copies its pacing and mood. Nothing is uploaded.")
            if isAnalyzing {
                HStack(alignment: .center, spacing: Theme.Space.small) {
                    ProgressView().tint(Theme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Analysing the reference on device...")
                            .font(Theme.TypeScale.bodyMedium)
                            .foregroundStyle(Theme.textPrimary)
                        Text("Finding cuts, keyframes, colours and audio energy.")
                            .font(Theme.TypeScale.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .padding(Theme.Space.card)
                .frame(maxWidth: .infinity, alignment: .leading)
                .solidCard()
            } else if let analysis = reference {
                VStack(alignment: .leading, spacing: Theme.Space.tight) {
                    HStack(spacing: Theme.Space.tight) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(Theme.success)
                        Text("Reference analysed")
                            .font(Theme.TypeScale.headline)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer(minLength: 8)
                        if !analysis.palette.isEmpty {
                            HStack(spacing: 4) {
                                ForEach(Array(analysis.palette.prefix(5).enumerated()), id: \.offset) { pair in
                                    Circle()
                                        .fill(pair.element.color)
                                        .frame(width: 16, height: 16)
                                        .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
                                }
                            }
                            .accessibilityLabel("Reference colours")
                        }
                    }
                    Text(referenceSummary ?? analysis.summaryLine)
                        .font(Theme.TypeScale.bodyMedium)
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !analysis.labels.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(analysis.labels.prefix(6), id: \.self) { label in
                                    BadgePill(text: label)
                                }
                            }
                        }
                    }
                    if let match = referenceMatch {
                        let name = TemplateLibrary.template(id: match.templateID)?.name ?? match.templateID
                        Text("Closest template: \(name) · \(match.slotCount) shots · \(FormatText.duration(match.totalDuration))")
                            .font(Theme.TypeScale.secondaryMedium)
                            .foregroundStyle(Theme.accent)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(match.reason)
                            .font(Theme.TypeScale.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: Theme.Space.tight) {
                        GlassChip(title: "Replace", systemImage: "arrow.triangle.2.circlepath") { showPhotosPicker = true }
                        GlassChip(title: "Remove", systemImage: "xmark") {
                            reference = nil
                            referenceSummary = nil
                            referenceMatch = nil
                            referenceError = nil
                        }
                    }
                }
                .padding(Theme.Space.card)
                .frame(maxWidth: .infinity, alignment: .leading)
                .solidCard()
            } else {
                VStack(alignment: .leading, spacing: Theme.Space.small) {
                    Text("Pick a short video from Photos or Files. ReelMix measures its cuts, keyframes, colours and audio energy on this iPhone, then matches its pace and look.")
                        .font(Theme.TypeScale.secondary)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: Theme.Space.tight) {
                        SecondaryButton(title: "Photos", systemImage: "photo.on.rectangle") { showPhotosPicker = true }
                        SecondaryButton(title: "Files", systemImage: "folder") { showFileImporter = true }
                    }
                }
                .padding(Theme.Space.card)
                .frame(maxWidth: .infinity, alignment: .leading)
                .solidCard()
            }
            if let referenceError {
                Text(referenceError)
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .photosPicker(isPresented: $showPhotosPicker, selection: $photoItem, matching: .videos, photoLibrary: .shared())
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { @MainActor in
                isAnalyzing = true
                referenceError = nil
                do {
                    if let transfer = try await item.loadTransferable(type: VideoTransferable.self) {
                        await analyze(url: transfer.url)
                        try? FileManager.default.removeItem(at: transfer.url)
                    } else {
                        referenceError = "Could not load that video. Try another clip."
                        isAnalyzing = false
                    }
                } catch {
                    referenceError = "Could not load that video. Try another clip."
                    isAnalyzing = false
                }
                photoItem = nil
            }
        }
        .fileImporter(isPresented: $showFileImporter,
                      allowedContentTypes: [.movie, .mpeg4Movie, .quickTimeMovie],
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { Task { @MainActor in await importFile(url) } }
            case .failure(let error):
                referenceError = error.localizedDescription
            }
        }
    }

    @MainActor
    private func importFile(_ url: URL) async {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.isEmpty ? "mov" : url.pathExtension
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("reelmix-reference-\(UUID().uuidString).\(ext)")
        do {
            try FileManager.default.copyItem(at: url, to: copy)
        } catch {
            referenceError = "Could not open that file. Try another clip."
            return
        }
        await analyze(url: copy)
        try? FileManager.default.removeItem(at: copy)
    }

    @MainActor
    private func analyze(url: URL) async {
        isAnalyzing = true
        referenceError = nil
        let analysis = await ReferenceAnalyzer.analyze(url: url)
        isAnalyzing = false
        guard let analysis else {
            referenceError = "ReelMix could not read that video. Try another clip."
            return
        }
        reference = analysis
        let labelPart = analysis.labels.prefix(3).joined(separator: ", ")
        referenceSummary = analysis.summaryLine + (labelPart.isEmpty ? "" : " · " + labelPart)
        referenceMatch = TemplateMatcher.match(analysis)
    }
}

/// Template, photo count and date window controls with real defaults.
struct MakeAdjustSection: View {
    let outcome: IntelligenceOutcome
    let prompt: String
    let referenceMatch: TemplateMatch?
    @Binding var templateOverride: String?
    @Binding var countOverride: Int?
    @Binding var datesCustomized: Bool
    @Binding var useDateLimit: Bool
    @Binding var uiStartDate: Date
    @Binding var uiEndDate: Date

    private var template: ReelTemplate {
        MakeLogic.effectiveTemplate(prompt: prompt, intent: outcome.intent, templateOverride: templateOverride, referenceMatch: referenceMatch)
    }

    private var maxCount: Int {
        MakeLogic.maxCount(template: template, referenceMatch: referenceMatch)
    }

    private var count: Int {
        MakeLogic.effectiveCount(intent: outcome.intent, template: template, referenceMatch: referenceMatch, countOverride: countOverride)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.medium) {
            VStack(alignment: .leading, spacing: Theme.Space.tight) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Template")
                        .font(Theme.TypeScale.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text("\(template.shotCount) shots by default")
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Space.tight) {
                        ForEach(TemplateLibrary.all) { item in
                            GlassChip(title: item.name, systemImage: item.symbol, isSelected: item.id == template.id) {
                                choose(template: item)
                            }
                        }
                    }
                }
                Text("\(template.name): \(template.grade.name) grade · \(template.motion(at: 0).label.lowercased())")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider().overlay(Theme.hairline)

            VStack(alignment: .leading, spacing: Theme.Space.tight) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Photos")
                        .font(Theme.TypeScale.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text("\(count) photos")
                        .font(Theme.TypeScale.figure(.subheadline))
                        .foregroundStyle(Theme.accent)
                        .contentTransition(.numericText(value: Double(count)))
                        .animation(Theme.Motion.quick, value: count)
                }
                HStack(spacing: Theme.Space.small) {
                    stepButton(systemName: "minus", label: "One fewer photo", enabled: count > 3) {
                        countOverride = max(3, count - 1)
                    }
                    Slider(value: Binding(get: { Double(count) }, set: { newValue in
                        countOverride = min(maxCount, max(3, Int(newValue.rounded())))
                    }), in: 3...Double(max(3, maxCount)), step: 1)
                        .tint(Theme.accent)
                        .accessibilityLabel("Photo count")
                        .accessibilityValue("\(count) photos")
                    stepButton(systemName: "plus", label: "One more photo", enabled: count < maxCount) {
                        countOverride = min(maxCount, count + 1)
                    }
                }
                Text(countNote)
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider().overlay(Theme.hairline)

            VStack(alignment: .leading, spacing: Theme.Space.tight) {
                HStack {
                    Text("Date window")
                        .font(Theme.TypeScale.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Toggle("", isOn: Binding(get: { useDateLimit }, set: { newValue in
                        useDateLimit = newValue
                        datesCustomized = true
                    }))
                        .labelsHidden()
                        .tint(Theme.accent)
                        .accessibilityLabel("Limit dates")
                }
                if useDateLimit {
                    HStack(alignment: .bottom, spacing: Theme.Space.tight) {
                        dateField(title: "From", accessibility: "Start date", selection: Binding(get: { uiStartDate }, set: { newValue in
                            uiStartDate = newValue
                            if uiEndDate < newValue { uiEndDate = newValue }
                            datesCustomized = true
                        }))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.textSecondary)
                            .padding(.bottom, 12)
                        dateField(title: "To", accessibility: "End date", selection: Binding(get: { uiEndDate }, set: { newValue in
                            uiEndDate = max(uiStartDate, newValue)
                            datesCustomized = true
                        }))
                    }
                } else {
                    Text("Any date is allowed. Turn this on to limit the reel to a date range.")
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    private var countNote: String {
        if let referenceMatch {
            return "Reference pacing: \(referenceMatch.slotCount) shots at about \(String(format: "%.1f", referenceMatch.meanShotSeconds)) s each. Up to 15 photos still stays near 15 seconds."
        }
        return "This template fits up to \(maxCount) photos in 15 seconds. The reel uses as many matching photos as it finds."
    }

    private func choose(template newTemplate: ReelTemplate) {
        let current = count
        templateOverride = newTemplate.id
        let maximum = MakeLogic.maxCount(template: newTemplate, referenceMatch: referenceMatch)
        countOverride = max(3, min(maximum, current))
    }

    private func stepButton(systemName: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        IconButton(systemName: systemName, label: label, action: action)
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.35)
    }

    private func dateField(title: String, accessibility: String, selection: Binding<Date>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(Theme.TypeScale.label)
                .foregroundStyle(Theme.textSecondary)
            DatePicker(title, selection: selection, displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.compact)
                .tint(Theme.accent)
                .accessibilityLabel(accessibility)
                .padding(.horizontal, 10)
                .frame(minHeight: Theme.Space.tap)
                .chipSurface(cornerRadius: Theme.Radius.control)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
