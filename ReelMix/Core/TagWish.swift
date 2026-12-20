import Foundation

/// Soft wishes parsed from the plain-language request ("beach", "golden hour", "sharp", "autumn"...).
/// Wishes rank photos by their real tags. Hard FilterRules still win and are never relaxed.
struct TagWish: Codable, Hashable, Sendable {
    var subjects: [SubjectKind] = []
    var times: [TimeOfDay] = []
    var seasons: [SeasonTag] = []
    var weather: [WeatherLook] = []
    var moods: [MoodTag] = []
    var colors: [String] = []
    var wantsSharp: Bool = false
    var noBlurry: Bool = false

    var isEmpty: Bool {
        subjects.isEmpty && times.isEmpty && seasons.isEmpty && weather.isEmpty && moods.isEmpty && colors.isEmpty && !wantsSharp && !noBlurry
    }

    /// True when the request asks for a kind of photo, not only for quality.
    var asksForKind: Bool {
        !subjects.isEmpty || !times.isEmpty || !seasons.isEmpty || !weather.isEmpty || !moods.isEmpty || !colors.isEmpty
    }

    /// Plain words for the Understood line: "beach · golden hour · sharp".
    var summaryWords: [String] {
        var words: [String] = []
        for subject in subjects { words.append(subject.label) }
        for time in times { words.append(time.label) }
        for season in seasons { words.append(season.label) }
        for item in weather { words.append(item.label) }
        for mood in moods { words.append("\(mood.label) mood") }
        for color in colors { words.append(color) }
        if wantsSharp { words.append("sharp") }
        if noBlurry { words.append("not blurry") }
        return words
    }

    /// 0...1 share of the wishes that the photo's real tags satisfy, or nil when the photo has no current tags.
    func matchScore(_ record: AssetRecord) -> Double? {
        guard let tags = record.tags, tags.tagVersion >= PhotoTagger.version, !isEmpty else { return nil }
        var total = 0.0
        var matched = 0.0
        if !subjects.isEmpty {
            total += 1.5
            if subjects.contains(where: { tags.subject == $0 || tags.subjects.contains($0) }) { matched += 1.5 }
        }
        if !times.isEmpty {
            total += 1.0
            if times.contains(tags.timeOfDay) { matched += 1.0 }
        }
        if !seasons.isEmpty {
            total += 1.0
            if seasons.contains(tags.season) { matched += 1.0 }
        }
        if !weather.isEmpty {
            total += 0.7
            if weather.contains(tags.weather) { matched += 0.7 }
        }
        if !moods.isEmpty {
            total += 0.7
            if moods.contains(tags.mood) { matched += 0.7 }
        }
        if !colors.isEmpty {
            total += 0.5
            if colors.contains(where: { tags.colors.contains($0) }) { matched += 0.5 }
        }
        if wantsSharp {
            total += 0.8
            if let sharpness = tags.sharpness, sharpness >= 0.50 { matched += 0.8 }
        }
        if noBlurry {
            total += 0.8
            if !tags.quality.contains(.blurry) { matched += 0.8 }
        }
        guard total > 0 else { return nil }
        return matched / total
    }

    /// True when the tags satisfy at least one kind wish. Used to tell "matches your ask" from "best available".
    func matchesKind(_ record: AssetRecord) -> Bool {
        guard let tags = record.tags, tags.tagVersion >= PhotoTagger.version else { return false }
        if !subjects.isEmpty && subjects.contains(where: { tags.subject == $0 || tags.subjects.contains($0) }) { return true }
        if !times.isEmpty && times.contains(tags.timeOfDay) { return true }
        if !seasons.isEmpty && seasons.contains(tags.season) { return true }
        if !weather.isEmpty && weather.contains(tags.weather) { return true }
        if !moods.isEmpty && moods.contains(tags.mood) { return true }
        if !colors.isEmpty && colors.contains(where: { tags.colors.contains($0) }) { return true }
        return false
    }
}

