import SwiftUI
import AVFoundation
import UIKit

/// The Reels tab: every built reel is saved on this iPhone with a local MP4 copy,
/// so it can be reopened, re-edited, shared again or deleted later.
struct SavedReelsView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var library = ProjectLibrary.shared
    @State private var pendingDelete: SavedReelProject?
    @State private var showDeleteDialog = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.large) {
                header
                if library.projects.isEmpty {
                    emptyCard
                } else {
                    VStack(spacing: Theme.Space.medium) {
                        ForEach(library.projects) { project in
                            projectCard(project)
                        }
                    }
                }
                storageNote
            }
            .padding(.horizontal, Theme.Space.screen)
            .padding(.top, Theme.Space.medium)
            .padding(.bottom, 120)
            .frame(maxWidth: Theme.Layout.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Theme.softBackground.ignoresSafeArea())
        .onAppear {
            library.refresh()
        }
        .confirmationDialog("Delete this reel?",
                            isPresented: $showDeleteDialog,
                            titleVisibility: .visible,
                            presenting: pendingDelete) { project in
            Button("Delete reel", role: .destructive) {
                library.delete(project)
            }
            Button("Keep it", role: .cancel) {}
        } message: { project in
            Text("This removes the saved copy of “\(project.displayTitle)” from ReelMix. Videos already saved to Photos are not touched.")
        }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .center, spacing: Theme.Space.small) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Saved reels")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(library.projects.isEmpty
                     ? "Every reel you build is saved here automatically."
                     : "\(library.projects.count) saved on this iPhone. Reopen, re-edit or share any reel.")
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            BadgePill(text: library.projects.isEmpty ? "On-device" : "\(library.projects.count) saved",
                      systemImage: library.projects.isEmpty ? "lock.fill" : "film.stack.fill",
                      tint: Theme.accent)
        }
    }

    private var emptyCard: some View {
        VStack(spacing: Theme.Space.large) {
            EmptyStateView(symbol: "film.stack",
                           sentence: "No saved reels yet. Build a reel and it lands here with its video, shots and caption style ready to change.",
                           buttonTitle: "Make a reel") {
                model.openMake()
            }
            VStack(alignment: .leading, spacing: Theme.Space.tight) {
                savedBullet(symbol: "arrow.uturn.backward.circle.fill", text: "Reopen any reel to swap photos, change the template or framing.")
                savedBullet(symbol: "textformat", text: "Try Bold, Clean or Editorial captions, then update the preview.")
                savedBullet(symbol: "lock.fill", text: "Saved copies stay inside ReelMix. Nothing is uploaded.")
            }
            .padding(Theme.Space.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .chipSurface(cornerRadius: Theme.Radius.control)
        }
        .padding(Theme.Space.small)
        .frame(maxWidth: .infinity)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    private func savedBullet(symbol: String, text: String) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.tight) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 20, height: 20)
            Text(text)
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func projectCard(_ project: SavedReelProject) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(alignment: .top, spacing: Theme.Space.medium) {
                Button {
                    open(project)
                } label: {
                    ReelThumbnailView(url: library.videoURL(for: project), template: project.plan.template)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open \(project.displayTitle)")
                VStack(alignment: .leading, spacing: Theme.Space.hair) {
                    Text(project.displayTitle)
                        .font(Theme.TypeScale.headline)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(project.templateName) · \(FormatText.duration(project.duration)) · \(project.shotCount) shot\(project.shotCount == 1 ? "" : "s")")
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(project.captionStyleName) captions · \(project.engineLabel)")
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Saved \(FormatText.shortDay(project.updatedAt))")
                        .font(Theme.TypeScale.label)
                        .foregroundStyle(Theme.accent)
                }
                Spacer(minLength: 0)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Space.tight) {
                    GlassChip(title: "Open & edit", systemImage: "pencil") {
                        open(project)
                    }
                    GlassChip(title: "Delete", systemImage: "trash") {
                        pendingDelete = project
                        showDeleteDialog = true
                    }
                }
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    private var storageNote: some View {
        HStack(alignment: .top, spacing: Theme.Space.tight) {
            Image(systemName: "internaldrive.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.accent)
            Text("Reels are saved on this iPhone only. Each copy is a silent 1080×1920 MP4 ready to share again. ReelMix keeps the newest \(ProjectStore.defaultMaxProjects) reels.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Theme.Space.hair)
    }

    // MARK: - Actions

    private func open(_ project: SavedReelProject) {
        let url = library.videoURL(for: project)
        guard FileManager.default.fileExists(atPath: url.path) else {
            library.refresh()
            return
        }
        model.editorSession = EditorSession(plan: project.plan,
                                            videoURL: url,
                                            extras: EditorExtras(request: project.buildRequest))
    }
}

/// A poster frame pulled from the saved MP4, with the template gradient as a fallback.
private struct ReelThumbnailView: View {
    let url: URL
    let template: ReelTemplate
    @State private var thumbnail: UIImage?

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: template.preview.topHex), Color(hex: template.preview.bottomHex)],
                           startPoint: .topLeading,
                           endPoint: .bottomTrailing)
            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: template.symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
            }
        }
        .frame(width: 84, height: 150)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.thumbnail, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.thumbnail, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
        .task(id: url) {
            await loadThumbnail()
        }
        .accessibilityHidden(true)
    }

    @MainActor
    private func loadThumbnail() async {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 420, height: 720)
        do {
            let result = try await generator.image(at: CMTime(seconds: 0.25, preferredTimescale: 600))
            thumbnail = UIImage(cgImage: result.image)
        } catch {
            thumbnail = nil
        }
    }
}
