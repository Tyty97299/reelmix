import SwiftUI
import Photos
import UIKit

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

/// Square-cropped thumbnail loader that fills whatever frame it is given.
struct EditorThumbView: View {
    let asset: PHAsset
    var pixelSize: CGSize = CGSize(width: 360, height: 450)
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                } else {
                    SkeletonBlock(cornerRadius: 0)
                }
            }
        }
        .task(id: asset.localIdentifier) {
            image = nil
            image = await PhotoLibraryService.thumbnail(for: asset, pixelSize: pixelSize)
        }
        .accessibilityHidden(true)
    }
}

struct ShotStripCell: View {
    let index: Int
    let shot: ReelShot
    let asset: PHAsset?
    let action: () -> Void

    var body: some View {
        HapticButton(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topLeading) {
                    Group {
                        if let asset {
                            EditorThumbView(asset: asset, pixelSize: CGSize(width: 300, height: 400))
                        } else {
                            SkeletonBlock(cornerRadius: 0)
                        }
                    }
                    .frame(width: 96, height: 128)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.thumbnail, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.thumbnail, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))

                    Text("\(index + 1)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.black.opacity(0.55)))
                        .padding(6)
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Image(systemName: shot.frame.symbolName)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(Color.black.opacity(0.5)))
                        }
                    }
                    .padding(6)
                    .frame(width: 96, height: 128)
                }
                Text(shot.reason)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(width: 96, alignment: .leading)
            }
        }
        .accessibilityLabel("Shot \(index + 1). \(shot.reason). \(shot.motion.label). Tap to edit.")
    }
}

struct AlternativeCard: View {
    let alt: SelectedPhoto
    let asset: PHAsset?
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            Group {
                if let asset {
                    EditorThumbView(asset: asset, pixelSize: CGSize(width: 360, height: 450))
                } else {
                    SkeletonBlock(cornerRadius: 0)
                }
            }
            .frame(height: 170)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.thumbnail, style: .continuous))
            Text(alt.reason)
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                GlassChip(title: actionTitle, systemImage: "plus.circle.fill", action: action)
                Spacer(minLength: 0)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard(cornerRadius: Theme.Radius.nested)
    }
}
