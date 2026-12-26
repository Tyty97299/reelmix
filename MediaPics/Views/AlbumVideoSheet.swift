import SwiftUI

/// Album video sheet: choose a look, a per-photo length and an export size, then export
/// a silent video to Photos. Shows a progress state, a done state, and a clear message
/// with a path to Settings when photo permission is denied.
struct AlbumVideoSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let albumID: String

    @State private var look: AlbumVideoLook = .slowZoom
    @State private var secondsPerPhoto: Double = AlbumVideoSettings.defaultSecondsPerPhoto
    @State private var size: AlbumVideoSize = .portrait1080
    @State private var phase: Phase = .idle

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

    private var settings: AlbumVideoSettings {
        AlbumVideoSettings(look: look, secondsPerPhoto: secondsPerPhoto, size: size)
    }

    private var plan: AlbumVideoPlan {
        AlbumVideoPlan(assetIDs: photos.map(\.id), settings: settings)
    }

    private var isExporting: Bool {
        if case .exporting = phase { return true }
        return false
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
                    Text("Make a silent video from the photos in this album. It is saved to Photos and never leaves this iPhone.")
                        .font(Theme.TypeScale.secondary)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: Theme.Space.tight) {
                BadgePill(text: "\(photos.count) photos", systemImage: "photo.fill", tint: Theme.accent)
                BadgePill(text: String(format: "%.1f s each", secondsPerPhoto), systemImage: "timer", tint: Theme.accent)
                BadgePill(text: "Silent", systemImage: "speaker.slash.fill", tint: Theme.textSecondary)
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

    // MARK: - Export and states

    private var exportCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            switch phase {
            case .idle:
                PrimaryButton(title: "Export to Photos",
                              systemImage: "square.and.arrow.up",
                              isEnabled: !photos.isEmpty) {
                    startExport()
                }
                .accessibilityLabel("Export to Photos")
                .accessibilityIdentifier("mediapics.videoExport")
                Text(photos.isEmpty ? "This album has no photos to export yet." : "The video is silent and stays on this iPhone.")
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
                    Text("Rendering \(photos.count) photos at \(size.label). Keep the app open until it finishes.")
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
                            Text("Your silent album video is in Photos. \(photos.count) photos · \(size.label) · \(durationText).")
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

    private func resetFinishedState() {
        switch phase {
        case .done, .denied, .failed:
            phase = .idle
        default:
            break
        }
    }

    private func startExport() {
        guard !photos.isEmpty, !isExporting else { return }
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
