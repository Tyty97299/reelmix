import Foundation

/// Turns a plain-language request into a structured BuildIntent with no model and no network.
/// This is the fallback that always works, and it always enforces the hard filters.
enum PromptInterpreter {
    static let chips: [String] = [
        "2026 recap", "only landscapes", "only people", "best of my trip",
        "no people", "only food", "only pets", "12 photos"
    ]

    static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let cleaned = folded.replacingOccurrences(of: "[^a-z0-9'\\s-]", with: " ", options: .regularExpression)
        return cleaned.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func parse(_ text: String,
                      now: Date = Date(),
                      calendar: Calendar = .current,
                      engine: IntelligenceEngine = .rules) -> BuildIntent {
        let lowered = normalize(text)
        let currentYear = calendar.component(.year, from: now)

        // 1. Count
        let count = parseCount(lowered)

        // 2. Year and date range
        let explicitYear = parseYear(lowered, currentYear: currentYear)
        let recapMention = contains("\\b(recap|year in review|my year|year recap|best of the year|this year|last year)\\b", in: lowered)
        let yearContext = explicitYear != nil || recapMention
        let calendarYear = explicitYear ?? currentYear
        var year: Int? = nil

        // 3. Trip place
        let tripQuery = parseTripQuery(lowered)

        // 4. Hard filters
        var filters = parseFilters(lowered)

        // 5. Soft preferences (used only for ranking, never as a hard rule)
        filters.preferredGroups = parsePreferredGroups(lowered, filters: filters)
        filters.normalize()

        // 6. Template
        let template = chooseTemplate(lowered, filters: filters, tripQuery: tripQuery, yearContext: yearContext)

        // 7. Date window
        var dateStart: Date? = nil
        var dateEnd: Date? = nil
        if let month = parseMonth(lowered) {
            dateStart = date(year: calendarYear, month: month, day: 1, calendar: calendar)
            if let start = dateStart, let end = calendar.date(byAdding: .month, value: 1, to: start) {
                dateEnd = calendar.date(byAdding: .day, value: 0, to: end)
            }
        } else if let season = parseSeason(lowered), let range = seasonRange(season, year: calendarYear, calendar: calendar) {
            dateStart = range.start
            dateEnd = range.end
        } else if let relative = parseRelativeRange(lowered, now: now, calendar: calendar) {
            dateStart = relative.start
            dateEnd = relative.end
        } else if yearContext {
            dateStart = date(year: calendarYear, month: 1, day: 1, calendar: calendar)
            dateEnd = date(year: calendarYear + 1, month: 1, day: 1, calendar: calendar)
        }

        if template.id == "year-recap" {
            if let explicitYear {
                year = explicitYear
            } else if let recapYear = parseYear(lowered, currentYear: currentYear) {
                year = recapYear
            } else if yearContext {
                year = calendarYear
            } else {
                year = currentYear
            }
            if dateStart == nil || dateEnd == nil {
                dateStart = date(year: calendarYear, month: 1, day: 1, calendar: calendar)
                dateEnd = date(year: calendarYear + 1, month: 1, day: 1, calendar: calendar)
            }
        }

        let hook = ruleHook(for: template, year: year, tripQuery: tripQuery)
        let wish = TagWishParser.parse(text, filters: filters)

        return BuildIntent(rawText: text.trimmingCharacters(in: .whitespacesAndNewlines),
                           templateID: template.id,
                           count: count,
                           filters: filters,
                           year: year,
                           dateStart: dateStart,
                           dateEnd: dateEnd,
                           tripQuery: tripQuery,
                           customHook: hook,
                           engine: engine,
                           tagWish: wish.isEmpty ? nil : wish)
    }

    // MARK: - Count and dates

    static func clampCount(_ value: Int) -> Int { max(3, min(15, value)) }

