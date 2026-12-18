import XCTest
import Foundation
@testable import ReelMix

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
                       height: Int = 4032) -> AssetRecord {
        AssetRecord(id: id,
                    creationDate: date,
                    isVideo: isVideo,
                    pixelWidth: width,
                    pixelHeight: height,
                    labels: labels,
                    hasFace: hasFace,
                    hasPerson: hasPerson,
                    hasAnimal: hasAnimal,
                    isDocument: isDocument,
                    isScreenshot: isScreenshot,
                    isUtility: isUtility,
                    aestheticsScore: aesthetics,
                    latitude: latitude,
                    longitude: longitude)
    }

    static func wants(template: ReelTemplate = TemplateLibrary.goldenHour,
                      filters: FilterRules = FilterRules(),
                      count: Int = 6,
                      calendar: Calendar = TestCalendar.utc()) -> SelectionRequest {
        SelectionRequest(template: template, filters: filters, count: count, calendar: calendar)
    }
}
