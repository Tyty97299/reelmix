import Foundation
import AVFoundation
import UIKit
import Photos
import CoreGraphics

/// The three album video looks. Slow zoom is the default; soft crossfade blends each
/// photo into the next; hard cut switches at the photo boundary. Every video is silent.
enum AlbumVideoLook: String, Codable, CaseIterable, Identifiable, Sendable {
    case slowZoom
    case softCrossfade
    case hardCut

    var id: String { rawValue }

    var label: String {
        switch self {
        case .slowZoom: return "Slow zoom"
        case .softCrossfade: return "Soft crossfade"
        case .hardCut: return "Hard cut"
        }
    }

    var symbolName: String {
        switch self {
        case .slowZoom: return "plus.magnifyingglass"
        case .softCrossfade: return "square.on.square.dashed"
        case .hardCut: return "scissors"
        }
    }
}

/// Export frame size. Both are 1080 wide: portrait is 1080 x 1920, square is 1080 x 1080.
enum AlbumVideoSize: String, Codable, CaseIterable, Identifiable, Sendable {
    case portrait1080
    case square1080

    var id: String { rawValue }

    var pixelWidth: Int { 1080 }

    var pixelHeight: Int {
        switch self {
        case .portrait1080: return 1920
        case .square1080: return 1080
        }
    }

    var width: Int { pixelWidth }
    var height: Int { pixelHeight }

    var label: String {
        switch self {
        case .portrait1080: return "1080 x 1920"
        case .square1080: return "1080 x 1080"
        }
    }

    var detail: String {
        switch self {
        case .portrait1080: return "Vertical"
        case .square1080: return "Square"
        }
    }
}

/// Settings for one album video export. The per-photo length is always clamped to
/// 1.5...5 seconds; the defaults are slow zoom, 3 seconds and 1080 x 1920.
struct AlbumVideoSettings: Codable, Hashable, Sendable {
    static let minSecondsPerPhoto: Double = 1.5
    static let maxSecondsPerPhoto: Double = 5.0
    static let defaultSecondsPerPhoto: Double = 3.0
    static let zoomAmount: Double = 0.08
    static let crossfadeSeconds: Double = 0.6

    var look: AlbumVideoLook
    var secondsPerPhoto: Double
    var size: AlbumVideoSize

    init(look: AlbumVideoLook = .slowZoom,
         secondsPerPhoto: Double = AlbumVideoSettings.defaultSecondsPerPhoto,
         size: AlbumVideoSize = .portrait1080) {
        self.look = look
        self.secondsPerPhoto = AlbumVideoSettings.clampedSeconds(secondsPerPhoto)
        self.size = size
    }

    static func clampedSeconds(_ value: Double) -> Double {
        min(max(value, minSecondsPerPhoto), maxSecondsPerPhoto)
    }

    var safeSecondsPerPhoto: Double {
        AlbumVideoSettings.clampedSeconds(secondsPerPhoto)
    }

    var durationLine: String {
        String(format: "%.1f s per photo · %@", safeSecondsPerPhoto, look.label)
    }
}

/// What one output frame shows: the primary photo, an optional crossfade photo over it,
/// and the slow zoom scale for each. Keeping this pure makes the timeline testable for
/// 1, 20 and 200 photos without rendering.
struct AlbumVideoFrameState: Equatable, Sendable {
    let primaryIndex: Int
    let secondaryIndex: Int?
    let secondaryAlpha: Double
    let primaryZoom: Double
    let secondaryZoom: Double
}

/// The exact frame timeline for one album video: 30 fps, silent, every photo shown for
/// the chosen per-photo length. First frame is the first photo at full opacity and the
/// last frame is the last photo at full opacity.
struct AlbumVideoTimeline: Equatable, Sendable {
    static let framesPerSecond: Int32 = 30

    let photoCount: Int
    let secondsPerPhoto: Double
    let look: AlbumVideoLook
    let framesPerSecond: Int32

    init(photoCount: Int, settings: AlbumVideoSettings, framesPerSecond: Int32 = AlbumVideoTimeline.framesPerSecond) {
        self.photoCount = max(0, photoCount)
        self.secondsPerPhoto = settings.safeSecondsPerPhoto
        self.look = settings.look
        self.framesPerSecond = max(1, framesPerSecond)
    }