    private static func parseCount(_ text: String) -> Int? {
        guard let raw = capture("\\b(\\d{1,3})\\s+(?:[a-z'-]+\\s+){0,3}(?:photos?|pictures?|pics?|shots?|images?|moments?)\\b", in: text),
              let value = Int(raw) else { return nil }
        return clampCount(value)
    }

    private static func parseYear(_ text: String, currentYear: Int) -> Int? {
        if let raw = capture("\\b(20\\d{2})\\b", in: text), let value = Int(raw), value >= 2000, value <= currentYear + 1 {
            return value
        }
        if contains("\\blast year\\b", in: text) { return currentYear - 1 }
        if contains("\\bthis year\\b", in: text) { return currentYear }
        return nil
    }

    private static func parseMonth(_ text: String) -> Int? {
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

    private enum Season { case spring, summer, autumn, winter }

    private static func parseSeason(_ text: String) -> Season? {
        if contains("\\bsummer\\b", in: text) { return .summer }
        if contains("\\b(autumn|fall)\\b", in: text) { return .autumn }
        if contains("\\bwinter\\b", in: text) { return .winter }
        if contains("\\bspring\\b", in: text) { return .spring }
        return nil
    }

    private static func seasonRange(_ season: Season, year: Int, calendar: Calendar) -> (start: Date, end: Date)? {
        let months: (Int, Int, Int, Int, Int, Int)
        switch season {
        case .spring: months = (year, 3, 1, year, 6, 1)
        case .summer: months = (year, 6, 1, year, 9, 1)
        case .autumn: months = (year, 9, 1, year, 12, 1)
        case .winter: months = (year - 1, 12, 1, year, 3, 1)
        }
        guard let start = date(year: months.0, month: months.1, day: months.2, calendar: calendar),
              let end = date(year: months.3, month: months.4, day: months.5, calendar: calendar) else { return nil }
        return (start, end)
    }

    private static func parseRelativeRange(_ text: String, now: Date, calendar: Calendar) -> (start: Date, end: Date)? {
        if contains("\\bthis month\\b", in: text), let interval = calendar.dateInterval(of: .month, for: now) {
            return (interval.start, interval.end)
        }
        if contains("\\blast month\\b", in: text), let interval = calendar.dateInterval(of: .month, for: now),
           let previous = calendar.date(byAdding: .month, value: -1, to: interval.start) {
            return (previous, interval.start)
        }
        if contains("\\bthis week\\b", in: text), let interval = calendar.dateInterval(of: .weekOfYear, for: now) {
            return (interval.start, interval.end)
        }
        if contains("\\blast week\\b", in: text), let interval = calendar.dateInterval(of: .weekOfYear, for: now),
           let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: interval.start) {
            return (previous, interval.start)
        }
        return nil
    }

