import SwiftUI

/// Adds more photos to an existing live album. The album still stores only photo IDs.
struct AddPhotosSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let albumID: String
    @State private var selected: Set<String> = []

    private var album: Album? {
        model.albums.first { $0.id == albumID }
    }

    private var candidates: [String] {
        guard let album else { return [] }
        return model.albumCandidateIDs(album)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.softBackground.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.medium) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Add photos")
                                .font(.system(.title2, design: .rounded, weight: .bold))
                                .foregroundStyle(Theme.textPrimary)
                                .accessibilityAddTraits(.isHeader)
                            Text(candidates.isEmpty
                                 ? "No more photos match this album yet. Tag more photos or try a follow-up in Remix."
                                 : "Tap photos to add them to this live album. \(candidates.count) matching photos are not in the album yet.")
                                .font(Theme.TypeScale.secondary)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if !candidates.isEmpty {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                                ForEach(Array(candidates.enumerated()), id: \.element) { index, id in
                                    Button {
                                        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
                                    } label: {
                                        ZStack(alignment: .topTrailing) {
                                            PhotoThumbView(assetID: id,
                                                           pixelSize: CGSize(width: 400, height: 400),
                                                           contentMode: .fill)
                                                .aspectRatio(1, contentMode: .fit)
                                                .frame(maxWidth: .infinity)
                                                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.thumbnail, style: .continuous))
                                            Image(systemName: selected.contains(id) ? "checkmark.circle.fill" : "plus.circle")
                                                .font(.system(size: 22, weight: .semibold))
                                                .foregroundStyle(selected.contains(id) ? Theme.accent : Theme.photoOverlayText)
                                                .background(Circle().fill(Theme.photoOverlayScrim))
                                                .padding(6)
                                        }
                                    }
                                    .buttonStyle(PressableButtonStyle())
                                    .accessibilityLabel("Add photo \(index + 1)")
                                    .accessibilityValue(selected.contains(id) ? "Selected" : "Not selected")
                                }
                            }
                        }
                        PrimaryButton(title: selected.isEmpty ? "Add photos" : "Add \(selected.count) photos",
                                      systemImage: "plus",
                                      isEnabled: !selected.isEmpty && album != nil) {
                            let chosen = Array(selected)
                            model.addPhotosToAlbum(albumID: albumID, photoIDs: chosen)
                            dismiss()
                        }
                        .accessibilityLabel("Add selected photos")
                    }
                    .padding(Theme.Space.screen)
                    .frame(maxWidth: Theme.Layout.maxContentWidth)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Add photos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityLabel("Close")
                }
            }
        }
        .presentationDetents([.large])
    }
}
