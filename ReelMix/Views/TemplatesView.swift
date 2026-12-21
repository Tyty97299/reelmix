import SwiftUI
import Combine

/// Renders and caches the short real preview clip of every template, one after another, on a
/// background thread so the Templates list stays responsive.
@MainActor
final class TemplatePreviewStore: ObservableObject {
    static let shared = TemplatePreviewStore()
    @Published private(set) var urls: [String: URL] = [:]
    @Published private(set) var rendering: Set<String> = []

    func url(for template: ReelTemplate) -> URL? { urls[template.id] }
    func isRendering(_ template: ReelTemplate) -> Bool { rendering.contains(template.id) }

    /// Starts rendering every preview that is not ready yet. Safe to call on every appear.
    func prepareAll() {
        var pending: [ReelTemplate] = []
        for template in TemplateLibrary.all {
            if urls[template.id] != nil || rendering.contains(template.id) { continue }
            if let cached = TemplatePreviewStudio.cachedURL(for: template) {
                urls[template.id] = cached
            } else {
                rendering.insert(template.id)
                pending.append(template)
            }
        }
        guard !pending.isEmpty else { return }
        Task.detached(priority: .utility) {
            for template in pending {
                let url = TemplatePreviewStudio.render(template: template)
                await MainActor.run {
                    self.rendering.remove(template.id)
                    if let url { self.urls[template.id] = url }
                }
            }
        }
    }
}

struct TemplatesView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var previews = TemplatePreviewStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.large) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Templates")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("Twelve ready-made recipes, including Slow Living and City Beat. Every card plays a short real preview of its own grade, title, push-in and zoom blur. Every reel renders at 1080×1920, 30 fps, H.264 and silent.")
                        .font(Theme.TypeScale.secondary)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                LazyVStack(spacing: Theme.Space.medium) {
                    ForEach(TemplateLibrary.all) { template in
                        TemplateCard(template: template,
                                     previewURL: previews.url(for: template),
                                     isRendering: previews.isRendering(template)) {
                            model.openMake(prefill: template.name)
                        }
                    }
                }
            }
            .padding(.horizontal, Theme.Space.screen)
            .padding(.top, Theme.Space.medium)
            .padding(.bottom, 40)
            .frame(maxWidth: Theme.Layout.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Theme.softBackground.ignoresSafeArea())
        .task { previews.prepareAll() }
    }
}

struct TemplateCard: View {
    let template: ReelTemplate
    let previewURL: URL?
    let isRendering: Bool
    let action: () -> Void

    var body: some View {
        HapticButton(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topLeading) {
                    Group {
                        if let previewURL {
                            LoopingPlayerView(url: previewURL)
                                .allowsHitTesting(false)
                        } else {
                            TemplatePreviewArt(template: template)
                        }
                    }
                    .frame(height: 164)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    HStack(spacing: 4) {
                        Image(systemName: previewURL == nil ? "sparkles.rectangle.stack" : "play.fill")
                        Text(previewURL == nil ? (isRendering ? "Rendering preview" : "Preview") : "Live preview")
                    }
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.black.opacity(0.42)))
                    .padding(Theme.Space.small)
                    .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: Theme.Space.tight) {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Space.tight) {
                        Text(template.name)
                            .font(Theme.TypeScale.title2)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer(minLength: 8)
                        Image(systemName: "arrow.up.right.circle.fill")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    Text(template.bestFor)
                        .font(Theme.TypeScale.secondary)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            BadgePill(text: "\(template.shotCount) shots", systemImage: "rectangle.stack.fill")
                            BadgePill(text: FormatText.duration(template.defaultDuration), systemImage: "clock.fill")
                            BadgePill(text: template.grade.name, systemImage: "camera.filters")
                            BadgePill(text: energyWord, systemImage: "bolt.fill")
                        }
                    }
                }
                .padding(Theme.Space.card)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        }
        .accessibilityLabel("\(template.name). \(template.bestFor). \(template.shotCount) shots, \(FormatText.duration(template.defaultDuration)). Shows a short real preview.")
    }

    private var energyWord: String {
        if template.energy > 0.62 { return "High energy" }
        if template.energy > 0.36 { return "Medium energy" }
        return "Calm"
    }
}

/// Decorative preview built from the template's own palette, shown until the real preview clip is ready.
struct TemplatePreviewArt: View {
    let template: ReelTemplate

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: template.preview.topHex), Color(hex: template.preview.bottomHex)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle()
                .fill(Color(hex: template.preview.accentHex).opacity(0.65))
                .frame(width: 200, height: 200)
                .blur(radius: 34)
                .offset(x: 120, y: -30)
            HStack(spacing: Theme.Space.small) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.18))
                    .frame(width: 76, height: 104)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.38), lineWidth: 1))
                    .rotationEffect(.degrees(-8))
                    .offset(y: 10)
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.24))
                    .frame(width: 96, height: 128)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.48), lineWidth: 1)
                    )
                    .overlay(
                        Image(systemName: template.symbol)
                            .font(.system(size: 34, weight: .semibold))
                            .foregroundStyle(Color.white)
                    )
                    .rotationEffect(.degrees(6))
                    .offset(y: -4)
            }
            .offset(x: 24)
            VStack {
                Spacer()
                HStack {
                    Text(template.grade.name.uppercased())
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(Color.white.opacity(0.9))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.black.opacity(0.28)))
                    Spacer()
                }
                .padding(Theme.Space.small)
            }
        }
    }
}
