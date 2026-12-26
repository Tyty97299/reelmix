import Foundation
import CoreGraphics
import ImageIO

/// Raw evidence for one asset: what Vision and Photos metadata actually say.
/// The tagger below turns it into PhotoTags with plain rules and leaves anything unsure unknown.
struct TagEvidence: Sendable {
    var labels: [String] = []
    var hasFace: Bool = false
    var hasPerson: Bool = false
    var hasAnimal: Bool = false
    var faceCount: Int = 0
    var isDocument: Bool = false
    var isScreenshot: Bool = false
    var isUtility: Bool = false
    var isVideo: Bool = false
    var isScreenRecording: Bool = false
    var aestheticsScore: Float = 0
    var ocrText: String = ""
    var pixelWidth: Int = 0
    var pixelHeight: Int = 0
    var creationDate: Date? = nil
    var placeName: String? = nil
    var area: String? = nil
    var region: String? = nil
    var country: String? = nil
    var averageColor: RGBAColor? = nil
    var dominantColor: RGBAColor? = nil
    var sharpness: Double? = nil
    var exposure: Double? = nil
    var fingerprint: String? = nil
    var largestFaceArea: Double? = nil
    /// True when the file carries EXIF camera fields (make, model, lens, shutter or focal length).
    var hasCameraMetadata: Bool? = nil
    var isPNG: Bool = false
    var flatColorShare: Double = 0
    /// True when the pixels show directional motion blur rather than simple softness.
    var motionBlur: Bool = false
    /// Number of detected faces whose eyes look closed.
    var closedEyes: Int? = nil
    /// Average Vision face capture quality (0...1).
    var faceCaptureQuality: Double? = nil
    /// Share of the image covered by detected text boxes (0...1).
    var textOverlayShare: Double? = nil
}

/// On-device rules from Vision output. Every tag has a reason, and anything unsure stays unknown.
enum PhotoTagger {
    static let version = 4

    private static let cityWords: [String] = [
        "city", "cityscape", "skyline", "street", "urban", "downtown", "building", "buildings",
        "architecture", "skyscraper", "bridge", "tower", "town", "metropolis", "plaza", "traffic", "crosswalk", "streetwear"
    ]
    private static let indoorWords: [String] = [
        "indoor", "room", "interior", "living room", "bedroom", "kitchen", "restaurant", "cafe", "office",
        "classroom", "bathroom", "hallway", "furniture", "sofa", "couch", "bed", "desk", "table"
    ]
    private static let snowWords: [String] = ["snow", "snowy", "snowing", "snowfall", "blizzard"]
    private static let rainWords: [String] = ["rain", "rainy", "raining", "umbrella", "storm", "thunderstorm"]
    private static let fogWords: [String] = ["fog", "foggy", "mist", "misty", "haze"]
    private static let sunnyWords: [String] = ["sunny", "sunshine", "sunlight", "sun", "clear sky", "blue sky"]
    private static let cloudyWords: [String] = ["cloud", "clouds", "cloudy", "overcast"]
    private static let nightWords: [String] = ["night", "nighttime", "night time", "moon", "stars", "milky way", "fireworks", "city lights", "after dark", "neon"]
    private static let sunsetWords: [String] = ["sunset", "sunrise", "dusk", "dawn", "golden hour"]
    /// Labels that point to drawn or designed images rather than a camera capture.
    private static let graphicWords: [String] = [
        "illustration", "logo", "graphic", "graphic design", "cartoon", "comic", "clip art", "clipart",
        "drawing", "sketch", "painting", "digital art", "abstract art", "wallpaper", "poster", "banner",
        "icon", "app icon", "emblem", "symbol", "font", "typography", "video game", "game art",
        "screenshot", "text", "meme", "collage", "pattern", "design"
    ]
    private static let actionWords: [String] = [
        "sport", "sports", "ball", "basketball", "soccer", "football", "tennis", "running", "gym", "weightlifting",
        "skateboard", "skateboarding", "bicycle", "cycling", "bike", "swimming", "surfing", "skiing", "snowboarding",
        "dance", "dancing", "boxing", "race", "racing", "motorcycle", "stadium", "concert", "jumping", "fitness", "athlete"
    ]

