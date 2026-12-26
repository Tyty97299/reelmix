import Foundation

/// How the picked photos must sit in the frame. A photo's stored orientation comes from
/// its real pixel size in the index, not from how it is shown.
enum AlbumOrientation: String, Codable, CaseIterable, Identifiable, Sendable {
    case any, portrait, landscape, square

    var id: String { rawValue }

    var label: String {
        switch self {
        case .any: return "Any"
        case .portrait: return "Portrait"
        case .landscape: return "Landscape"
        case .square: return "Square"
        }
    }

    var symbolName: String {
        switch self {
        case .any: return "square.grid.2x2"
        case .portrait: return "rectangle.portrait"
        case .landscape: return "rectangle"
        case .square: return "square"
        }
    }

    /// True when the photo's stored pixel size matches this orientation.
    func matches(_ record: AssetRecord) -> Bool {
        switch self {
        case .any: return true
        case .portrait: return record.isPortraitPhoto
        case .landscape: return record.isLandscapePhoto
        case .square: return !record.isPortraitPhoto && !record.isLandscapePhoto
        }
    }
}

/// The album size the user asked for. A single number has lower == upper.
struct AlbumQuantity: Hashable, Sendable {
    var lower: Int
    var upper: Int

    init(lower: Int, upper: Int) {
        let low = max(1, min(500, lower))
        let high = max(low, min(500, upper))
        self.lower = low
        self.upper = high
    }

    var isRange: Bool { lower != upper }

    var label: String {
        isRange ? "\(lower)-\(upper) photos" : "\(lower) photos"
    }

    /// Short word for the understood line: "30-50 photos".
    var shortLabel: String { label }

    /// The chips next to the prompt box.
    static let presets: [AlbumQuantity] = [
        AlbumQuantity(lower: 30, upper: 30),
        AlbumQuantity(lower: 40, upper: 40),
        AlbumQuantity(lower: 50, upper: 50),
        AlbumQuantity(lower: 30, upper: 50)
    ]

    static let defaultValue = AlbumQuantity(lower: 30, upper: 30)
}

/// One saved state of the editable parts of an album. The owner can undo the last
/// edit (remove, add, cover, reorder, restore removed) even after a relaunch.
struct AlbumEditSnapshot: Codable, Hashable, Sendable {
    var assetIDs: [String]
    var coverID: String?
    var targetCount: Int
    var fallbackLine: String?
    var excludedIDs: [String]?
    var pinnedIDs: [String]?
    var manualOrder: [String]?
    var manualCoverID: String?
    var updatedAt: Date
}

/// A saved album. It stores only references into the photo index (asset IDs) and the
/// prompt that made it, so an album is a live view over the index and never a copy of photos.
struct Album: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var prompt: String
    var quantityLower: Int
    var quantityUpper: Int
    var orientation: AlbumOrientation
    var assetIDs: [String]
    var coverID: String?
    var targetCount: Int
    /// One plain line that says why the set is the closest set when there were not enough matches.
    var fallbackLine: String?
    /// The understood line from the prompt: "30-50 photos · 2026 · any orientation".
    var understoodLine: String
    var createdAt: Date
    var updatedAt: Date
    var remixCount: Int
    /// Plain words for excluded kinds, for example "selfies left out".
    var filterNote: String? = nil
    /// Photo IDs added automatically on the latest live refresh, shown as a "N new" chip.
    var newPhotoIDs: [String]? = nil
    /// Photo IDs dismissed from the "N new" chip. They stay out of this album.
    var dismissedNewIDs: [String]? = nil
    /// Photo IDs the owner removed from this album. They stay out after relaunch and after a remix.
    var excludedIDs: [String]? = nil
    /// Photo IDs the owner added by hand. They stay in even when they score low.
    var pinnedIDs: [String]? = nil
    /// Explicit story order from drag to reorder. nil uses the default date and place order.
    var manualOrder: [String]? = nil
    /// Cover chosen by the owner. nil uses the highest scoring photo.
    var manualCoverID: String? = nil
    /// Saved states for Undo, oldest first. Capped at 20 so the album file stays small.
    var undoHistory: [AlbumEditSnapshot]? = nil

    var quantity: AlbumQuantity {
        get { AlbumQuantity(lower: quantityLower, upper: quantityUpper) }
        set {
            quantityLower = newValue.lower
            quantityUpper = newValue.upper
        }
    }

    /// The count line shown to the owner. It always uses the photos shown and states
    /// any excluded kind in plain words, for example "14 photos, selfies left out".
    var countLine: String {
        let base = "\(assetIDs.count) photos"
        if let note = filterNote?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
            return base + ", " + note
        }
        return base
    }
}

