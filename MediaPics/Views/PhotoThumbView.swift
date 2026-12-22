import SwiftUI
import Photos
import UIKit

/// One photo from the photo library, loaded on demand. Albums never copy photos,
/// so every thumbnail and every full-screen photo is the real photo from Photos.
struct PhotoThumbView: View {
    let assetID: String
    var pixelSize: CGSize = CGSize(width: 600, height: 600)
    var contentMode: ContentMode = .fill
    var backgroundColor: Color = Theme.surface

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            backgroundColor
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                SkeletonBlock(cornerRadius: 0, soft: true)
            }
        }
        .clipped()
        .task(id: assetID) {
            await load()
        }
    }

    @MainActor
    private func load() async {
        image = nil
        guard let asset = PhotoLibraryService.fetchAssetMap(ids: [assetID])[assetID] else { return }
        let loaded = await PhotoLibraryService.thumbnail(for: asset, pixelSize: pixelSize)
        if Task.isCancelled { return }
        image = loaded
    }
}
