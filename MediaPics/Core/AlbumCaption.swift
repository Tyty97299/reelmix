import Foundation

extension AlbumSelector {
    /// One short line on a photo in the album view, built from the tags that put it there.
    /// Example: "beach, August, 2026". Returns nil when no tag applies.
    static func captionLine(for record: AssetRecord, parse: AlbumPromptParse, calendar: Calendar = .current) -> String? {
        var parts: [String] = []

        // The requested subject word, when this photo's tags satisfy it.
        if !parse.subjectGroups.isEmpty {
            for (index, group) in parse.subjectGroups.enumerated() where matchesGroup(record, group: group) {
                let word: String
                if index < parse.subjectWords.count, !parse.subjectWords[index].isEmpty {
                    word = parse.subjectWords[index]
                } else {
                    word = captionWord(forGroup: group)
                }
                parts.append(word)
                break
            }
        }

        // No requested subject matched (for example a plain count prompt): use the photo's own tag.
        if parts.isEmpty, let tags = record.tags {
            if tags.subject != .unknown && tags.subject != .other {
                parts.append(tags.subject.label)
            } else if let place = tags.placeName, !place.isEmpty {
                parts.append(place)
            }
        }

        // Month and year from the photo date, for example "August, 2026".
        if let date = record.creationDate {
            let monthFormatter = DateFormatter()
            monthFormatter.locale = Locale(identifier: "en_US_POSIX")
            monthFormatter.calendar = calendar
            monthFormatter.dateFormat = "MMMM"
            let month = monthFormatter.string(from: date)
            let year = String(calendar.component(.year, from: date))
            if !month.isEmpty { parts.append(month) }
            parts.append(year)
        }

        let line = parts.prefix(3).joined(separator: ", ")
        return line.isEmpty ? nil : line
    }

    private static func captionWord(forGroup group: String) -> String {
        switch group {
        case "places", "travel": return "places"
        case "pets", "dogs", "cats", "animals": return group
        default: return group
        }
    }
}

extension Album {
    /// Exclusion list without optional noise.
    var excludedPhotoIDs: [String] { excludedIDs ?? [] }
    /// Hand-added photo IDs.
    var pinnedPhotoIDs: [String] { pinnedIDs ?? [] }
}
