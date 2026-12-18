import Foundation
import AVFoundation
import CoreMedia
import CoreGraphics
import CoreImage
import UIKit

/// Reads a reference video on device: cuts, shots, keyframes with Vision, colours and audio energy.
enum ReferenceAnalyzer {
    static func analyze(url: URL) async -> ReferenceAnalysis? {
        let asset = AVURLAsset(url: url)
        let duration: Double
        do {
            let loaded = try await asset.load(.duration)
            duration = loaded.seconds
        } catch {
            return nil
        }
        guard duration.isFinite, duration > 0.2 else { return nil }

        let videoTracks = (try? await asset.loadTracks(withMediaType: .video)) ?? []
        guard let videoTrack = videoTracks.first else { return nil }
        _ = videoTrack

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 96, height: 96)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.05, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.05, preferredTimescale: 600)

        // Sample up to 90 small frames across the clip to find cuts.
        let step = max(1.0 / 8.0, duration / 90.0)
        var sampleTimes: [Double] = []
        var t = 0.0
        while t < duration - 0.02 {
            sampleTimes.append(t)
            t += step
        }
        if sampleTimes.isEmpty { sampleTimes = [0] }

        var smallFrames: [(time: Double, pixels: [UInt8])] = []
        for time in sampleTimes {
            let cmTime = CMTime(seconds: time, preferredTimescale: 600)
            if let generated = try? await generator.image(at: cmTime) {
                smallFrames.append((time, smallPixels(generated.image)))
            }
        }
        guard !smallFrames.isEmpty else { return nil }

        // Cut detection from frame-to-frame difference with a running average.
        var diffs: [Double] = []
        for index in 1..<smallFrames.count {
            diffs.append(difference(smallFrames[index - 1].pixels, smallFrames[index].pixels))
        }
        var cutTimes: [Double] = []
        var lastCut = -10.0
        for index in diffs.indices {
            let recent = diffs[max(0, index - 8)..<index]
            let runningMean = recent.isEmpty ? diffs[index] : recent.reduce(0, +) / Double(recent.count)
            let diff = diffs[index]
            let isCut = diff > 0.20 && diff > runningMean * 1.7 + 0.035
            let time = smallFrames[index + 1].time
            if isCut && time - lastCut > 0.25 {
                cutTimes.append(time)
                lastCut = time
            }
        }
        let shotCount = max(1, cutTimes.count + 1)
        let cutRate = Double(cutTimes.count) / max(0.1, duration)

        // Brightness across all samples.
        var luminanceSum = 0.0
        var pixelSamples = 0
        for frame in smallFrames {
            let pixels = frame.pixels
            for index in stride(from: 0, to: pixels.count - 3, by: 4) {
                luminanceSum += 0.2126 * Double(pixels[index]) + 0.7152 * Double(pixels[index + 1]) + 0.0722 * Double(pixels[index + 2])
                pixelSamples += 1
            }
        }
        let brightness = pixelSamples > 0 ? luminanceSum / Double(pixelSamples) / 255.0 : 0.5

        // Keyframes: one per shot (up to 5) plus evenly spaced fill, analysed with Vision.
        var keyTimes: [Double] = [0]
        for cut in cutTimes where keyTimes.count < 5 { keyTimes.append(cut + 0.05) }
        var fillIndex = 1
        while keyTimes.count < 5 && fillIndex < 6 {
            let fraction = Double(fillIndex) / 5.0
            keyTimes.append(max(0, min(duration - 0.05, duration * fraction)))
            fillIndex += 1
        }
        let keyGenerator = AVAssetImageGenerator(asset: asset)
        keyGenerator.appliesPreferredTrackTransform = true
        keyGenerator.maximumSize = CGSize(width: 1024, height: 1024)
        keyGenerator.requestedTimeToleranceBefore = CMTime(seconds: 0.1, preferredTimescale: 600)
        keyGenerator.requestedTimeToleranceAfter = CMTime(seconds: 0.1, preferredTimescale: 600)

        var labels: [String] = []
        var ocrPieces: [String] = []
        var palette: [RGBAColor] = []
        var paletteHexes: Set<String> = []
        var keyVectors: [[Float]] = []
        for time in keyTimes {
            let cmTime = CMTime(seconds: max(0, min(duration - 0.03, time)), preferredTimescale: 600)
            guard let generated = try? await keyGenerator.image(at: cmTime) else { continue }
            let cgImage = generated.image
            let analysis: VisionAnalysisResult = autoreleasepool(invoking: { VisionAnalyzer.analyze(cgImage: cgImage, orientation: .up) })
            for label in analysis.labels where !labels.contains(label) && labels.count < 14 { labels.append(label) }
            if !analysis.ocrText.isEmpty { ocrPieces.append(analysis.ocrText) }
            if !analysis.featureVector.isEmpty { keyVectors.append(analysis.featureVector) }
            let colors = VisionAnalyzer.colors(for: cgImage)
            for color in [colors.dominant, colors.average] {
                let hex = color.hexString
                if !paletteHexes.contains(hex) && palette.count < 5 {
                    paletteHexes.insert(hex)
                    palette.append(color)
                }
            }
        }
        let ocrText = String(ocrPieces.joined(separator: " ").prefix(600))

        // Audio energy and a tempo estimate from onsets.
        let audio = await analyzeAudio(asset: asset, duration: duration)

        return ReferenceAnalysis(duration: duration,
                                 shotCount: shotCount,
                                 cutTimes: cutTimes,
                                 cutRate: cutRate,
                                 brightness: brightness,
                                 palette: palette,
                                 labels: labels,
                                 ocrText: ocrText,
                                 bpm: audio.bpm,
                                 energy: audio.energy,
                                 hasAudio: audio.hasAudio,
                                 keyVectors: keyVectors)
    }

    // MARK: - Pixels and difference

    private static func smallPixels(_ image: CGImage) -> [UInt8] {
        let width = 16
        let height = 16
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        buffer.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress,
                                          width: width,
                                          height: height,
                                          bitsPerComponent: 8,
                                          bytesPerRow: width * 4,
                                          space: colorSpace,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.interpolationQuality = .low
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return buffer
    }

    private static func difference(_ lhs: [UInt8], _ rhs: [UInt8]) -> Double {
        guard lhs.count == rhs.count, !lhs.isEmpty else { return 0 }
        var total = 0.0
        var count = 0
        for index in stride(from: 0, to: lhs.count - 3, by: 4) {
            total += abs(Double(lhs[index]) - Double(rhs[index]))
            total += abs(Double(lhs[index + 1]) - Double(rhs[index + 1]))
            total += abs(Double(lhs[index + 2]) - Double(rhs[index + 2]))
            count += 3
        }
        return count > 0 ? total / Double(count) / 255.0 : 0
    }

    // MARK: - Audio

    private static func analyzeAudio(asset: AVAsset, duration: Double) async -> (energy: Double, bpm: Double?, hasAudio: Bool) {
        let audioTracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
        guard !audioTracks.isEmpty else { return (0, nil, false) }
        let sampleRate = 22050.0
        let hop = 256
        guard let track = audioTracks.first else { return (0, nil, true) }
        let reader = try? AVAssetReader(asset: asset)
        guard let reader else { return (0, nil, true) }
        reader.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: min(max(duration, 1), 60), preferredTimescale: 600))
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return (0, nil, true) }
        reader.add(output)
        guard reader.startReading() else { return (0, nil, true) }

        var windowSamples: [Float] = []
        windowSamples.reserveCapacity(hop * 2)
        var energies: [Double] = []
        let windowLength = hop * 2

        func flushWindow() {
            guard !windowSamples.isEmpty else { return }
            var sum = 0.0
            for value in windowSamples { sum += Double(value) * Double(value) }
            let rms = sqrt(sum / Double(windowSamples.count))
            energies.append(rms)
            windowSamples.removeAll(keepingCapacity: true)
        }

        while reader.status == .reading {
            guard let sampleBuffer = output.copyNextSampleBuffer() else { break }
            guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }
            let length = CMBlockBufferGetDataLength(blockBuffer)
            guard length >= 4 else { continue }
            var bytes = [UInt8](repeating: 0, count: length)
            let status = bytes.withUnsafeMutableBytes { raw -> OSStatus in
                guard let base = raw.baseAddress else { return -1 }
                return CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: length, destination: base)
            }
            guard status == kCMBlockBufferNoErr else { continue }
            var offset = 0
            while offset + 4 <= length {
                let bits = UInt32(bytes[offset]) | (UInt32(bytes[offset + 1]) << 8) | (UInt32(bytes[offset + 2]) << 16) | (UInt32(bytes[offset + 3]) << 24)
                windowSamples.append(Float(bitPattern: bits))
                offset += 4
                if windowSamples.count >= windowLength {
                    flushWindow()
                }
            }
            if energies.count > 6000 { break }
        }
        reader.cancelReading()
        flushWindow()
        guard !energies.isEmpty else { return (0, nil, true) }

        let overallRMS = sqrt(energies.map { $0 * $0 }.reduce(0, +) / Double(energies.count))
        let energy = max(0, min(1, overallRMS * 5.0))

        // Onset flux and median interval for tempo.
        var flux = [Double](repeating: 0, count: energies.count)
        for index in 1..<energies.count {
            flux[index] = max(0, energies[index] - energies[index - 1])
        }
        let meanFlux = flux.reduce(0, +) / Double(max(1, flux.count))
        let variance = flux.map { ($0 - meanFlux) * ($0 - meanFlux) }.reduce(0, +) / Double(max(1, flux.count))
        let threshold = meanFlux + sqrt(variance) * 1.4 + 0.0005
        let hopSeconds = Double(hop) / sampleRate
        var onsetTimes: [Double] = []
        for index in 1..<flux.count where flux[index] > threshold && flux[index] >= flux[index - 1] {
            let time = Double(index) * hopSeconds
            if let last = onsetTimes.last, time - last < 0.22 { continue }
            onsetTimes.append(time)
        }
        var bpm: Double? = nil
        if onsetTimes.count >= 5 {
            var intervals: [Double] = []
            for index in 1..<onsetTimes.count {
                let interval = onsetTimes[index] - onsetTimes[index - 1]
                if interval >= 0.22 && interval <= 1.1 { intervals.append(interval) }
            }
            if intervals.count >= 4 {
                let sorted = intervals.sorted()
                let median = sorted[sorted.count / 2]
                if median > 0 {
                    var candidate = 60.0 / median
                    while candidate < 70 { candidate *= 2 }
                    while candidate > 180 { candidate /= 2 }
                    if candidate >= 60 && candidate <= 190 { bpm = candidate }
                }
            }
        }
        return (energy, bpm, true)
    }
}
