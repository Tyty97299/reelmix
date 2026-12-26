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
                    Text("Media Pics runs entirely on this iPhone.")
                        .font(Theme.TypeScale.secondary)
                        .foregroundStyle(Theme.textSecondary)
                }

                appleIntelligenceCard
                appearanceCard
                libraryCard
                privacyCard
                photoIndexCard
                aboutCard
            }
            .padding(.horizontal, Theme.Space.screen)
            .padding(.top, Theme.Space.medium)
            .padding(.bottom, 120)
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
            Text("This clears the Vision index on this iPhone and tags your photos again. Your photos are not changed.")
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
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalIntelligence.cloudStatus.title)
                        .font(Theme.TypeScale.secondaryMedium)
                        .foregroundStyle(Theme.textPrimary)
                    Text(LocalIntelligence.cloudStatus.detail)
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(Theme.Space.small)
            .frame(maxWidth: .infinity, alignment: .leading)
            .chipSurface(cornerRadius: Theme.Radius.control)
            Text("Media Pics reads your words with on-device rules and Apple's on-device model, then picks real photos by their tags in the index. Your photos are never uploaded.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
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
                    .accessibilityLabel(appearance.label)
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
        let total = model.photoCount
        let tagged = model.taggedCount
        var rows: [(String, String, String?)] = []
        rows.append(("Photos in Photos", "\(total)", "Videos and screen recordings are skipped"))
        rows.append(("Photos tagged", "\(tagged) of \(total)", total > 0 && tagged >= total ? "All caught up" : "Tagging resumes by itself"))
        rows.append(("Local index size", ByteCountFormatter.string(fromByteCount: model.indexSizeBytes, countStyle: .file), "Tags, locations and feature prints"))
        rows.append(("Last finished tagging", model.lastScanDate.map { FormatText.day($0) } ?? "Not yet", nil))
        rows.append(("Photo access", accessWord, nil))
        return VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack {
                Text("Library and index")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                if model.isScanning {
                    BadgePill(text: "Tagging", systemImage: "tag.fill", tint: Theme.accent)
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
                SecondaryButton(title: model.isScanning ? "View tagging" : "Open tagging", systemImage: "tag.fill") {
                    model.showScan = true
                }
                .accessibilityLabel(model.isScanning ? "View tagging" : "Open tagging")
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
            Text("No account, no sign-in, no network requests and no analytics. Your photos, locations, tags and albums never leave the device. Media Pics never sends your library to a server.")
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
        let tagged = model.recordList.filter { IndexGate.isTagged($0) }.count
        return VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(spacing: Theme.Space.tight) {
                Image(systemName: "tag.fill")
                    .foregroundStyle(Theme.accent)
                Text("Photo index")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
            }
            Text("\(tagged) of \(model.records.count) indexed photos have the full tag set: what it is, people, place, date, time of day, season, weather look, colours, mood, sharpness, exposure and duplicate fingerprint. Unsure tags stay unknown.")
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
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.7"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "4"
        return VStack(alignment: .leading, spacing: Theme.Space.tight) {
            Text("Media Pics")
                .font(Theme.TypeScale.headline)
                .foregroundStyle(Theme.textPrimary)
            Text("Version \(version) (\(build))")
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textSecondary)
            Text("Media Pics is a photos-only app. Type a prompt, and it builds a real album from your own photos with the count, orientation, dates, places, people, subjects and mood you ask for. Albums are live views over the photo index, never copies of photos. The AI album button stays disabled until every photo is tagged. Every number in the app comes from your library or the current build.")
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
