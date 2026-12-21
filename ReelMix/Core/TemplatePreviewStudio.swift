import Foundation
import AVFoundation
import CoreImage
import CoreVideo
import CoreMedia
import Metal

/// Renders a short, real MP4 preview of a template on device: the template's own palette,
/// colour grade, hook title, lower third, Ken Burns push and pull and a zoom blur handover.
/// Each preview is 270x480, 15 fps, 24 frames (1.6 s) and cached in Application Support.
enum TemplatePreviewStudio {
    static let width = 270
    static let height = 480
    static let fps: Int32 = 15
    static let shotFrames = 12
    static let totalFrames = 24
    static let version = "v1"

    static func directory() -> URL {
        let manager = FileManager.default
        let base = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? manager.temporaryDirectory
        return base.appendingPathComponent("ReelMix", isDirectory: true).appendingPathComponent("TemplatePreviews", isDirectory: true)
    }

    static func url(for template: ReelTemplate) -> URL {
        directory().appendingPathComponent("\(template.id)-\(version).mp4")
    }

    static func cachedURL(for template: ReelTemplate) -> URL? {
        let candidate = url(for: template)
        return FileManager.default.fileExists(atPath: candidate.path) ? candidate : nil
    }

    /// The two preview stills, graded with the real template grade, in full 1080x1920 coordinates.
    static func sourceFrames(for template: ReelTemplate) -> (first: CIImage, second: CIImage) {
        let canvas = Transitions.canvas
        let base = EndingComposer.background(from: nil, template: template)
        var first = base
        if let hook = TextOverlayRenderer.hookOverlay(text: template.hook, style: .bold, look: template.look) {
            first = Transitions.over(hook.ciImage, first).cropped(to: canvas)
        }
        if let lowerText = template.lowerCaption, let lower = TextOverlayRenderer.captionOverlay(text: lowerText, style: .clean, look: template.look) {
            first = Transitions.over(lower.ciImage, first).cropped(to: canvas)
        }
        var second = base
        if let title = TextOverlayRenderer.captionOverlay(text: template.endTitle, style: .bold, look: template.look) {
            second = Transitions.over(title.ciImage, second).cropped(to: canvas)
        }
        return (ShotComposer.grade(first, with: template.grade).cropped(to: canvas),
                ShotComposer.grade(second, with: template.grade).cropped(to: canvas))
    }

    /// One preview frame in full 1080x1920 coordinates: Ken Burns push on the first still, a zoom
    /// blur handover, then a Ken Burns pull on the second still.
    static func frame(first: CIImage, second: CIImage, index: Int) -> CIImage {
        let canvas = Transitions.canvas
        let handoverStart = shotFrames - 3
        let center = CIVector(x: canvas.midX, y: canvas.midY)
        if index < handoverStart {
            let u = Double(index) / Double(max(1, shotFrames - 1))
            return Transitions.scaleAboutCenter(first, CGFloat(1.02 + 0.10 * MotionPlanner.ease(u)))
        }
        if index < shotFrames {
            let p = (Double(index - handoverStart) + 1) / 4.0
            let blur = max(0.1, 34 * sin(Double.pi * p))
            let outBase = Transitions.scaleAboutCenter(first, CGFloat(1.12 + 0.06 * p))
            let inBase = Transitions.scaleAboutCenter(second, CGFloat(1.02 + 0.10 * p))
            let outImage = outBase.clampedToExtent()
                .applyingFilter("CIZoomBlur", parameters: [kCIInputCenterKey: center, kCIInputAmountKey: blur])
                .cropped(to: canvas)
            let inImage = inBase.clampedToExtent()
                .applyingFilter("CIZoomBlur", parameters: [kCIInputCenterKey: center, kCIInputAmountKey: blur])
                .cropped(to: canvas)
            let eased = p * p * (3 - 2 * p)
            return Transitions.dissolve(outImage, inImage, t: eased)
        }
        let u = Double(index - shotFrames) / Double(max(1, totalFrames - shotFrames - 1))
        return Transitions.scaleAboutCenter(second, CGFloat(1.12 - 0.10 * MotionPlanner.ease(u)))
    }

    /// Writes the preview MP4 if needed. Returns its URL, or nil when the writer could not finish.
    @discardableResult
    static func render(template: ReelTemplate) -> URL? {
        if let cached = cachedURL(for: template) { return cached }
        let destination = url(for: template)
        var finished = false
        defer { if !finished { try? FileManager.default.removeItem(at: destination) } }
        do {
            try FileManager.default.createDirectory(at: directory(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: destination)
            let writer = try AVAssetWriter(outputURL: destination, fileType: .mp4)
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height
            ]
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            input.expectsMediaDataInRealTime = false
            let bufferAttributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
                kCVPixelBufferMetalCompatibilityKey as String: true
            ]
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: bufferAttributes)
            guard writer.canAdd(input) else { return nil }
            writer.add(input)
            guard writer.startWriting() else { return nil }
            writer.startSession(atSourceTime: .zero)

            let context: CIContext
            if let device = MTLCreateSystemDefaultDevice() {
                context = CIContext(mtlDevice: device, options: [.cacheIntermediates: false])
            } else {
                context = CIContext(options: [.cacheIntermediates: false])
            }
            let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            let bounds = CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height))
            let scale = CGAffineTransform(scaleX: CGFloat(width) / Transitions.canvas.width, y: CGFloat(height) / Transitions.canvas.height)
            let frames = sourceFrames(for: template)

            for index in 0..<totalFrames {
                guard let pool = adaptor.pixelBufferPool else { writer.cancelWriting(); return nil }
                var buffer: CVPixelBuffer?
                guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &buffer) == kCVReturnSuccess, let buffer else {
                    writer.cancelWriting()
                    return nil
                }
                let full = frame(first: frames.first, second: frames.second, index: index)
                let small = full.transformed(by: scale).cropped(to: bounds)
                context.render(small, to: buffer, bounds: bounds, colorSpace: colorSpace)
                var waited = 0
                while !input.isReadyForMoreMediaData && waited < 4000 {
                    Thread.sleep(forTimeInterval: 0.005)
                    waited += 1
                }
                let time = CMTime(value: CMTimeValue(index), timescale: CMTimeScale(fps))
                if !adaptor.append(buffer, withPresentationTime: time) {
                    writer.cancelWriting()
                    return nil
                }
            }
            input.markAsFinished()
            let semaphore = DispatchSemaphore(value: 0)
            writer.finishWriting { semaphore.signal() }
            _ = semaphore.wait(timeout: .now() + 30)
            guard writer.status == .completed else { writer.cancelWriting(); return nil }
            finished = true
            return destination
        } catch {
            return nil
        }
    }
}