    static func tags(from evidence: TagEvidence, calendar: Calendar = .current) -> PhotoTags {
        let labels = evidence.labels.map { LabelCatalog.canonical($0) }
        var tags = PhotoTags()
        tags.tagVersion = version
        tags.isVideo = evidence.isVideo
        tags.isScreenRecording = evidence.isVideo && evidence.isScreenRecording
        tags.dominantHex = evidence.dominantColor?.hexString
        tags.placeName = evidence.placeName
        tags.area = evidence.area
        tags.region = evidence.region
        tags.country = evidence.country
        tags.faces = evidence.hasFace ? evidence.faceCount : nil
        tags.orientation = orientationWord(width: evidence.pixelWidth, height: evidence.pixelHeight)

        let food = has(labels, LabelCatalog.group(id: "food")?.labels ?? [])
        let animal = evidence.hasAnimal || has(labels, LabelCatalog.group(id: "animals")?.labels ?? []) || has(labels, LabelCatalog.group(id: "pets")?.labels ?? [])
        let beach = has(labels, LabelCatalog.group(id: "beach")?.labels ?? [])
        let city = has(labels, Set(cityWords))
        let landscape = has(labels, LabelCatalog.group(id: "landscape")?.labels ?? []) || has(labels, LabelCatalog.group(id: "mountains")?.labels ?? [])
        let nature = has(labels, LabelCatalog.group(id: "nature")?.labels ?? [])
        let nightLook = has(labels, Set(nightWords))
        let indoor = has(labels, Set(indoorWords))
        let action = has(labels, Set(actionWords))
        let selfieLook = has(labels, Set(["selfie"])) || (evidence.faceCount == 1 && (evidence.largestFaceArea ?? 0) >= 0.14)
        let groupLook = evidence.faceCount >= 3
        let personLook = evidence.hasFace || evidence.hasPerson

        // A saved graphic is never a place or a scene. Only an image with no camera metadata
        // that also looks synthetic (PNG, flat colour areas, illustration/logo labels,
        // screenshot-like, a meme with text, or no faces and a simple flat look) is a graphic.
        let graphicLabel = has(labels, Set(graphicWords))
        let noCamera = evidence.hasCameraMetadata == false
        let noFaces = !evidence.hasFace && !evidence.hasPerson
        let flat = evidence.flatColorShare
        let syntheticLook = evidence.isPNG || evidence.isScreenshot || evidence.isUtility || evidence.isDocument
            || graphicLabel
            || flat >= 0.58
            || (flat >= 0.34 && noFaces)
            || (noFaces && evidence.ocrText.count >= 12)
        let graphic = noCamera && syntheticLook
        tags.hasCameraMetadata = evidence.hasCameraMetadata
        tags.isPNG = evidence.isPNG
        tags.flatColorShare = evidence.flatColorShare
        tags.isGraphic = graphic

        // What it is: facts from Photos metadata first, then scene evidence, most specific first.
        var subjects: [SubjectKind] = []
        func add(_ kind: SubjectKind) { if !subjects.contains(kind) { subjects.append(kind) } }
        if tags.isScreenRecording { add(.screenRecording) }
        if evidence.isVideo { add(.video) }
        if evidence.isScreenshot { add(.screenshot) }
        if evidence.isDocument { add(.document) }
        if groupLook { add(.group) }
        if selfieLook { add(.selfie) }
        if personLook { add(.person) }
        if food && !graphic { add(.food) }
        if animal && !graphic { add(.animal) }
        if beach && !graphic { add(.beach) }
        if city && !graphic { add(.city) }
        if landscape && !graphic { add(.landscape) }
        if nature && !graphic { add(.nature) }
        if nightLook && !graphic { add(.night) }
        if indoor { add(.indoor) }

        let subject: SubjectKind
        if tags.isScreenRecording { subject = .screenRecording }
        else if evidence.isScreenshot { subject = .screenshot }
        else if evidence.isDocument { subject = .document }
        else if groupLook { subject = .group }
        else if selfieLook { subject = .selfie }
        else if food && !graphic { subject = .food }
        else if animal && !graphic { subject = .animal }
        else if beach && !graphic { subject = .beach }
        else if city && !graphic { subject = .city }
        else if landscape && !graphic { subject = .landscape }
        else if nature && !graphic { subject = .nature }
        else if nightLook && !graphic { subject = .night }
        else if indoor { subject = .indoor }
        else if personLook { subject = .person }
        else if evidence.isVideo { subject = .video }
        else if graphic || !labels.isEmpty { subject = .other }
        else { subject = .unknown }
        if subjects.isEmpty && subject != .unknown { subjects.append(subject) }
        tags.subject = subject
        tags.subjects = subjects

        // People count. Faces are counted; a person without a detected face stays unknown.
        if evidence.hasFace { tags.peopleCount = evidence.faceCount }
        else if evidence.hasPerson { tags.peopleCount = nil }
        else { tags.peopleCount = 0 }

        // Time of day: clear sunset or night labels win, otherwise the photo's own clock.
        if has(labels, Set(sunsetWords)) {
            tags.timeOfDay = .sunset
        } else if nightLook {
            tags.timeOfDay = .night
        } else if let date = evidence.creationDate {
            tags.timeOfDay = timeOfDay(for: date, calendar: calendar)
        }
        if let date = evidence.creationDate {
            tags.season = season(for: date, calendar: calendar)
        }

        // Weather look: only when the scene clearly shows it.
        if has(labels, Set(snowWords)) { tags.weather = .snow }
        else if has(labels, Set(rainWords)) { tags.weather = .rain }
        else if has(labels, Set(fogWords)) { tags.weather = .fog }
        else if has(labels, Set(sunnyWords)) { tags.weather = .sunny }
        else if has(labels, Set(cloudyWords)) { tags.weather = .cloudy }
        else if subject == .indoor { tags.weather = .indoor }
        else { tags.weather = .unknown }

        // Colours from the real pixels.
        var colors: [String] = []
        if let dominant = evidence.dominantColor, let name = colorName(dominant) {
            colors.append(name)
        }
        if let average = evidence.averageColor {
            if let name = colorName(average), !colors.contains(name) { colors.append(name) }
            if average.warmth >= 0.10 && !colors.contains("warm") { colors.append("warm") }
            else if average.warmth <= -0.10 && !colors.contains("cool") { colors.append("cool") }
        }
        tags.colors = Array(colors.prefix(3))

        // Mood is derived from scene and colour, and stays unknown when nothing clear applies.
        if graphic { tags.mood = .unknown }
        else if nightLook || tags.timeOfDay == .night || tags.timeOfDay == .dusk { tags.mood = .moody }
        else if action { tags.mood = .energetic }
        else if animal { tags.mood = .playful }
        else if tags.timeOfDay == .sunset || tags.timeOfDay == .goldenHour || tags.timeOfDay == .dawn {
            tags.mood = personLook ? .romantic : .warm
        } else if landscape || nature || indoor || (tags.colors.contains("warm")) { tags.mood = .calm }
        else { tags.mood = .unknown }

        // Quality from measured pixels.
        tags.sharpness = evidence.sharpness
        tags.exposure = evidence.exposure
        tags.motionBlur = evidence.motionBlur
        tags.closedEyes = evidence.closedEyes
        tags.faceCaptureQuality = evidence.faceCaptureQuality
        tags.textOverlayShare = evidence.textOverlayShare
        var quality: [QualityFlag] = []
        if let sharpness = evidence.sharpness {
            if sharpness >= 0.50 { quality.append(.sharp) }
            else if sharpness >= 0.28 { quality.append(.soft) }
            else { quality.append(.blurry) }
        }
        if let exposure = evidence.exposure {
            if exposure < 0.16 { quality.append(.dark) }
            else if exposure > 0.88 { quality.append(.bright) }
        }
        if evidence.pixelWidth > 0, evidence.pixelHeight > 0, min(evidence.pixelWidth, evidence.pixelHeight) < 720 {
            quality.append(.lowResolution)
        }
        if evidence.motionBlur { quality.append(.motionBlur) }
        if let share = evidence.textOverlayShare, share >= PhotoScorer.heavyTextThreshold { quality.append(.heavyText) }
        if let closed = evidence.closedEyes, closed > 0 { quality.append(.closedEyes) }
        tags.quality = quality
        tags.fingerprint = evidence.fingerprint

        return tags
    }

