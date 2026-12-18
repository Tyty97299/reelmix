import Foundation

/// One place that maps Vision labels, flags and plain words to scene groups.
/// Filters, template matching, reference matching and reason lines all use this.
struct LabelGroup: Hashable, Sendable {
    let id: String
    let name: String
    let labels: Set<String>
    var needsFace: Bool = false
    var needsPerson: Bool = false
    var needsAnimal: Bool = false
}

enum LabelCatalog {
    static func canonical(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static let groups: [LabelGroup] = [
        LabelGroup(id: "landscape", name: "landscapes", labels: [
            "landscape", "outdoors", "outdoor", "scenery", "scenic", "nature", "mountain", "mountains", "hill", "hills",
            "beach", "coast", "coastal", "shore", "ocean", "sea", "seascape", "lake", "river", "waterfall", "island",
            "sky", "cloud", "clouds", "sunset", "sunrise", "dusk", "dawn", "forest", "woods", "field", "meadow",
            "valley", "desert", "canyon", "cliff", "snow", "glacier", "horizon", "sun", "park", "water", "wave", "waves"
        ]),
        LabelGroup(id: "nature", name: "nature", labels: [
            "nature", "landscape", "outdoors", "scenery", "plant", "flower", "flowers", "tree", "trees", "leaf", "leaves",
            "garden", "grass", "forest", "woods", "mountain", "lake", "river", "waterfall", "beach", "ocean", "sea",
            "sky", "cloud", "sunset", "sunrise", "snow", "field", "meadow", "wildflower", "butterfly", "sunlight"
        ]),
        LabelGroup(id: "beach", name: "beaches", labels: [
            "beach", "coast", "coastal", "shore", "shoreline", "ocean", "sea", "seascape", "sand", "waves", "wave", "island", "surf", "palm tree", "tropical"
        ]),
        LabelGroup(id: "travel", name: "travel", labels: [
            "city", "cityscape", "skyline", "street", "building", "architecture", "landmark", "bridge", "road", "path", "car", "train",
            "airplane", "airport", "boat", "ship", "harbor", "market", "temple", "church", "monument", "castle", "beach", "ocean",
            "mountain", "island", "tower", "waterfront", "plaza", "village", "town"
        ]),
        LabelGroup(id: "warm", name: "warm light", labels: [
            "sunset", "sunrise", "golden hour", "beach", "sand", "desert", "autumn", "fall", "fire", "candle", "sunlight", "sun", "dusk", "dawn"
        ]),
        LabelGroup(id: "food", name: "food", labels: [
            "food", "dish", "cuisine", "meal", "restaurant", "pizza", "burger", "hamburger", "sushi", "cake", "dessert", "coffee", "drink",
            "fruit", "vegetable", "breakfast", "lunch", "dinner", "snack", "pasta", "salad", "bread", "cocktail", "ice cream", "doughnut",
            "donut", "taco", "sandwich", "plate", "bowl", "baked goods", "pastry", "cookie", "chocolate", "tea", "juice", "smoothie", "cafe", "bakery"
        ]),
        LabelGroup(id: "pets", name: "pets", labels: [
            "pet", "dog", "cat", "puppy", "kitten", "canine", "feline", "hamster", "rabbit", "bunny"
        ], needsAnimal: true),
        LabelGroup(id: "animals", name: "animals", labels: [
            "animal", "dog", "cat", "pet", "puppy", "kitten", "canine", "feline", "bird", "horse", "cow", "sheep", "goat", "pig",
            "rabbit", "hamster", "wildlife", "mammal", "reptile", "fish", "insect", "butterfly", "duck", "chicken", "lion", "tiger", "bear", "elephant"
        ], needsAnimal: true),
        LabelGroup(id: "dogs", name: "dogs", labels: ["dog", "puppy", "canine"], needsAnimal: false),
        LabelGroup(id: "cats", name: "cats", labels: ["cat", "kitten", "feline"]),
        LabelGroup(id: "people", name: "people", labels: [
            "person", "people", "human", "portrait", "selfie", "face", "friends", "friend", "crowd", "child", "kid", "woman", "man",
            "smile", "family", "couple", "group", "student", "boy", "girl", "baby", "toddler"
        ], needsFace: true, needsPerson: true),
        LabelGroup(id: "faces", name: "faces", labels: ["face", "selfie", "portrait", "close up portrait"], needsFace: true, needsPerson: true),
        LabelGroup(id: "night", name: "night", labels: [
            "night", "nighttime", "night time", "dark", "moon", "stars", "star", "milky way", "fireworks", "concert", "stage", "neon",
            "nightclub", "city lights", "after dark", "lights", "party", "lantern", "bonfire", "dusk"
        ]),
        LabelGroup(id: "action", name: "action", labels: [
            "sport", "sports", "ball", "basketball", "soccer", "football", "tennis", "baseball", "running", "runner", "gym", "weightlifting",
            "skateboard", "skateboarding", "bicycle", "cycling", "bike", "swimming", "surfing", "skiing", "snowboarding", "dance", "dancing",
            "boxing", "martial arts", "race", "racing", "car", "motorcycle", "stadium", "crowd", "concert", "jump", "jumping", "parkour", "fitness", "athlete"
        ]),
        LabelGroup(id: "minimal", name: "minimal", labels: [
            "minimal", "minimalist", "wall", "architecture", "building", "window", "chair", "interior", "table", "geometric", "pattern",
            "hallway", "stairs", "staircase", "bridge", "sky", "line", "room", "door", "doorway", "monochrome", "simple", "white", "shadow"
        ]),
        LabelGroup(id: "architecture", name: "architecture", labels: [
            "architecture", "building", "house", "bridge", "tower", "church", "temple", "castle", "monument", "skyline", "city", "cityscape",
            "skyscraper", "window", "doorway", "stairs", "staircase", "wall", "roof", "museum", "interior", "room"
        ]),
        LabelGroup(id: "sunset", name: "sunsets", labels: ["sunset", "sunrise", "dusk", "dawn", "golden hour", "sky", "sun"]),
        LabelGroup(id: "mountains", name: "mountains", labels: ["mountain", "mountains", "hill", "peak", "alps", "valley", "hiking", "snow", "glacier"]),
    ]

    static let readOnlyGroups: [String: LabelGroup] = Dictionary(uniqueKeysWithValues: groups.map { ($0.id, $0) })

    static func group(id: String) -> LabelGroup? {
        readOnlyGroups[id.lowercased()]
    }

    static func displayName(for id: String) -> String {
        group(id: id)?.name ?? id
    }

    static func canonicalLabels(for record: AssetRecord) -> [String] {
        record.labels.map(canonical)
    }

    private static func tokens(_ text: String) -> Set<String> {
        Set(text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
    }

    private static func labelMatches(recordLabel: String, required: String) -> Bool {
        if recordLabel == required { return true }
        let recordTokens = tokens(recordLabel)
        let requiredTokens = tokens(required)
        if requiredTokens.isEmpty { return false }
        if requiredTokens.count == 1 {
            return recordTokens.contains(required)
        }
        return requiredTokens.isSubset(of: recordTokens) || recordLabel.contains(required)
    }

    /// True when an asset belongs to a scene group. Flags from Vision count as real evidence.
    static func matches(_ record: AssetRecord, groupID: String) -> Bool {
        guard let group = readOnlyGroups[groupID.lowercased()] else { return false }
        if group.needsFace && record.hasFace { return true }
        if group.needsPerson && record.hasPerson { return true }
        if group.needsAnimal && record.hasAnimal { return true }
        let labels = canonicalLabels(for: record)
        for label in labels {
            for required in group.labels where labelMatches(recordLabel: label, required: required) {
                return true
            }
        }
        return false
    }

    static func matchesAny(_ record: AssetRecord, groups: [String]) -> Bool {
        groups.contains { matches(record, groupID: $0) }
    }

    static func matchesAll(_ record: AssetRecord, groups: [String]) -> Bool {
        groups.allSatisfy { matches(record, groupID: $0) }
    }

    static func containsPerson(_ record: AssetRecord) -> Bool {
        record.hasPerson || record.hasFace || matches(record, groupID: "people")
    }

    static func containsFace(_ record: AssetRecord) -> Bool {
        record.hasFace || matches(record, groupID: "faces")
    }

    static func containsAnimal(_ record: AssetRecord) -> Bool {
        record.hasAnimal || matches(record, groupID: "animals")
    }

    /// Human words for the labels Vision found, used only for plain reason lines.
    static func readableLabels(_ record: AssetRecord, limit: Int = 3) -> [String] {
        var result: [String] = []
        for raw in record.labels {
            let text = canonical(raw)
            guard text.count > 1, !text.allSatisfy({ $0.isNumber }) else { continue }
            let words = text.split(separator: " ").map(String.init)
            for word in words where word.count > 1 && !stopWords.contains(word) {
                if !result.contains(word) { result.append(word) }
                if result.count >= limit { return result }
            }
        }
        return result
    }

    private static let stopWords: Set<String> = [
        "the", "and", "with", "for", "from", "that", "this", "has", "have", "are", "was", "were", "its", "their", "photo", "image", "picture"
    ]

    /// A short plain label for the group a template uses as its main subject.
    static func firstGroupName(in groups: [String]) -> String? {
        groups.first { $0 != "any" }.map { displayName(for: $0) }
    }
}
