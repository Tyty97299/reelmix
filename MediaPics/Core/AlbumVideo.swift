import Foundation
import AVFoundation
import UIKit
import Photos
import CoreGraphics
import CoreMedia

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
/// Optional title and end card text stay inside the TikTok middle safe zone. Optional
/// imported music is trimmed to the video length, faded in and out, and its beats can
/// snap the photo changes. With no audio the video stays silent.
struct AlbumVideoSettings: Codable, Hashable, Sendable {
    static let minSecondsPerPhoto: Double = 1.5
    static let maxSecondsPerPhoto: Double = 5.0
    static let defaultSecondsPerPhoto: Double = 3.0
    static let zoomAmount: Double = 0.08
    static let crossfadeSeconds: Double = 0.6
    static let endCardSeconds: Double = 1.5
    static let defaultMusicVolume: Double = 0.8
    static let defaultFadeInSeconds: Double = 0.5
    static let defaultFadeOutSeconds: Double = 0.8
    static let maxTitleLength: Int = 80
    static let maxEndCardLength: Int = 60

    var look: AlbumVideoLook
    var secondsPerPhoto: Double
    var size: AlbumVideoSize
    var titleText: String
    var endCardText: String
    var audioURL: URL?
    var musicVolume: Double
    var musicFadeIn: Double
    var musicFadeOut: Double
    var beatTimes: [Double]
    var beatSyncEnabled: Bool

