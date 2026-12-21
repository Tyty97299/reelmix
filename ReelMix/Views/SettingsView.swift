import SwiftUI
import Photos

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showRebuildConfirm = false
    @State private var showPhotoTags = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.large) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Settings")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("ReelMix runs entirely on this iPhone.")
                        .font(Theme.TypeScale.secondary)
                        .foregroundStyle(Theme.textSecondary)
                }

                appleIntelligenceCard
                appearanceCard
                libraryCard
                editingCard
                privacyCard
                aboutCard
                photoIndexCard
            }
            .padding(.horizontal, Theme.Space.screen)
            .padding(.top, Theme.Space.medium)
            .padding(.bottom, 40)
            .frame(maxWidth: Theme.Layout.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Theme.softBackground.ignoresSafeArea())
        .onAppear { model.refreshAIStatus() }
        .sheet(isPresented: $showPhotoTags) { PhotoTagsBrowserView() }
        .confirmationDialog("Rebuild photo index?", isPresented: $showRebuildConfirm, titleVisibility: .visible) {
            Button("Rebuild index", role: .destructive) { model.rebuildIndex() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears the Vision index on this iPhone and scans your library again. Your photos are not changed.")
        }
    }

    // MARK: - Apple Intelligence

    private var appleIntelligenceCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(alignment: .top, spacing: Theme.Space.small) {
                Image(systemName: model.aiStatus.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(model.aiStatus == .available ? Theme.success : Theme.accent)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(model.aiStatus == .available ? Theme.success.opacity(0.14) : Theme.accentSoft))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Apple Intelligence")
                        .font(Theme.TypeScale.label)
                        .foregroundStyle(Theme.textSecondary)
                    Text(model.aiStatus.title)
                        .font(Theme.TypeScale.headline)
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Text(model.aiStatus.detail)
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: Theme.Space.tight) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text("When Apple Intelligence is ready, ReelMix uses it only to understand your wording and pick a template. It never reads photos. Vision and Core Image do all photo work on device.")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Theme.Space.small)
            .frame(maxWidth: .infinity, alignment: .leading)
            .chipSurface(cornerRadius: Theme.Radius.control)
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    // MARK: - Appearance

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            Text("Appearance")
                .font(Theme.TypeScale.headline)
                .foregroundStyle(Theme.textPrimary)
            HStack(spacing: Theme.Space.tight) {
                ForEach(Appearance.allCases) { appearance in
                    GlassChip(title: appearance.label,
                              systemImage: appearance == .system ? "circle.lefthalf.filled" : (appearance == .light ? "sun.max.fill" : "moon.stars.fill"),
                              isSelected: model.appearance == appearance) {
                        model.setAppearance(appearance)
                    }
                }
            }
            Text("System follows your iPhone's Light or Dark setting.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    // MARK: - Library

    private var libraryCard: some View {
        let total = model.assets.count
        let indexed = model.records.count
        var rows: [(String, String, String?)] = []
        rows.append(("Photos and videos in Photos", "\(total)", nil))
        rows.append(("Photos indexed with Vision", "\(indexed)", total > 0 && indexed >= total ? "All caught up" : nil))
        rows.append(("Local index size", ByteCountFormatter.string(fromByteCount: model.indexSizeBytes, countStyle: .file), "Labels, locations and feature prints"))
        rows.append(("Last finished scan", model.lastScanDate.map { FormatText.day($0) } ?? "Not yet", nil))
        rows.append(("Trips found", "\(model.trips.count)", model.trips.isEmpty ? "Trips appear from photos taken away from home" : model.trips.prefix(2).map(\.displayName).joined(separator: " · ")))
        rows.append(("Photo access", accessWord, nil))
        return VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack {
                Text("Library and index")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                if model.isScanning {
                    BadgePill(text: "Scanning", systemImage: "photo.stack", tint: Theme.accent)
                }
            }
            VStack(alignment: .leading, spacing: Theme.Space.small) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(row.0)
                                .font(Theme.TypeScale.secondaryMedium)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer(minLength: 8)
                            Text(row.1)
                                .font(Theme.TypeScale.figure(.subheadline))
                                .foregroundStyle(Theme.accent)
                                .multilineTextAlignment(.trailing)
                        }
                        if let detail = row.2, !detail.isEmpty {
                            Text(detail)
                                .font(Theme.TypeScale.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if index < rows.count - 1 {
                        Divider().overlay(Theme.hairline)
                    }
                }
            }
            HStack(spacing: Theme.Space.small) {
                SecondaryButton(title: model.isScanning ? "View scan" : "Open scan", systemImage: "photo.stack") {
                    model.showScan = true
                }
                SecondaryButton(title: "Rebuild index", systemImage: "arrow.clockwise", isEnabled: !model.isScanning) {
                    showRebuildConfirm = true
                }
            }
            if model.authStatus == .limited {
                SecondaryButton(title: "Choose more photos", systemImage: "photo.on.rectangle") {
                    model.openLimitedPicker()
                }
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    private var accessWord: String {
        switch model.authStatus {
        case .authorized: return "Full access"
        case .limited: return "Limited access"
        case .denied: return "Not allowed"
        case .restricted: return "Restricted"
        case .notDetermined: return "Not asked yet"
        @unknown default: return "Unknown"
        }
    }

    // MARK: - Editing (v1.4.0)

    private var editingCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(spacing: Theme.Space.tight) {
                Image(systemName: "wand.and.rays")
                    .foregroundStyle(Theme.accent)
                Text("Editing")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
            }
            Text("Deeper video editing, all on this iPhone.")
                .font(Theme.TypeScale.bodyMedium)
                .foregroundStyle(Theme.textPrimary)
            VStack(alignment: .leading, spacing: 8) {
                editingRow("metronome.fill", "Beat grid: every cut lands on a beat or half-beat, shot lengths are whole or half beats, the reel lands on the bar and the ending collage lands its last tile on the final beat. Each slot shows its beat position, for example \"cut 3, beat 9\".")
                editingRow("arrow.up.left.and.arrow.down.right", "Ken Burns motion: a gentle push or pull on every still photo, direction alternating between neighbours and eased at both ends. Photos that are already a motion clip get no added motion.")
                editingRow("speedometer", "Speed ramps: on short action bursts (two shots at most) the motion ramps 1x to 0.5x and back, and the beat still lands.")
                editingRow("camera.filters", "Colour: exposure and white balance are matched across neighbouring photos so the reel does not flicker. Skin tones are protected and each template keeps its own subtle look: warm film, cool clean or high contrast.")
                editingRow("textformat.size", "Titles: a template-driven title card and lower third with a real type scale, always inside the TikTok safe zones (clear of the top bar, the caption bar and the side buttons).")
                editingRow("sparkles", "Transitions: whip pan, light leak and zoom blur join the set, and a flashy transition is never put on the beat drop.")
                editingRow("waveform", "Your own audio: import a voice memo or a track you own from Files. The beat grid is built from that file, the music is ducked under the voice, and the fade in and out are planned. Spotify audio stays undownloaded and reels stay silent.")
                editingRow("rectangle.stack.fill", "Template cards play a short real preview instead of a still, and Arrangement A/B in the Editor shows two arrangements of the same photos so you can pick one.")
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    private func editingRow(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.tight) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 20)
            Text(text)
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Privacy

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(spacing: Theme.Space.tight) {
                Image(systemName: "lock.shield.fill")
                    .foregroundStyle(Theme.accent)
                Text("Privacy")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
            }
            Text("Everything stays on this iPhone.")
                .font(Theme.TypeScale.bodyMedium)
                .foregroundStyle(Theme.textPrimary)
            Text("No account, no sign-in, no network requests and no analytics. Your photos, locations, labels and rendered videos never leave the device. ReelMix never sends your library to a server.")
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Image(systemName: "wifi.slash")
                Text("Works offline")
                Text("·")
                Image(systemName: "person.crop.circle.badge.xmark")
                Text("No account")
            }
            .font(Theme.TypeScale.caption)
            .foregroundStyle(Theme.textSecondary)
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    // MARK: - Photo index

    private var photoIndexCard: some View {
        let tagged = model.recordList.filter { ($0.tags?.tagVersion ?? 0) >= PhotoTagger.version }.count
        return VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(spacing: Theme.Space.tight) {
                Image(systemName: "tag.fill")
                    .foregroundStyle(Theme.accent)
                Text("Photo index")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
            }
            Text("\(tagged) of \(model.records.count) indexed photos have the full v1.3.0 tag set: what it is, people, place, date, time of day, season, weather look, colours, mood, sharpness, exposure and duplicate fingerprint. Unsure tags stay unknown.")
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            SecondaryButton(title: "Photo tags", systemImage: "tag.fill") {
                showPhotoTags = true
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    // MARK: - About

    private var aboutCard: some View {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.4.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "5"
        return VStack(alignment: .leading, spacing: Theme.Space.tight) {
            Text("ReelMix")
                .font(Theme.TypeScale.headline)
                .foregroundStyle(Theme.textPrimary)
            Text("Version \(version) (\(build))")
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textSecondary)
            Text("Silent vertical videos at 1080×1920, 30 fps, H.264. Videos are saved to Photos and can be shared from the Editor. Nothing is built with fake data: every number in the app comes from your library or the current build. v1.4.0 is the deeper video editing pass: beat grid, Ken Burns motion, speed ramps, colour matching, safe-zone titles, new transitions, your own audio, a collage that lands on the beat, live template previews and Arrangement A/B.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                Text("On-device rules always work, even without Apple Intelligence")
            }
            .font(Theme.TypeScale.caption)
            .foregroundStyle(Theme.textSecondary)
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }
}