/// One picked photo with its plain reason line.
struct AlbumPhoto: Hashable, Identifiable, Sendable {
    var record: AssetRecord
    var reason: String
    var score: Double
    /// One short line on the photo in the album view, from the tags that picked it.
    var caption: String? = nil
    var id: String { record.id }
}

/// What one prompt means, before any photo is picked.
struct AlbumPromptParse: Equatable, Sendable {
    var text: String = ""
    var quantity: AlbumQuantity? = nil
    var orientation: AlbumOrientation? = nil
    var year: Int? = nil
    var month: Int? = nil
    var season: String? = nil
    var dateStart: Date? = nil
    var dateEnd: Date? = nil
    var dateWords: [String] = []
    var place: String? = nil
    var onlyPeople: Bool = false
    var onlyGroup: Bool = false
    var onlySelfie: Bool = false
    /// True when the prompt mentions me, my family or my friends, or names a person.
    var peopleFocus: Bool = false
    /// A named person from the prompt, for example "Person 1" or a known name.
    var personQuery: String? = nil
    var noPeople: Bool = false
    var noFaces: Bool = false
    /// True for "no selfies" or "without selfies". Selfies only are excluded, not all faces.
    var noSelfies: Bool = false
    /// Excluded kinds as short keys: "selfie", "screenshot", "graphic", "blurry", "duplicate".
    var excludedKinds: [String] = []
    var subjectGroups: [String] = []
    var subjectWords: [String] = []
    var excludedGroups: [String] = []
    var mood: MoodTag? = nil
    var moodWord: String? = nil
    var explicitName: String? = nil
    var chronological: Bool = false

    /// One plain line that shows what the app understood from the words.
    var understoodLine: String {
        var parts: [String] = []
        parts.append(quantity?.label ?? "Photos")
        parts.append(dateWords.joined(separator: " ") )
        if let place, !place.isEmpty { parts.append(place) }
        if let moodWord, !moodWord.isEmpty { parts.append(moodWord) }
        if !subjectWords.isEmpty { parts.append(subjectWords.joined(separator: ", ")) }
        if onlySelfie { parts.append("selfies only") }
        else if onlyGroup { parts.append("group photos") }
        else if onlyPeople { parts.append("people only") }
        else if let personQuery, !personQuery.isEmpty { parts.append(personQuery) }
        else if peopleFocus { parts.append("people") }
        if noPeople { parts.append("no people") }
        else if noFaces { parts.append("no faces") }
        if !excludedKinds.isEmpty {
            let words = excludedKinds.map { kind -> String in
                switch kind {
                case "selfie": return "selfies"
                case "screenshot": return "screenshots"
                case "graphic": return "graphics"
                case "blurry": return "blurry photos"
                case "duplicate": return "duplicates"
                default: return kind
                }
            }
            parts.append("no " + words.joined(separator: ", "))
        }
        if !excludedGroups.isEmpty { parts.append("no " + excludedGroups.joined(separator: ", ")) }
        parts.append("\(orientation?.label ?? "Any") orientation")
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Plain words for the count line when filters leave kinds of photos out.
    /// Example: "selfies left out" or "selfies and screenshots left out".
    var filterNote: String? {
        var words: [String] = []
        for kind in excludedKinds {
            switch kind {
            case "selfie": if !words.contains("selfies") { words.append("selfies") }
            case "screenshot": if !words.contains("screenshots") { words.append("screenshots") }
            case "graphic": if !words.contains("graphics") { words.append("graphics") }
            case "blurry": if !words.contains("blurry photos") { words.append("blurry photos") }
            case "duplicate": if !words.contains("duplicates") { words.append("duplicates") }
            default: break
            }
        }
        if noPeople { words.append("people") }
        if noFaces { words.append("faces") }
        if onlyPeople && !noPeople && !noFaces { words.append("no-people photos") }
        guard !words.isEmpty else { return nil }
        let joined: String
        if words.count == 1 { joined = words[0] }
        else if words.count == 2 { joined = words[0] + " and " + words[1] }
        else { joined = words.dropLast().joined(separator: ", ") + " and " + (words.last ?? "") }
        return joined + " left out"
    }
}
