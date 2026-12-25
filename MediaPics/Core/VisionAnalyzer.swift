import Foundation
import Vision
import CoreImage
import UIKit
import ImageIO

struct VisionAnalysisResult {
    var labels: [String]
    var hasFace: Bool
    var hasPerson: Bool
    var hasAnimal: Bool
    var faceCount: Int
    var isDocument: Bool
    var aestheticsScore: Float
    var isUtility: Bool
    var ocrText: String
    var focusX: Double
    var focusY: Double
    var averageColor: RGBAColor
    var dominantColor: RGBAColor
    var featureVector: [Float]
    /// Area of the biggest detected face as a share of the whole image (0 when there is no face).
    var largestFaceArea: Double = 0
    /// Feature print of the biggest face region, used for recurring-face groups.
    var faceVector: [Float] = []
    /// Number of detected faces whose eyes look closed.
    var closedEyes: Int = 0
    /// Average Vision face capture quality (0...1), 0 when there is no face.
    var faceCaptureQuality: Double = 0
    /// Share of the image covered by detected text boxes (0...1).
    var textOverlayShare: Double = 0
}

/// Runs Apple's Vision requests and Core Image colour extraction on one image.
/// This is real on-device photo understanding. Nothing here uses the network.
enum VisionAnalyzer {
    private static let ciContext = CIContext(options: [.cacheIntermediates: false])
    private static let colorSpace = CGColorSpaceCreateDeviceRGB()
    private static let documentWords: Set<String> = ["document", "text", "receipt", "page", "paper", "screenshot", "whiteboard", "spreadsheet", "form", "letter"]

    static func analyze(cgImage: CGImage, orientation: CGImagePropertyOrientation = .up) -> VisionAnalysisResult {
        let classify = VNClassifyImageRequest()
        let faces = VNDetectFaceRectanglesRequest()
        let faceLandmarks = VNDetectFaceLandmarksRequest()
        let faceQuality = VNDetectFaceCaptureQualityRequest()
        let humans = VNDetectHumanRectanglesRequest()
        humans.upperBodyOnly = false
        let animals = VNRecognizeAnimalsRequest()
        let textRequest = VNRecognizeTextRequest()
        textRequest.recognitionLevel = .fast
        textRequest.usesLanguageCorrection = false
        let saliency = VNGenerateAttentionBasedSaliencyImageRequest()
        let featureRequest = VNGenerateImageFeaturePrintRequest()
        let aesthetics = VNCalculateImageAestheticsScoresRequest()

        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
        try? handler.perform([classify, faces, faceLandmarks, faceQuality, humans, animals, textRequest, saliency, featureRequest])
        try? handler.perform([aesthetics])

        // Scene labels from Vision's classifier.
        var labels: [String] = []
        if let observations = classify.results {
            for observation in observations.sorted(by: { $0.confidence > $1.confidence }) where observation.confidence >= 0.20 {
                let label = LabelCatalog.canonical(observation.identifier)
                if !label.isEmpty && !labels.contains(label) { labels.append(label) }
                if labels.count >= 10 { break }
            }
        }

        // Faces and people.
        let faceObservations = faces.results ?? []
        let hasFace = !faceObservations.isEmpty
        let hasPerson = hasFace || !(humans.results ?? []).isEmpty
        let faceCount = faceObservations.count

        // Animals.
        let animalObservations = animals.results ?? []
        let hasAnimal = animalObservations.contains { !$0.labels.isEmpty }
            || LabelCatalog.matches(AssetRecord(id: "probe", labels: labels), groupID: "animals")

        // On-screen text.
        let ocrPieces = (textRequest.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        let ocrText = String(ocrPieces.joined(separator: " ").prefix(600))
        let textObservationCount = textRequest.results?.count ?? 0
        let textBoxArea = (textRequest.results ?? []).reduce(0.0) { sum, observation in
            let box = observation.boundingBox
            let area = max(0, min(1, box.width)) * max(0, min(1, box.height))
            return sum + Double(area)
        }
        let textOverlayShare = min(1, textBoxArea)

        // Eyes open: the landmark points outline each eye. A very flat eye outline means
        // the eyes are closed. Vision's face capture quality also drops for closed eyes.
        var closedEyes = 0
        for observation in faceLandmarks.results ?? [] {
            guard let landmarks = observation.landmarks else { continue }
            var closed = false
            for region in [landmarks.leftEye, landmarks.rightEye].compactMap({ $0 }) {
                let points = region.normalizedPoints
                guard points.count >= 3 else { continue }
                let xs = points.map { Double($0.x) }
                let ys = points.map { Double($0.y) }
                let width = (xs.max() ?? 0) - (xs.min() ?? 0)
                let height = (ys.max() ?? 0) - (ys.min() ?? 0)
                if width > 0.001 && height / width < 0.16 { closed = true }
            }
            if closed { closedEyes += 1 }
        }
        let qualityValues = (faceQuality.results ?? []).compactMap { ($0 as? VNFaceObservation)?.faceCaptureQuality }.map { Double($0) }
        let faceCaptureQuality = qualityValues.isEmpty ? 0 : qualityValues.reduce(0, +) / Double(qualityValues.count)
        let isDocument = labels.contains(where: { documentWords.contains($0) })
            || (ocrText.count >= 120 && textObservationCount >= 5)
            || ocrText.count >= 220

        // Real aesthetics score from iOS 18 Vision.
        let aestheticObservation = aesthetics.results?.first
        let aestheticsScore = aestheticObservation?.overallScore ?? 0
        let isUtility = aestheticObservation?.isUtility ?? false

        // Crop focus: biggest face, otherwise the attention saliency box.
        var focusX = 0.5
        var focusY = 0.5
        var largestFaceArea = 0.0
        var faceVector: [Float] = []
        if let biggestFace = faceObservations.max(by: { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height }) {
            focusX = Double(biggestFace.boundingBox.midX)
            focusY = Double(1.0 - biggestFace.boundingBox.midY)
            largestFaceArea = Double(biggestFace.boundingBox.width * biggestFace.boundingBox.height)
            // A real feature print of just the face region, for same-face grouping inside the library.
            let faceRequest = VNGenerateImageFeaturePrintRequest()
            faceRequest.regionOfInterest = biggestFace.boundingBox
            let faceHandler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
            try? faceHandler.perform([faceRequest])
            if let observation = faceRequest.results?.first {
                faceVector = floatVector(from: observation)
            }
        } else if let box = (saliency.results?.first?.salientObjects ?? []).max(by: { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height })?.boundingBox {
            focusX = Double(box.midX)
            focusY = Double(1.0 - box.midY)
        }
        focusX = max(0.08, min(0.92, focusX))
        focusY = max(0.08, min(0.92, focusY))

        // Feature print as raw Float32 values for similarity and duplicate checks.
        var featureVector: [Float] = []
        if let observation = featureRequest.results?.first {
            featureVector = floatVector(from: observation)
        }

        let colors = colors(for: cgImage)

        return VisionAnalysisResult(labels: labels,
                                    hasFace: hasFace,
                                    hasPerson: hasPerson,
                                    hasAnimal: hasAnimal,
                                    faceCount: faceCount,
                                    isDocument: isDocument,
                                    aestheticsScore: aestheticsScore,
                                    isUtility: isUtility,
                                    ocrText: ocrText,
                                    focusX: focusX,
                                    focusY: focusY,
                                    averageColor: colors.average,
                                    dominantColor: colors.dominant,
                                    featureVector: featureVector,
                                    largestFaceArea: largestFaceArea,
                                    faceVector: faceVector,
                                    closedEyes: closedEyes,
                                    faceCaptureQuality: faceCaptureQuality,
                                    textOverlayShare: textOverlayShare)
    }

    // MARK: - Feature print

    private static func floatVector(from observation: VNFeaturePrintObservation) -> [Float] {
        let data = observation.data
        let count = observation.elementCount
        guard count > 0, !data.isEmpty else { return [] }
        if observation.elementType == .double {
            let usable = min(count, data.count / MemoryLayout<Double>.size)
            guard usable > 0 else { return [] }
            var doubles = [Double](repeating: 0, count: usable)
            _ = doubles.withUnsafeMutableBytes { data.copyBytes(to: $0) }
            return doubles.map { Float($0) }
        }
        let usable = min(count, data.count / MemoryLayout<Float>.size)
        guard usable > 0 else { return [] }
        var floats = [Float](repeating: 0, count: usable)
        _ = floats.withUnsafeMutableBytes { data.copyBytes(to: $0) }
        return floats
    }

    // MARK: - Core Image colours

    static func colors(for cgImage: CGImage) -> (average: RGBAColor, dominant: RGBAColor) {
        let fallback = RGBAColor(r: 0.5, g: 0.5, b: 0.5, a: 1)
        let input = CIImage(cgImage: cgImage)
        guard let averageFilter = CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: input,
            kCIInputExtentKey: CIVector(cgRect: input.extent)
        ]), let averageOutput = averageFilter.outputImage else { return (fallback, fallback) }

