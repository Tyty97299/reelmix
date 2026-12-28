import SwiftUI
import UniformTypeIdentifiers

/// Album video sheet: choose a look, a per-photo length and an export size, optionally
/// add a title and an end card, import music that is trimmed and faded with its beats
/// synced to the photo changes, preview the result, then export to Photos. Shows a
/// progress state, a done state, and a clear message with a path to Settings when photo
/// permission is denied. With no audio the video stays silent.
struct AlbumVideoSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let albumID: String

    @State private var look: AlbumVideoLook = .slowZoom
    @State private var secondsPerPhoto: Double = AlbumVideoSettings.defaultSecondsPerPhoto
    @State private var size: AlbumVideoSize = .portrait1080
    @State private var phase: Phase = .idle

    @State private var titleOn = false
    @State private var titleText = ""
    @State private var endCardOn = false
    @State private var endCardText = ""
    @State private var showAudioPicker = false
    @State private var audioURL: URL?
    @State private var audioName = ""
    @State private var audioDuration: Double = 0
    @State private var musicVolume: Double = AlbumVideoSettings.defaultMusicVolume
    @State private var beatSyncOn = true
    @State private var beats: [Double] = []
    @State private var isLoadingAudio = false
    @State private var audioError: String?

    enum Phase: Equatable {
        case idle
        case exporting(Double)
        case done
        case denied
        case failed(String)
    }

    private var album: Album? {
        model.albums.first { $0.id == albumID }
    }

    private var photos: [AlbumPhoto] {
        guard let album else { return [] }
        return model.albumPhotos(album)
    }

    private var resolvedTitle: String {
        guard titleOn else { return "" }
        let trimmed = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? (album?.name ?? "Album") : trimmed
    }

    private var resolvedEndCard: String {
        guard endCardOn else { return "" }
        let trimmed = endCardText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? (album?.name ?? "Album") : trimmed
    }

    private var settings: AlbumVideoSettings {
        AlbumVideoSettings(look: look,
                           secondsPerPhoto: secondsPerPhoto,
                           size: size,
                           titleText: resolvedTitle,
                           endCardText: resolvedEndCard,
                           audioURL: audioURL,
                           musicVolume: musicVolume,
                           musicFadeIn: AlbumVideoSettings.defaultFadeInSeconds,
                           musicFadeOut: AlbumVideoSettings.defaultFadeOutSeconds,
                           beatTimes: beats,
                           beatSyncEnabled: beatSyncOn && audioURL != nil)
    }

    private var plan: AlbumVideoPlan {
        AlbumVideoPlan(assetIDs: photos.map(\.id), settings: settings)
    }

    private var isExporting: Bool {
        if case .exporting = phase { return true }
        return false
    }

    private var usesAudioFixture: Bool {
        ProcessInfo.processInfo.arguments.contains("-mediapics.audioFixture")
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.softBackground.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.large) {
                        headerCard
                        lookCard
                        lengthCard
                        sizeCard
                        previewCard
                        textCard
                        musicCard
                        beatCard
                        exportCard
                    }
                    .padding(Theme.Space.screen)
                    .frame(maxWidth: Theme.Layout.maxContentWidth)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)
            }
            .navigationTitle("Album video")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                        .disabled(isExporting)
                        .accessibilityLabel("Close album video")
                }
            }
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(isExporting)
        .fileImporter(isPresented: $showAudioPicker,
                      allowedContentTypes: [.audio],
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { importAudio(from: url) }
            case .failure(let error):
                audioError = error.localizedDescription
            }
        }
    }

    // MARK: - Header

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(spacing: Theme.Space.small) {
                Image(systemName: "film.stack")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.accentSoft))
                VStack(alignment: .leading, spacing: 2) {
                    Text((album?.name ?? "Album") + " video")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Make a video from the photos in this album. Add text and your own music, or keep it silent. It is saved to Photos and never leaves this iPhone.")
                        .font(Theme.TypeScale.secondary)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: Theme.Space.tight) {
                BadgePill(text: "\(photos.count) photos", systemImage: "photo.fill", tint: Theme.accent)
                BadgePill(text: String(format: "%.1f s each", secondsPerPhoto), systemImage: "timer", tint: Theme.accent)
                BadgePill(text: audioURL == nil ? "Silent" : "Music",
                          systemImage: audioURL == nil ? "speaker.slash.fill" : "music.note",
                          tint: audioURL == nil ? Theme.textSecondary : Theme.accent)
            }
            if let audioURL {
                let beatText = beatSyncOn && !beats.isEmpty ? "\(beats.count) beats · Synced" : (isLoadingAudio ? "Finding beats…" : "Music")
                Text(audioURL.lastPathComponent.isEmpty ? "Music added" : beatText)
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("Music summary")
                    .accessibilityValue(beatText)
                    .accessibilityIdentifier("mediapics.videoMusicSummary")
            }
            Text("Video length: \(durationText) · \(size.label)")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .accessibilityLabel("Video summary")
                .accessibilityValue("\(photos.count) photos, \(durationLine), \(size.label)")
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    private var durationLine: String {
        String(format: "%.1f seconds per photo", secondsPerPhoto)
    }

    private var durationText: String {
        let total = plan.durationSeconds
        let minutes = Int(total) / 60
        let seconds = Int(total.rounded()) % 60
        if minutes > 0 { return String(format: "%d:%02d", minutes, seconds) }
        return String(format: "%.1f s", total)
    }

    // MARK: - Look

    private var lookCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            SectionHeader(title: "Look", subtitle: "Slow zoom is the default. Every look starts and ends cleanly.")
            VStack(spacing: Theme.Space.tight) {
                ForEach(AlbumVideoLook.allCases) { option in
                    Button {
                        guard !isExporting else { return }
                        look = option
                        resetFinishedState()
                    } label: {
                        HStack(spacing: Theme.Space.small) {
                            Image(systemName: option.symbolName)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(look == option ? Theme.accent : Theme.textSecondary)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.label)
                                    .font(Theme.TypeScale.bodyMedium)
                                    .foregroundStyle(Theme.textPrimary)
                                Text(lookDetail(option))
                                    .font(Theme.TypeScale.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 6)
                            Image(systemName: look == option ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(look == option ? Theme.accent : Theme.textTertiary)
                        }
                        .padding(Theme.Space.small)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassPanel(cornerRadius: Theme.Radius.control, shadow: false)
                    }
                    .buttonStyle(.plain)
                    .disabled(isExporting)
                    .accessibilityLabel(option.label)
                    .accessibilityValue(look == option ? "Selected" : "Not selected")
                    .accessibilityIdentifier("mediapics.videoLook.\(option.rawValue)")
                }
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    private func lookDetail(_ option: AlbumVideoLook) -> String {
        switch option {
        case .slowZoom: return "A gentle zoom on every photo (default)."
        case .softCrossfade: return "Each photo fades softly into the next."
        case .hardCut: return "A quick cut between photos."
        }
    }

    // MARK: - Length

    private var lengthCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            SectionHeader(title: "Time per photo", subtitle: "From 1.5 s to 5 s. Default is 3 s.")
            HStack {
                Text("Seconds per photo")
                    .font(Theme.TypeScale.bodyMedium)
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 8)
                Text(String(format: "%.1f s", secondsPerPhoto))
                    .font(Theme.TypeScale.figure(.headline))
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("Seconds per photo value")
                    .accessibilityValue(String(format: "%.1f s", secondsPerPhoto))
                    .accessibilityIdentifier("mediapics.videoLengthValue")
            }
            Slider(value: $secondsPerPhoto, in: AlbumVideoSettings.minSecondsPerPhoto...AlbumVideoSettings.maxSecondsPerPhoto, step: 0.5) {
                Text("Seconds per photo")
            } minimumValueLabel: {
                Text("1.5 s").font(Theme.TypeScale.caption).foregroundStyle(Theme.textSecondary)
            } maximumValueLabel: {
                Text("5 s").font(Theme.TypeScale.caption).foregroundStyle(Theme.textSecondary)
            }
            .tint(Theme.accent)
            .disabled(isExporting)
            .accessibilityLabel("Seconds per photo")
            .accessibilityValue(String(format: "%.1f s", secondsPerPhoto))
            .accessibilityIdentifier("mediapics.videoLength")
            .onChange(of: secondsPerPhoto) { _, _ in
                resetFinishedState()
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    // MARK: - Size

    private var sizeCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            SectionHeader(title: "Export size", subtitle: "Both sizes are 1080 wide and saved to Photos.")
            FlowLayout(spacing: Theme.Space.tight, lineSpacing: Theme.Space.tight) {
                ForEach(AlbumVideoSize.allCases) { option in
                    Button {
                        guard !isExporting else { return }
                        size = option
                        resetFinishedState()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: option == .portrait1080 ? "rectangle.portrait" : "square")
                                .font(.system(size: 14, weight: .semibold))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(option.label)
                                    .font(Theme.TypeScale.secondaryMedium)
                                Text(option.detail)
                                    .font(Theme.TypeScale.caption)
                                    .opacity(0.8)
                            }
                        }
                        .foregroundStyle(size == option ? Theme.accent : Theme.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .glassPanel(cornerRadius: Theme.Radius.control, shadow: false)
                    }
                    .buttonStyle(.plain)
                    .disabled(isExporting)
                    .accessibilityLabel(option.label)
                    .accessibilityValue(size == option ? "Selected" : "Not selected")
                    .accessibilityIdentifier("mediapics.videoSize.\(option.rawValue)")
                }
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    // MARK: - Preview

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            SectionHeader(title: "Preview", subtitle: "The dashed box is the TikTok middle safe zone. Text stays inside it, sized to fit.")
            AlbumVideoPreview(size: size,
                              title: resolvedTitle,
                              endCard: resolvedEndCard,
                              coverID: photos.first?.id,
                              hasMusic: audioURL != nil)
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    // MARK: - Text

    private var textCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            SectionHeader(title: "Text on the video", subtitle: "Add a title, an end card, or both. Leave the words empty to use the album name.")
            Toggle(isOn: $titleOn) {
                Text("Title on the video")
                    .font(Theme.TypeScale.bodyMedium)
                    .foregroundStyle(Theme.textPrimary)
            }
            .tint(Theme.accent)
            .disabled(isExporting)
            .accessibilityLabel("Title on the video")
            .accessibilityIdentifier("mediapics.videoTitleToggle")
            .onChange(of: titleOn) { _, _ in resetFinishedState() }
            if titleOn {
                TextField(album?.name ?? "Album name", text: $titleText)
                    .font(Theme.TypeScale.bodyMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .padding(12)
                    .chipSurface(cornerRadius: Theme.Radius.control)
                    .disabled(isExporting)
                    .accessibilityLabel("Title words")
                    .accessibilityIdentifier("mediapics.videoTitleField")
                    .onChange(of: titleText) { _, newValue in
                        if newValue.count > AlbumVideoSettings.maxTitleLength {
                            titleText = String(newValue.prefix(AlbumVideoSettings.maxTitleLength))
                        }
                        resetFinishedState()
                    }
                Text("\(resolvedTitle.count) of \(AlbumVideoSettings.maxTitleLength) characters · fits inside the middle safe zone")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityIdentifier("mediapics.videoTitleFit")
            }
            Toggle(isOn: $endCardOn) {
                Text("End card")
                    .font(Theme.TypeScale.bodyMedium)
                    .foregroundStyle(Theme.textPrimary)
            }
            .tint(Theme.accent)
            .disabled(isExporting)
            .accessibilityLabel("End card")
            .accessibilityIdentifier("mediapics.videoEndCardToggle")
            .onChange(of: endCardOn) { _, _ in resetFinishedState() }
            if endCardOn {
                TextField(album?.name ?? "Album name", text: $endCardText)
                    .font(Theme.TypeScale.bodyMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .padding(12)
                    .chipSurface(cornerRadius: Theme.Radius.control)
                    .disabled(isExporting)
                    .accessibilityLabel("End card words")
                    .accessibilityIdentifier("mediapics.videoEndCardField")
                    .onChange(of: endCardText) { _, newValue in
                        if newValue.count > AlbumVideoSettings.maxEndCardLength {
                            endCardText = String(newValue.prefix(AlbumVideoSettings.maxEndCardLength))
                        }
                        resetFinishedState()
                    }
                Text("\(resolvedEndCard.count) of \(AlbumVideoSettings.maxEndCardLength) characters · shows on the last photo")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityIdentifier("mediapics.videoEndCardFit")
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    // MARK: - Music

    private var musicCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            SectionHeader(title: "Music", subtitle: "Import a track from Files. It is trimmed to the video length, fades in and out, and stays on this iPhone.")
            Button {
                guard !isExporting else { return }
                showAudioPicker = true
            } label: {
                Label(audioURL == nil ? "Choose music" : "Choose another track", systemImage: "music.note.list")
                    .font(Theme.TypeScale.secondaryMedium)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.accent)
            .disabled(isExporting)
            .glassPanel(cornerRadius: Theme.Radius.control, shadow: false)
            .accessibilityLabel("Choose music")
            .accessibilityIdentifier("mediapics.videoChooseMusic")
            if usesAudioFixture {
                Button {
                    guard !isExporting else { return }
                    do {
                        let url = try AlbumAudioFixture.makeClickTrack()
                        importAudio(from: url)
                    } catch {
                        audioError = error.localizedDescription
                    }
                } label: {
                    Label("Use test track (120 BPM)", systemImage: "waveform")
                        .font(Theme.TypeScale.secondaryMedium)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.accent)
                .disabled(isExporting || isLoadingAudio)
                .glassPanel(cornerRadius: Theme.Radius.control, shadow: false)
                .accessibilityLabel("Use test track")
                .accessibilityIdentifier("mediapics.videoUseTestTrack")
            }
            if let audioError, !audioError.isEmpty {
                Text(audioError)
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("mediapics.videoAudioError")
            }
            if audioURL != nil {
                if isLoadingAudio {
                    HStack(spacing: Theme.Space.small) {
                        ProgressView().tint(Theme.accent)
                        Text("Finding beats…")
                            .font(Theme.TypeScale.secondary)
                            .foregroundStyle(Theme.textSecondary)
                            .accessibilityIdentifier("mediapics.videoFindingBeats")
                    }
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(audioName.isEmpty ? "Music track" : audioName, systemImage: "music.note")
                            .font(Theme.TypeScale.bodyMedium)
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(2)
                            .accessibilityIdentifier("mediapics.videoAudioName")
                        Text(String(format: "Audio %.1f s · trimmed to video length %.1f s", audioDuration, plan.durationSeconds))
                            .font(Theme.TypeScale.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("mediapics.videoAudioTrim")
                        Text("Fade in 0.5 s · fade out 0.8 s")
                            .font(Theme.TypeScale.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .accessibilityIdentifier("mediapics.videoAudioFades")
                    }
                    HStack {
                        Text("Volume")
                            .font(Theme.TypeScale.bodyMedium)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer(minLength: 8)
                        Text("\(Int((musicVolume * 100).rounded()))%")
                            .font(Theme.TypeScale.figure(.headline))
                            .foregroundStyle(Theme.accent)
                            .accessibilityLabel("Music volume value")
                            .accessibilityValue("\(Int((musicVolume * 100).rounded())) percent")
                            .accessibilityIdentifier("mediapics.videoMusicVolumeValue")
                    }
                    Slider(value: $musicVolume, in: 0...1, step: 0.05) {
                        Text("Music volume")
                    }
                    .tint(Theme.accent)
                    .disabled(isExporting)
                    .accessibilityLabel("Music volume")
                    .accessibilityValue("\(Int((musicVolume * 100).rounded())) percent")
                    .accessibilityIdentifier("mediapics.videoMusicVolume")
                    .onChange(of: musicVolume) { _, _ in resetFinishedState() }
                    Button("Remove music") {
                        audioURL = nil
                        audioName = ""
                        audioDuration = 0
                        beats = []
                        audioError = nil
                        beatSyncOn = true
                        resetFinishedState()
                    }
                    .font(Theme.TypeScale.secondaryMedium)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(minHeight: 40)
                    .disabled(isExporting)
                    .accessibilityLabel("Remove music")
                    .accessibilityIdentifier("mediapics.videoRemoveMusic")
                }
            } else {
                Text("No music chosen. The video stays silent, as it is now.")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("mediapics.videoSilentNote")
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    // MARK: - Beat sync

    private var beatCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            SectionHeader(title: "Beat sync", subtitle: "With music, Media Pics finds the beats and snaps each photo change to a beat.")
            if audioURL == nil {
                Text("Add music to find beats and sync photo changes.")
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("mediapics.videoBeatNote")
            } else if isLoadingAudio {
                Text("Finding beats in your track…")
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityIdentifier("mediapics.videoBeatNote")
            } else if beats.isEmpty {
                Text("No beats found. Photo changes stay on the timer.")
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("mediapics.videoBeatNote")
            } else {
                HStack(spacing: Theme.Space.tight) {
                    BadgePill(text: "\(beats.count) beats", systemImage: "waveform", tint: Theme.accent)
                        .accessibilityLabel("Beat count")
                        .accessibilityValue("\(beats.count) beats")
                        .accessibilityIdentifier("mediapics.videoBeatCount")
                    if beatSyncOn {
                        BadgePill(text: "Synced", systemImage: "checkmark.circle.fill", tint: Theme.success)
                            .accessibilityIdentifier("mediapics.videoSyncedBadge")
                    }
                }
                Text(settings.beatSyncLine)
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(beatSyncOn ? Theme.success : Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("mediapics.videoBeatNote")
                Toggle(isOn: $beatSyncOn) {
                    Text("Snap photo changes to beats")
                        .font(Theme.TypeScale.bodyMedium)
                        .foregroundStyle(Theme.textPrimary)
                }
                .tint(Theme.accent)
                .disabled(isExporting)
                .accessibilityLabel("Snap photo changes to beats")
                .accessibilityIdentifier("mediapics.videoBeatToggle")
                .onChange(of: beatSyncOn) { _, _ in resetFinishedState() }
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    // MARK: - Export and states

    private var exportCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            switch phase {
            case .idle:
                PrimaryButton(title: "Export to Photos",
                              systemImage: "square.and.arrow.up",
                              isEnabled: !photos.isEmpty && !isLoadingAudio) {
                    startExport()
                }
                .accessibilityLabel("Export to Photos")
                .accessibilityIdentifier("mediapics.videoExport")
                Text(photos.isEmpty ? "This album has no photos to export yet." : (audioURL == nil ? "The video is silent and stays on this iPhone." : "The video has music and stays on this iPhone."))
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
            case .exporting(let value):
                VStack(alignment: .leading, spacing: Theme.Space.small) {
                    HStack(spacing: Theme.Space.small) {
                        ProgressView()
                            .tint(Theme.accent)
                        Text("Exporting video…")
                            .font(Theme.TypeScale.label)
                            .foregroundStyle(Theme.textPrimary)
                            .accessibilityIdentifier("mediapics.videoExporting")
                        Spacer(minLength: 8)
                        Text("\(Int((value * 100).rounded()))%")
                            .font(Theme.TypeScale.figure(.headline))
                            .foregroundStyle(Theme.accent)
                    }
                    GlassProgressBar(value: value, height: 10)
                    Text("Rendering \(photos.count) photos at \(size.label)\(audioURL == nil ? "" : " with music"). Keep the app open until it finishes.")
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Export progress")
                .accessibilityValue("\(Int((value * 100).rounded()))%")
                .accessibilityIdentifier("mediapics.videoProgress")
            case .done:
                VStack(alignment: .leading, spacing: Theme.Space.small) {
                    HStack(spacing: Theme.Space.small) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(Theme.success)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Saved to Photos")
                                .font(Theme.TypeScale.bodyMedium)
                                .foregroundStyle(Theme.textPrimary)
                                .accessibilityIdentifier("mediapics.videoDone")
                            Text("Your album video is in Photos. \(photos.count) photos · \(size.label) · \(durationText)\(audioURL == nil ? " · silent" : " · music").")
                                .font(Theme.TypeScale.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Button("Done") { dismiss() }
                        .font(Theme.TypeScale.secondaryMedium)
                        .foregroundStyle(Theme.accent)
                        .frame(minHeight: 40)
                        .accessibilityLabel("Done")
                        .accessibilityIdentifier("mediapics.videoDoneButton")
                }
                .padding(Theme.Space.small)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassPanel(cornerRadius: Theme.Radius.nested, shadow: false)
            case .denied:
                permissionDeniedCard
            case .failed(let message):
                VStack(alignment: .leading, spacing: Theme.Space.small) {
                    Label("Export did not finish", systemImage: "exclamationmark.triangle.fill")
                        .font(Theme.TypeScale.label)
                        .foregroundStyle(Theme.warning)
                    Text(message)
                        .font(Theme.TypeScale.secondary)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Try again") {
                        startExport()
                    }
                    .font(Theme.TypeScale.secondaryMedium)
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 40)
                    .accessibilityLabel("Try again")
                }
                .padding(Theme.Space.small)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassPanel(cornerRadius: Theme.Radius.nested, shadow: false)
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    private var permissionDeniedCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            Label("Photo access is off", systemImage: "photo.badge.exclamationmark")
                .font(Theme.TypeScale.label)
                .foregroundStyle(Theme.warning)
            Text("Media Pics cannot add the video to Photos. Allow adding photos in Settings, then try again.")
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("mediapics.videoDeniedMessage")
            HStack(spacing: Theme.Space.small) {
                Button("Open Settings") {
                    model.openSettings()
                }
                .font(Theme.TypeScale.secondaryMedium)
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 40)
                .accessibilityLabel("Open Settings")
                .accessibilityIdentifier("mediapics.videoOpenSettings")
                Button("Try again") {
                    startExport()
                }
                .font(Theme.TypeScale.secondaryMedium)
                .foregroundStyle(Theme.textSecondary)
                .frame(minHeight: 40)
                .accessibilityLabel("Try again")
            }
        }
        .padding(Theme.Space.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.nested, shadow: false)
    }

    // MARK: - Audio actions

    private func importAudio(from url: URL) {
        guard !isExporting, !isLoadingAudio else { return }
        audioError = nil
        isLoadingAudio = true
        beats = []
        beatSyncOn = true
        Task {
            do {
                let local = try AlbumAudioImporter.copyToLocal(url: url)
                let duration = await AlbumBeatDetector.duration(of: local)
                let detected = await AlbumBeatDetector.detectBeats(in: local)
                await MainActor.run {
                    audioURL = local
                    audioName = url.lastPathComponent
                    audioDuration = duration
                    beats = detected
                    isLoadingAudio = false
                    resetFinishedState()
                }
            } catch {
                await MainActor.run {
                    isLoadingAudio = false
                    audioError = "Could not open that audio file. Pick another file from Files."
                    resetFinishedState()
                }
            }
        }
    }

    private func resetFinishedState() {
        switch phase {
        case .done, .denied, .failed:
            phase = .idle
        default:
            break
        }
    }

    private func startExport() {
        guard !photos.isEmpty, !isExporting, !isLoadingAudio else { return }
        let ids = photos.map(\.id)
        let exportSettings = settings
        phase = .exporting(0)
        Task {
            do {
                let url = try await AlbumVideoExporter.export(assetIDs: ids, settings: exportSettings) { value in
                    await MainActor.run {
                        if case .exporting = phase {
                            phase = .exporting(value)
                        }
                    }
                }
                try await AlbumVideoPhotoSaver.save(at: url)
                try? FileManager.default.removeItem(at: url)
                await MainActor.run {
                    phase = .done
                }
            } catch AlbumVideoExportError.photoPermissionDenied {
                await MainActor.run {
                    phase = .denied
                }
            } catch {
                await MainActor.run {
                    phase = .failed(error.localizedDescription)
                }
            }
        }
    }
}

/// A clear preview of the video frame: the chosen aspect ratio, the photo, the dashed
/// TikTok middle safe zone, the title and the end card, sized the same way the export
/// draws them.
struct AlbumVideoPreview: View {
    let size: AlbumVideoSize
    let title: String
    let endCard: String
    let coverID: String?
    let hasMusic: Bool

    private var previewWidth: CGFloat { 190 }
    private var previewHeight: CGFloat {
        size == .portrait1080 ? previewWidth * 1920 / 1080 : previewWidth
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(alignment: .center, spacing: Theme.Space.medium) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.black)
                    if let coverID {
                        PhotoThumbView(assetID: coverID,
                                       pixelSize: CGSize(width: 500, height: 700),
                                       contentMode: .fill)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    } else {
                        LinearGradient(colors: [Color(red: 0.17, green: 0.12, blue: 0.20), Color(red: 0.08, green: 0.06, blue: 0.12)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    GeometryReader { geo in
                        let zone = AlbumVideoTextLayout.safeRect(canvas: CGSize(width: geo.size.width, height: geo.size.height))
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .foregroundStyle(Color.white.opacity(0.55))
                            .frame(width: zone.width, height: zone.height)
                            .position(x: zone.midX, y: zone.midY)
                    }
                    VStack(spacing: 6) {
                        if !title.isEmpty {
                            Text(title)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.5)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.42)))
                                .accessibilityIdentifier("mediapics.videoPreviewTitle")
                        }
                        if !endCard.isEmpty {
                            Text(endCard)
                                .font(.system(size: 14, weight: .heavy))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.5)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.50)))
                                .accessibilityIdentifier("mediapics.videoPreviewEndCard")
                        }
                    }
                    .frame(width: AlbumVideoTextLayout.safeRect(canvas: CGSize(width: previewWidth, height: previewHeight)).width * 0.88)
                }
                .frame(width: previewWidth, height: previewHeight)
                .clipped()
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Video preview")
                .accessibilityIdentifier("mediapics.videoPreview")

                VStack(alignment: .leading, spacing: Theme.Space.tight) {
                    Text(size.label)
                        .font(Theme.TypeScale.label)
                        .foregroundStyle(Theme.textPrimary)
                    Text(size == .portrait1080 ? "Vertical preview" : "Square preview")
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Label(title.isEmpty ? "No title" : "Title on", systemImage: title.isEmpty ? "textformat" : "checkmark.circle.fill")
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(title.isEmpty ? Theme.textSecondary : Theme.success)
                    Label(endCard.isEmpty ? "No end card" : "End card on", systemImage: endCard.isEmpty ? "rectangle.and.text.magnifyingglass" : "checkmark.circle.fill")
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(endCard.isEmpty ? Theme.textSecondary : Theme.success)
                    Label(hasMusic ? "Music on" : "Silent", systemImage: hasMusic ? "music.note" : "speaker.slash.fill")
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(hasMusic ? Theme.accent : Theme.textSecondary)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
