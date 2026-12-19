import Foundation
import Photos
import UIKit
import UniformTypeIdentifiers
import ImageIO

/// All PhotoKit access goes through here. Access is requested only from live UI.
enum PhotoLibraryService {
    static let imageManager = PHCachingImageManager()

    static var readStatus: PHAuthorizationStatus { PHPhotoLibrary.authorizationStatus(for: .readWrite) }
    static var addStatus: PHAuthorizationStatus { PHPhotoLibrary.authorizationStatus(for: .addOnly) }

    static func requestReadAccess() async -> PHAuthorizationStatus {
        await withCheckedContinuation { continuation in
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                continuation.resume(returning: status)
            }
        }
    }

    static func requestAddAccess() async -> PHAuthorizationStatus {
        await withCheckedContinuation { continuation in
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                continuation.resume(returning: status)
            }
        }
    }

    // MARK: - Fetch

    static func fetchAllAssets() -> [PHAsset] {
        // UI tests launch with -reelmix.emptyLibrary to exercise the empty-library
        // states: a fresh iOS simulator still ships with a few built-in sample photos.
        if ProcessInfo.processInfo.arguments.contains("-reelmix.emptyLibrary") { return [] }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.includeHiddenAssets = false
        let result = PHAsset.fetchAssets(with: options)
        var assets: [PHAsset] = []
        result.enumerateObjects { asset, _, _ in assets.append(asset) }
        return assets
    }

    static func fetchAssetMap(ids: [String]) -> [String: PHAsset] {
        guard !ids.isEmpty else { return [:] }
        var map: [String: PHAsset] = [:]
        let result = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        result.enumerateObjects { asset, _, _ in map[asset.localIdentifier] = asset }
        return map
    }

    // MARK: - Images

    /// Preview-sized thumbnail for the gallery and strips.
    static func thumbnail(for asset: PHAsset, pixelSize: CGSize) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.resizeMode = .fast
            options.isNetworkAccessAllowed = false
            imageManager.requestImage(for: asset, targetSize: pixelSize, contentMode: .aspectFill, options: options) { image, info in
                if (info?[PHImageCancelledKey] as? Bool) == true || info?[PHImageErrorKey] != nil {
                    continuation.resume(returning: nil)
                } else {
                    continuation.resume(returning: image)
                }
            }
        }
    }

    /// Full image for the renderer. Target size keeps decoded bitmaps bounded.
    static func renderImage(for asset: PHAsset, maxPixelSize: CGFloat = 2400) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.resizeMode = .exact
            options.isNetworkAccessAllowed = false
            let size = CGSize(width: maxPixelSize, height: maxPixelSize)
            imageManager.requestImage(for: asset, targetSize: size, contentMode: .aspectFit, options: options) { image, info in
                if (info?[PHImageCancelledKey] as? Bool) == true || info?[PHImageErrorKey] != nil {
                    continuation.resume(returning: nil)
                } else {
                    continuation.resume(returning: image)
                }
            }
        }
    }

    static func imageData(for asset: PHAsset) async -> (data: Data, uti: String?, orientation: CGImagePropertyOrientation)? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.version = .current
            options.isNetworkAccessAllowed = false
            imageManager.requestImageDataAndOrientation(for: asset, options: options) { data, uti, orientation, info in
                if let data, (info?[PHImageCancelledKey] as? Bool) != true, info?[PHImageErrorKey] == nil {
                    continuation.resume(returning: (data, uti, orientation))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    // MARK: - Screenshots via UTType

    /// PhotoKit's screenshot subtype is the main signal. For saved PNGs that lose the subtype,
    /// a PNG with screen proportions and a real Vision utility flag also counts as a screenshot.
    static func isScreenshot(asset: PHAsset, dataUTI: String?, isUtility: Bool) -> Bool {
        if asset.mediaSubtypes.contains(.photoScreenshot) { return true }
        guard let dataUTI, let type = UTType(dataUTI) else { return false }
        guard type.conforms(to: .png), isUtility, asset.pixelWidth >= 640, asset.pixelHeight >= 640 else { return false }
        let ratio = Double(asset.pixelWidth) / Double(max(1, asset.pixelHeight))
        let screenShaped = (ratio > 0.43 && ratio < 0.49) || (ratio > 0.73 && ratio < 0.78) || (ratio > 0.55 && ratio < 0.60)
        return screenShaped
    }

    // MARK: - Limited access and Settings

    @MainActor
    static func presentLimitedPicker() {
        guard let controller = topViewController() else { return }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: controller)
    }

    @MainActor
    static func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    @MainActor
    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var controller = window?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }

    // MARK: - Save video

    static func saveVideo(at url: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }, completionHandler: { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: error ?? NSError(domain: "ReelMix", code: 1, userInfo: [NSLocalizedDescriptionKey: "Photos did not accept the video."]))
                }
            })
        }
    }
}

/// Watches the library so new or changed photos start an incremental scan.
final class LibraryChangeObserver: NSObject, PHPhotoLibraryChangeObserver {
    var onChange: (() -> Void)?

    func photoLibraryDidChange(_ changeInstance: PHChange) {
        DispatchQueue.main.async { [weak self] in self?.onChange?() }
    }
}
