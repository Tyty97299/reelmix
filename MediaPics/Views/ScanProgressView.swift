import SwiftUI
import Photos

/// Shows the real photo tagging progress: count, measured speed, time left and states.
struct ScanProgressView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.softBackground.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.medium) {
                        if model.authorizedForLibrary {
                            scanContent
                        } else {
                            permissionContent
                        }
                    }
                    .padding(Theme.Space.screen)
                    .frame(maxWidth: Theme.Layout.maxContentWidth)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Tagging photos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(Theme.TypeScale.headline)
                        .foregroundStyle(Theme.accent)
                        .accessibilityLabel("Done")
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var permissionContent: some View {
        VStack(spacing: Theme.Space.medium) {
            EmptyStateView(symbol: "photo.on.rectangle.angled",
                           sentence: model.authStatus == .notDetermined
                                ? "Media Pics needs photo access to tag your photos on this iPhone."
                                : "Photo access is off. Turn it on in Settings to tag your photos.",
                           buttonTitle: model.authStatus == .notDetermined ? "Allow Photo Access" : "Open Settings") {
                if model.authStatus == .notDetermined {
                    model.requestPhotoAccess()
                } else {
                    model.openSettings()
                }
            }
        }
        .solidCard()
    }

    private var scanContent: some View {
        let update = model.scanUpdate
        let progress = model.taggingProgress
        let total = progress.total
        let tagged = progress.tagged
        let pendingAtStart = update?.pendingAtStart ?? 0
        let scannedThisRun = update?.scannedThisRun ?? 0
        let scanning = model.isScanning
        let isDone = progress.isComplete
        let wasCancelled = update?.wasCancelled ?? false
        let paused = update?.paused ?? false
        let percent = Int((progress.fraction * 100).rounded())
        let stateLine: String = {
            if scanning { return "Tagging your photos on this iPhone" }
            if isDone { return total == 0 ? "No photos to tag yet" : "Every photo is tagged" }
            if paused { return "Tagging paused" }
            if wasCancelled { return "Tagging paused" }
            return "Ready to tag"
        }()

        return Group {
            VStack(alignment: .leading, spacing: Theme.Space.small) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(percent)%")
                            .font(.system(size: 64, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Theme.accentGradient)
                            .contentTransition(.numericText(value: Double(percent)))
                            .animation(reduceMotion ? nil : Theme.Motion.spring, value: percent)
                            .accessibilityLabel("Tagging progress")
                            .accessibilityValue("\(percent) percent")
                        Text(stateLine)
                            .font(Theme.TypeScale.secondaryMedium)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer(minLength: 8)
                    BadgePill(text: "Vision", systemImage: "eye.fill", tint: Theme.accent)
                }
                GlassProgressBar(value: progress.fraction, height: 12)
                Text(progress.progressLine)
                    .font(Theme.TypeScale.figure(.headline))
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityLabel("Tagging count")
                    .accessibilityValue(progress.progressLine)
                if let etaLine = progress.etaLine {
                    Text(etaLine)
                        .font(Theme.TypeScale.secondary)
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityLabel("Time left")
                        .accessibilityValue(etaLine)
                }
                if !isDone && !scanning {
                    Text("Media Pics saved every tag and resumes tagging by itself after a restart or a memory warning.")
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(Theme.Space.large)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassPanel(cornerRadius: Theme.Radius.card)

            if model.authStatus == .limited {
                VStack(alignment: .leading, spacing: Theme.Space.small) {
                    HStack(spacing: 8) {
                        Image(systemName: "photo.badge.checkmark").foregroundStyle(Theme.accent)
                        Text("Limited access")
                            .font(Theme.TypeScale.headline)
                            .foregroundStyle(Theme.textPrimary)
                    }
                    Text("Only the photos you chose in Photos are tagged. Choose more or allow full access to tag everything.")
                        .font(Theme.TypeScale.secondary)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: Theme.Space.small) {
                        SecondaryButton(title: "Choose more", systemImage: "photo.on.rectangle") { model.openLimitedPicker() }
                        SecondaryButton(title: "Full access", systemImage: "lock.open") { model.openSettings() }
                    }
                }
                .padding(Theme.Space.card)
                .frame(maxWidth: .infinity, alignment: .leading)
                .solidCard()
            }

            VStack(alignment: .leading, spacing: Theme.Space.small) {
                Text("Tagging details")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                statRow(title: "Tagged photos", value: "\(tagged) of \(total)", detail: "Each photo gets real tags on this iPhone: subject, people, place, date, time of day, season, weather look, colours, mood and quality. Videos and screen recordings are skipped.")
                if let line = model.scanUpdate?.lastTagLine, !line.isEmpty {
                    Divider().overlay(Theme.hairline)
                    statRow(title: "Just tagged", value: line, detail: "Real tags from Vision and measured pixels. Unsure tags stay unknown.")
                }
                Divider().overlay(Theme.hairline)
                statRow(title: "This run", value: scanning ? "\(scannedThisRun) of \(pendingAtStart)" : (pendingAtStart > 0 ? "\(scannedThisRun) of \(pendingAtStart) tagged" : "No new photos"), detail: "Only new or changed photos are tagged again.")
                Divider().overlay(Theme.hairline)
                statRow(title: "Measured speed", value: speedLine(progress), detail: "The time left is computed from this measured speed.")
                Divider().overlay(Theme.hairline)
                statRow(title: "Last finished tagging", value: model.lastScanDate.map { FormatText.day($0) } ?? "Not yet", detail: nil)
            }
            .padding(Theme.Space.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .solidCard()

            VStack(alignment: .leading, spacing: Theme.Space.small) {
                Text("What happens on this iPhone")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                scanBullet("eye.fill", "Vision reads scene labels, faces, people, animals, on-screen text and attention focus.")
                scanBullet("star.fill", "Vision gives each photo an aesthetics score and marks screenshots and documents.")
                scanBullet("paintpalette.fill", "Core Image measures the average and dominant colours.")
                scanBullet("lock.fill", "Labels, locations and feature prints stay in the local index. Nothing is uploaded.")
                Text("Photos stored only in iCloud are skipped because Media Pics does not use the network.")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Theme.Space.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .solidCard()

            if scanning {
                SecondaryButton(title: "Pause tagging", systemImage: "pause.fill") { model.cancelScan() }
            } else {
                PrimaryButton(title: wasCancelled || paused ? "Continue tagging" : "Tag again", systemImage: "arrow.clockwise") {
                    if total == 0 { model.refreshAndScan() } else { model.startScan() }
                }
                .accessibilityLabel(wasCancelled || paused ? "Continue tagging" : "Tag again")
            }
            Text("Media Pics asks iOS to keep tagging in the background when you leave the app.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func speedLine(_ progress: TaggingProgress) -> String {
        if let rate = progress.photosPerSecond, rate > 0 {
            return String(format: "%.1f photos per second", rate)
        }
        return progress.isScanning ? "Measuring..." : "Not measured yet"
    }

    private func statRow(title: String, value: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(Theme.TypeScale.secondaryMedium)
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 8)
                Text(value)
                    .font(Theme.TypeScale.figure(.subheadline))
                    .foregroundStyle(Theme.accent)
                    .multilineTextAlignment(.trailing)
            }
            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func scanBullet(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.small) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Theme.accentSoft))
            Text(text)
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
