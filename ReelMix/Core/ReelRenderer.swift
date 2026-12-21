import Foundation
import AVFoundation
import CoreImage
import CoreVideo
import CoreMedia
import Metal
import UIKit

struct RenderedReel: Sendable {
    let url: URL
    let totalFrames: Int
    let duration: Double
    let missingImages: Int
}

struct ReelSchedule: Sendable {
    let shotStarts: [Int]
    let shotFrames: [Int]
    let endStart: Int
    let endFrames: Int
    let totalFrames: Int
}

enum ReelRenderError: LocalizedError {
    case writer(String)
    case noFrames

    var errorDescription: String? {
        switch self {
        case .writer(let message): return message
        case .noFrames: return "There were no shots to render."
        }
    }
}

/// Renders a ReelPlan to a silent 1080x1920, 30 fps H.264 MP4 on device with AVAssetWriter and Core Image.
enum ReelRenderer {
    static func makeSchedule(for plan: ReelPlan) -> ReelSchedule {
        let fps = Int(ReelTemplate.framesPerSecond)
        var starts: [Int] = []
        var frames: [Int] = []
        var cursor = 0
        let count = plan.shots.count
        for (index, shot) in plan.shots.enumerated() {
            let base = max(6, Int((shot.duration * Double(fps)).rounded()))
            var overlap = 0
            if index < count - 1 {
                let requested = Transitions.frameCount(for: shot.transitionOut)
                if requested > 0 { overlap = min(requested, max(1, base / 3)) }
            }
            starts.append(cursor)
            frames.append(base + overlap)
            cursor += base
        }
        let endFrames = max(6, Int((plan.template.endCardDuration * Double(fps)).rounded()))
        return ReelSchedule(shotStarts: starts, shotFrames: frames, endStart: cursor, endFrames: endFrames, totalFrames: cursor + endFrames)
    }

    /// Ending-local frame of the final beat before the hold starts, taken from the reel's beat grid.
    /// The ending collage lands its last tile on this beat (v1.4.0).
    static func lastBeatFrameInEnding(plan: ReelPlan, template: ReelTemplate, schedule: ReelSchedule, fps: Int) -> Int? {
        let bpm = plan.music?.bpm ?? template.beatBPM
        guard bpm > 0, fps > 0 else { return nil }
        let firstBeat = plan.music?.firstBeat ?? 0
        let beatSeconds = 60.0 / bpm
        let endingStart = Double(schedule.endStart) / Double(fps)
        let hold = max(6, Int((Double(schedule.endFrames) * 0.26).rounded()))
        let holdStart = schedule.endFrames - hold
        guard holdStart > 0 else { return nil }
        let maxTime = endingStart + Double(holdStart) / Double(fps)
        let steps = floor((maxTime - firstBeat) / beatSeconds + 0.0001)
        guard steps >= 0 else { return nil }
        let beatTime = firstBeat + steps * beatSeconds
        let local = Int(((beatTime - endingStart) * Double(fps)).rounded())
        guard local >= 6 else { return nil }
        return min(local, holdStart)
    }

