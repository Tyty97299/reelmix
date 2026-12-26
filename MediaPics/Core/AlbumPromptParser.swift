import Foundation

/// Turns plain words like "make an album of 30-50 pictures of my 2026 year" into a real
/// request: count or range, dates, place, people, subjects, mood and orientation.
/// No model and no network are needed, so the rules always work.
enum AlbumPromptParser {
    static let examples: [String] = [
        "make an album of 30-50 pictures of my 2026 year",
        "40 beach photos from summer 2025 in portrait",
        "the best 50 pictures of my trip to Paris",
        "30 photos of my dog, no people",
        "square food photos from this year"
    ]

    static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let cleaned = folded.replacingOccurrences(of: "[^a-z0-9'\\s-]", with: " ", options: .regularExpression)
        return cleaned.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func parse(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> AlbumPromptParse {
        let lowered = normalize(text)
        let currentYear = calendar.component(.year, from: now)
        var result = AlbumPromptParse()
        result.text = text.trimmingCharacters(in: .whitespacesAndNewlines)

        // 1. Count or count range.
        result.quantity = parseQuantity(lowered)

        // 2. Orientation.
        result.orientation = parseOrientation(lowered)

        // 3. Year, month, season, relative dates.
        var resolvedYear: Int? = nil
        if let year = parseYear(lowered, currentYear: currentYear) {
            resolvedYear = year
            result.year = year
            result.dateWords.append("\(year)")
        }
        let recapMention = contains("\\b(recap|year in review|my year|year recap|best of the year|this year|last year|in photos)\\b", in: lowered)
        let calendarYear = resolvedYear ?? currentYear
        if resolvedYear == nil && recapMention && !contains("\\b(this month|last month|this week|last week)\\b", in: lowered) {
            // "my 2026 year", "this year", "last year" and recaps work on a calendar year.
            if contains("\\b(year|recap|this year|last year)\\b", in: lowered) {
                resolvedYear = calendarYear
                result.year = calendarYear
                if !result.dateWords.contains("\(calendarYear)") { result.dateWords.append("\(calendarYear)") }
            }
        }
        if let month = parseMonth(lowered) {
            result.month = month
            let monthName = monthLabel(month, calendar: calendar)
            result.dateWords.append("\(monthName) \(calendarYear)")
            result.dateStart = date(year: calendarYear, month: month, day: 1, calendar: calendar)
            if let start = result.dateStart, let next = calendar.date(byAdding: .month, value: 1, to: start) {
                result.dateEnd = next
            }
        } else if let season = parseSeason(lowered), let range = seasonRange(season, year: calendarYear, calendar: calendar) {
            result.season = season
            result.dateWords.append("\(season) \(calendarYear)")
            result.dateStart = range.start
            result.dateEnd = range.end
        } else if let relative = parseRelativeRange(lowered, now: now, calendar: calendar) {
            result.dateStart = relative.start
            result.dateEnd = relative.end
            result.dateWords.append(relative.label)
        } else if resolvedYear != nil {
            result.dateStart = date(year: calendarYear, month: 1, day: 1, calendar: calendar)
            result.dateEnd = date(year: calendarYear + 1, month: 1, day: 1, calendar: calendar)
        }

        // 4. Place: a known gazetteer name, or a plain "trip to ..." phrase.
        if let place = Gazetteer.findMention(in: lowered) ?? parseTripPlace(lowered) {
            result.place = place
        }

        // 5. People.
        result.noPeople = contains("\\bno\\b[^.;,]{0,36}\\b(people|persons?|humans?|anyone|anybody|someone|friends|crowds?)\\b", in: lowered)
            || contains("\\bwithout\\b[^.;,]{0,24}\\b(people|persons?|humans?|anyone|anybody)\\b", in: lowered)
            || contains("\\b(nobody|no one|no-one|people[- ]free|person[- ]free)\\b", in: lowered)
        let exclusionVerb = "(?:no|without|exclude|excluding|skip|skipping|leave out|leaving out|drop|dropping|omit|omitting)"
        result.noSelfies = contains("\\b" + exclusionVerb + "\\b[^.;,]{0,30}\\bselfies?\\b", in: lowered)
            || contains("\\bselfie[- ]free\\b", in: lowered)
        result.noFaces = contains("\\bno\\b[^.;,]{0,36}\\bfaces?\\b", in: lowered)
            || contains("\\bwithout\\b[^.;,]{0,24}\\bfaces?\\b", in: lowered)
            || contains("\\bfaceless\\b", in: lowered)
        var excludedKinds: [String] = []
        if result.noSelfies { excludedKinds.append("selfie") }
        if contains("\\b" + exclusionVerb + "\\b[^.;,]{0,30}\\bscreenshots?\\b", in: lowered)
            || contains("\\b" + exclusionVerb + "\\b[^.;,]{0,30}\\bscreen shots?\\b", in: lowered)
            || contains("\\bscreenshot[- ]free\\b", in: lowered) {
            excludedKinds.append("screenshot")
        }
        if contains("\\b" + exclusionVerb + "\\b[^.;,]{0,30}\\b(graphics?|logos?|wallpapers?|illustrations?|memes?)\\b", in: lowered)
            || contains("\\b(graphic|logo|wallpaper|illustration|meme)[- ]free\\b", in: lowered) {
            excludedKinds.append("graphic")
        }
        if contains("\\b" + exclusionVerb + "\\b[^.;,]{0,30}\\b(blurry|blurred|out of focus|blur)\\b", in: lowered) {
            excludedKinds.append("blurry")
        }
        if contains("\\b" + exclusionVerb + "\\b[^.;,]{0,30}\\b(duplicates?|bursts?|repeats?|near[- ]identical(?: shots?)?)\\b", in: lowered) {
            excludedKinds.append("duplicate")
        }
        result.excludedKinds = excludedKinds
        // Any clear mention of selfies means selfies, with or without the word "only".
        result.onlySelfie = !result.noPeople && !result.noFaces && !result.noSelfies
            && (contains("\\b(only|just)\\b[^.;,]{0,20}\\bselfies?\\b", in: lowered)
                || contains("\\bselfies?\\s+only\\b", in: lowered)
                || contains("\\bselfies?\\b", in: lowered))
        result.onlyPeople = !result.noPeople && !result.noFaces && !result.noSelfies && !result.onlySelfie
            && (contains("\\b(only|just)\\b[^.;,]{0,20}\\b(people|persons?|humans?|friends|portraits?|me)\\b", in: lowered)
                || contains("\\b(people|portraits?)\\s+only\\b", in: lowered))
        result.onlyGroup = !result.noPeople && !result.onlySelfie
            && (contains("\\bgroup photos?\\b", in: lowered) || contains("\\bphotos? with (friends|family|everyone)\\b", in: lowered)
                || contains("\\b(family|friends)\\b", in: lowered))

        // People words: "me", "my family", "my friends" or a named person. They rank
        // real photos of people above empty scenery; they never make a graphic eligible.
        var namedPerson: String? = nil
        func titleCaseName(_ raw: String) -> String {
            raw.split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
        }
        func cleanedPersonName(_ raw: String) -> String? {
            let genericNames: Set<String> = ["me", "us", "you", "my", "our", "the", "a", "an", "people", "person", "persons", "someone", "anyone", "everyone", "everybody", "family", "families", "friends", "friend", "them", "him", "her", "kids", "children", "crowd", "guys", "girls", "boys", "photos", "pictures", "pics", "album", "shots", "my family", "my friends", "my dog", "my cat"]
            let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty && !genericNames.contains(cleaned) && !cleaned.hasPrefix("my ") && !cleaned.hasPrefix("the ") && !cleaned.hasPrefix("our ") {
                return titleCaseName(cleaned)
            }
            return nil
        }
        if let raw = capture("\\b(?:photos?|pictures?|pics?|album|shots?)\\s+of\\s+(person\\s*\\d+)\\b", in: lowered) {
            namedPerson = titleCaseName(raw)
        }
        if namedPerson == nil, let raw = capture("\\b(?:photos?|pictures?|pics?|album|shots?)\\s+of\\s+([a-z][a-z' -]{1,24}?)(?=$|\\s+(?:in|from|at|during|with|and|of)\\b|[,.]|\\d)", in: lowered) {
            namedPerson = cleanedPersonName(raw)
        }
        if namedPerson == nil, let raw = capture("\\b(?:photos?|pictures?|pics?|album|shots?)\\s+with\\s+([a-z][a-z' -]{1,24}?)(?=$|\\s+(?:in|from|at|during|and|of|on)\\b|[,.]|\\d)", in: lowered) {
            namedPerson = cleanedPersonName(raw)
        }
        if namedPerson == nil, let raw = capture("\\b(?:me|us)\\s+and\\s+([a-z][a-z' -]{1,24}?)(?=$|\\s+(?:in|from|at|during|with|and|of|on)\\b|[,.]|\\d)", in: lowered) {
            namedPerson = cleanedPersonName(raw)
        }
        if namedPerson == nil, let raw = capture("\\bwith\\s+([a-z][a-z' -]{1,24}?)(?=$|\\s+(?:in|from|at|during|and|of|on)\\b|[,.]|\\d)", in: lowered) {
            namedPerson = cleanedPersonName(raw)
        }
        let mentionsPeople = namedPerson != nil
            || contains("\\b(me|us|my family|my friends|family|friends)\\b", in: lowered)
        result.personQuery = namedPerson
        result.peopleFocus = !result.noPeople && !result.noFaces && mentionsPeople
        if result.onlyGroup && result.peopleFocus && contains("\\b(me|us)\\b", in: lowered) && !contains("\\bgroup photos?\\b", in: lowered) {
            // "photos of me and my family" includes a selfie of me as well as family group shots.
            result.onlyGroup = false
        }

        // 6. Subjects: map plain words to real scene groups in the index.
        let subjectTable: [(String, String, String)] = [
            ("\\bbeach(es)?|ocean|seaside|coast|shore|sea\\b", "beach", "beach"),
            ("\\bfood|foodie|meal|meals|dish|dishes|restaurant|cafe|coffee|breakfast|lunch|dinner|dessert|cake|pizza|burger|sushi|brunch|eat|eating\\b", "food", "food"),
            ("\\bdogs?|puppy|puppies\\b", "dogs", "dogs"),
            ("\\bcats?|kitten|kittens\\b", "cats", "cats"),
            ("\\bpets?|animals?|furry|wildlife\\b", "pets", "pets"),
            ("\\bmountains?|hiking|hike\\b", "mountains", "mountains"),
            ("\\bsunsets?|sunrises?|golden hour\\b", "sunset", "sunset"),
            ("\\bnight|nights|nighttime|party|parties|concert|concerts|neon|fireworks|after dark\\b", "night", "night"),
            ("\\bcity|cityscape|street|streets|urban|downtown|skyline\\b", "travel", "city"),
            ("\\barchitecture|buildings?|monuments?\\b", "architecture", "architecture"),
            ("\\blandscapes?|scenery|scenic|nature|outdoors?|mountains?\\b", "landscape", "landscape"),
            ("\\bminimal|minimalist|clean aesthetic\\b", "minimal", "minimal"),
            ("\\bsports?|gym|workout|running|football|basketball|soccer|action|dance|dancing\\b", "action", "action"),
            ("\\bflowers?|trees?|gardens?|forest\\b", "nature", "nature"),
            ("\\bplaces?|destinations?|where i'?ve been|where i have been\\b", "travel", "places")
        ]
        // Orientation phrases such as "in landscape" or "landscape orientation" describe the
// shape of the photo, not a landscape scene subject. "30 landscape photos" keeps the subject.
var subjectText = lowered
if result.orientation == .landscape {
    subjectText = subjectText
        .replacingOccurrences(of: "\\bin\\s+landscape\\b", with: " ", options: .regularExpression)
        .replacingOccurrences(of: "\\blandscape\\s+(orientation|format|mode)\\b", with: " ", options: .regularExpression)
        .replacingOccurrences(of: "\\blandscape\\s+only\\b", with: " ", options: .regularExpression)
}
for (pattern, group, word) in subjectTable where contains("\\b(\(pattern))\\b", in: subjectText) {
            if !result.subjectGroups.contains(group) { result.subjectGroups.append(group) }
            if !result.subjectWords.contains(word) { result.subjectWords.append(word) }
        }
        // "travel" as a word means a city or trip scene, not a separate group.
        if contains("\\btravel|trip|vacation|holiday|adventure|wanderlust\\b", in: lowered) {
            if result.subjectWords.isEmpty {
                if !result.subjectGroups.contains("travel") { result.subjectGroups.append("travel") }
                result.subjectWords.append("travel")
            }
        }

        // 7. Exclusions.
        if contains("\\bno\\b[^.;,]{0,32}\\b(food|meals?|dishes?)\\b", in: lowered) || contains("\\bwithout\\s+(any\\s+)?food\\b", in: lowered) {
            result.excludedGroups.append("food")
        }
        if contains("\\bno\\b[^.;,]{0,32}\\b(pets?|animals?|dogs?|cats?)\\b", in: lowered) || contains("\\bwithout\\s+(any\\s+)?(pets?|animals?)\\b", in: lowered) {
            result.excludedGroups.append("animals")
        }
        if contains("\\bno\\b[^.;,]{0,32}\\b(night|nighttime|parties|concerts?)\\b", in: lowered) {
            result.excludedGroups.append("night")
        }
        if result.noPeople || result.noFaces {
            result.onlyPeople = false
            result.onlySelfie = false
            result.onlyGroup = false
        }

        // 8. Mood.
        let moodTable: [(String, MoodTag, String)] = [
            ("\\bcalm|peaceful|relaxing|quiet|slow|cozy|cosy\\b", .calm, "calm"),
            ("\\bwarm|golden|sunny|summer vibes\\b", .warm, "warm"),
            ("\\benergetic|fun|party|hype|exciting|action\\b", .energetic, "energetic"),
            ("\\bmoody|dark|mysterious|rainy\\b", .moody, "moody"),
            ("\\bplayful|funny|silly|happy\\b", .playful, "playful"),
            ("\\bromantic|love|date night\\b", .romantic, "romantic")
        ]
        for (pattern, mood, word) in moodTable where contains(pattern, in: lowered) {
            if result.mood == nil {
                result.mood = mood
                result.moodWord = word
            }
        }

        // 9. Explicit album name: called X / named X / title X.
        if let raw = capture("\\b(?:called|named|titled)\\s+([a-z0-9' ]{2,40}?)(?=\\s+(?:with|of|from|and|in)\\b|$)", in: lowered) {
            let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if cleaned.count >= 2 {
                result.explicitName = cleaned.split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
            }
        }

        result.chronological = result.dateStart != nil || recapMention || contains("\\bchronological|story of|timeline|recap\\b", in: lowered)
        return result
    }

    // MARK: - Quantity

    static func clamp(_ value: Int) -> Int { max(1, min(500, value)) }

    static func parseQuantity(_ text: String) -> AlbumQuantity? {
        // Plain numeric limits: "fewer than 20", "at most 10", "more than 5".
        if let raw = capture("\\b(?:fewer|less)\\s+than\\s+(\\d{1,3})\\b", in: text), let value = Int(raw), value >= 2 {
            let upper = clamp(value - 1)
            return AlbumQuantity(lower: upper, upper: upper)
        }
        if let raw = capture("\\b(?:at most|up to|no more than|maximum(?: of)?)\\s+(\\d{1,3})\\b", in: text), let value = Int(raw), value >= 1 {
            let upper = clamp(value)
            return AlbumQuantity(lower: upper, upper: upper)
        }
        if let raw = capture("\\b(?:more than|over|at least)\\s+(\\d{1,3})\\b", in: text), let value = Int(raw), value >= 1 {
            let lower = clamp(value + (text.contains("at least") ? 0 : 1))
            return AlbumQuantity(lower: lower, upper: lower)
        }
        // A range first: "30-50 pictures", "30 to 50 photos", "between 30 and 50".
        if let match = captures("\\b(\\d{1,3})\\s*(?:-|to|and)\\s*(\\d{1,3})\\b", in: text), match.count == 2,
           let a = Int(match[0]), let b = Int(match[1]), a >= 1, b >= 1 {
            let low = clamp(min(a, b))
            let high = clamp(max(a, b))
            if high - low >= 1 { return AlbumQuantity(lower: low, upper: high) }
        }
        if let raw = capture("\\b(\\d{1,3})\\s+(?:[a-z'-]+\\s+){0,3}(?:photos?|pictures?|pics?|images?|shots?)\\b", in: text),
           let value = Int(raw) {
            let count = clamp(value)
            return AlbumQuantity(lower: count, upper: count)
        }
        if let raw = capture("\\b(?:album|collection)\\s+of\\s+(\\d{1,3})\\b", in: text), let value = Int(raw) {
            let count = clamp(value)
            return AlbumQuantity(lower: count, upper: count)
        }
        if let raw = capture("\\b(\\d{1,3})\\s+(?:[a-z'-]+\\s+){0,2}(?:album|collection)\\b", in: text), let value = Int(raw) {
            let count = clamp(value)
            return AlbumQuantity(lower: count, upper: count)
        }
        return nil
    }

    // MARK: - Orientation

    static func parseOrientation(_ text: String) -> AlbumOrientation? {
        if contains("\\bany orientation|mixed orientation|all orientations\\b", in: text) { return .any }
        if contains("\\bportrait\\b", in: text) { return .portrait }
        if contains("\\blandscape\\s+(orientation|format|mode)\\b", in: text)
            || contains("\\bin\\s+landscape\\b", in: text)
            || contains("\\blandscape\\s+only\\b", in: text) {
            return .landscape
        }
        if contains("\\bsquare\\b", in: text) { return .square }
        return nil
    }

    // MARK: - Dates

    static func parseYear(_ text: String, currentYear: Int) -> Int? {
        if let raw = capture("\\b(20\\d{2})\\b", in: text), let value = Int(raw), value >= 2000, value <= currentYear + 1 {
            return value
        }
        if contains("\\blast year\\b", in: text) { return currentYear - 1 }
        if contains("\\bthis year\\b", in: text) { return currentYear }
        return nil
    }

    static func parseMonth(_ text: String) -> Int? {
        let months: [(String, Int)] = [
            ("january", 1), ("february", 2), ("march", 3), ("april", 4), ("june", 6), ("july", 7),
            ("august", 8), ("september", 9), ("october", 10), ("november", 11), ("december", 12),
            ("jan", 1), ("feb", 2), ("mar", 3), ("apr", 4), ("jun", 6), ("jul", 7), ("aug", 8),
            ("sept", 9), ("sep", 9), ("oct", 10), ("nov", 11), ("dec", 12)
        ]
        for (name, number) in months where contains("\\b\(name)\\b", in: text) {
            return number
        }
        if contains("\\bmay\\s+20\\d{2}\\b", in: text) || contains("\\bin may\\b", in: text) { return 5 }
        return nil
    }

    static func parseSeason(_ text: String) -> String? {
        if contains("\\bsummer\\b", in: text) { return "summer" }
        if contains("\\b(autumn|fall)\\b", in: text) { return "autumn" }
        if contains("\\bwinter\\b", in: text) { return "winter" }
        if contains("\\bspring\\b", in: text) { return "spring" }
        return nil
    }

    static func seasonRange(_ season: String, year: Int, calendar: Calendar) -> (start: Date, end: Date)? {
        let parts: (Int, Int, Int, Int, Int, Int)
        switch season {
        case "spring": parts = (year, 3, 1, year, 6, 1)
        case "summer": parts = (year, 6, 1, year, 9, 1)
        case "autumn": parts = (year, 9, 1, year, 12, 1)
        default: parts = (year - 1, 12, 1, year, 3, 1)
        }
        guard let start = date(year: parts.0, month: parts.1, day: parts.2, calendar: calendar),
              let end = date(year: parts.3, month: parts.4, day: parts.5, calendar: calendar) else { return nil }
        return (start, end)
    }

    static func parseRelativeRange(_ text: String, now: Date, calendar: Calendar) -> (start: Date, end: Date, label: String)? {
        if contains("\\bthis month\\b", in: text), let interval = calendar.dateInterval(of: .month, for: now) {
            return (interval.start, interval.end, "this month")
        }
        if contains("\\blast month\\b", in: text), let interval = calendar.dateInterval(of: .month, for: now),
           let previous = calendar.date(byAdding: .month, value: -1, to: interval.start) {
            return (previous, interval.start, "last month")
        }
        if contains("\\bthis week\\b", in: text), let interval = calendar.dateInterval(of: .weekOfYear, for: now) {
            return (interval.start, interval.end, "this week")
        }
        if contains("\\blast week\\b", in: text), let interval = calendar.dateInterval(of: .weekOfYear, for: now),
           let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: interval.start) {
            return (previous, interval.start, "last week")
        }
        return nil
    }

