import SwiftUI

/// Sheet for adding gallery-selected photos to another existing album. Every chosen
/// photo is pinned by `AlbumEditor.adding`, so a later remix never drops it.
struct AddSelectionToAlbumSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let sourceAlbumID: String
    let photoIDs: [String]
    let onAdded: (String) -> Void

    private var targets: [Album] {
        model.albums.filter { $0.id != sourceAlbumID }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.softBackground.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.medium) {
                        Text("\(photoIDs.count) selected \(photoIDs.count == 1 ? "photo" : "photos")")
                            .font(Theme.TypeScale.headline)
                            .foregroundStyle(Theme.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Text("Pick an album to add the selection to. Hand-picked photos stay in the album, even after a remix.")
                            .font(Theme.TypeScale.secondary)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if targets.isEmpty {
                            Text("There is no other album yet. Make a new album from this selection instead.")
                                .font(Theme.TypeScale.secondary)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(Theme.Space.card)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .solidCard()
                        } else {
                            VStack(spacing: Theme.Space.tight) {
                                ForEach(targets) { album in
                                    Button {
                                        let ids = photoIDs
                                        model.addPhotosToAlbum(albumID: album.id, photoIDs: ids)
                                        let name = album.name
                                        dismiss()
                                        onAdded(name)
                                    } label: {
                                        HStack(spacing: Theme.Space.small) {
                                            Image(systemName: "rectangle.stack.fill")
                                                .foregroundStyle(Theme.accent)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(album.name)
                                                    .font(Theme.TypeScale.bodyMedium)
                                                    .foregroundStyle(Theme.textPrimary)
                                                Text("\(album.assetIDs.count) photos")
                                                    .font(Theme.TypeScale.caption)
                                                    .foregroundStyle(Theme.textSecondary)
                                            }
                                            Spacer(minLength: 4)
                                            Image(systemName: "plus.circle.fill")
                                                .foregroundStyle(Theme.accent)
                                        }
                                        .padding(Theme.Space.small)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .glassPanel(cornerRadius: Theme.Radius.control, shadow: false)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Add to \(album.name)")
                                    .accessibilityIdentifier("mediapics.selectionTarget.\(album.id)")
                                }
                            }
                        }
                    }
                    .padding(Theme.Space.screen)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Add to album")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityLabel("Close add to album")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Sheet for making a new album from the gallery selection. All chosen photos are
/// pinned in the new album so a later remix never drops a hand-picked photo.
struct NewAlbumFromSelectionSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let photoIDs: [String]
    let onCreated: (String) -> Void

    @State private var name = ""

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.softBackground.ignoresSafeArea()
                VStack(alignment: .leading, spacing: Theme.Space.medium) {
                    Text("New album from \(photoIDs.count) \(photoIDs.count == 1 ? "photo" : "photos")")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("Only the selected photos go into this album. They are pinned, so a later remix keeps them.")
                        .font(Theme.TypeScale.secondary)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    TextField("Album name", text: $name)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .font(Theme.TypeScale.bodyMedium)
                        .foregroundStyle(Theme.textPrimary)
                        .padding(12)
                        .chipSurface(cornerRadius: Theme.Radius.control)
                        .accessibilityLabel("Album name")
                        .accessibilityIdentifier("mediapics.selectionAlbumName")
                    PrimaryButton(title: "Create album",
                                  systemImage: "plus.square.on.square",
                                  isEnabled: !trimmedName.isEmpty && !photoIDs.isEmpty) {
                        let chosen = photoIDs
                        let title = trimmedName
                        if let id = model.createAlbumFromSelection(photoIDs: chosen, name: title) {
                            dismiss()
                            onCreated(title)
                            _ = id
                        }
                    }
                    .accessibilityLabel("Create album")
                    .accessibilityIdentifier("mediapics.selectionCreateAlbum")
                    Spacer(minLength: 0)
                }
                .padding(Theme.Space.screen)
            }
            .navigationTitle("New album")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityLabel("Cancel new album")
                }
            }
        }
        .presentationDetents([.medium])
    }
}