    // MARK: - Rules

    private static func orientationWord(width: Int, height: Int) -> String {
        guard width > 0, height > 0 else { return "" }
        let ratio = Double(width) / Double(height)
        if ratio < 0.9 { return "portrait" }
        if ratio > 1.15 { return "landscape" }
        return "square"
    }

    static func timeOfDay(for date: Date, calendar: Calendar) -> TimeOfDay {
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 5..<7: return .dawn
        case 7..<12: return .morning
        case 12..<17: return .midday
        case 17..<19: return .goldenHour
        case 19..<20: return .sunset
        case 20..<22: return .dusk
        default: return .night
        }
    }

    static func season(for date: Date, calendar: Calendar) -> SeasonTag {
        let month = calendar.component(.month, from: date)
        switch month {
        case 12, 1, 2: return .winter
        case 3, 4, 5: return .spring
        case 6, 7, 8: return .summer
        default: return .autumn
        }
    }

    static func has(_ labels: [String], _ required: Set<String>) -> Bool {
        guard !required.isEmpty else { return false }
        for requiredLabel in required {
            for label in labels {
                if label == requiredLabel { return true }
                let tokens = Set(label.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
                if tokens.contains(requiredLabel) { return true }
            }
        }
        return false
    }

    static func has(_ labels: [String], _ words: [String]) -> Bool {
        has(labels, Set(words))
    }

    /// Plain colour name from real RGB values, or nil when the colour is too dark or washed out to name.
    static func colorName(_ color: RGBAColor) -> String? {
        let r = max(0, min(1, color.r)), g = max(0, min(1, color.g)), b = max(0, min(1, color.b))
        let high = max(r, max(g, b))
        let low = min(r, min(g, b))
        if high < 0.16 { return "black" }
        if low > 0.86 { return "white" }
        let delta = high - low
        let saturation = high > 0 ? delta / high : 0
        if saturation < 0.16 { return high > 0.72 ? "white" : "gray" }
        var hue = 0.0
        if high == r { hue = 60 * (((g - b) / delta).truncatingRemainder(dividingBy: 6)) }
        else if high == g { hue = 60 * ((b - r) / delta + 2) }
        else { hue = 60 * ((r - g) / delta + 4) }
        if hue < 0 { hue += 360 }
        switch hue {
        case ..<15, 345...: return "red"
        case 15..<40: return "orange"
        case 40..<52: return "golden"
        case 52..<70: return "yellow"
        case 70..<165: return "green"
        case 165..<195: return "teal"
        case 195..<255: return "blue"
        case 255..<290: return "purple"
        default: return "pink"
        }
    }
}