    private static func date(year: Int, month: Int, day: Int, calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 0, minute: 0, second: 0))
    }

    private static func monthLabel(_ month: Int, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMMM"
        let components = DateComponents(year: 2026, month: month, day: 1)
        if let date = calendar.date(from: components) { return formatter.string(from: date) }
        return "\(month)"
    }

    // MARK: - Place

    private static func parseTripPlace(_ text: String) -> String? {
        let patterns = [
            "\\bfrom my ([a-z' -]{2,32}?) trip\\b",
            "\\b(?:my|our) ([a-z' -]{2,32}?) trip\\b",
            "\\btrip to ([a-z' -]{2,32}?)(?:$|[,.]| in | from | with )\\b",
            "\\bvacation (?:in|to) ([a-z' -]{2,32}?)(?:$|[,.]| in | from | with )\\b",
            "\\bphotos? (?:from|in) ([a-z' -]{2,32}?)(?:$|[,.]| in | from | with |\\d| photos?\\b)"
        ]
        let generic: Set<String> = ["best", "of", "my", "the", "a", "an", "this", "that", "whole", "summer", "winter", "spring", "autumn", "fall", "weekend", "day", "photo", "photos", "landscape", "portrait", "square", "orientation", "any", "picture", "pictures", "album", "recap", "year", "last", "next", "favorite", "favourite", "me", "us", "you", "week", "month", "today", "yesterday", "morning", "evening", "night", "recent", "recently", "top", "all", "some", "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december", "jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec"]
        for pattern in patterns {
            if let raw = capture(pattern, in: text) {
                let words = raw.split(separator: " ").map(String.init).filter { !generic.contains($0) }
                if words.isEmpty { continue }
                let query = words.joined(separator: " ")
                // A month, season, year or relative date word is never a place name.
                if query.rangeOfCharacter(from: .decimalDigits) != nil { continue }
                if query.count >= 2 { return query.split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ") }
            }
        }
        return nil
    }

    // MARK: - Regex helpers

    private static func contains(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func capture(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range), match.numberOfRanges > 1,
              let found = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[found]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func captures(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range), match.numberOfRanges > 2 else { return nil }
        var values: [String] = []
        for index in 1..<match.numberOfRanges {
            guard let found = Range(match.range(at: index), in: text) else { return nil }
            values.append(String(text[found]).trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return values
    }
}
