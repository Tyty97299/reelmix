import SwiftUI

/// Full-screen build progress. Shows a large real percentage, real steps, frames,
/// seconds and an ETA from earlier builds on this iPhone (or Estimating... when none exist).
struct BuildProgressView: View {
    let progress: BuildProgressState
    var onCancel: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var phases: [BuildPhase] { BuildPhase.allCases }
    private var currentIndex: Int { phases.firstIndex(of: progress.phase) ?? 0 }

    var body: some View {
        ZStack {
            Theme.softBackground.ignoresSafeArea()
            RadialGradient(colors: [Theme.accent.opacity(0.22), Color.clear], center: .topTrailing, startRadius: 20, endRadius: 460)
                .ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.medium) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: Theme.Space.hair) {
                            Text(progress.operationTitle)
                                .font(Theme.TypeScale.section)
                                .foregroundStyle(Theme.textPrimary)
                            Text(progress.phase.activeTitle)
                                .font(Theme.TypeScale.secondary)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer(minLength: Theme.Space.small)
                        BadgePill(text: "On-device", systemImage: "lock.fill", tint: Theme.accent)
                    }

                    // Large real percentage counter.
                    VStack(alignment: .leading, spacing: Theme.Space.small) {
                        Text("\(progress.percent)%")
                            .font(.system(size: 86, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Theme.accentGradient)
                            .contentTransition(.numericText(value: Double(progress.percent)))
                            .animation(reduceMotion ? nil : Theme.Motion.spring, value: progress.percent)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                            .accessibilityLabel("Build progress")
                            .accessibilityValue("\(progress.percent) percent")
                        GlassProgressBar(value: progress.fraction, height: 14)
                        Text(progress.detail.isEmpty ? progress.phase.activeTitle : progress.detail)
                            .font(Theme.TypeScale.secondaryMedium)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(Theme.Space.large)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassPanel(cornerRadius: Theme.Radius.card)

                    // Real frames, seconds and ETA.
                    VStack(alignment: .leading, spacing: Theme.Space.small) {
                        Text("This build")
                            .font(Theme.TypeScale.headline)
                            .foregroundStyle(Theme.textPrimary)
                        HStack(spacing: Theme.Space.small) {
                            statTile(title: "Frames", value: framesText)
                            statTile(title: "Video length", value: lengthText)
                        }
                        HStack(spacing: Theme.Space.small) {
                            statTile(title: "Time left", value: BuildETA.text(seconds: progress.etaSeconds))
                            statTile(title: "Speed", value: speedText)
                        }
                        if progress.phase == .scanReady, progress.scanTotal > 0 {
                            Text("Library scan: \(progress.scanScanned) of \(progress.scanTotal) photos ready")
                                .font(Theme.TypeScale.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .padding(Theme.Space.card)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .solidCard()

                    // Real steps.
                    VStack(alignment: .leading, spacing: Theme.Space.small) {
                        Text("Steps")
                            .font(Theme.TypeScale.headline)
                            .foregroundStyle(Theme.textPrimary)
                        ForEach(phases, id: \.self) { phase in
                            stepRow(phase)
                        }
                    }
                    .padding(Theme.Space.card)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .solidCard()

                    Text("Everything runs on this iPhone. Keep ReelMix open while the video builds.")
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(Theme.Space.screen)
                .frame(maxWidth: Theme.Layout.maxContentWidth)
                .frame(maxWidth: .infinity)
            }
            // Keep Cancel build on screen. At the end of the scrolled content it sat
            // below the fold, so a user had to scroll down to stop a build.
            .safeAreaInset(edge: .bottom) {
                if let onCancel {
                    SecondaryButton(title: "Cancel build", systemImage: "xmark", action: onCancel)
                        .padding(.horizontal, Theme.Space.screen)
                        .padding(.vertical, Theme.Space.small)
                        .frame(maxWidth: Theme.Layout.maxContentWidth)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .interactiveDismissDisabled()
    }

    private var framesText: String {
        guard progress.totalFrames > 0 else { return "Not started" }
        return "\(progress.renderedFrames) / \(progress.totalFrames)"
    }

    private var lengthText: String {
        guard progress.totalFrames > 0 else { return "Not started" }
        return "\(FormatText.duration(progress.renderedSeconds)) of \(FormatText.duration(progress.totalSeconds))"
    }

    private var speedText: String {
        guard progress.totalFrames > 0, progress.renderedFrames > 0, progress.renderedFrames < progress.totalFrames, let eta = progress.etaSeconds, eta > 0 else {
            return "—"
        }
        let remainingFrames = max(1, progress.totalFrames - progress.renderedFrames)
        let secondsPerFrame = eta / Double(remainingFrames)
        return String(format: "%.2f s / frame", secondsPerFrame)
    }

    private func statTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(Theme.TypeScale.figure(.headline))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(Theme.TypeScale.label)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .chipSurface(cornerRadius: Theme.Radius.control)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func stepRow(_ phase: BuildPhase) -> some View {
        let index = phases.firstIndex(of: phase) ?? 0
        let isDone = index < currentIndex
        let isCurrent = index == currentIndex
        HStack(alignment: .center, spacing: Theme.Space.small) {
            Image(systemName: isDone ? "checkmark.circle.fill" : (isCurrent ? "circle.inset.filled" : "circle"))
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(isDone || isCurrent ? Theme.accent : Theme.textTertiary)
                .frame(width: 26)
            Image(systemName: phase.symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isDone || isCurrent ? Theme.textPrimary : Theme.textTertiary)
                .frame(width: 26, height: 26)
                .background(Circle().fill(isCurrent ? Theme.accentSoft : Theme.chipFill))
            VStack(alignment: .leading, spacing: 2) {
                Text(phase.activeTitle)
                    .font(Theme.TypeScale.secondaryMedium)
                    .foregroundStyle(isDone || isCurrent ? Theme.textPrimary : Theme.textTertiary)
                if isCurrent && !progress.detail.isEmpty && phase != .rendering {
                    Text(progress.detail)
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if isDone {
                Text("Done")
                    .font(Theme.TypeScale.label)
                    .foregroundStyle(Theme.success)
            } else if isCurrent {
                Text("Now")
                    .font(Theme.TypeScale.label)
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(phase.activeTitle), \(isDone ? "done" : (isCurrent ? "in progress" : "waiting"))")
    }
}