    init(look: AlbumVideoLook = .slowZoom,
         secondsPerPhoto: Double = AlbumVideoSettings.defaultSecondsPerPhoto,
         size: AlbumVideoSize = .portrait1080,
         titleText: String = "",
         endCardText: String = "",
         audioURL: URL? = nil,
         musicVolume: Double = AlbumVideoSettings.defaultMusicVolume,
         musicFadeIn: Double = AlbumVideoSettings.defaultFadeInSeconds,
         musicFadeOut: Double = AlbumVideoSettings.defaultFadeOutSeconds,
         beatTimes: [Double] = [],
         beatSyncEnabled: Bool = true) {
        self.look = look
        self.secondsPerPhoto = AlbumVideoSettings.clampedSeconds(secondsPerPhoto)
        self.size = size
        self.titleText = String(titleText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(AlbumVideoSettings.maxTitleLength))
        self.endCardText = String(endCardText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(AlbumVideoSettings.maxEndCardLength))
        self.audioURL = audioURL
        self.musicVolume = min(max(musicVolume, 0.0), 1.0)
        self.musicFadeIn = max(0.0, musicFadeIn)
        self.musicFadeOut = max(0.0, musicFadeOut)
        self.beatTimes = beatTimes.filter { $0.isFinite && $0 > 0 }.sorted()
        self.beatSyncEnabled = beatSyncEnabled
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

    var hasAudio: Bool { audioURL != nil }

    var effectiveTitle: String {
        titleText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var effectiveEndCard: String {
        endCardText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var syncedBeatCount: Int {
        guard beatSyncEnabled, audioURL != nil else { return 0 }
        return beatTimes.count
    }

    var beatSyncLine: String {
        guard audioURL != nil else { return "Add music to find beats and sync photo changes." }
        if !beatSyncEnabled { return "Beat sync off · photo changes stay on the timer." }
        let count = beatTimes.count
        guard count > 0 else { return "No beats found · photo changes stay on the timer." }
        return "\(count) beats · Synced · photo changes snap to the beat"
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

/// The exact frame timeline for one album video: 30 fps, every photo shown for the
/// chosen per-photo length. When music is chosen and beats are found, the photo
/// boundaries snap to those beats. First frame is the first photo and the last frame
/// is the last photo.
struct AlbumVideoTimeline: Equatable, Sendable {
    static let framesPerSecond: Int32 = 30

    let photoCount: Int
    let secondsPerPhoto: Double
    let look: AlbumVideoLook
    let framesPerSecond: Int32
    /// Photo boundary times in seconds. First is 0, last is the total duration.
    let cuts: [Double]

    init(photoCount: Int, settings: AlbumVideoSettings, framesPerSecond: Int32 = AlbumVideoTimeline.framesPerSecond) {
        self.photoCount = max(0, photoCount)
        self.secondsPerPhoto = settings.safeSecondsPerPhoto
        self.look = settings.look
        self.framesPerSecond = max(1, framesPerSecond)
        self.cuts = AlbumBeatSync.photoCuts(secondsPerPhoto: self.secondsPerPhoto,
                                            photoCount: self.photoCount,
                                            beats: settings.beatTimes,
                                            enabled: settings.beatSyncEnabled && settings.audioURL != nil)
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

    /// True on the last 1.5 seconds (or the last photo when it is shorter).
    func isEndCardFrame(_ frame: Int) -> Bool {
        guard photoCount > 0, totalDuration > 0 else { return false }
        let time = Double(min(max(frame, 0), max(0, totalFrames - 1))) / Double(framesPerSecond)
        return time >= max(0, totalDuration - min(AlbumVideoSettings.endCardSeconds, secondsPerPhoto))
    }

    func frameState(atFrame frame: Int) -> AlbumVideoFrameState {
        guard photoCount > 0 else {
            return AlbumVideoFrameState(primaryIndex: 0, secondaryIndex: nil, secondaryAlpha: 0, primaryZoom: 1, secondaryZoom: 1)
        }
        let clampedFrame = min(max(frame, 0), max(0, totalFrames - 1))
        let time = Double(clampedFrame) / Double(framesPerSecond)
        var index = 0
        if cuts.count > 1 {
            for candidate in 0..<photoCount {
                if candidate + 1 < cuts.count, time >= cuts[candidate + 1] {
                    index = candidate + 1
                }
            }
        } else {
            index = Int(time / secondsPerPhoto)
        }
        index = min(photoCount - 1, max(0, index))
        let start = cuts.indices.contains(index) ? cuts[index] : Double(index) * secondsPerPhoto
        let end = cuts.indices.contains(index + 1) ? cuts[index + 1] : totalDuration
        let photoDuration = max(0.001, end - start)
        let local = min(max(0, time - start), photoDuration)
        let progress = photoDuration > 0 ? local / photoDuration : 0
        let eased = AlbumVideoTimeline.smoothStep(progress)
        let primaryZoom = 1.0 + AlbumVideoSettings.zoomAmount * eased

        var secondaryIndex: Int? = nil
        var secondaryAlpha = 0.0
        var secondaryZoom = 1.0
        if look == .softCrossfade, index + 1 < photoCount {
            let fade = min(AlbumVideoSettings.crossfadeSeconds, photoDuration * 0.3)
            if fade > 0 {
                let fadeStart = photoDuration - fade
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

/// Beat snapping: turns raw beat times into photo cuts. With no music or beats the
/// cuts stay evenly spaced on the per-photo timer.
enum AlbumBeatSync {
    static func photoCuts(secondsPerPhoto: Double,
                          photoCount: Int,
                          beats: [Double],
                          enabled: Bool) -> [Double] {
        guard photoCount > 0 else { return [] }
        let step = max(0.1, secondsPerPhoto)
        let total = Double(photoCount) * step
        guard enabled, !beats.isEmpty else {
            return (0...photoCount).map { Double($0) * step }
        }
        let usable = beats.filter { $0.isFinite && $0 > 0 && $0 < total }.sorted()
        guard !usable.isEmpty else {
            return (0...photoCount).map { Double($0) * step }
        }
        let tolerance = max(0.35, step * 0.45)
        var cuts: [Double] = [0]
        for index in 1..<photoCount {
            let target = Double(index) * step
            let nearest = usable.min { abs($0 - target) < abs($1 - target) }
            var cut = target
            if let nearest, abs(nearest - target) <= tolerance {
                cut = nearest
            }
            let minNext = (cuts.last ?? 0) + 0.25
            let slotsLeft = photoCount - index
            let maxNext = total - 0.25 * Double(slotsLeft)
            cut = min(max(cut, minNext), max(minNext, maxNext))
            cuts.append(cut)
        }
        cuts.append(total)
        return cuts
    }
}

/// One audio trim plan: start at the beginning, stop at the video length, fade in and
/// out, and keep the volume in 0...1.
struct AlbumAudioTrimPlan: Equatable, Sendable {
    let start: Double
    let duration: Double
    let fadeIn: Double
    let fadeOut: Double
    let volume: Float

    static func plan(audioDuration: Double,
                     videoDuration: Double,
                     volume: Double,
                     fadeIn: Double,
                     fadeOut: Double) -> AlbumAudioTrimPlan {
        let audio = max(0, audioDuration.isFinite ? audioDuration : 0)
        let video = max(0, videoDuration.isFinite ? videoDuration : 0)
        let duration = min(audio, video)
        let gain = Float(min(max(volume, 0.0), 1.0))
        let fadeInClamped = min(max(0, fadeIn), duration / 2)
        let fadeOutClamped = min(max(0, fadeOut), duration / 2)
        return AlbumAudioTrimPlan(start: 0,
                                  duration: duration,
                                  fadeIn: fadeInClamped,
                                  fadeOut: fadeOutClamped,
                                  volume: gain)
    }

    var trimmedLine: String {
        String(format: "Trimmed to %.1f s · fade in %.1f s · fade out %.1f s · volume %d%%",
               duration, fadeIn, fadeOut, Int((Double(volume) * 100).rounded()))
    }
}

/// Finds beats from audio samples. A beat is a sharp rise in short-time energy that is
/// louder than its neighbours; beats closer than 0.22 s collapse into one.
enum AlbumBeatDetector {
    static func duration(of url: URL) async -> Double {
        let asset = AVURLAsset(url: url)
        guard let time = try? await asset.load(.duration) else { return 0 }
        let seconds = time.seconds
        return seconds.isFinite ? max(0, seconds) : 0
    }

    /// Reads the audio track as 22.05 kHz mono float samples, then finds beats.
    static func detectBeats(in url: URL) async -> [Double] {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first,
              let reader = try? AVAssetReader(asset: asset) else { return [] }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
            AVSampleRateKey: 22_050,
            AVNumberOfChannelsKey: 1
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        guard reader.canAdd(output) else { return [] }
        reader.add(output)
        guard reader.startReading() else { return [] }
        var samples: [Float] = []
        let maxSamples = 22_050 * 180
        while samples.count < maxSamples, let buffer = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            var length = 0
            var pointer: UnsafeMutablePointer<Int8>?
            let status = CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &pointer)
            guard status == kCMBlockBufferNoErr, let pointer, length > 0 else { continue }
            let count = length / MemoryLayout<Float>.size
            pointer.withMemoryRebound(to: Float.self, capacity: count) { typed in
                let room = maxSamples - samples.count
                let take = min(count, room)
                samples.append(contentsOf: UnsafeBufferPointer(start: typed, count: take))
            }
        }
        reader.cancelReading()
        return detectBeats(samples: samples, sampleRate: 22_050)
    }

    static func detectBeats(samples: [Float], sampleRate: Double) -> [Double] {
        let rate = sampleRate.isFinite && sampleRate > 0 ? sampleRate : 44_100
        let hop = max(1, Int(rate * 0.01))
        let window = hop * 2
        guard samples.count >= window * 4 else { return [] }
        var energies: [Double] = []
        var start = 0
        while start + window <= samples.count {
            var sum = 0.0
            for offset in 0..<window {
                let value = Double(samples[start + offset])
                sum += value * value
            }
            energies.append(sum / Double(window))
            start += hop
        }
        guard energies.count > 2 else { return [] }
        var onsets = [Double](repeating: 0, count: energies.count)
        for index in 1..<energies.count {
            let rise = energies[index] - energies[index - 1]
            if rise > 0 { onsets[index] = rise }
        }
        let frameDuration = Double(hop) / rate
        let meanWindow = max(2, Int(0.30 / frameDuration))
        let minGap = max(1, Int(0.22 / frameDuration))
        var beats: [Double] = []
        var lastIndex = -minGap
        for index in 1..<onsets.count {
            let value = onsets[index]
            guard value > 0 else { continue }
            let peakFrom = max(1, index - 2)
            let peakTo = min(onsets.count - 1, index + 2)
            var isPeak = true
            for other in peakFrom...peakTo where other != index && onsets[other] > value {
                isPeak = false
                break
            }
            guard isPeak else { continue }
            let low = max(1, index - meanWindow)
            let high = min(onsets.count - 1, index + meanWindow)
            var mean = 0.0
            var count = 0
            for other in low...high {
                mean += onsets[other]
                count += 1
            }
            mean = count > 0 ? mean / Double(count) : 0
            let threshold = max(1e-7, mean * 2.0)
            guard value > threshold, index - lastIndex >= minGap else { continue }
            beats.append(Double(index) * frameDuration)
            lastIndex = index
        }
        return beats
    }
}

/// Copies a picked audio file into the app's temporary folder so the exporter can read
/// it after the Files picker closes. No network code.
enum AlbumAudioImporter {
    static func copyToLocal(url: URL) throws -> URL {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.isEmpty ? "m4a" : url.pathExtension
        let target = FileManager.default.temporaryDirectory.appendingPathComponent("MediaPics-Music-\(UUID().uuidString).\(ext)")
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.copyItem(at: url, to: target)
        return target
    }
}

/// Writes a short 120 BPM click track for the UI test fixture. It is a real WAV file,
/// so the beat detector and audio mux run the same code as a track picked in Files.
enum AlbumAudioFixture {
    static func makeClickTrack(duration: Double = 6.0, bpm: Double = 120.0) throws -> URL {
        let sampleRate = 44_100
        let count = max(1, Int(duration * Double(sampleRate)))
        let interval = 60.0 / max(30.0, bpm)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("MediaPics-ClickTrack-\(UUID().uuidString).wav")
        var pcm = Data()
        pcm.reserveCapacity(count * 2)
        for index in 0..<count {
            let time = Double(index) / Double(sampleRate)
            let sinceBeat = time.truncatingRemainder(dividingBy: interval)
            var value = 0.0
            if sinceBeat < 0.035 {
                let envelope = exp(-sinceBeat * 70.0)
                value = sin(2.0 * Double.pi * 1_000.0 * sinceBeat) * envelope * 0.9
            }
            let sample = Int16(max(-1.0, min(1.0, value)) * 32_000.0)
            var little = sample.littleEndian
            withUnsafeBytes(of: &little) { pcm.append(contentsOf: $0) }
        }
        var data = Data()
        func add32(_ value: UInt32) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        func add16(_ value: UInt16) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8))
        add32(UInt32(36 + pcm.count))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        add32(16)
        add16(1)
        add16(1)
        add32(UInt32(sampleRate))
        add32(UInt32(sampleRate * 2))
        add16(2)
        add16(16)
        data.append(contentsOf: Array("data".utf8))
        add32(UInt32(pcm.count))
        data.append(pcm)
        try data.write(to: url, options: [.atomic])
        return url
    }
}

/// Adds the chosen music to the silent video: trimmed to the video length, with a
/// fade in and a fade out and the chosen volume. With no audio the video is untouched.
enum AlbumAudioMux {
    static func mux(videoURL: URL, audioURL: URL, plan: AlbumAudioTrimPlan) async throws -> URL {
        guard plan.duration > 0 else {
            throw AlbumVideoExportError.writerFailed("The audio file has no sound for this video length.")
        }
        let videoAsset = AVURLAsset(url: videoURL)
        let audioAsset = AVURLAsset(url: audioURL)
        guard let videoSource = try await videoAsset.loadTracks(withMediaType: .video).first,
              let audioSource = try await audioAsset.loadTracks(withMediaType: .audio).first else {
            throw AlbumVideoExportError.writerFailed("The chosen file has no audio track.")
        }
        let videoTime = try await videoAsset.load(.duration)
        let audioTime = try await audioAsset.load(.duration)
        let videoSeconds = videoTime.seconds
        let audioSeconds = audioTime.seconds
        let usable = min(plan.duration, min(videoSeconds, audioSeconds))
        guard usable > 0 else {
            throw AlbumVideoExportError.writerFailed("The audio file is too short for this video.")
        }
        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw AlbumVideoExportError.writerFailed("The video tracks could not be joined.")
        }
        try videoTrack.insertTimeRange(CMTimeRange(start: .zero, duration: videoTime), of: videoSource, at: .zero)
        videoTrack.preferredTransform = try await videoSource.load(.preferredTransform)
        let trimRange = CMTimeRange(start: .zero, duration: CMTime(seconds: usable, preferredTimescale: 600))
        try audioTrack.insertTimeRange(trimRange, of: audioSource, at: .zero)

        let mix = AVMutableAudioMix()
        let parameters = AVMutableAudioMixInputParameters(track: audioTrack)
        parameters.setVolume(plan.volume, at: .zero)
        if plan.fadeIn > 0 {
            parameters.setVolumeRamp(fromStartVolume: 0,
                                     toEndVolume: plan.volume,
                                     timeRange: CMTimeRange(start: .zero, duration: CMTime(seconds: plan.fadeIn, preferredTimescale: 600)))
        }
        if plan.fadeOut > 0 {
            let start = max(0, usable - plan.fadeOut)
            parameters.setVolumeRamp(fromStartVolume: plan.volume,
                                     toEndVolume: 0,
                                     timeRange: CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                                            duration: CMTime(seconds: plan.fadeOut, preferredTimescale: 600)))
        }
        mix.inputParameters = [parameters]

        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("MediaPics-AlbumVideo-Music-\(UUID().uuidString).mp4")
        try? FileManager.default.removeItem(at: outputURL)
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw AlbumVideoExportError.writerFailed("The audio mixer could not start.")
        }
        session.outputURL = outputURL
        session.outputFileType = .mp4
        session.audioMix = mix
        session.shouldOptimizeForNetworkUse = false
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously {
                continuation.resume()
            }
        }
        guard session.status == .completed else {
            throw AlbumVideoExportError.writerFailed(session.error?.localizedDescription ?? "The music could not be added to the video.")
        }
        return outputURL
    }
}

/// One fitted text overlay drawn on a video frame. The text is always inside the
/// TikTok middle safe zone and its font is the largest size that fits the whole text.
struct AlbumVideoTextOverlay: Equatable, Sendable {
    let text: String
    let fontSize: CGFloat
    let rect: CGRect
    let isEndCard: Bool

    var font: UIFont {
        UIFont.systemFont(ofSize: fontSize, weight: isEndCard ? .heavy : .bold)
    }
}

/// Places and sizes video text. The middle safe zone keeps text away from the top
/// caption area, the bottom caption and controls, and the right-side TikTok buttons.
enum AlbumVideoTextLayout {
    static func safeRect(canvas: CGSize) -> CGRect {
        let width = max(1, canvas.width)
        let height = max(1, canvas.height)
        if height > width * 1.2 {
            return CGRect(x: width * 0.06, y: height * 0.20, width: width * 0.74, height: height * 0.46)
        }
        return CGRect(x: width * 0.06, y: height * 0.15, width: width * 0.74, height: height * 0.60)
    }

    static func measuredHeight(text: String, fontSize: CGFloat, weight: UIFont.Weight, width: CGFloat) -> CGFloat {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: fontSize, weight: weight),
            .paragraphStyle: paragraph
        ]
        let bounds = (text as NSString).boundingRect(with: CGSize(width: max(1, width), height: .greatestFiniteMagnitude),
                                                     options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                     attributes: attributes,
                                                     context: nil)
        return ceil(bounds.height)
    }

