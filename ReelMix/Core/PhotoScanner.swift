import Foundation
import Photos
import UIKit
import AVFoundation
import CoreLocation

struct ScanUpdate: Sendable {
    var total: Int
    var indexed: Int
    var scannedThisRun: Int
    var pendingAtStart: Int
    var isDone: Bool
    var wasCancelled: Bool
}

struct ScanOutcome: Sendable {
    var total: Int
    var indexed: Int
    var scanned: Int
    var cancelled: Bool
    var alreadyRunning: Bool
}

/// Scans every photo and video in the library with Vision, in resumable chunks.
/// Progress counts are real: indexed photos out of the whole library.
actor ScanEngine {
    static let shared = ScanEngine()
    private var isScanning = false

    func scan(store: AssetIndexStore, progress: @escaping @Sendable (ScanUpdate) -> Void) async -> ScanOutcome {
        // If another scan is already running, wait for it, then finish anything left.
        while isScanning {
            if Task.isCancelled {
                let total = await store.recordCount()
                return ScanOutcome(total: total, indexed: total, scanned: 0, cancelled: true, alreadyRunning: true)
            }
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        isScanning = true
        defer { isScanning = false }

        let assets = PhotoLibraryService.fetchAllAssets()
        let total = assets.count
        let existingRecords = await store.allRecords()
        var recordsByID: [String: AssetRecord] = [:]
        for record in existingRecords { recordsByID[record.id] = record }

        var pending: [PHAsset] = []
        var upToDate = 0
        for asset in assets {
            if let record = recordsByID[asset.localIdentifier], record.isCurrent(forModificationDate: asset.modificationDate) {
                upToDate += 1
            } else {
                pending.append(asset)
            }
        }

        var indexed = upToDate
        let pendingAtStart = pending.count
        progress(ScanUpdate(total: total, indexed: indexed, scannedThisRun: 0, pendingAtStart: pendingAtStart, isDone: pending.isEmpty, wasCancelled: false))

        if pending.isEmpty {
            await store.completeScan()
            return ScanOutcome(total: total, indexed: total, scanned: 0, cancelled: false, alreadyRunning: false)
        }

        var scanned = 0
        var cancelled = false
        for asset in pending {
            if Task.isCancelled {
                cancelled = true
                break
            }
            let record = await analyze(asset: asset, store: store)
            await store.upsert(record)
            scanned += 1
            indexed += 1
            if scanned % 5 == 0 {
                await store.save()
            }
            progress(ScanUpdate(total: total, indexed: indexed, scannedThisRun: scanned, pendingAtStart: pendingAtStart, isDone: indexed >= total, wasCancelled: false))
        }
        await store.save()
        if !cancelled {
            await store.completeScan()
        }
        progress(ScanUpdate(total: total, indexed: indexed, scannedThisRun: scanned, pendingAtStart: pendingAtStart, isDone: !cancelled && indexed >= total, wasCancelled: cancelled))
        return ScanOutcome(total: total, indexed: indexed, scanned: scanned, cancelled: cancelled, alreadyRunning: false)
    }

    // MARK: - One asset

    private func analyze(asset: PHAsset, store: AssetIndexStore) async -> AssetRecord {
        let id = asset.localIdentifier
        let isVideo = asset.mediaType == .video
        let place: Place? = {
            guard let coordinate = asset.location?.coordinate else { return nil }
            return Gazetteer.nearest(latitude: coordinate.latitude, longitude: coordinate.longitude, maxDistanceKm: 500)
        }()

        var result: VisionAnalysisResult?
        var screenshot = false

        if isVideo {
            result = await analyzeVideo(asset: asset)
        } else if let payload = await PhotoLibraryService.imageData(for: asset) {
            let decoded: VisionAnalysisResult? = autoreleasepool {
                guard let image = UIImage(data: payload.data), let cgImage = image.cgImage else { return nil }
                return VisionAnalyzer.analyze(cgImage: cgImage, orientation: payload.orientation)
            }
            result = decoded
            let utility = decoded?.isUtility ?? false
            screenshot = PhotoLibraryService.isScreenshot(asset: asset, dataUTI: payload.uti, isUtility: utility)
        }

        if let result, !result.featureVector.isEmpty {
            if let file = await store.saveFeatureVector(result.featureVector, for: id) {
                return makeRecord(asset: asset, result: result, featureFile: file, featureCount: result.featureVector.count, isVideo: isVideo, screenshot: screenshot, place: place)
            }
        }
        if let result {
            return makeRecord(asset: asset, result: result, featureFile: nil, featureCount: 0, isVideo: isVideo, screenshot: screenshot, place: place)
        }

        // Unreadable or iCloud-only asset with network access off. Keep real metadata so progress finishes.
        let fallback = VisionAnalysisResult(labels: [], hasFace: false, hasPerson: false, hasAnimal: false, faceCount: 0, isDocument: false, aestheticsScore: -0.5, isUtility: true, ocrText: "", focusX: 0.5, focusY: 0.5, averageColor: RGBAColor(r: 0.5, g: 0.5, b: 0.5), dominantColor: RGBAColor(r: 0.5, g: 0.5, b: 0.5), featureVector: [])
        return makeRecord(asset: asset, result: fallback, featureFile: nil, featureCount: 0, isVideo: isVideo, screenshot: screenshot, place: place)
    }

    private func makeRecord(asset: PHAsset, result: VisionAnalysisResult, featureFile: String?, featureCount: Int, isVideo: Bool, screenshot: Bool, place: Place?) -> AssetRecord {
        let coordinate = asset.location?.coordinate
        return AssetRecord(id: asset.localIdentifier,
                           creationDate: asset.creationDate,
                           modificationDate: asset.modificationDate,
                           isVideo: isVideo,
                           pixelWidth: asset.pixelWidth,
                           pixelHeight: asset.pixelHeight,
                           duration: asset.duration,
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
                           scannerVersion: AssetRecord.currentScannerVersion)
    }

    // MARK: - Videos

    private func analyzeVideo(asset: PHAsset) async -> VisionAnalysisResult? {
        guard let avAsset = await requestAVAsset(for: asset) else { return nil }
        let duration: Double
        if let loaded = try? await avAsset.load(.duration) {
            duration = loaded.seconds
        } else {
            duration = asset.duration
        }
        guard duration.isFinite, duration > 0.1 else { return nil }

        let generator = AVAssetImageGenerator(asset: avAsset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1024, height: 1024)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.15, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.15, preferredTimescale: 600)

        var samples: [VisionAnalysisResult] = []
        for fraction in [0.2, 0.5, 0.8] {
            if Task.isCancelled { break }
            let seconds = max(0.0, min(duration - 0.05, duration * fraction))
            let time = CMTime(seconds: seconds, preferredTimescale: 600)
            if let generated = try? await generator.image(at: time) {
                let cgImage = generated.image
                let analysis: VisionAnalysisResult = autoreleasepool(invoking: { VisionAnalyzer.analyze(cgImage: cgImage, orientation: .up) })
                samples.append(analysis)
            }
        }
        guard let merged = merge(samples) else { return nil }
        return merged
    }

    private func merge(_ samples: [VisionAnalysisResult]) -> VisionAnalysisResult? {
        guard !samples.isEmpty else { return nil }
        let middle = samples[samples.count / 2]
        var labels: [String] = []
        for sample in samples {
            for label in sample.labels where !labels.contains(label) && labels.count < 12 { labels.append(label) }
        }
        let ocr = String(samples.map(\.ocrText).filter { !$0.isEmpty }.joined(separator: " ").prefix(600))
        let docVotes = samples.filter { $0.isDocument }.count
        return VisionAnalysisResult(labels: labels,
                                    hasFace: samples.contains { $0.hasFace },
                                    hasPerson: samples.contains { $0.hasPerson },
                                    hasAnimal: samples.contains { $0.hasAnimal },
                                    faceCount: samples.map(\.faceCount).max() ?? 0,
                                    isDocument: docVotes * 2 >= samples.count,
                                    aestheticsScore: samples.map(\.aestheticsScore).max() ?? 0,
                                    isUtility: samples.allSatisfy { $0.isUtility },
                                    ocrText: ocr,
                                    focusX: middle.focusX,
                                    focusY: middle.focusY,
                                    averageColor: middle.averageColor,
                                    dominantColor: middle.dominantColor,
                                    featureVector: middle.featureVector)
    }

    private func requestAVAsset(for asset: PHAsset) async -> AVAsset? {
        await withCheckedContinuation { continuation in
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = false
            options.deliveryMode = .highQualityFormat
            options.version = .current
            PhotoLibraryService.imageManager.requestAVAsset(forVideo: asset, options: options) { avAsset, _, info in
                if (info?[PHImageCancelledKey] as? Bool) == true || info?[PHImageErrorKey] != nil {
                    continuation.resume(returning: nil)
                } else {
                    continuation.resume(returning: avAsset)
                }
            }
        }
    }
}