/// Real pixel measurements from the decoded image: sharpness, exposure and a duplicate fingerprint.
enum ImageQuality {
    static let side = 64

    /// True when the image source carries real camera fields: EXIF make, model, lens,
    /// shutter time or focal length. Saved graphics and screenshots have none of these.
    static func hasCameraMetadata(in source: CGImageSource) -> Bool {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as NSDictionary? else { return false }
        func filled(_ value: Any?) -> Bool {
            if let text = value as? String { return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            return value != nil
        }
        if let tiff = props[kCGImagePropertyTIFFDictionary] as? NSDictionary {
            if filled(tiff[kCGImagePropertyTIFFMake]) || filled(tiff[kCGImagePropertyTIFFModel]) { return true }
        }
        if let exif = props[kCGImagePropertyExifDictionary] as? NSDictionary {
            if filled(exif[kCGImagePropertyExifLensModel])
                || filled(exif[kCGImagePropertyExifExposureTime])
                || filled(exif[kCGImagePropertyExifFNumber])
                || filled(exif[kCGImagePropertyExifFocalLength]) { return true }
        }
        return false
    }

    /// Fallback for PNG files that carry an eXIf chunk with camera fields: ImageIO does not
    /// always surface PNG EXIF as TIFF properties, so read the chunk directly.
    static func pngHasCameraMetadata(data: Data) -> Bool {
        let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        guard data.count > 16, Array(data.prefix(8)) == signature else { return false }
        let bytes = [UInt8](data)
        var offset = 8
        while offset + 12 <= bytes.count {
            let length = (Int(bytes[offset]) << 24) | (Int(bytes[offset + 1]) << 16) | (Int(bytes[offset + 2]) << 8) | Int(bytes[offset + 3])
            let typeStart = offset + 4
            let type = String(bytes: bytes[typeStart..<(typeStart + 4)], encoding: .ascii) ?? ""
            let dataStart = offset + 8
            guard length >= 0, dataStart + length + 4 <= bytes.count else { return false }
            if type == "eXIf" {
                let chunk = String(decoding: bytes[dataStart..<(dataStart + length)], as: UTF8.self)
                if chunk.contains("Apple") || chunk.contains("iPhone") || chunk.contains("Camera") { return true }
            }
            if type == "IEND" { break }
            offset = dataStart + length + 4
        }
        return false
    }

    /// sharpness: 0...1 from the standard deviation of the Laplacian on a 64 px grey copy.
    /// exposure: mean luminance 0...1. fingerprint: 64-bit difference hash as 16 hex digits.
    /// flatShare: share of pixels in the single most common brightness band (0...1).
    /// motionBlur: low detail with edges in one direction only, the sign of camera or subject movement.
    static func measure(cgImage: CGImage) -> (sharpness: Double, exposure: Double, fingerprint: String, flatShare: Double, motionBlur: Bool) {
        var pixels = [UInt8](repeating: 0, count: side * side)
        let drawn: Bool = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let base = raw.baseAddress,
                  let context = CGContext(data: base,
                                          width: side,
                                          height: side,
                                          bitsPerComponent: 8,
                                          bytesPerRow: side,
                                          space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return (0, 0, "", 0, false) }
        let values = pixels.map { Double($0) / 255.0 }
        let exposure = values.reduce(0, +) / Double(values.count)
        var bands = [Int](repeating: 0, count: 16)
        for value in values { bands[min(15, max(0, Int(value * 16)))] += 1 }
        let flatShare = Double(bands.max() ?? 0) / Double(max(1, values.count))

        var sum = 0.0
        var sumSquares = 0.0
        var count = 0.0
        for y in 1..<(side - 1) {
            for x in 1..<(side - 1) {
                let index = y * side + x
                let laplacian = 4 * values[index] - values[index - 1] - values[index + 1] - values[index - side] - values[index + side]
                sum += laplacian
                sumSquares += laplacian * laplacian
                count += 1
            }
        }
        let mean = sum / max(1, count)
        let variance = max(0, sumSquares / max(1, count) - mean * mean)
        let deviation = variance.squareRoot()
        let sharpness = max(0, min(1, deviation / 0.12))

        // Directional edge energy: a moving camera smears edges in one direction, so one
        // gradient axis carries almost all of the detail while the other stays flat.
        var gxEnergy = 0.0
        var gyEnergy = 0.0
        for y in 1..<(side - 1) {
            for x in 1..<(side - 1) {
                let index = y * side + x
                let gx = values[index + 1] - values[index - 1]
                let gy = values[index + side] - values[index - side]
                gxEnergy += gx * gx
                gyEnergy += gy * gy
            }
        }
        let maxEnergy = max(gxEnergy, gyEnergy)
        let minEnergy = min(gxEnergy, gyEnergy)
        let anisotropy = maxEnergy > 1e-9 ? minEnergy / maxEnergy : 1.0
        let motionBlur = deviation < 0.045 && anisotropy < 0.22

        var bits: UInt64 = 0
        var bitIndex: UInt64 = 0
        for row in 0..<8 {
            let y = min(side - 1, Int((Double(row) + 0.5) * Double(side) / 8.0))
            for column in 0..<8 {
                let x0 = min(side - 1, Int(Double(column) * Double(side) / 9.0))
                let x1 = min(side - 1, Int(Double(column + 1) * Double(side) / 9.0))
                if values[y * side + x1] > values[y * side + x0] {
                    bits |= (UInt64(1) << bitIndex)
                }
                bitIndex += 1
            }
        }
        return (sharpness, exposure, String(format: "%016llx", bits), flatShare, motionBlur)
    }

    /// Hamming distance between two hex fingerprints, or nil when either cannot be read.
    static func hamming(_ lhs: String, _ rhs: String) -> Int? {
        guard let a = UInt64(lhs, radix: 16), let b = UInt64(rhs, radix: 16) else { return nil }
        return (a ^ b).nonzeroBitCount
    }
}