    var totalDuration: Double {
        Double(photoCount) * secondsPerPhoto
    }

    var totalFrames: Int {
        Int((totalDuration * Double(framesPerSecond)).rounded())
    }

    var transitionDuration: Double {
        guard look == .softCrossfade, photoCount > 1 else { return 0 }
        return min(AlbumVideoSettings.crossfadeSeconds, secondsPerPhoto * 0.3)
    }

    static func smoothStep(_ value: Double) -> Double {
        let t = min(1.0, max(0.0, value))
        return t * t * (3.0 - 2.0 * t)
    }

    func frameState(atFrame frame: Int) -> AlbumVideoFrameState {
        guard photoCount > 0 else {
            return AlbumVideoFrameState(primaryIndex: 0, secondaryIndex: nil, secondaryAlpha: 0, primaryZoom: 1, secondaryZoom: 1)
        }
        let clampedFrame = min(max(frame, 0), max(0, totalFrames - 1))
        let time = Double(clampedFrame) / Double(framesPerSecond)
        let rawIndex = Int(time / secondsPerPhoto)
        let index = min(photoCount - 1, max(0, rawIndex))
        let local = max(0, min(secondsPerPhoto, time - Double(index) * secondsPerPhoto))
        let progress = secondsPerPhoto > 0 ? local / secondsPerPhoto : 0
        let eased = AlbumVideoTimeline.smoothStep(progress)
        let primaryZoom = 1.0 + AlbumVideoSettings.zoomAmount * eased

        var secondaryIndex: Int? = nil
        var secondaryAlpha = 0.0
        var secondaryZoom = 1.0
        if look == .softCrossfade, index + 1 < photoCount {
            let fade = transitionDuration
            if fade > 0 {
                let fadeStart = secondsPerPhoto - fade
                if local >= fadeStart {
                    let fadeProgress = min(1.0, max(0.0, (local - fadeStart) / fade))
                    secondaryIndex = index + 1
                    secondaryAlpha = AlbumVideoTimeline.smoothStep(fadeProgress)
                    secondaryZoom = 1.0
                }
            }
        }
        return AlbumVideoFrameState(primaryIndex: index,
                                    secondaryIndex: secondaryIndex,
                                    secondaryAlpha: secondaryAlpha,
                                    primaryZoom: primaryZoom,
                                    secondaryZoom: secondaryZoom)
    }
}

/// The export plan for an album: input photo ids, output size, duration and frame count.
struct AlbumVideoPlan: Equatable, Sendable {
    let assetIDs: [String]
    let settings: AlbumVideoSettings
    let timeline: AlbumVideoTimeline

    init(assetIDs: [String], settings: AlbumVideoSettings) {
        self.assetIDs = assetIDs
        self.settings = settings
        self.timeline = AlbumVideoTimeline(photoCount: assetIDs.count, settings: settings)
    }

    var width: Int { settings.size.pixelWidth }
    var height: Int { settings.size.pixelHeight }
    var durationSeconds: Double { timeline.totalDuration }
    var totalFrames: Int { timeline.totalFrames }
    var isEmpty: Bool { assetIDs.isEmpty }
}

enum AlbumVideoExportError: LocalizedError, Equatable {
    case emptyAlbum
    case photoPermissionDenied
    case imageUnavailable
    case writerFailed(String)
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .emptyAlbum:
            return "Add at least one photo before you export a video."
        case .photoPermissionDenied:
            return "Photo access is denied. Allow Media Pics to add photos in Settings, then try again."
        case .imageUnavailable:
            return "One of the album photos could not be loaded. Try again."
        case .writerFailed(let detail):
            return "The video could not be made. \(detail)"
        case .saveFailed(let detail):
            return "The video was made but could not be saved to Photos. \(detail)"
        }
    }
}

/// Renders the album video to a silent H.264 MP4 in the app's temporary folder.
/// Frames are drawn one at a time and appended through AVAssetWriter, so start and
/// end are clean, the zoom moves smoothly, and memory stays bounded for 200 photos.
enum AlbumVideoExporter {
    private final class ImageLoader {
        let assetIDs: [String]
        let assets: [String: PHAsset]
        let maxPixelSize: CGFloat
        var cache: [Int: CGImage] = [:]