    static func fittedFontSize(text: String, in box: CGSize, preferred: CGFloat, weight: UIFont.Weight) -> CGFloat {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, box.width > 0, box.height > 0 else { return 1 }
        var low: CGFloat = 1
        var high = max(1, preferred)
        for _ in 0..<22 {
            let mid = (low + high) / 2
            let height = measuredHeight(text: clean, fontSize: mid, weight: weight, width: box.width)
            if height <= box.height {
                low = mid
            } else {
                high = mid
            }
        }
        return max(1, floor(low * 10) / 10)
    }

    static func overlay(text: String,
                        canvas: CGSize,
                        preferredFontSize: CGFloat,
                        isEndCard: Bool) -> AlbumVideoTextOverlay? {
        let clean = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(isEndCard ? AlbumVideoSettings.maxEndCardLength : AlbumVideoSettings.maxTitleLength))
        guard !clean.isEmpty else { return nil }
        let safe = safeRect(canvas: canvas)
        let box = safe.insetBy(dx: safe.width * 0.04, dy: safe.height * 0.04)
        let weight: UIFont.Weight = isEndCard ? .heavy : .bold
        let size = fittedFontSize(text: clean, in: box.size, preferred: preferredFontSize, weight: weight)
        let height = min(box.height, measuredHeight(text: clean, fontSize: size, weight: weight, width: box.width))
        let y = isEndCard ? box.midY - height / 2 : box.minY + box.height * 0.04
        let rect = CGRect(x: box.minX, y: min(max(y, box.minY), max(box.minY, box.maxY - height)), width: box.width, height: height)
        return AlbumVideoTextOverlay(text: clean, fontSize: size, rect: rect, isEndCard: isEndCard)
    }

    static func draw(_ overlay: AlbumVideoTextOverlay, in context: CGContext) {
        UIGraphicsPushContext(context)
        let scrim = UIBezierPath(roundedRect: overlay.rect.insetBy(dx: -20, dy: -14), cornerRadius: 28)
        UIColor.black.withAlphaComponent(0.38).setFill()
        scrim.fill()
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        let attributes: [NSAttributedString.Key: Any] = [
            .font: overlay.font,
            .foregroundColor: UIColor.white,
            .paragraphStyle: paragraph,
            .strokeColor: UIColor.black.withAlphaComponent(0.55),
            .strokeWidth: -2.0
        ]
        (overlay.text as NSString).draw(with: overlay.rect,
                                        options: [.usesLineFragmentOrigin, .usesFontLeading],
                                        attributes: attributes,
                                        context: nil)
        UIGraphicsPopContext()
    }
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
        let canvas = CGSize(width: plan.width, height: plan.height)
        let titleOverlay = AlbumVideoTextLayout.overlay(text: settings.effectiveTitle,
                                                        canvas: canvas,
                                                        preferredFontSize: CGFloat(plan.width) * 0.075,
                                                        isEndCard: false)
        let endCardOverlay = AlbumVideoTextLayout.overlay(text: settings.effectiveEndCard,
                                                          canvas: canvas,
                                                          preferredFontSize: CGFloat(plan.width) * 0.095,
                                                          isEndCard: true)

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
            let showEndCard = timeline.isEndCardFrame(frame)
            let drawn = drawFrame(into: buffer,
                                  width: plan.width,
                                  height: plan.height,
                                  primary: primary,
                                  primaryZoom: state.primaryZoom,
                                  secondary: secondary,
                                  secondaryAlpha: state.secondaryAlpha,
                                  secondaryZoom: state.secondaryZoom,
                                  titleOverlay: showEndCard ? nil : titleOverlay,
                                  endCardOverlay: showEndCard ? endCardOverlay : nil)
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
        if let audioURL = settings.audioURL {
            let audioDuration = await AlbumBeatDetector.duration(of: audioURL)
            let trim = AlbumAudioTrimPlan.plan(audioDuration: audioDuration,
                                               videoDuration: timeline.totalDuration,
                                               volume: settings.musicVolume,
                                               fadeIn: settings.musicFadeIn,
                                               fadeOut: settings.musicFadeOut)
            let mixed = try await AlbumAudioMux.mux(videoURL: outputURL, audioURL: audioURL, plan: trim)
            try? FileManager.default.removeItem(at: outputURL)
            return mixed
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
                                  secondaryZoom: Double,
                                  titleOverlay: AlbumVideoTextOverlay?,
                                  endCardOverlay: AlbumVideoTextOverlay?) -> Bool {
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
        if let titleOverlay {
            AlbumVideoTextLayout.draw(titleOverlay, in: context)
        }
        if let endCardOverlay {
            AlbumVideoTextLayout.draw(endCardOverlay, in: context)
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
