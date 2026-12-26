import XCTest
import Foundation
@testable import MediaPics

enum TestCalendar {
    static func utc() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    static func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: hour)
        return utc().date(from: components)!
    }
}

enum TestFixtures {
    static func record(id: String,
                       labels: [String] = [],
                       hasFace: Bool = false,
                       hasPerson: Bool = false,
                       hasAnimal: Bool = false,
                       isVideo: Bool = false,
                       isScreenshot: Bool = false,
                       isDocument: Bool = false,
                       isUtility: Bool = false,
                       aesthetics: Float = 0.2,
                       date: Date? = nil,
                       latitude: Double? = nil,
                       longitude: Double? = nil,
                       width: Int = 3024,
                       height: Int = 4032,
                       placeName: String? = nil,
                       area: String? = nil,
                       region: String? = nil,
                       country: String? = nil,
                       countryCode: String? = nil,
                       tags: PhotoTags? = nil,
                       modificationDate: Date? = nil) -> AssetRecord {
        AssetRecord(id: id,
                    creationDate: date,
                    modificationDate: modificationDate,
                    isVideo: isVideo,
                    pixelWidth: width,
                    pixelHeight: height,
                    labels: labels,
                    hasFace: hasFace,
                    hasPerson: hasPerson,
                    hasAnimal: hasAnimal,
                    faceCount: hasFace ? 1 : 0,
                    isDocument: isDocument,
                    isScreenshot: isScreenshot,
                    isUtility: isUtility,
                    aestheticsScore: aesthetics,
                    latitude: latitude,
                    longitude: longitude,
                    placeName: placeName,
                    area: area,
                    region: region,
                    country: country,
                    countryCode: countryCode,
                    tags: tags)
    }

    static func tags(subject: SubjectKind = .landscape,
                     subjects: [SubjectKind]? = nil,
                     mood: MoodTag = .unknown,
                     peopleCount: Int? = 0,
                     timeOfDay: TimeOfDay = .midday,
                     place: String? = nil,
                     area: String? = nil,
                     region: String? = nil,
                     knownPeople: [String] = [],
                     tagVersion: Int = PhotoTagger.version,
                     cameraMetadata: Bool? = true,
                     isPNG: Bool? = false,
                     flatColorShare: Double? = 0.12,
                     isGraphic: Bool? = false,
                     sharpness: Double? = 0.8,
                     exposure: Double? = nil,
                     motionBlur: Bool? = nil,
                     closedEyes: Int? = nil,
                     faceCaptureQuality: Double? = nil,
                     textOverlayShare: Double? = nil,
                     faces: Int? = nil,
                     fingerprint: String? = nil) -> PhotoTags {
        var tags = PhotoTags()
        tags.subject = subject
        tags.subjects = subjects ?? (subject == .unknown ? [] : [subject])
        tags.mood = mood
        tags.peopleCount = peopleCount
        tags.timeOfDay = timeOfDay
        tags.placeName = place
        tags.area = area
        tags.region = region
        tags.knownPeople = knownPeople
        tags.tagVersion = tagVersion
        tags.sharpness = sharpness
        tags.exposure = exposure
        tags.motionBlur = motionBlur
        tags.closedEyes = closedEyes
        tags.faceCaptureQuality = faceCaptureQuality
        tags.textOverlayShare = textOverlayShare
        tags.faces = faces
        tags.fingerprint = fingerprint
        tags.hasCameraMetadata = cameraMetadata
        tags.isPNG = isPNG
        tags.flatColorShare = flatColorShare
        tags.isGraphic = isGraphic
        return tags
    }

    static func snapshot(_ records: [AssetRecord]) -> [String: AssetRecord] {
        var map: [String: AssetRecord] = [:]
        for record in records { map[record.id] = record }
        return map
    }

    static func progress(total: Int, tagged: Int, scanning: Bool = false, rate: Double? = nil, eta: Double? = nil) -> TaggingProgress {
        TaggingProgress(total: total, tagged: tagged, isScanning: scanning, photosPerSecond: rate, etaSeconds: eta)
    }
}
