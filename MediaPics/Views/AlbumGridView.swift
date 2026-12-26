import SwiftUI

struct ViewerRoute: Identifiable {
    let id = UUID()
    let albumID: String
    let startIndex: Int
}

/// One album: a live grid over the index with rename, delete and remix controls.
struct AlbumGridView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let albumID: String

    @State private var showRename = false
    @State private var showRemix = false
    @State private var showDelete = false
    @State private var showAdd = false
    @State private var showVideo = false
    @State private var isEditing = false
    @State private var viewer: ViewerRoute?
    @State private var remixPrompt = ""
    @State private var remixQuantity: AlbumQuantity = .defaultValue
    @State private var remixOrientation: AlbumOrientation = .any
    @State private var isSelecting = false
    @State private var selectedPhotoIDs: Set<String> = []
    @State private var suppressViewerTap = false
    @State private var showSelectionAdd = false
    @State private var showSelectionNew = false
    @State private var selectionBanner: String?

    private var album: Album? {
        model.albums.first { $0.id == albumID }
    }

    private var photos: [AlbumPhoto] {
        guard let album else { return [] }
        return model.albumPhotos(album)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.softBackground.ignoresSafeArea()
                if let album {
                    ScrollView {
                        VStack(alignment: .leading, spacing: Theme.Space.large) {
                            header(album)
                            if let fallback = album.fallbackLine, !fallback.isEmpty {
                                fallbackCard(fallback)
                            }
                            if isSelecting {
                                selectionBar
                            }
                            if let selectionBanner, !selectionBanner.isEmpty {
                                selectionNote(selectionBanner)
                            }
                            photoGrid
                        }
                        .padding(.horizontal, Theme.Space.screen)
                        .padding(.top, Theme.Space.small)
                        .padding(.bottom, 40)
                        .frame(maxWidth: Theme.Layout.maxContentWidth)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                } else {
                    Text("This album was removed.")
                        .font(Theme.TypeScale.bodyMedium)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .navigationTitle(album?.name ?? "Album")
            .navigationBarTitleDisplayMode(.inline)
            .task(id: albumID) {
                await model.refreshLiveAlbum(albumID: albumID)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close album") { dismiss() }
                        .font(Theme.TypeScale.headline)
                        .foregroundStyle(Theme.accent)
                        .accessibilityLabel("Close album")
                }
            }
            .sheet(isPresented: $showRename) {
                renameSheet
            }
            .sheet(isPresented: $showRemix) {
                remixSheet
            }
            .sheet(isPresented: $showAdd) {
                AddPhotosSheet(albumID: albumID)
                    .environmentObject(model)
            }
            .sheet(isPresented: $showVideo) {
                AlbumVideoSheet(albumID: albumID)
                    .environmentObject(model)
            }
            .sheet(isPresented: $showSelectionAdd) {
                AddSelectionToAlbumSheet(sourceAlbumID: albumID,
                                         photoIDs: selectedOrderedIDs) { name in
                    finishSelection(message: "Added \(selectedPhotoIDs.count) \(selectedPhotoIDs.count == 1 ? "photo" : "photos") to \(name).")
                }
                .environmentObject(model)
            }
            .sheet(isPresented: $showSelectionNew) {
                NewAlbumFromSelectionSheet(photoIDs: selectedOrderedIDs) { name in
                    finishSelection(message: "Made album “\(name)” with \(selectedPhotoIDs.count) \(selectedPhotoIDs.count == 1 ? "photo" : "photos").")
                }
                .environmentObject(model)
            }
            .confirmationDialog("Delete this album?", isPresented: $showDelete, titleVisibility: .visible) {
                Button("Delete album", role: .destructive) {
                    model.deleteAlbum(id: albumID)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The album is removed from Media Pics. Your photos stay in your photo library.")
            }
            .fullScreenCover(item: $viewer) { route in
                PhotoViewerView(albumID: route.albumID, startIndex: route.startIndex)
                    .environmentObject(model)
            }
        }
    }

    // MARK: - Header

    private func header(_ album: Album) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            VStack(alignment: .leading, spacing: 4) {
                Text(album.name)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("“\(album.prompt)”")
                    .font(Theme.TypeScale.bodyMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(album.understoodLine)
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Understood")
                    .accessibilityValue(album.understoodLine)
            }
            HStack(spacing: Theme.Space.tight) {
                BadgePill(text: album.countLine, systemImage: "photo.fill", tint: Theme.accent)
                BadgePill(text: album.orientation.label, systemImage: album.orientation.symbolName)
                if album.remixCount > 0 {
                    BadgePill(text: "Remixed \(album.remixCount)×", systemImage: "arrow.triangle.2.circlepath")
                }
                if let newIDs = album.newPhotoIDs, !newIDs.isEmpty {
                    Button {
                        model.dismissNewPhotos(albumID: albumID)
                    } label: {
                        HStack(spacing: 4) {
                            Text("\(newIDs.count) new")
                                .font(Theme.TypeScale.caption.weight(.semibold))
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Theme.accentSoft))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(newIDs.count) new, dismiss to keep the album as it was")
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                albumAction("Remix", symbol: "arrow.triangle.2.circlepath") {
                    remixPrompt = album.prompt
                    remixQuantity = album.quantity
                    remixOrientation = album.orientation
                    showRemix = true
                }
                albumAction("Video", symbol: "film") {
                    showVideo = true
                }
                albumAction("Add photos", symbol: "plus") {
                    showAdd = true
                }
                albumAction(isEditing ? "Done" : "Edit", symbol: isEditing ? "checkmark" : "slider.horizontal.3") {
                    isEditing.toggle()
                }
                albumAction("Rename", symbol: "pencil") {
                    remixPrompt = album.name
                    showRename = true
                }
                albumAction("Delete", symbol: "trash", tint: Theme.danger) {
                    showDelete = true
                }
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    private func albumAction(_ title: String, symbol: String, tint: Color = Theme.textPrimary, action: @escaping () -> Void) -> some View {
        HapticButton(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                Text(title)
                    .font(Theme.TypeScale.caption)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 48)
            .glassPanel(cornerRadius: Theme.Radius.control, shadow: false)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
        }
        .accessibilityLabel(title)
    }

    private func fallbackCard(_ line: String) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.tight) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.warning)
            Text(line)
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Closest set")
                .accessibilityValue(line)
        }
        .padding(Theme.Space.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.nested)
    }

    // MARK: - Grid

    private var photoGrid: some View {
        let items = photos
        return VStack(alignment: .leading, spacing: Theme.Space.small) {
            SectionHeader(title: isEditing ? "Edit album" : "Date and place order",
                          subtitle: items.isEmpty ? "No photos in this album yet."
                            : (isEditing ? "Drag a photo to reorder the story. Tap the star to change the cover. Tap minus to remove a photo."
                                         : "\(items.count) photos grouped by day and place. Tap any photo to open it full screen."))
            if isEditing || model.canUndoAlbumEdit(albumID) || model.removedPhotoCount(albumID) > 0 {
                editBar
            }
            if items.isEmpty {
                Text("Add photos or type a follow-up in Remix, or tag more photos, then try again.")
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(Theme.Space.card)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .solidCard()
            } else {
                let coverID = album.flatMap { model.albumCoverID($0) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, photo in
                        if isEditing {
                            photoCell(photo, index: index, isCover: coverID == photo.record.id)
                                .overlay(alignment: .topTrailing) {
                                    HStack(spacing: 2) {
                                        Button {
                                            model.setAlbumCover(albumID: albumID, photoID: photo.record.id)
                                        } label: {
                                            Image(systemName: coverID == photo.record.id ? "star.fill" : "star")
                                                .font(.system(size: 16, weight: .semibold))
                                                .foregroundStyle(Theme.warning)
                                                .background(Circle().fill(Theme.photoOverlayScrim))
                                                .frame(width: 34, height: 34)
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("Set cover photo \(index + 1)")
                                        Button {
                                            model.removePhotoFromAlbum(albumID: albumID, photoID: photo.record.id)
                                        } label: {
                                            Image(systemName: "minus.circle.fill")
                                                .font(.system(size: 20, weight: .semibold))
                                                .foregroundStyle(Theme.danger)
                                                .background(Circle().fill(Theme.photoOverlayScrim))
                                                .frame(width: 34, height: 34)
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("Remove photo \(index + 1)")
                                    }
                                    .padding(4)
                                }
                                .draggable(photo.record.id)
                                .dropDestination(for: String.self) { items, _ in
                                    guard let dragged = items.first else { return false }
                                    model.movePhotoInAlbum(albumID: albumID, photoID: dragged, toIndex: index)
                                    return true
                                }
                        } else {
                            let isSelected = isSelecting && selectedPhotoIDs.contains(photo.record.id)
                            Button {
                                if isSelecting {
                                    toggleSelection(photo.record.id)
                                } else if suppressViewerTap {
                                    suppressViewerTap = false
                                } else {
                                    viewer = ViewerRoute(albumID: albumID, startIndex: index)
                                }
                            } label: {
                                photoCell(photo, index: index, isCover: coverID == photo.record.id)
                                    .overlay(alignment: .topTrailing) {
                                        if isSelecting {
                                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                                .font(.system(size: 22, weight: .semibold))
                                                .foregroundStyle(isSelected ? Theme.accent : Theme.photoOverlayText)
                                                .background(Circle().fill(Theme.photoOverlayScrim))
                                                .padding(5)
                                        }
                                    }
                            }
                            .buttonStyle(PressableButtonStyle())
                            .accessibilityLabel(isSelecting ? (isSelected ? "Selected photo \(index + 1)" : "Select photo \(index + 1)") : "Photo \(index + 1)")
                            .accessibilityIdentifier("mediapics.albumPhoto.\(index + 1)")
                            .accessibilityValue(isSelecting ? (isSelected ? "Selected" : "Not selected") : photo.reason)
                            .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                                guard !isEditing && !isSelecting else { return }
                                suppressViewerTap = true
                                startSelection(photo.record.id)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                                    suppressViewerTap = false
                                }
                            })
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Multi-select

    private var selectedOrderedIDs: [String] {
        photos.filter { selectedPhotoIDs.contains($0.record.id) }.map(\.record.id)
    }

    private var otherAlbums: [Album] {
        model.albums.filter { $0.id != albumID }
    }

    private func startSelection(_ photoID: String) {
        guard !isEditing else { return }
        isSelecting = true
        selectedPhotoIDs = [photoID]
        selectionBanner = nil
    }

    private func toggleSelection(_ photoID: String) {
        if selectedPhotoIDs.contains(photoID) {
            selectedPhotoIDs.remove(photoID)
        } else {
            selectedPhotoIDs.insert(photoID)
        }
    }

    private func cancelSelection() {
        isSelecting = false
        selectedPhotoIDs = []
    }

    private func finishSelection(message: String) {
        isSelecting = false
        selectedPhotoIDs = []
        selectionBanner = message
    }

    private var selectionBar: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(spacing: Theme.Space.small) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.accent)
                Text("\(selectedPhotoIDs.count) selected")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityLabel("Selection count")
                    .accessibilityValue("\(selectedPhotoIDs.count) selected")
                    .accessibilityIdentifier("mediapics.selectionCount")
                Spacer(minLength: 8)
                Button("Cancel") {
                    cancelSelection()
                }
                .font(Theme.TypeScale.secondaryMedium)
                .foregroundStyle(Theme.textSecondary)
                .frame(minHeight: 40)
                .accessibilityLabel("Cancel selection")
                .accessibilityIdentifier("mediapics.selectionCancel")
            }
            Text("Tap more photos to add them. Tap a selected photo to take it out.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Theme.Space.tight) {
                Button {
                    showSelectionNew = true
                } label: {
                    Label("New album", systemImage: "plus.square.on.square")
                        .font(Theme.TypeScale.secondaryMedium)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 40)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.accent)
                .disabled(selectedPhotoIDs.isEmpty)
                .glassPanel(cornerRadius: Theme.Radius.control, shadow: false)
                .accessibilityLabel("New album")
                .accessibilityIdentifier("mediapics.selectionNewAlbum")
                Button {
                    showSelectionAdd = true
                } label: {
                    Label("Add to album", systemImage: "folder.badge.plus")
                        .font(Theme.TypeScale.secondaryMedium)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 40)
                }
                .buttonStyle(.plain)
                .foregroundStyle(otherAlbums.isEmpty ? Theme.textSecondary.opacity(0.5) : Theme.accent)
                .disabled(selectedPhotoIDs.isEmpty || otherAlbums.isEmpty)
                .glassPanel(cornerRadius: Theme.Radius.control, shadow: false)
                .accessibilityLabel("Add to album")
                .accessibilityIdentifier("mediapics.selectionAddToAlbum")
            }
        }
        .padding(Theme.Space.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.nested)
    }

    private func selectionNote(_ message: String) -> some View {
        HStack(spacing: Theme.Space.tight) {
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(Theme.success)
            Text(message)
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("mediapics.selectionBanner")
        }
        .padding(Theme.Space.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.nested)
    }

    /// Undo reverses the last edit and Restore removed brings back every photo taken
    /// out of this album. Both stay available after a relaunch because the album file
    /// stores the edit history and the exclusion list.
    private var editBar: some View {
        HStack(spacing: Theme.Space.tight) {
            let canUndo = model.canUndoAlbumEdit(albumID)
            let removed = model.removedPhotoCount(albumID)
            Button {
                model.undoAlbumEdit(albumID: albumID)
            } label: {
                Label("Undo", systemImage: "arrow.uturn.backward")
                    .font(Theme.TypeScale.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 40)
            }
            .buttonStyle(.plain)
            .foregroundStyle(canUndo ? Theme.textPrimary : Theme.textSecondary.opacity(0.5))
            .disabled(!canUndo)
            .glassPanel(cornerRadius: Theme.Radius.control, shadow: false)
            .accessibilityLabel("Undo")
            .accessibilityIdentifier("mediapics.albumUndo")
            Button {
                model.restoreRemovedPhotos(albumID: albumID)
            } label: {
                Label(removed > 0 ? "Restore removed (\(removed))" : "Restore removed", systemImage: "arrow.uturn.forward")
                    .font(Theme.TypeScale.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 40)
            }
            .buttonStyle(.plain)
            .foregroundStyle(removed > 0 ? Theme.accent : Theme.textSecondary.opacity(0.5))
            .disabled(removed == 0)
            .glassPanel(cornerRadius: Theme.Radius.control, shadow: false)
            .accessibilityLabel("Restore removed")
            .accessibilityIdentifier("mediapics.albumRestoreRemoved")
        }
    }

    private func photoCell(_ photo: AlbumPhoto, index: Int, isCover: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    PhotoThumbView(assetID: photo.record.id,
                                   pixelSize: CGSize(width: 500, height: 500),
                                   contentMode: .fill)
                }
                .clipped()
            HStack(spacing: 4) {
                Text("\(index + 1)")
                    .font(Theme.TypeScale.label)
                    .foregroundStyle(Theme.photoOverlayText)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.photoOverlayScrim))
                if isCover && !isEditing {
                    HStack(spacing: 2) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 8, weight: .semibold))
                        Text("Cover")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(Theme.photoOverlayText)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.photoOverlayScrim))
                    .accessibilityLabel("Cover photo")
                }
            }
            .padding(5)
        }
        .overlay(alignment: .bottomLeading) {
            if let caption = photo.caption, !caption.isEmpty {
                Text(caption)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.photoOverlayText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .padding(.horizontal, 5)
                    .padding(.top, 10)
                    .padding(.bottom, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        LinearGradient(colors: [Color.black.opacity(0.0), Color.black.opacity(0.68)],
                                       startPoint: .top, endPoint: .bottom)
                    )
                    .accessibilityLabel(caption)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.thumbnail, style: .continuous))
    }

    // MARK: - Rename sheet

    private var renameSheet: some View {
        NavigationStack {
            ZStack {
                Theme.softBackground.ignoresSafeArea()
                VStack(alignment: .leading, spacing: Theme.Space.medium) {
                    Text("Album name")
                        .font(Theme.TypeScale.label)
                        .foregroundStyle(Theme.textSecondary)
                    TextField("Album name", text: $remixPrompt)
                        .font(Theme.TypeScale.bodyMedium)
                        .foregroundStyle(Theme.textPrimary)
                        .padding(12)
                        .chipSurface(cornerRadius: Theme.Radius.control)
                        .accessibilityLabel("Album name")
                        .accessibilityIdentifier("mediapics.renameField")
                    PrimaryButton(title: "Save name", systemImage: "checkmark", isEnabled: !remixPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                        model.renameAlbum(id: albumID, to: remixPrompt)
                        showRename = false
                    }
                    .accessibilityLabel("Save name")
                    Spacer(minLength: 0)
                }
                .padding(Theme.Space.screen)
            }
            .navigationTitle("Rename album")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showRename = false }
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Remix sheet

    private var remixSheet: some View {
        NavigationStack {
            ZStack {
                Theme.softBackground.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.medium) {
                        Text("Write a new prompt. Media Pics rebuilds this album from your index as a live view. Your old album is not copied. For a follow-up like “more sunsets”, Media Pics keeps the album's photos and adds more that match.")
                            .font(Theme.TypeScale.secondary)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        TextField("30-50 photos of my 2026 year", text: $remixPrompt, axis: .vertical)
                            .font(Theme.TypeScale.bodyMedium)
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1...4)
                            .padding(12)
                            .chipSurface(cornerRadius: Theme.Radius.control)
                            .accessibilityLabel("Album prompt")
                            .accessibilityIdentifier("mediapics.remixPrompt")
                            .onChange(of: remixPrompt) { _, newValue in
                                let value = AlbumPromptParser.parse(newValue)
                                if let newQuantity = value.quantity { remixQuantity = newQuantity }
                                if let newOrientation = value.orientation { remixOrientation = newOrientation }
                            }
                        Text("QUANTITY")
                            .font(Theme.TypeScale.label)
                            .foregroundStyle(Theme.textSecondary)
                        FlowLayout(spacing: Theme.Space.tight, lineSpacing: Theme.Space.tight) {
                            ForEach(AlbumQuantity.presets, id: \.self) { preset in
                                GlassChip(title: preset.label, isSelected: remixQuantity == preset) {
                                    remixQuantity = preset
                                }
                                .accessibilityLabel(preset.label)
                            }
                        }
                        Text("ORIENTATION")
                            .font(Theme.TypeScale.label)
                            .foregroundStyle(Theme.textSecondary)
                        FlowLayout(spacing: Theme.Space.tight, lineSpacing: Theme.Space.tight) {
                            ForEach(AlbumOrientation.allCases) { option in
                                GlassChip(title: option.label, systemImage: option.symbolName, isSelected: remixOrientation == option) {
                                    remixOrientation = option
                                }
                                .accessibilityLabel(option.label)
                            }
                        }
                        PrimaryButton(title: model.isBuildingAlbum ? "Making your album..." : "Remix album",
                                      systemImage: "arrow.triangle.2.circlepath",
                                      isEnabled: !model.isBuildingAlbum && !remixPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                            let promptSnapshot = remixPrompt
                            let quantitySnapshot = remixQuantity
                            let orientationSnapshot = remixOrientation
                            Task {
                                let updated = await model.remixAlbum(id: albumID, prompt: promptSnapshot, quantity: quantitySnapshot, orientation: orientationSnapshot)
                                if updated != nil { showRemix = false }
                            }
                        }
                        .accessibilityLabel("Remix album")
                    }
                    .padding(Theme.Space.screen)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)
            }
            .navigationTitle("Remix album")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { showRemix = false }
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityLabel("Close")
                }
            }
        }
        .presentationDetents([.large])
    }
}