    static func render(plan: ReelPlan,
                       records: [String: AssetRecord],
                       outputURL: URL,
                       progress: @escaping @Sendable (_ renderedFrames: Int, _ totalFrames: Int) -> Void) async throws -> RenderedReel {
        guard !plan.shots.isEmpty else { throw ReelRenderError.noFrames }
        let schedule = makeSchedule(for: plan)
        let template = plan.template
        let fps = Int(ReelTemplate.framesPerSecond)

        try? FileManager.default.removeItem(at: outputURL)
        try? FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        let ciContext: CIContext
        if let device = MTLCreateSystemDefaultDevice() {
            ciContext = CIContext(mtlDevice: device, options: [.cacheIntermediates: false])
        } else {
            ciContext = CIContext(options: [.cacheIntermediates: false])
        }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        let hookOverlay = plan.hookText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : TextOverlayRenderer.hookOverlay(text: plan.hookText, style: plan.captionStyle, look: template.look)
        // Layered multi-photo ending: photo tiles pop in one after another, the last tile lands on
        // the final beat, the caption fades in, the last frame holds.
        let endingLastBeat = lastBeatFrameInEnding(plan: plan, template: template, schedule: schedule, fps: fps)
        let endingRecipe = EndingRecipe.make(design: template.endingDesign, shotCount: plan.shots.count, endFrames: schedule.endFrames, lastBeatFrame: endingLastBeat)
        // Colour match: one small exposure and white balance correction per shot so neighbours do not flicker.
        let colourAdjustments = ColourMatcher.adjustments(records: plan.shots.map { records[$0.assetID] }, look: template.look)
        let endTextLayer: CIImage? = TextOverlayRenderer.endTextOverlay(plan: plan, template: template)?.ciImage.cropped(to: Transitions.canvas)
        var endingTiles: [EndingTileSource] = []
        var endingBackground: CIImage? = nil

        let assetMap = PhotoLibraryService.fetchAssetMap(ids: Array(Set(plan.shots.map { $0.assetID })))
        var preparedCache: [Int: PreparedShot] = [:]
        var missingImages = 0

        func preparedShot(at index: Int) async -> PreparedShot {
            if let cached = preparedCache[index] { return cached }
            let shot = plan.shots[index]
            let record = records[shot.assetID]
            var source: CIImage? = nil
            var aspect = Double(max(1, record?.pixelWidth ?? 3)) / Double(max(1, record?.pixelHeight ?? 4))
            if let asset = assetMap[shot.assetID],
               let image = await PhotoLibraryService.renderImage(for: asset, maxPixelSize: 2400),
               let cgImage = image.cgImage {
                let upright = ShotComposer.uprightImage(cgImage: cgImage, orientation: image.imageOrientation.cgOrientation)
                let extent = upright.extent
                if extent.width > 1, extent.height > 1 {
                    source = upright
                    aspect = Double(extent.width / extent.height)
                } else {
                    missingImages += 1
                }
            } else {
                missingImages += 1
            }
            let colour = colourAdjustments.indices.contains(index) ? colourAdjustments[index] : ColourAdjustment.neutral
            let prepared = ShotComposer.prepare(index: index, shot: shot, template: template, source: source, imageAspect: aspect, record: record, captionStyle: plan.captionStyle, colour: colour)
            preparedCache[index] = prepared
            return prepared
        }

        var activeWriter: AVAssetWriter? = nil
        do {
            let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
            activeWriter = writer
            writer.shouldOptimizeForNetworkUse = true
            let compression: [String: Any] = [
                AVVideoAverageBitRateKey: 10_000_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoMaxKeyFrameIntervalKey: 60,
                AVVideoExpectedSourceFrameRateKey: fps
            ]
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: ReelTemplate.outputWidth,
                AVVideoHeightKey: ReelTemplate.outputHeight,
                AVVideoCompressionPropertiesKey: compression
            ]
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            input.expectsMediaDataInRealTime = false
            let bufferAttributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
                kCVPixelBufferWidthKey as String: ReelTemplate.outputWidth,
                kCVPixelBufferHeightKey as String: ReelTemplate.outputHeight,
                kCVPixelBufferMetalCompatibilityKey as String: true
            ]
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: bufferAttributes)
            guard writer.canAdd(input) else { throw ReelRenderError.writer("The video writer refused the input.") }
            writer.add(input)
            guard writer.startWriting() else { throw ReelRenderError.writer(writer.error?.localizedDescription ?? "Could not start the video writer.") }
            writer.startSession(atSourceTime: .zero)

            var lastShotFinalImage: CIImage? = nil
            let lastIndex = plan.shots.count - 1

            for frame in 0..<schedule.totalFrames {
                try Task.checkCancellation()
                var frameImage: CIImage

                if frame >= schedule.endStart {
                    let endFrame = frame - schedule.endStart
                    if endingBackground == nil {
                        var sources: [EndingTileSource] = []
                        for tile in endingRecipe.tiles {
                            let shotIndex = plan.shots.count - 1 - tile.shotOffsetFromEnd
                            guard shotIndex >= 0, shotIndex < plan.shots.count else { continue }
                            let prep = await preparedShot(at: shotIndex)
                            guard let source = prep.source,
                                  let placed = EndingComposer.makeTile(source: source, tile: tile, focusX: prep.focusX, focusY: prep.focusY, grade: template.grade) else { continue }
                            sources.append(EndingTileSource(tile: tile, image: placed))
                        }
                        endingTiles = sources
                        endingBackground = EndingComposer.background(from: lastShotFinalImage, template: template)
                    }
                    let background = endingBackground ?? Transitions.black
                    let endingFrame = EndingComposer.frame(recipe: endingRecipe, tiles: endingTiles, background: background, textLayer: endTextLayer, localFrame: endFrame)
                    if endFrame < endingRecipe.dissolveFrames, let lastImage = lastShotFinalImage {
                        let t = Double(endFrame + 1) / Double(endingRecipe.dissolveFrames + 1)
                        let eased = t * t * (3 - 2 * t)
                        frameImage = Transitions.dissolve(lastImage, endingFrame, t: eased)
                    } else {
                        frameImage = endingFrame
                    }
                } else {
                    var firstActive: (index: Int, local: Int)? = nil
                    var secondActive: (index: Int, local: Int)? = nil
                    for index in plan.shots.indices {
                        let start = schedule.shotStarts[index]
                        if frame >= start && frame < start + schedule.shotFrames[index] {
                            if firstActive == nil {
                                firstActive = (index, frame - start)
                            } else if secondActive == nil {
                                secondActive = (index, frame - start)
                            }
                        }
                    }

                    if let first = firstActive, let second = secondActive {
                        let outPrep = await preparedShot(at: first.index)
                        let inPrep = await preparedShot(at: second.index)
                        let outImage = ShotComposer.compose(prepared: outPrep, localFrame: first.local, shotFrames: schedule.shotFrames[first.index])
                        let inImage = ShotComposer.compose(prepared: inPrep, localFrame: second.local, shotFrames: schedule.shotFrames[second.index])
                        let overlap = schedule.shotStarts[first.index] + schedule.shotFrames[first.index] - schedule.shotStarts[second.index]
                        let p = Double(frame - schedule.shotStarts[second.index] + 1) / Double(max(1, overlap) + 1)
                        frameImage = Transitions.blend(outgoing: outImage, incoming: inImage, kind: plan.shots[first.index].transitionOut, progress: p)
                    } else if let first = firstActive {
                        let prep = await preparedShot(at: first.index)
                        let image = ShotComposer.compose(prepared: prep, localFrame: first.local, shotFrames: schedule.shotFrames[first.index])
                        frameImage = image
                        if first.index == lastIndex && first.local >= schedule.shotFrames[first.index] - 1 {
                            lastShotFinalImage = image
                        }
                    } else {
                        frameImage = Transitions.black
                    }

                    if let hookOverlay {
                        frameImage = Transitions.hook(hookOverlay, on: frameImage, frame: frame)
                    }
                    frameImage = frameImage.cropped(to: Transitions.canvas)

                    let keepFrom = (firstActive?.index ?? 0) - 1
                    for key in preparedCache.keys where key < keepFrom {
                        preparedCache.removeValue(forKey: key)
                    }
                }

                var waited = 0
                while !input.isReadyForMoreMediaData {
                    try Task.checkCancellation()
                    try await Task.sleep(nanoseconds: 2_000_000)
                    waited += 1
                    // 2 ms per pass: wait about a minute before giving up. A busy
                    // device (or a loaded simulator) can hold the encoder back for
                    // many seconds; the progress view keeps showing "Estimating...".
                    if waited > 30_000 { throw ReelRenderError.writer("The video writer stalled.") }
                }

                try autoreleasepool {
                    guard let pool = adaptor.pixelBufferPool else {
                        throw ReelRenderError.writer("The pixel buffer pool is not ready.")
                    }
                    var pixelBuffer: CVPixelBuffer?
                    let bufferStatus = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer)
                    guard bufferStatus == kCVReturnSuccess, let buffer = pixelBuffer else {
                        throw ReelRenderError.writer("Could not create a video frame buffer.")
                    }
                    ciContext.render(frameImage, to: buffer, bounds: Transitions.canvas, colorSpace: colorSpace)
                    let time = CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps))
                    if !adaptor.append(buffer, withPresentationTime: time) {
                        throw ReelRenderError.writer(writer.error?.localizedDescription ?? "Could not add a video frame.")
                    }
                }
                progress(frame + 1, schedule.totalFrames)
            }

            input.markAsFinished()
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                writer.finishWriting { continuation.resume() }
            }
            guard writer.status == .completed else {
                throw ReelRenderError.writer(writer.error?.localizedDescription ?? "The video could not be finished.")
            }
            let duration = Double(schedule.totalFrames) / Double(fps)
            return RenderedReel(url: outputURL, totalFrames: schedule.totalFrames, duration: duration, missingImages: missingImages)
        } catch {
            if let activeWriter, activeWriter.status == .writing {
                activeWriter.cancelWriting()
            }
            try? FileManager.default.removeItem(at: outputURL)
            throw error
        }
    }
}
