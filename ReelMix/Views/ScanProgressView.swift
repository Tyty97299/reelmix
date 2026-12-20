import SwiftUI
import Photos

/// Shows the real library scan: percentage, indexed count, this-run count and states.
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
            .navigationTitle("Library scan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(Theme.TypeScale.headline)
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task {
            if model.authorizedForLibrary && !model.isScanning && model.scanUpdate == nil {
                model.startScan()
            }
        }
    }

    private var permissionContent: some View {
        VStack(spacing: Theme.Space.medium) {
            EmptyStateView(symbol: "photo.on.rectangle.angled",
                           sentence: model.authStatus == .notDetermined
                                ? "ReelMix needs photo access to scan your library on this iPhone."
                                : "Photo access is off. Turn it on in Settings to scan your library.",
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
        let total = update?.total ?? model.assets.count
        let indexed = update?.indexed ?? model.records.count
        let pendingAtStart = update?.pendingAtStart ?? 0
        let scannedThisRun = update?.scannedThisRun ?? 0
        let scanning = model.isScanning
        let isDone = update?.isDone ?? false
        let wasCancelled = update?.wasCancelled ?? false
        let fraction: Double = {
            if total > 0 { return min(1, max(0, Double(indexed) / Double(total))) }
            return isDone ? 1 : 0
        }()
        let percent = Int((fraction * 100).rounded())
        let stateLine: String = {
            if scanning { return "Checking your library on this iPhone" }
            if wasCancelled { return "Scan paused" }
            if isDone { return total == 0 ? "No photos to scan yet" : "Library scan complete" }
            return "Ready to scan"
        }()

        return Group {
            VStack(alignment: .leading, spacing: Theme.Space.small) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(percent)%")
                            .font(.system(size: 72, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Theme.accentGradient)
                            .contentTransition(.numericText(value: Double(percent)))
                            .animation(reduceMotion ? nil : Theme.Motion.spring, value: percent)
                            .accessibilityLabel("Scan progress")
                            .accessibilityValue("\(percent) percent")
                        Text(stateLine)
                            .font(Theme.TypeScale.secondaryMedium)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer(minLength: 8)
                    BadgePill(text: "Vision", systemImage: "eye.fill", tint: Theme.accent)
                }
                GlassProgressBar(value: fraction, height: 12)
                if wasCancelled && !scanning {
                    Text("ReelMix saved its progress and will continue later in the background when iOS allows it.")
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
                    Text("Only the photos you chose in Photos are scanned. Choose more or allow full access to scan everything.")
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
                Text("Scan details")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                statRow(title: "Indexed photos", value: "\(indexed) of \(total)", detail: "Each photo gets real tags on this iPhone: subject, people, place, date, time of day, season, weather look, colours, mood and quality.")
                if let line = model.scanUpdate?.lastTagLine, !line.isEmpty {
                    Divider().overlay(Theme.hairline)
                    statRow(title: "Just tagged", value: line, detail: "Real tags from Vision and measured pixels. Unsure tags stay unknown.")
                }
                Divider().overlay(Theme.hairline)
                statRow(title: "This run", value: scanning ? "\(scannedThisRun) of \(pendingAtStart)" : (pendingAtStart > 0 ? "\(scannedThisRun) of \(pendingAtStart) scanned" : "No new photos"), detail: "Only new or changed photos are scanned again.")
                Divider().overlay(Theme.hairline)
                statRow(title: "Last finished scan", value: model.lastScanDate.map { FormatText.day($0) } ?? "Not yet", detail: nil)
                Divider().overlay(Theme.hairline)
                statRow(title: "Trips found", value: "\(model.trips.count)", detail: model.trips.isEmpty ? "Trips appear when photos have locations away from home." : model.trips.prefix(2).map(\.displayName).joined(separator: " · "))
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
                scanBullet("paintpalette.fill", "Core Image measures the average and dominant colours for matching and grades.")
                scanBullet("lock.fill", "Labels, locations and feature prints stay in the local index. Nothing is uploaded.")
                Text("Photos stored only in iCloud are skipped because ReelMix does not use the network.")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Theme.Space.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .solidCard()

            if scanning {
                SecondaryButton(title: "Cancel scan", systemImage: "pause.fill") { model.cancelScan() }
            } else {
                PrimaryButton(title: wasCancelled ? "Continue scan" : "Scan again", systemImage: "arrow.clockwise") {
                    if total == 0 { model.refreshLibrary() }
                    model.startScan()
                }
            }
            Text("ReelMix asks iOS to keep scanning in the background when you leave the app.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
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
