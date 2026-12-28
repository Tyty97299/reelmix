import SwiftUI
import Photos

struct AlbumRoute: Identifiable, Equatable {
    let id: String
}

/// The albums gallery: the live tagging gate, the prompt box with the QUANTITY and
/// ORIENTATION controls next to it, and every saved album as a live view.
struct AlbumsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var prompt = ""
    @State private var quantity: AlbumQuantity = .defaultValue
    @State private var orientation: AlbumOrientation = .any
    @State private var openAlbum: AlbumRoute?

    private var parsed: AlbumPromptParse {
        AlbumPromptParser.parse(prompt)
    }

    private var canBuild: Bool {
        model.gateAllowsAlbum && !model.isBuildingAlbum && !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.softBackground.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.large) {
                        header
                        if !model.authorizedForLibrary {
                            permissionCard
                        }
                        indexGateCard
                        composerCard
                        if let note = model.buildNote, !note.isEmpty {
                            noteCard(note)
                        }
                        albumsSection
                        PeopleSectionView()
                    }
                    .padding(.horizontal, Theme.Space.screen)
                    .padding(.top, Theme.Space.medium)
                    .padding(.bottom, 120)
                    .frame(maxWidth: Theme.Layout.maxContentWidth)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)
            }
            .navigationBarHidden(true)
            .fullScreenCover(item: $openAlbum) { route in
                AlbumGridView(albumID: route.id)
                    .environmentObject(model)
            }
            .onChange(of: openAlbum) { oldValue, newValue in
                if oldValue != nil && newValue == nil {
                    Task { await model.reloadAlbumsFromStore() }
                }
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Media Pics")
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Type a prompt. Media Pics builds a real photo album from your own photos.")
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            EmptyStateView(symbol: "photo.on.rectangle.angled",
                           sentence: model.authStatus == .notDetermined
                                ? "Media Pics needs photo access to tag your photos on this iPhone."
                                : "Photo access is off. Turn it on in Settings to tag your photos and build albums.",
                           buttonTitle: model.authStatus == .notDetermined ? "Allow Photo Access" : "Open Settings") {
                if model.authStatus == .notDetermined {
                    model.requestPhotoAccess()
                } else {
                    model.openSettings()
                }
            }
        }
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    // MARK: - Index gate card

    private var indexGateCard: some View {
        let progress = model.taggingProgress
        return VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(alignment: .top, spacing: Theme.Space.small) {
                Image(systemName: progress.isComplete ? "checkmark.seal.fill" : "tag.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(progress.isComplete ? Theme.success : Theme.accent)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(progress.isComplete ? Theme.success.opacity(0.14) : Theme.accentSoft))
                VStack(alignment: .leading, spacing: 3) {
                    Text(progress.isComplete ? "All photos tagged" : "Tagging photos")
                        .font(Theme.TypeScale.label)
                        .foregroundStyle(Theme.textSecondary)
                    Text(progress.progressLine)
                        .font(Theme.TypeScale.figure(.headline))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(progress.progressLine)
                    if let etaLine = progress.etaLine {
                        Text(etaLine)
                            .font(Theme.TypeScale.secondary)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer(minLength: 8)
                if model.isScanning {
                    BadgePill(text: "Tagging", systemImage: "sparkles", tint: Theme.accent)
                }
            }
            GlassProgressBar(value: progress.fraction, height: 10)
            HStack(spacing: Theme.Space.small) {
                if progress.isComplete {
                    Text("The AI album button is ready.")
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let reason = model.gateReason {
                    Text(reason)
                        .font(Theme.TypeScale.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if !progress.isComplete {
                    Button("View tagging") { model.showScan = true }
                        .font(Theme.TypeScale.captionMedium)
                        .foregroundStyle(Theme.accent)
                        .accessibilityLabel("View tagging")
                }
            }
            if let line = model.scanUpdate?.lastTagLine, !line.isEmpty, !progress.isComplete {
                Text("Just tagged: \(line)")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    // MARK: - Prompt composer

    private var composerCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            SectionHeader(title: "Make an album", subtitle: "Say what you want, then tap AI album.")
            promptField
            if !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("Understood: \(AlbumBuilder.understoodLine(parse: parsed, quantity: quantity, orientation: orientation))")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Understood")
                    .accessibilityValue(AlbumBuilder.understoodLine(parse: parsed, quantity: quantity, orientation: orientation))
            }
            quantityControl
            orientationControl
            PrimaryButton(title: model.isBuildingAlbum ? "Making your album..." : "AI album",
                          systemImage: "sparkles",
                          isEnabled: canBuild) {
                makeAlbum()
            }
            .accessibilityLabel("AI album")
            .accessibilityIdentifier("mediapics.aiAlbum")
            if let reason = model.gateReason {
                Text(reason)
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Album gate")
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    private var promptField: some View {
        HStack(alignment: .top, spacing: Theme.Space.tight) {
            TextField("30-50 photos of my 2026 year", text: $prompt, axis: .vertical)
                .font(Theme.TypeScale.bodyMedium)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...4)
                .padding(12)
                .accessibilityLabel("Album prompt")
                .accessibilityIdentifier("mediapics.prompt")
            if !prompt.isEmpty {
                Button {
                    prompt = ""
                    quantity = .defaultValue
                    orientation = .any
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Clear prompt")
            }
        }
        .padding(.horizontal, 4)
        .chipSurface(cornerRadius: Theme.Radius.control)
        .onChange(of: prompt) { _, newValue in
            let value = AlbumPromptParser.parse(newValue)
            if let newQuantity = value.quantity { quantity = newQuantity }
            if let newOrientation = value.orientation { orientation = newOrientation }
        }
    }

    private var quantityControl: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("QUANTITY")
                .font(Theme.TypeScale.label)
                .foregroundStyle(Theme.textSecondary)
                .accessibilityLabel("QUANTITY")
            FlowLayout(spacing: Theme.Space.tight, lineSpacing: Theme.Space.tight) {
                ForEach(AlbumQuantity.presets, id: \.self) { preset in
                    GlassChip(title: preset.label,
                              systemImage: "photo.on.rectangle",
                              isSelected: quantity == preset) {
                        quantity = preset
                    }
                    .accessibilityLabel(preset.label)
                }
            }
        }
    }

    private var orientationControl: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("ORIENTATION")
                .font(Theme.TypeScale.label)
                .foregroundStyle(Theme.textSecondary)
                .accessibilityLabel("ORIENTATION")
            FlowLayout(spacing: Theme.Space.tight, lineSpacing: Theme.Space.tight) {
                ForEach(AlbumOrientation.allCases) { option in
                    GlassChip(title: option.label,
                              systemImage: option.symbolName,
                              isSelected: orientation == option) {
                        orientation = option
                    }
                    .accessibilityLabel(option.label)
                }
            }
        }
    }

    @ViewBuilder
    private func noteCard(_ note: String) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.tight) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.accent)
            Text(note)
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Theme.Space.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.nested)
    }

    // MARK: - Albums

    private var albumsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                Text("Your albums")
                    .font(Theme.TypeScale.section)
                    .foregroundStyle(Theme.textPrimary)
                Text(model.albums.isEmpty ? "No albums yet." : "\(model.albums.count) live albums over your photo index.")
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Album count")
                    .accessibilityValue(model.albums.isEmpty ? "0 albums" : "\(model.albums.count) albums")
                    .accessibilityIdentifier("mediapics.albumCount")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if model.albums.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Space.tight) {
                    Text("Nothing here yet")
                        .font(Theme.TypeScale.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Text("Type a prompt like “make an album of 30-50 pictures of my 2026 year” and tap AI album. Your album appears here as a live view over your photos.")
                        .font(Theme.TypeScale.secondary)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(Theme.Space.card)
                .frame(maxWidth: .infinity, alignment: .leading)
                .solidCard()
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.gutter), GridItem(.flexible(), spacing: Theme.Space.gutter)], spacing: Theme.Space.gutter) {
                    ForEach(model.albums) { album in
                        Button {
                            openAlbum = AlbumRoute(id: album.id)
                        } label: {
                            albumCard(album)
                        }
                        .buttonStyle(PressableButtonStyle())
                        .accessibilityLabel("\(album.name), \(model.albumPhotos(album).count) photos")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func albumCard(_ album: Album) -> some View {
        let photos = model.albumPhotos(album)
        return VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                if let coverID = model.albumCoverID(album) {
                    PhotoThumbView(assetID: coverID, pixelSize: CGSize(width: 700, height: 700), contentMode: .fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: 150)
                } else {
                    SkeletonBlock(cornerRadius: 0, soft: true).frame(height: 150)
                }
                Text("\(photos.count) photos")
                    .font(Theme.TypeScale.label)
                    .foregroundStyle(Theme.photoOverlayText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.photoOverlayScrim))
                    .padding(8)
            }
            .frame(height: 150)
            .clipped()
            VStack(alignment: .leading, spacing: 3) {
                Text(album.name)
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(album.quantity.label + " · " + album.orientation.label)
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            .padding(Theme.Space.small)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface.opacity(0.6))
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.nested, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.nested, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
    }

    // MARK: - Actions

    private func makeAlbum() {
        let promptSnapshot = prompt
        let quantitySnapshot = quantity
        let orientationSnapshot = orientation
        Task {
            let id = await model.createAlbum(prompt: promptSnapshot, quantity: quantitySnapshot, orientation: orientationSnapshot)
            if let id {
                prompt = ""
                quantity = .defaultValue
                orientation = .any
                openAlbum = AlbumRoute(id: id)
            }
        }
    }
}