    private static func date(year: Int, month: Int, day: Int, calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 0, minute: 0, second: 0))
    }

    // MARK: - Filters

    static func parseFilters(_ text: String) -> FilterRules {
        var rules = FilterRules()

        // No people is stronger than no faces and always wins over positive rules.
        let noPeople = contains("\\bno\\b[^.;,]{0,36}\\b(people|persons?|humans?|anyone|anybody|someone|friends|crowds?)\\b", in: text)
            || contains("\\bwithout\\b[^.;,]{0,24}\\b(people|persons?|humans?|anyone|anybody)\\b", in: text)
            || contains("\\b(nobody|no one|no-one|people[- ]free|person[- ]free)\\b", in: text)
        let noFaces = contains("\\bno\\b[^.;,]{0,36}\\b(faces?|selfies?)\\b", in: text)
            || contains("\\bwithout\\b[^.;,]{0,24}\\b(faces?|selfies?)\\b", in: text)
            || contains("\\b(faceless|no selfies?)\\b", in: text)
        if noPeople {
            rules.excludePeople = true
            rules.excludeFaces = true
            rules.onlyPeople = false
            rules.onlySelfies = false
        }
        if noFaces && !noPeople { rules.excludeFaces = true }

        // Only landscapes / nature: a hard scene rule and no people.
        let onlyLandscape = contains("\\b(only|just|nothing but)\\b[^.;,]{0,24}\\b(landscapes?|scenery|scenic views?|nature scenes?)\\b", in: text)
            || contains("\\b(landscapes?|scenery)\\s+(only|just)\\b", in: text)
            || contains("\\blandscapes?\\b[^.;,]{0,24}\\bonly\\b", in: text)
        let onlyNature = contains("\\b(only|just)\\b[^.;,]{0,24}\\bnature\\b", in: text)
            || contains("\\bnature\\s+only\\b", in: text)
        if onlyLandscape {
            rules.requireGroups.append("landscape")
        } else if onlyNature {
            rules.requireGroups.append("nature")
        }

        // Only people and selfies.
        let onlySelfies = contains("\\b(only|just)\\b[^.;,]{0,20}\\bselfies?\\b", in: text) || contains("\\bselfies?\\s+only\\b", in: text)
        let onlyPeople = contains("\\b(only|just)\\b[^.;,]{0,20}\\b(people|persons?|humans?|friends|portraits?|me)\\b", in: text)
            || contains("\\b(people|portraits?)\\s+only\\b", in: text)
        if onlySelfies {
            rules.onlySelfies = true
        } else if onlyPeople {
            rules.onlyPeople = true
        }

        // Only groups.
        let onlyFood = contains("\\b(only|just)\\b[^.;,]{0,20}\\b(food|meals?|dishes?|restaurant|eat|eating)\\b", in: text) || contains("\\bfood\\s+only\\b", in: text)
        if onlyFood { rules.requireGroups.append("food") }

        let onlyPets = contains("\\b(only|just)\\b[^.;,]{0,20}\\b(pets?|animals?|dogs?|cats?|puppies|puppy|kittens?|kitten)\\b", in: text)
            || contains("\\b(pets?|animals?|dogs?|cats?)\\s+only\\b", in: text)
        if onlyPets {
            if contains("\\b(dogs?|pupp(y|ies))\\b", in: text) { rules.requireGroups.append("dogs") }
            else if contains("\\b(cats?|kittens?)\\b", in: text) { rules.requireGroups.append("cats") }
            else if contains("\\banimals?\\b", in: text) { rules.requireGroups.append("animals") }
            else { rules.requireGroups.append("pets") }
        }

        let onlyNight = contains("\\b(only|just)\\b[^.;,]{0,20}\\b(night|nighttime|night photos?)\\b", in: text) || contains("\\bnight\\s+(photos?\\s+)?only\\b", in: text)
        if onlyNight { rules.requireGroups.append("night") }

        let onlyBeach = contains("\\b(only|just)\\b[^.;,]{0,20}\\bbeach(es)?\\b", in: text) || contains("\\bbeach(es)?\\s+only\\b", in: text)
        if onlyBeach { rules.requireGroups.append("beach") }

        let onlyMountains = contains("\\b(only|just)\\b[^.;,]{0,20}\\b(mountains?|hiking)\\b", in: text) || contains("\\bmountains?\\s+only\\b", in: text)
        if onlyMountains { rules.requireGroups.append("mountains") }

        let onlySunsets = contains("\\b(only|just)\\b[^.;,]{0,20}\\b(sunsets?|sunrises?)\\b", in: text) || contains("\\bsunsets?\\s+only\\b", in: text)
        if onlySunsets { rules.requireGroups.append("sunset") }

        let onlyArchitecture = contains("\\b(only|just)\\b[^.;,]{0,20}\\b(architecture|buildings?)\\b", in: text) || contains("\\barchitecture\\s+only\\b", in: text)
        if onlyArchitecture { rules.requireGroups.append("architecture") }

        let onlyMinimal = contains("\\b(only|just)\\b[^.;,]{0,20}\\b(minimal|minimalist)\\b", in: text) || contains("\\bminimal\\s+only\\b", in: text)
        if onlyMinimal { rules.requireGroups.append("minimal") }

        // Negative rules for other groups.
        if contains("\\bno\\b[^.;,]{0,32}\\b(food|meals?|dishes?)\\b", in: text) || contains("\\bwithout\\s+(any\\s+)?food\\b", in: text) {
            rules.excludeGroups.append("food")
        }
        if contains("\\bno\\b[^.;,]{0,32}\\b(pets?|animals?|dogs?|cats?)\\b", in: text) || contains("\\bwithout\\s+(any\\s+)?(pets?|animals?)\\b", in: text) {
            rules.excludeGroups.append("animals")
        }
        if contains("\\bno\\b[^.;,]{0,32}\\b(night|nighttime|parties|concerts?)\\b", in: text) {
            rules.excludeGroups.append("night")
        }
        if noPeople {
            rules.onlyPeople = false
            rules.onlySelfies = false
        }
        rules.normalize()
        return rules
    }

    private static func parsePreferredGroups(_ text: String, filters: FilterRules) -> [String] {
        var groups: [String] = []
        let table: [(String, String)] = [
            ("landscapes?", "landscape"), ("nature", "nature"), ("beach(es)?", "beach"), ("ocean|sea", "beach"),
            ("sunsets?|sunrises?", "sunset"), ("mountains?", "mountains"), ("food|foodie|coffee|cafe|restaurant|dessert", "food"),
            ("pets?|animals?|dogs?|cats?", "pets"), ("architecture|buildings?", "architecture"),
            ("portraits?|selfies?|friends?|people", "people"), ("night|party|concert|neon", "night"),
            ("sports?|gym|action|football|basketball|running", "action"), ("city|travel|trip|vacation|adventure", "travel")
        ]
        for (pattern, group) in table where contains("\\b(\(pattern))\\b", in: text) {
            if filters.excludePeople && group == "people" { continue }
            if filters.excludeFaces && group == "people" { continue }
            if filters.excludeGroups.contains(group) { continue }
            if group == "pets" && filters.excludeGroups.contains("animals") { continue }
            if !groups.contains(group) { groups.append(group) }
        }
        return groups
    }

    // MARK: - Trip

    private static func parseTripQuery(_ text: String) -> String? {
        // A known place name in the offline gazetteer wins (Martinique, Paris, Tokyo...).
        if let known = Gazetteer.findMention(in: text) { return known }
        let patterns = [
            "\\bfrom my ([a-z' -]{2,32}?) trip\\b",
            "\\b(?:my|our) ([a-z' -]{2,32}?) trip\\b",
            "\\btrip to ([a-z' -]{2,32}?)(?:$|[,.]| in | from | with )\\b",
            "\\bvacation (?:in|to) ([a-z' -]{2,32}?)(?:$|[,.]| in | from | with )\\b"
        ]
        let generic: Set<String> = ["best", "of", "my", "the", "a", "an", "this", "that", "whole", "summer", "winter", "spring", "autumn", "fall", "weekend", "day", "photo", "photos", "picture", "pictures", "video", "reel", "recap", "year", "last", "next", "favorite", "favourite"]
        for pattern in patterns {
            if let raw = capture(pattern, in: text) {
                let words = raw.split(separator: " ").map(String.init).filter { !generic.contains($0) }
                if words.isEmpty { continue }
                let query = words.joined(separator: " ")
                if query.count >= 2 { return query.capitalized }
            }
        }
        return nil
    }

    // MARK: - Template

    private static func chooseTemplate(_ text: String, filters: FilterRules, tripQuery: String?, yearContext: Bool) -> ReelTemplate {
        // Explicit template name.
        for template in TemplateLibrary.all {
            let name = normalize(template.name)
            let idWords = template.id.replacingOccurrences(of: "-", with: " ")
            if text.contains(name) || text.contains(idWords) { return template }
        }

        // Hard scene filters.
        if filters.onlySelfies || filters.onlyPeople || filters.requireGroups.contains("people") { return TemplateLibrary.mainCharacter }
        if filters.requireGroups.contains("food") { return TemplateLibrary.foodie }
        if filters.requireGroups.contains("pets") || filters.requireGroups.contains("dogs") || filters.requireGroups.contains("cats") || filters.requireGroups.contains("animals") { return TemplateLibrary.pawfect }
        if filters.requireGroups.contains("night") { return TemplateLibrary.nightOut }
        if filters.requireGroups.contains("landscape") || filters.requireGroups.contains("nature") { return tripQuery == nil ? TemplateLibrary.goldenHour : TemplateLibrary.wanderlust }
        if filters.requireGroups.contains("beach") || filters.requireGroups.contains("mountains") || filters.requireGroups.contains("sunset") { return tripQuery == nil ? TemplateLibrary.goldenHour : TemplateLibrary.wanderlust }
        if filters.requireGroups.contains("architecture") || filters.requireGroups.contains("minimal") { return TemplateLibrary.cleanCanvas }

        // Subject keywords.
        let food = contains("\\b(food|foodie|eat|eating|meal|meals|dish|dishes|restaurant|cafe|coffee|breakfast|lunch|dinner|dessert|cake|pizza|burger|sushi|recipe|snack|brunch)\\b", in: text)
        let pets = contains("\\b(pet|pets|dog|dogs|puppy|puppies|cat|cats|kitten|kittens|animal|animals|furry)\\b", in: text)
        let night = contains("\\b(night|nights|nighttime|party|parties|concert|concerts|neon|after dark|club|clubbing|fireworks|halloween)\\b", in: text)
        let action = contains("\\b(hype|fast|energy|energetic|sport|sports|gym|workout|action|football|basketball|soccer|skate|skating|running|race|dance|dancing|bike|biking|game|game day)\\b", in: text)
        let people = contains("\\b(friends?|selfie|selfies|portrait|portraits|me|outfit|birthday|family|party pics?|main character|fun with)\\b", in: text)
        let minimal = contains("\\b(clean|minimal|minimalist|aesthetic|calm|quiet|simple|architecture|buildings?|interior)\\b", in: text)
        let day = contains("\\b(vlog|day in|day in a life|weekend|routine|morning|my day|daily|everyday)\\b", in: text)
        let travel = contains("\\b(travel|trip|vacation|holiday|adventure|wanderlust|road trip|explore|exploring|journey|passport|abroad)\\b", in: text)
        let golden = contains("\\b(golden|sunset|sunrise|summer|warm|spring|autumn|fall|sunny|light)\\b", in: text)
        let cozy = contains("\\b(cozy|cosy|slow living|slow|tea|books?|reading|rainy|hygge|soft morning)\\b", in: text)
        let city = contains("\\b(city|cityscape|street|streetwear|urban|downtown|skyline|metro|subway)\\b", in: text)

        if cozy { return TemplateLibrary.slowLiving }
        if food { return TemplateLibrary.foodie }
        if pets { return TemplateLibrary.pawfect }
        if night { return TemplateLibrary.nightOut }
        if action { return TemplateLibrary.hypeCut }
        if people { return TemplateLibrary.mainCharacter }
        if minimal { return TemplateLibrary.cleanCanvas }
        if tripQuery != nil || travel { return TemplateLibrary.wanderlust }
        if city { return TemplateLibrary.cityBeat }
        if day { return TemplateLibrary.dayInLife }
        if golden { return TemplateLibrary.goldenHour }
        if yearContext { return TemplateLibrary.yearRecap }
        return TemplateLibrary.goldenHour
    }

    private static func ruleHook(for template: ReelTemplate, year: Int?, tripQuery: String?) -> String? {
        if template.isYearRecap {
            return "\(year ?? Calendar.current.component(.year, from: Date())) IN PHOTOS"
        }
        return template.hook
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
}