        var averagePixel = [UInt8](repeating: 0, count: 4)
        ciContext.render(averageOutput, toBitmap: &averagePixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: colorSpace)
        let average = RGBAColor(r: Double(averagePixel[0]) / 255.0, g: Double(averagePixel[1]) / 255.0, b: Double(averagePixel[2]) / 255.0, a: 1)

        // Dominant colour: scale down with Core Image, then pick the fullest 4-bit colour bucket.
        let maxDimension = max(input.extent.width, input.extent.height)
        guard maxDimension > 0 else { return (average, average) }
        let scale = 24.0 / maxDimension
        let small = input.applyingFilter("CILanczosScaleTransform", parameters: [
            kCIInputScaleKey: scale,
            kCIInputAspectRatioKey: 1.0
        ])
        let width = max(1, min(24, Int(small.extent.width.rounded())))
        let height = max(1, min(24, Int(small.extent.height.rounded())))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        ciContext.render(small, toBitmap: &pixels, rowBytes: width * 4, bounds: CGRect(x: small.extent.minX, y: small.extent.minY, width: CGFloat(width), height: CGFloat(height)), format: .RGBA8, colorSpace: colorSpace)

        var buckets: [Int: (r: Double, g: Double, b: Double, count: Int)] = [:]
        for index in stride(from: 0, to: pixels.count - 3, by: 4) {
            let r = Int(pixels[index]), g = Int(pixels[index + 1]), b = Int(pixels[index + 2])
            let key = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4)
            let current = buckets[key] ?? (0, 0, 0, 0)
            buckets[key] = (current.r + Double(r), current.g + Double(g), current.b + Double(b), current.count + 1)
        }
        guard let best = buckets.values.max(by: { $0.count < $1.count }), best.count > 0 else { return (average, average) }
        let dominant = RGBAColor(r: best.r / Double(best.count) / 255.0, g: best.g / Double(best.count) / 255.0, b: best.b / Double(best.count) / 255.0, a: 1)
        return (average, dominant)
    }
}
