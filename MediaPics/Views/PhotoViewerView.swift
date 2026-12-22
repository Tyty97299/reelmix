import SwiftUI

/// Full-screen viewer for one album. Swipe left or right to move through the story.
struct PhotoViewerView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let albumID: String
    @State private var index: Int

    init(albumID: String, startIndex: Int) {
        self.albumID = albumID
        _index = State(initialValue: max(0, startIndex))
    }

    private var album: Album? {
        model.albums.first { $0.id == albumID }
    }

    private var photos: [AlbumPhoto] {
        guard let album else { return [] }
        return model.albumPhotos(album)
    }

    private var safeIndex: Int {
        guard !photos.isEmpty else { return 0 }
        return min(max(index, 0), photos.count - 1)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if photos.isEmpty {
                Text("No photos in this album.")
                    .font(Theme.TypeScale.bodyMedium)
                    .foregroundStyle(.white)
            } else {
                TabView(selection: $index) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { position, photo in
                        ZStack {
                            PhotoThumbView(assetID: photo.record.id,
                                           pixelSize: CGSize(width: 1800, height: 1800),
                                           contentMode: .fit,
                                           backgroundColor: .black)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .tag(position)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Photo \(position + 1) of \(photos.count)")
                        .accessibilityValue(photo.reason)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }

            VStack(spacing: 0) {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "xmark")
                                .font(.system(size: 13, weight: .bold))
                            Text("Close viewer")
                                .font(Theme.TypeScale.secondaryMedium)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(Theme.photoOverlayScrim))
                        .glassPanel(cornerRadius: Theme.Radius.pill, shadow: false)
                    }
                    .accessibilityLabel("Close viewer")
                    Spacer()
                }
                .padding(.horizontal, Theme.Space.medium)
                .padding(.top, Theme.Space.tight)
                Spacer()
                if !photos.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(safeIndex + 1) of \(photos.count)")
                            .font(Theme.TypeScale.figure(.subheadline))
                            .foregroundStyle(.white)
                            .accessibilityLabel("Photo position")
                            .accessibilityValue("\(safeIndex + 1) of \(photos.count)")
                        Text(photos[safeIndex].reason)
                            .font(Theme.TypeScale.caption)
                            .foregroundStyle(.white.opacity(0.85))
                            .fixedSize(horizontal: false, vertical: true)
                        if let date = photos[safeIndex].record.creationDate {
                            Text(FormatText.day(date))
                                .font(Theme.TypeScale.caption)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    .padding(.horizontal, Theme.Space.medium)
                    .padding(.vertical, Theme.Space.small)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.photoOverlayScrim)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.nested, style: .continuous))
                    .padding(.horizontal, Theme.Space.medium)
                    .padding(.bottom, Theme.Space.large)
                }
            }
        }
        .statusBarHidden(true)
        .onAppear {
            let count = photos.count
            if count > 0 { index = min(max(index, 0), count - 1) }
        }
    }
}
