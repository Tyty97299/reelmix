import Foundation
import Photos
import UIKit
import CoreLocation
import ImageIO

/// Saves the index in small batches instead of after every photo, so a large library
/// does not rewrite the whole manifest thousands of times. A pause, cancel or the end
/// of the scan always saves first.
enum ScanBatchPolicy {
    static let maxUnsaved = 20
    static let maxSeconds: TimeInterval = 2.0

    static func shouldSave(unsaved: Int, secondsSinceSave: TimeInterval) -> Bool {
        unsaved >= maxUnsaved || secondsSinceSave >= maxSeconds
    }
}

/// Real tagging progress for the index gate.
struct ScanUpdate: Sendable {
    var total: Int
    var tagged: Int
    var scannedThisRun: Int
    var pendingAtStart: Int
    var isDone: Bool
    var wasCancelled: Bool
    var lastTagLine: String? = nil
    /// True when the tagger paused on purpose (UI test hook `-mediapics.pausedTagging`).
    var paused: Bool = false
}

struct ScanOutcome: Sendable {
    var total: Int
    var tagged: Int
    var scanned: Int
    var cancelled: Bool
    var alreadyRunning: Bool
    var paused: Bool = false
}

/// Tags every photo in the library with Vision, in resumable chunks. Videos and screen
/// recordings are skipped: the index is photo-only. Progress counts are real: tagged
/// photos out of the whole photo library. The scan saves every photo, so it resumes
/// by itself after a restart or a memory warning.
actor ScanEngine {
    static let shared = ScanEngine()
    private var isScanning = false
    /// UI test hook: when true, the first scan pauses after this many photos.
    private var pauseAfterPhotos: Int? = ProcessInfo.processInfo.arguments.contains("-mediapics.pausedTagging") ? 5 : nil

    /// Outcome when a scan is asked to start while another scan is still running.
    /// The tagged count is the real count from the index, never the whole library.
    static func busyOutcome(total: Int, tagged: Int) -> ScanOutcome {
        ScanOutcome(total: total,
                    tagged: min(max(0, tagged), max(0, total)),
                    scanned: 0,
                    cancelled: true,
                    alreadyRunning: true)
    }

    private func currentTaggedCount(assets: [PHAsset], store: AssetIndexStore) async -> Int {
        let existing = await store.allRecords()
        var map: [String: AssetRecord] = [:]
        for record in existing { map[record.id] = record }
        var modifications: [String: Date?] = [:]
        for asset in assets { modifications[asset.localIdentifier] = asset.modificationDate }
        return IndexGate.taggedCount(records: map, photoIDs: assets.map(\.localIdentifier), modificationDates: modifications)
    }

    func scan(store: AssetIndexStore, progress: @escaping @Sendable (ScanUpdate) -> Void) async -> ScanOutcome {
        while isScanning {
            if Task.isCancelled {
                let assets = PhotoLibraryService.fetchPhotoAssets()
                let tagged = await currentTaggedCount(assets: assets, store: store)
                return ScanEngine.busyOutcome(total: assets.count, tagged: tagged)
            }
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        isScanning = true
        defer { isScanning = false }

        let assets = PhotoLibraryService.fetchPhotoAssets()
        let total = assets.count
        let existingRecords = await store.allRecords()
        var recordsByID: [String: AssetRecord] = [:]
        for record in existingRecords { recordsByID[record.id] = record }

        var pending: [PHAsset] = []
        var upToDate = 0
        for asset in assets {
            if let record = recordsByID[asset.localIdentifier], record.isCurrent(forModificationDate: asset.modificationDate), IndexGate.isTagged(record) {
                upToDate += 1
            } else {
                pending.append(asset)
            }
        }

        var tagged = upToDate
        let pendingAtStart = pending.count
        progress(ScanUpdate(total: total, tagged: tagged, scannedThisRun: 0, pendingAtStart: pendingAtStart, isDone: pending.isEmpty, wasCancelled: false))

        if pending.isEmpty {
            await store.completeScan()
            return ScanOutcome(total: total, tagged: total, scanned: 0, cancelled: false, alreadyRunning: false)
        }

        let pauseLimit = pauseAfterPhotos
        var scanned = 0
        var cancelled = false
        var paused = false
        var unsaved = 0
        var lastSave = Date()
        for asset in pending {
            if Task.isCancelled {
                cancelled = true
                break
            }
            if let pauseLimit, scanned >= pauseLimit {
                paused = true
                pauseAfterPhotos = nil
                break
            }
            let record = await analyze(asset: asset, store: store)
            await store.upsert(record)
            unsaved += 1
            let now = Date()
            // Save in small batches for speed; a pause, cancel or crash still resumes cleanly.
            if ScanBatchPolicy.shouldSave(unsaved: unsaved, secondsSinceSave: now.timeIntervalSince(lastSave)) {
                await store.save()
                unsaved = 0
                lastSave = now
            }
            scanned += 1
            tagged += 1
            progress(ScanUpdate(total: total, tagged: tagged, scannedThisRun: scanned, pendingAtStart: pendingAtStart, isDone: tagged >= total, wasCancelled: false, lastTagLine: record.tags?.oneLine))
        }
        await store.save()
        if !cancelled && !paused {
            await store.completeScan()
        }
        let done = !cancelled && !paused && tagged >= total
        progress(ScanUpdate(total: total, tagged: tagged, scannedThisRun: scanned, pendingAtStart: pendingAtStart, isDone: done, wasCancelled: cancelled, paused: paused))
        return ScanOutcome(total: total, tagged: tagged, scanned: scanned, cancelled: cancelled, alreadyRunning: false, paused: paused)
    }

    /// True when some photo has no current tag set. Used to resume tagging by itself.
    func pendingCount(store: AssetIndexStore) async -> Int {
        let assets = PhotoLibraryService.fetchPhotoAssets()
        let existingRecords = await store.allRecords()
        var recordsByID: [String: AssetRecord] = [:]
        for record in existingRecords { recordsByID[record.id] = record }
        var pending = 0
        for asset in assets {
            if let record = recordsByID[asset.localIdentifier], record.isCurrent(forModificationDate: asset.modificationDate), IndexGate.isTagged(record) {
                continue
            }
            pending += 1
        }
        return pending
    }

    // MARK: - One asset

    /// Re-tags one photo on demand from the photo detail screen. Same real analysis as a full scan.
    func reindex(id: String, store: AssetIndexStore) async -> AssetRecord? {
        let assets = PhotoLibraryService.fetchAssetMap(ids: [id])
        guard let asset = assets[id], asset.mediaType == .image else { return nil }
        let record = await analyze(asset: asset, store: store)
        await store.upsert(record)
        await store.save()
        return record
    }

    private func analyze(asset: PHAsset, store: AssetIndexStore) async -> AssetRecord {
        let id = asset.localIdentifier
        // Read the real place name from the photo's GPS coordinates on this device.
        var place: ResolvedPlace? = nil
        if let coordinate = asset.location?.coordinate {
            place = await PlaceResolver.resolve(latitude: coordinate.latitude,
                                                longitude: coordinate.longitude,
                                                cacheDirectory: store.directoryURL)
        }

        var result: VisionAnalysisResult?
        var screenshot = false
        var sharpness: Double? = nil
        var exposure: Double? = nil
        var fingerprint: String? = nil
        var motionBlur = false
        var cameraMetadata: Bool? = nil
        var isPNG = false
        var flatShare = 0.0

        if let payload = await PhotoLibraryService.imageData(for: asset) {
            var measured: (sharpness: Double, exposure: Double, fingerprint: String, flatShare: Double, motionBlur: Bool)? = nil
            isPNG = (payload.uti ?? "").lowercased() == "public.png"
            let decoded: VisionAnalysisResult? = autoreleasepool { () -> VisionAnalysisResult? in
                // Decode at most 2048 px on the long side: Vision and quality checks do not
                // need a full 48 MP bitmap, and the smaller decode is much faster.
                guard let source = CGImageSourceCreateWithData(payload.data as CFData, nil) else { return nil }
                cameraMetadata = ImageQuality.hasCameraMetadata(in: source) || ImageQuality.pngHasCameraMetadata(data: payload.data)
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: false,
                    kCGImageSourceThumbnailMaxPixelSize: 2048,
                    kCGImageSourceShouldCacheImmediately: true
                ]
                guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
                let analysis = VisionAnalyzer.analyze(cgImage: cgImage, orientation: payload.orientation)
                let quality = ImageQuality.measure(cgImage: cgImage)
                if !quality.fingerprint.isEmpty { measured = quality }
                return analysis
            }
            if let measured {
                sharpness = measured.sharpness
                exposure = measured.exposure
                fingerprint = measured.fingerprint
                flatShare = measured.flatShare
                motionBlur = measured.motionBlur
            }
            result = decoded
            let utility = decoded?.isUtility ?? false
            screenshot = PhotoLibraryService.isScreenshot(asset: asset, dataUTI: payload.uti, isUtility: utility)
        }

        let resolved: VisionAnalysisResult
        var featureFile: String? = nil
        var featureCount = 0
        if let result {
            resolved = result
            if !result.featureVector.isEmpty {
                featureFile = await store.saveFeatureVector(result.featureVector, for: id)
                featureCount = featureFile == nil ? 0 : result.featureVector.count
                if !result.faceVector.isEmpty {
                    _ = await store.saveFaceVector(result.faceVector, for: id)
                }
            }
        } else {
            // Unreadable or iCloud-only photo with network access off. Keep real metadata so progress finishes.
            resolved = VisionAnalysisResult(labels: [], hasFace: false, hasPerson: false, hasAnimal: false, faceCount: 0, isDocument: false, aestheticsScore: -0.5, isUtility: true, ocrText: "", focusX: 0.5, focusY: 0.5, averageColor: RGBAColor(r: 0.5, g: 0.5, b: 0.5), dominantColor: RGBAColor(r: 0.5, g: 0.5, b: 0.5), featureVector: [])
        }
        return makeRecord(asset: asset, result: resolved, featureFile: featureFile, featureCount: featureCount, screenshot: screenshot, place: place, sharpness: sharpness, exposure: exposure, fingerprint: fingerprint, motionBlur: motionBlur, cameraMetadata: cameraMetadata, isPNG: isPNG, flatColorShare: flatShare)
    }

    private func makeRecord(asset: PHAsset, result: VisionAnalysisResult, featureFile: String?, featureCount: Int, screenshot: Bool, place: ResolvedPlace?, sharpness: Double?, exposure: Double?, fingerprint: String?, motionBlur: Bool, cameraMetadata: Bool?, isPNG: Bool, flatColorShare: Double) -> AssetRecord {
        let coordinate = asset.location?.coordinate
        var evidence = TagEvidence()
        evidence.labels = result.labels
        evidence.hasFace = result.hasFace
        evidence.hasPerson = result.hasPerson
        evidence.hasAnimal = result.hasAnimal
        evidence.faceCount = result.faceCount
        evidence.isDocument = result.isDocument
        evidence.isScreenshot = screenshot
        evidence.isUtility = result.isUtility
        evidence.isVideo = false
        evidence.isScreenRecording = false
        evidence.aestheticsScore = result.aestheticsScore
        evidence.ocrText = result.ocrText
        evidence.pixelWidth = asset.pixelWidth
        evidence.pixelHeight = asset.pixelHeight
        evidence.creationDate = asset.creationDate
        evidence.placeName = place?.name
        evidence.country = place?.country
        evidence.averageColor = result.averageColor
        evidence.dominantColor = result.dominantColor
        evidence.sharpness = sharpness
        evidence.exposure = exposure
        evidence.fingerprint = fingerprint
        evidence.motionBlur = motionBlur
        evidence.closedEyes = result.closedEyes > 0 ? result.closedEyes : nil
        evidence.faceCaptureQuality = result.faceCaptureQuality > 0 ? result.faceCaptureQuality : nil
        evidence.textOverlayShare = result.textOverlayShare
        evidence.largestFaceArea = result.largestFaceArea
        evidence.hasCameraMetadata = cameraMetadata
        evidence.isPNG = isPNG
        evidence.flatColorShare = flatColorShare
        let tags = PhotoTagger.tags(from: evidence, calendar: .current)
        return AssetRecord(id: asset.localIdentifier,
                           creationDate: asset.creationDate,
                           modificationDate: asset.modificationDate,
                           isVideo: false,
                           pixelWidth: asset.pixelWidth,
                           pixelHeight: asset.pixelHeight,
                           duration: 0,
                           labels: result.labels,
                           hasFace: result.hasFace,
                           hasPerson: result.hasPerson,
                           hasAnimal: result.hasAnimal,
                           faceCount: result.faceCount,
                           isDocument: result.isDocument,
                           isScreenshot: screenshot,
                           isUtility: result.isUtility,
                           aestheticsScore: result.aestheticsScore,
                           ocrText: result.ocrText,
                           latitude: coordinate?.latitude,
                           longitude: coordinate?.longitude,
                           placeName: place?.name,
                           country: place?.country,
                           countryCode: place?.countryCode,
                           focusX: result.focusX,
                           focusY: result.focusY,
                           averageColor: result.averageColor,
                           dominantColor: result.dominantColor,
                           featureFile: featureFile,
                           featureCount: featureCount,
                           scannedAt: Date(),
                           scannerVersion: AssetRecord.currentScannerVersion,
                           tags: tags)
    }
}
