import SwiftUI
import Photos
import UIKit

/// Edits one shot: framing style, drag and pinch crop, caption, swap and remove.
struct SlotEditorView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Binding var plan: ReelPlan
    let shotID: UUID
    let extras: EditorExtras
    let onChanged: () -> Void

    @State private var image: UIImage?
    @State private var alternatives: [SelectedPhoto] = []
    @State private var altAssets: [String: PHAsset] = [:]
    @State private var isLoadingAlternatives = true
    @State private var dragStart: CGPoint?
    @State private var pinchStartZoom: Double?
    @State private var showTags = false

    var body: some View {
        Group {
            if let index = plan.shots.firstIndex(where: { $0.id == shotID }) {
                content(index: index)
            } else {
                Color.clear.onAppear { dismiss() }
            }
        }
    }

    private func content(index: Int) -> some View {
        let shot = plan.shots[index]
        let template = plan.template
        let record = model.records[shot.assetID]
        let aspect = imageAspect(for: record)
        let resolved = ReelTemplate.resolveFrame(chosen: shot.frame, preference: shot.preferredFrame, imageAspect: aspect, template: template)
        return NavigationStack {
            ZStack {
                Theme.softBackground.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.medium) {
                        canvasCard(index: index, shot: shot, resolved: resolved)
                        framingCard(shot: shot)
                        captionCard(shot: shot)
                        tagsCard(shot: shot, record: record)
                        swapCard()
                        SecondaryButton(title: "Remove shot", systemImage: "trash", isEnabled: plan.shots.count > 1) {
                            removeShot()
                        }
                        if plan.shots.count <= 1 {
                            Text("A reel needs at least one shot.")
                                .font(Theme.TypeScale.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .padding(Theme.Space.screen)
                    .frame(maxWidth: Theme.Layout.maxContentWidth)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 20)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)
            }
            .navigationTitle("Shot \(index + 1)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(Theme.TypeScale.headline)
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .sheet(isPresented: $showTags) { PhotoDetailView(assetID: shot.assetID) }
        .task(id: shot.assetID) { await load(assetID: shot.assetID) }
    }

    // MARK: - Why this photo

    private func tagsCard(shot: ReelShot, record: AssetRecord?) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            HStack(alignment: .firstTextBaseline) {
                Text("Why this photo")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                if record?.tags != nil {
                    Button("All tags") { showTags = true }
                        .font(Theme.TypeScale.label)
                        .foregroundStyle(Theme.accent)
                }
            }
            Text(shot.reason)
                .font(Theme.TypeScale.bodyMedium)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let tags = record?.tags {
                Text(tags.oneLine)
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !tags.knownPeople.isEmpty {
                    Text("Recurring face: \(tags.knownPeople.joined(separator: ", "))")
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                Text(tags.sharpness.map { String(format: "Sharpness %.2f of 1 · tag set v%d", $0, tags.tagVersion) } ?? "Sharpness not measured · tag set v\(tags.tagVersion)")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
            } else if record != nil {
                Text("No tag set for this photo yet. Open Settings, Photo tags and re-index it.")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    private func imageAspect(for record: AssetRecord?) -> Double {
        if let image, image.size.height > 0 {
            return Double(image.size.width / image.size.height)
        }
        return record?.aspectRatio ?? 0.75
    }

    @MainActor
    private func load(assetID: String) async {
        image = nil
        if let asset = PhotoLibraryService.fetchAssetMap(ids: [assetID])[assetID] {
            image = await PhotoLibraryService.renderImage(for: asset, maxPixelSize: 1400)
        }
        await loadAlternatives()
    }

    @MainActor
    private func loadAlternatives() async {
        isLoadingAlternatives = true
        let excluded = Set(plan.shots.map { $0.assetID })
        let found = await model.alternatives(for: plan, extras: extras, excludingIDs: excluded)
        alternatives = found
        altAssets = PhotoLibraryService.fetchAssetMap(ids: found.map { $0.record.id })
        isLoadingAlternatives = false
    }

    // MARK: - Canvas

    private func canvasCard(index: Int, shot: ReelShot, resolved: FrameStyle) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            HStack(alignment: .firstTextBaseline) {
                Text("Framing")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                BadgePill(text: resolved.label, systemImage: resolved.symbolName, tint: Theme.accent)
            }
            GeometryReader { proxy in
                let size = proxy.size
                ZStack {
                    Color.black
                    if let image {
                        switch resolved {
                        case .fit:
                            Image(uiImage: image)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: size.width, height: size.height)
                                .scaleEffect(shot.zoom)
                                .offset(x: CGFloat(shot.cropX) * size.width * 0.22, y: CGFloat(shot.cropY) * size.height * 0.16)
                        case .landscapeCard:
                            cardImage(image, width: size.width * 0.86, height: size.width * 0.86 * 0.72, zoom: shot.zoom, shot: shot, size: size, angle: index % 2 == 0 ? -1 : 1)
                        case .portraitCard:
                            cardImage(image, width: size.width * 0.62, height: size.width * 0.62 * 1.28, zoom: shot.zoom, shot: shot, size: size, angle: index % 2 == 0 ? -1 : 1)
                        default:
                            Image(uiImage: image)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: size.width, height: size.height)
                                .scaleEffect(shot.zoom)
                                .offset(x: CGFloat(shot.cropX) * size.width * 0.25, y: CGFloat(shot.cropY) * size.height * 0.18)
                        }
                    } else {
                        SkeletonBlock(cornerRadius: 0).frame(width: size.width, height: size.height)
                    }
                    VStack(spacing: 0) {
                        Spacer()
                        Rectangle().fill(Color.white.opacity(0.22)).frame(height: 1)
                        Spacer()
                        Rectangle().fill(Color.white.opacity(0.22)).frame(height: 1)
                        Spacer()
                    }
                    HStack(spacing: 0) {
                        Spacer()
                        Rectangle().fill(Color.white.opacity(0.22)).frame(width: 1)
                        Spacer()
                        Rectangle().fill(Color.white.opacity(0.22)).frame(width: 1)
                        Spacer()
                    }
                }
                .frame(width: size.width, height: size.height)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.nested, style: .continuous))
                .contentShape(Rectangle())
                .gesture(dragGesture(canvasSize: size))
                .simultaneousGesture(pinchGesture())
                .accessibilityLabel("Framing canvas. Drag to move and pinch to zoom.")
            }
            .aspectRatio(9.0 / 16.0, contentMode: .fit)
            .frame(maxHeight: 400)
            .frame(maxWidth: .infinity)
            Text("Drag to move and pinch to zoom. The exact crop is applied when you update the preview.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    private func cardImage(_ image: UIImage, width: CGFloat, height: CGFloat, zoom: Double, shot: ReelShot, size: CGSize, angle: Double) -> some View {
        Image(uiImage: image)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: width, height: height)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.85), lineWidth: 4))
            .scaleEffect(zoom)
            .offset(x: CGFloat(shot.cropX) * size.width * 0.18, y: CGFloat(shot.cropY) * size.height * 0.14)
            .rotationEffect(.degrees(angle))
    }

    private func dragGesture(canvasSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                guard let index = plan.shots.firstIndex(where: { $0.id == shotID }) else { return }
                if dragStart == nil {
                    dragStart = CGPoint(x: plan.shots[index].cropX, y: plan.shots[index].cropY)
                }
                guard let start = dragStart else { return }
                let dx = Double(value.translation.width / max(1, canvasSize.width)) * 2.2
                let dy = Double(value.translation.height / max(1, canvasSize.height)) * 2.2
                plan.shots[index].cropX = max(-1, min(1, Double(start.x) + dx))
                plan.shots[index].cropY = max(-1, min(1, Double(start.y) + dy))
                onChanged()
            }
            .onEnded { _ in dragStart = nil }
    }

    private func pinchGesture() -> some Gesture {
        MagnificationGesture()
            .onChanged { scale in
                guard let index = plan.shots.firstIndex(where: { $0.id == shotID }) else { return }
                if pinchStartZoom == nil { pinchStartZoom = plan.shots[index].zoom }
                guard let start = pinchStartZoom else { return }
                plan.shots[index].zoom = max(1, min(2.5, start * Double(scale)))
                onChanged()
            }
            .onEnded { _ in pinchStartZoom = nil }
    }

    // MARK: - Controls

    private func framingCard(shot: ReelShot) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            Text("Photo position")
                .font(Theme.TypeScale.headline)
                .foregroundStyle(Theme.textPrimary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Space.tight) {
                    ForEach(FrameStyle.allCases) { style in
                        GlassChip(title: style.label, systemImage: style.symbolName, isSelected: shot.frame == style) {
                            updateShot { $0.frame = style }
                        }
                    }
                }
            }
            Text("Auto picks the best fit for this photo. Cards place the photo on a clean card over a blurred copy.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Theme.Space.small) {
                Image(systemName: "minus.magnifyingglass")
                    .foregroundStyle(Theme.textSecondary)
                Slider(value: Binding(get: { shot.zoom }, set: { newValue in
                    updateShot { $0.zoom = min(2.5, max(1, newValue)) }
                }), in: 1...2.5)
                    .tint(Theme.accent)
                    .accessibilityLabel("Zoom")
                    .accessibilityValue(String(format: "%.1f times", shot.zoom))
                Image(systemName: "plus.magnifyingglass")
                    .foregroundStyle(Theme.textSecondary)
                Text(String(format: "%.1fx", shot.zoom))
                    .font(Theme.TypeScale.figure(.footnote))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 42, alignment: .trailing)
            }
            .padding(.horizontal, Theme.Space.small)
            .padding(.vertical, 6)
            .chipSurface(cornerRadius: Theme.Radius.control)
            Button("Reset framing") {
                updateShot {
                    $0.frame = .auto
                    $0.cropX = 0
                    $0.cropY = 0
                    $0.zoom = 1
                }
            }
            .font(Theme.TypeScale.secondaryMedium)
            .foregroundStyle(Theme.accent)
            .frame(minHeight: Theme.Space.tap)
            .buttonStyle(.plain)
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    private func captionCard(shot: ReelShot) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            Text("Lower caption")
                .font(Theme.TypeScale.headline)
                .foregroundStyle(Theme.textPrimary)
            TextField("Optional caption above the bottom 20%", text: Binding(get: { shot.lowerCaption ?? "" }, set: { newValue in
                updateShot { current in
                    let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    current.lowerCaption = trimmed.isEmpty ? nil : newValue
                }
            }), axis: .vertical)
                .font(Theme.TypeScale.body)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...2)
                .accessibilityLabel("Lower caption")
                .padding(Theme.Space.small)
                .chipSurface(cornerRadius: Theme.Radius.control)
            Text("Text stays above the bottom 20% and left of the right 15% so TikTok controls never cover it.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    private func swapCard() -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            HStack(alignment: .firstTextBaseline) {
                Text("Swap photo")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("Rules still apply")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            if isLoadingAlternatives {
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { _ in
                        SkeletonBlock(cornerRadius: Theme.Radius.thumbnail).frame(width: 124, height: 156)
                    }
                }
            } else if alternatives.isEmpty {
                Text("No other photos match the rules of this reel.")
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(alternatives) { alt in
                            VStack(alignment: .leading, spacing: 6) {
                                Group {
                                    if let asset = altAssets[alt.record.id] {
                                        EditorThumbView(asset: asset, pixelSize: CGSize(width: 360, height: 450))
                                    } else {
                                        SkeletonBlock(cornerRadius: 0)
                                    }
                                }
                                .frame(width: 124, height: 156)
                                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.thumbnail, style: .continuous))
                                Text(alt.reason)
                                    .font(.system(size: 10, weight: .medium, design: .rounded))
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(3)
                                    .frame(width: 124, alignment: .leading)
                                GlassChip(title: "Use", systemImage: "arrow.left.arrow.right") {
                                    swap(with: alt)
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    private func updateShot(_ change: (inout ReelShot) -> Void) {
        guard let index = plan.shots.firstIndex(where: { $0.id == shotID }) else { return }
        change(&plan.shots[index])
        onChanged()
    }

    private func swap(with alt: SelectedPhoto) {
        guard let index = plan.shots.firstIndex(where: { $0.id == shotID }) else { return }
        plan.shots[index].assetID = alt.record.id
        plan.shots[index].reason = alt.reason
        plan.shots[index].selectedLabels = Array(alt.record.labels.prefix(4))
        plan.shots[index].frame = .auto
        plan.shots[index].cropX = 0
        plan.shots[index].cropY = 0
        plan.shots[index].zoom = 1
        plan.shots[index].isUserPicked = true
        PlanBuilder.applyBeatTiming(to: &plan, records: model.records)
        PlanBuilder.refreshYearRecap(&plan, recordsByID: model.records)
        onChanged()
    }

    private func removeShot() {
        guard plan.shots.count > 1, let index = plan.shots.firstIndex(where: { $0.id == shotID }) else { return }
        plan.shots.remove(at: index)
        PlanBuilder.refreshYearRecap(&plan, recordsByID: model.records)
        onChanged()
        dismiss()
    }
}