        init(assetIDs: [String], assets: [String: PHAsset], maxPixelSize: CGFloat) {
            self.assetIDs = assetIDs
            self.assets = assets
            self.maxPixelSize = maxPixelSize
        }

        func image(at index: Int) async -> CGImage? {
            guard index >= 0, index < assetIDs.count else { return nil }
            if let cached = cache[index] { return cached }
            let id = assetIDs[index]
            guard let asset = assets[id] else { return nil }
            guard let uiImage = await PhotoLibraryService.renderImage(for: asset, maxPixelSize: maxPixelSize) else { return nil }
            guard let cgImage = AlbumVideoExporter.normalizedCGImage(uiImage) else { return nil }
            cache[index] = cgImage
            for key in Array(cache.keys) where abs(key - index) > 1 {
                cache.removeValue(forKey: key)
            }
            return cgImage
        }
    }

    static func normalizedCGImage(_ image: UIImage) -> CGImage? {
        if image.imageOrientation == .up, let cg = image.cgImage { return cg }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
        let normalized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
        return normalized.cgImage
    }

    /// Exports the album to a temporary MP4 and reports progress from 0 to 1.
    static func export(assetIDs: [String],
                       settings: AlbumVideoSettings,
                       progress: @escaping @Sendable (Double) async -> Void) async throws -> URL {
        let plan = AlbumVideoPlan(assetIDs: assetIDs, settings: settings)
        guard !plan.isEmpty else { throw AlbumVideoExportError.emptyAlbum }
        let timeline = plan.timeline
        let totalFrames = timeline.totalFrames
        guard totalFrames > 0 else { throw AlbumVideoExportError.emptyAlbum }

        let assetMap = PhotoLibraryService.fetchAssetMap(ids: assetIDs)
        let loader = ImageLoader(assetIDs: assetIDs,
                                 assets: assetMap,
                                 maxPixelSize: CGFloat(max(plan.width, plan.height)))
        guard let firstImage = await loader.image(at: 0) else { throw AlbumVideoExportError.imageUnavailable }
        _ = firstImage

        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("MediaPics-AlbumVideo-\(UUID().uuidString).mp4")
        try? FileManager.default.removeItem(at: outputURL)
        guard let writer = try? AVAssetWriter(outputURL: outputURL, fileType: .mp4) else {
            throw AlbumVideoExportError.writerFailed("The video writer could not start.")
        }
        let compression: [String: Any] = [
            AVVideoAverageBitRateKey: 6_000_000
        ]
        let outputSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: plan.width,
            AVVideoHeightKey: plan.height,
            AVVideoCompressionPropertiesKey: compression
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: outputSettings)
        input.expectsMediaDataInRealTime = false
        let sourceAttributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferWidthKey as String: plan.width,
            kCVPixelBufferHeightKey as String: plan.height,
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: sourceAttributes)
        guard writer.canAdd(input) else {
            throw AlbumVideoExportError.writerFailed("The video input was refused.")
        }
        writer.add(input)
        guard writer.startWriting() else {
            throw AlbumVideoExportError.writerFailed(writer.error?.localizedDescription ?? "The video writer could not start.")
        }
        writer.startSession(atSourceTime: .zero)
        guard let pool = adaptor.pixelBufferPool else {
            throw AlbumVideoExportError.writerFailed("The video buffer pool was not ready.")
        }
        let fps = timeline.framesPerSecond
        for frame in 0..<totalFrames {
            try Task.checkCancellation()
            while !input.isReadyForMoreMediaData {
                if writer.status == .failed {
                    throw AlbumVideoExportError.writerFailed(writer.error?.localizedDescription ?? "The video writer stopped.")
                }
                try await Task.sleep(nanoseconds: 2_000_000)
            }
            let state = timeline.frameState(atFrame: frame)
            guard let primary = await loader.image(at: state.primaryIndex) else {
                throw AlbumVideoExportError.imageUnavailable
            }
            var secondary: CGImage? = nil
            if let nextIndex = state.secondaryIndex, state.secondaryAlpha > 0 {
                guard let next = await loader.image(at: nextIndex) else {
                    throw AlbumVideoExportError.imageUnavailable
                }
                secondary = next
            }
            var pixelBuffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer)
            guard let buffer = pixelBuffer else {
                throw AlbumVideoExportError.writerFailed("A video frame buffer could not be made.")
            }
            CVPixelBufferLockBaseAddress(buffer, [])
            let drawn = drawFrame(into: buffer,
                                  width: plan.width,
                                  height: plan.height,
                                  primary: primary,
                                  primaryZoom: state.primaryZoom,
                                  secondary: secondary,
                                  secondaryAlpha: state.secondaryAlpha,
                                  secondaryZoom: state.secondaryZoom)
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard drawn else {
                throw AlbumVideoExportError.writerFailed("A video frame could not be drawn.")
            }
            let time = CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps))
            if !adaptor.append(buffer, withPresentationTime: time) {
                throw AlbumVideoExportError.writerFailed(writer.error?.localizedDescription ?? "A video frame could not be added.")
            }
            if frame % 8 == 0 || frame == totalFrames - 1 {
                await progress(Double(frame + 1) / Double(totalFrames))
            }
        }
        input.markAsFinished()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting {
                continuation.resume()
            }
        }
        guard writer.status == .completed else {
            throw AlbumVideoExportError.writerFailed(writer.error?.localizedDescription ?? "The video could not be finished.")
        }
        return outputURL
    }

    private static func drawFrame(into buffer: CVPixelBuffer,
                                  width: Int,
                                  height: Int,
                                  primary: CGImage,
                                  primaryZoom: Double,
                                  secondary: CGImage?,
                                  secondaryAlpha: Double,
                                  secondaryZoom: Double) -> Bool {
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return false }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(data: base,
                                      width: width,
                                      height: height,
                                      bitsPerComponent: 8,
                                      bytesPerRow: bytesPerRow,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: bitmapInfo) else { return false }
        context.setFillColor(UIColor.black.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.saveGState()
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .high
        draw(image: primary, in: context, width: width, height: height, zoom: primaryZoom, alpha: 1.0)
        if let secondary, secondaryAlpha > 0 {
            draw(image: secondary, in: context, width: width, height: height, zoom: secondaryZoom, alpha: secondaryAlpha)
        }
        context.restoreGState()
        return true
    }

    private static func draw(image: CGImage,
                             in context: CGContext,
                             width: Int,
                             height: Int,
                             zoom: Double,
                             alpha: Double) {
        let imageWidth = CGFloat(max(1, image.width))
        let imageHeight = CGFloat(max(1, image.height))
        let frameWidth = CGFloat(width)
        let frameHeight = CGFloat(height)
        let baseScale = max(frameWidth / imageWidth, frameHeight / imageHeight)
        let scale = baseScale * CGFloat(max(1.0, zoom))
        let drawWidth = imageWidth * scale
        let drawHeight = imageHeight * scale
        let rect = CGRect(x: (frameWidth - drawWidth) / 2.0,
                          y: (frameHeight - drawHeight) / 2.0,
                          width: drawWidth,
                          height: drawHeight)
        context.setAlpha(CGFloat(min(1.0, max(0.0, alpha))))
        context.draw(image, in: rect)
        context.setAlpha(1.0)
    }
}

/// Saves a finished album video to Photos with add-only access. A denied permission
/// returns `photoPermissionDenied` so the screen can explain the problem and offer Settings.
enum AlbumVideoPhotoSaver {
    static func ensureAddPermission() async -> Bool {
        let status = PhotoLibraryService.addStatus
        if status == .authorized || status == .limited { return true }
        if status == .notDetermined {
            let requested = await PhotoLibraryService.requestAddAccess()
            return requested == .authorized || requested == .limited
        }
        return false
    }

    static func save(at url: URL) async throws {
        guard await ensureAddPermission() else {
            throw AlbumVideoExportError.photoPermissionDenied
        }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }, completionHandler: { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: AlbumVideoExportError.saveFailed(error?.localizedDescription ?? "Photos refused the video."))
                }
            })
        }
    }
}