/// Maps plain words to tag wishes with fixed keyword rules. No network, no guessing outside known words.
enum TagWishParser {
    static func parse(_ text: String, filters: FilterRules = FilterRules()) -> TagWish {
        let lowered = PromptInterpreter.normalize(text)
        var wish = TagWish()
        func hit(_ pattern: String) -> Bool {
            lowered.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
        }
        func addSubject(_ kind: SubjectKind) { if !wish.subjects.contains(kind) { wish.subjects.append(kind) } }
        func addTime(_ value: TimeOfDay) { if !wish.times.contains(value) { wish.times.append(value) } }
        func addMood(_ value: MoodTag) { if !wish.moods.contains(value) { wish.moods.append(value) } }

        let noPeopleWanted = filters.excludePeople || filters.excludeFaces

        if hit("\\b(beach(es)?|ocean|sea|coast|coastal|tropical|island|shore|shoreline)\\b") { addSubject(.beach) }
        if hit("\\b(sunsets?|sunrises?|golden hour|dusk|dawn)\\b") {
            addTime(.sunset)
            addTime(.goldenHour)
            addMood(.warm)
        }
        if hit("\\b(night|nights|nighttime|after dark|party|parties|neon|concert|concerts|clubs?|clubbing|fireworks)\\b") {
            addSubject(.night)
            addTime(.night)
            addMood(.moody)
        }
        if hit("\\b(mornings?|breakfast|brunch)\\b") { addTime(.morning) }
        if hit("\\b(food|foodie|meal|meals|dish|dishes|restaurant|cafe|café|coffee|breakfast|lunch|dinner|dessert|cake|pizza|burger|sushi|recipe|snack|brunch|pastry|bakery)\\b") { addSubject(.food) }
        if hit("\\b(pets?|dogs?|doggo|pupp(y|ies)|cats?|kittens?|animals?|furry)\\b") {
            addSubject(.animal)
            addMood(.playful)
        }
        if hit("\\b(city|cities|cityscape|street|streets|urban|downtown|skyline|architecture|buildings?|skyscrapers?)\\b") { addSubject(.city) }
        if hit("\\b(landscapes?|nature|scenery|scenic|mountains?|hiking|forest|woods|lake|river|waterfall|field|meadow|valley)\\b") {
            addSubject(.landscape)
            addSubject(.nature)
        }
        if hit("\\b(indoor|indoors|cozy|cosy|home|room|interior|desk|reading|books?|candle|hygge)\\b") {
            addSubject(.indoor)
            addMood(.calm)
        }
        if !noPeopleWanted {
            if hit("\\b(selfies?|selfie)\\b") {
                addSubject(.selfie)
                addSubject(.person)
            }
            if hit("\\b(people|persons?|friends?|family|portraits?|outfits?|birthday|group|group photo|couple|me and)\\b") { addSubject(.person) }
            if hit("\\b(group|group photo|family|friends|crowd)\\b") { addSubject(.group) }
        }
        if hit("\\bsummer\\b") && !wish.seasons.contains(.summer) { wish.seasons.append(.summer) }
        if hit("\\bwinter\\b") && !wish.seasons.contains(.winter) { wish.seasons.append(.winter) }
        if hit("\\bspring\\b") && !wish.seasons.contains(.spring) { wish.seasons.append(.spring) }
        if hit("\\b(autumn|fall)\\b") && !wish.seasons.contains(.autumn) { wish.seasons.append(.autumn) }
        if hit("\\b(snow|snowy|snowing|snowfall)\\b") { wish.weather.append(.snow) }
        if hit("\\b(rain|rainy|raining|umbrella|storm)\\b") { wish.weather.append(.rain) }
        if hit("\\b(fog|foggy|misty|mist)\\b") { wish.weather.append(.fog) }
        if hit("\\b(sunny|sunshine|blue sky)\\b") { wish.weather.append(.sunny) }
        if hit("\\b(cloudy|overcast)\\b") { wish.weather.append(.cloudy) }
        let colorTable: [(String, String)] = [
            ("\\bred\\b", "red"), ("\\borange\\b", "orange"), ("\\b(golden|gold)\\b", "golden"),
            ("\\byellow\\b", "yellow"), ("\\bgreen\\b", "green"), ("\\bblue\\b", "blue"), ("\\bpink\\b", "pink"), ("\\bpurple\\b", "purple")
        ]
        for (pattern, name) in colorTable where hit(pattern) && !wish.colors.contains(name) {
            wish.colors.append(name)
        }
        if hit("\\b(sharp|crisp|best quality|high quality|highest quality)\\b") { wish.wantsSharp = true }
        if hit("\\b(no blur|no blurry|not blurry|no blurry photos?|sharp|crisp|clear)\\b") { wish.noBlurry = true }
        return wish
    }
}
