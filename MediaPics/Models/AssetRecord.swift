import Foundation
import SwiftUI
import UIKit

/// A colour stored with a scanned asset. Values are 0...1.
struct RGBAColor: Codable, Hashable, Sendable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double = 1

    var uiColor: UIColor {
        UIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: CGFloat(a))
    }

    var color: Color { Color(uiColor: uiColor) }

    var hexString: String {
        let ri = Int((max(0, min(1, r)) * 255).rounded())
        let gi = Int((max(0, min(1, g)) * 255).rounded())
        let bi = Int((max(0, min(1, b)) * 255).rounded())
        return String(format: "#%02X%02X%02X", ri, gi, bi)
    }

    /// Warmth from -1 (cool blue) to 1 (warm orange).
    var warmth: Double { (r - b) }

    var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
}

/// Everything MediaPics knows about one photo or video. Stored in the local index.
struct AssetRecord: Codable, Hashable, Identifiable, Sendable {
    static let currentScannerVersion = 2

    var id: String
    var creationDate: Date?
    var modificationDate: Date?
    var isVideo: Bool
    var pixelWidth: Int
    var pixelHeight: Int
    var duration: Double

    var labels: [String]
    var hasFace: Bool
    var hasPerson: Bool
    var hasAnimal: Bool
    var faceCount: Int
    var isDocument: Bool
    var isScreenshot: Bool
    var isUtility: Bool
    var aestheticsScore: Float
    var ocrText: String

    var latitude: Double?
    var longitude: Double?
    var placeName: String?
    /// County, district or neighbourhood from on-device reverse geocoding, when known.
    var area: String? = nil
    /// State, province or region from on-device reverse geocoding, when known.
    var region: String? = nil
    var country: String?
    var countryCode: String?

    var focusX: Double
    var focusY: Double
    var averageColor: RGBAColor?
    var dominantColor: RGBAColor?

    var featureFile: String?
    var featureCount: Int
    var scannedAt: Date
    var scannerVersion: Int
    /// Real tag set from on-device Vision analysis. Optional so older indexes still decode.
    var tags: PhotoTags? = nil

    init(id: String,
         creationDate: Date? = nil,
         modificationDate: Date? = nil,
         isVideo: Bool = false,
         pixelWidth: Int = 3024,
         pixelHeight: Int = 4032,
         duration: Double = 0,
         labels: [String] = [],
         hasFace: Bool = false,
         hasPerson: Bool = false,
         hasAnimal: Bool = false,
         faceCount: Int = 0,
         isDocument: Bool = false,
         isScreenshot: Bool = false,
         isUtility: Bool = false,
         aestheticsScore: Float = 0,
         ocrText: String = "",
         latitude: Double? = nil,
         longitude: Double? = nil,
         placeName: String? = nil,
         area: String? = nil,
         region: String? = nil,
         country: String? = nil,
         countryCode: String? = nil,
         focusX: Double = 0.5,
         focusY: Double = 0.5,
         averageColor: RGBAColor? = nil,
         dominantColor: RGBAColor? = nil,
         featureFile: String? = nil,
         featureCount: Int = 0,
         scannedAt: Date = Date(),
         scannerVersion: Int = AssetRecord.currentScannerVersion,
         tags: PhotoTags? = nil) {
        self.id = id
        self.creationDate = creationDate
        self.modificationDate = modificationDate
        self.isVideo = isVideo
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.duration = duration
        self.labels = labels
        self.hasFace = hasFace
        self.hasPerson = hasPerson
        self.hasAnimal = hasAnimal
        self.faceCount = faceCount
        self.isDocument = isDocument
        self.isScreenshot = isScreenshot
        self.isUtility = isUtility
        self.aestheticsScore = aestheticsScore
        self.ocrText = ocrText
        self.latitude = latitude
        self.longitude = longitude
        self.placeName = placeName
        self.area = area
        self.region = region
        self.country = country
        self.countryCode = countryCode
        self.focusX = focusX
        self.focusY = focusY
        self.averageColor = averageColor
        self.dominantColor = dominantColor
        self.featureFile = featureFile
        self.featureCount = featureCount
        self.scannedAt = scannedAt
        self.scannerVersion = scannerVersion
        self.tags = tags
    }

    var aspectRatio: Double {
        guard pixelHeight > 0 else { return 1 }
        return Double(pixelWidth) / Double(pixelHeight)
    }

    var isPortraitPhoto: Bool { aspectRatio < 0.9 }
    var isLandscapePhoto: Bool { aspectRatio > 1.15 }
    var shortSide: Int { min(pixelWidth, pixelHeight) }
    var hasLocation: Bool { latitude != nil && longitude != nil }
    var coordinate: (latitude: Double, longitude: Double)? {
        guard let latitude, let longitude else { return nil }
        return (latitude, longitude)
    }

    var orientationLabel: String {
        if isPortraitPhoto { return "Portrait" }
        if isLandscapePhoto { return "Landscape" }
        return "Square"
    }

    var topLabels: [String] { Array(labels.prefix(4)) }

    /// True when the record was made by the current scanner version and matches the asset's modified date.
    func isCurrent(forModificationDate modified: Date?) -> Bool {
        guard scannerVersion == AssetRecord.currentScannerVersion else { return false }
        guard let modified else { return true }
        guard let stored = modificationDate else { return false }
        return abs(stored.timeIntervalSince(modified)) < 1.0
    }
}
