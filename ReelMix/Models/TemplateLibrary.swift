import Foundation

/// The twelve built-in ReelMix templates. Each one is a full renderable recipe.
enum TemplateLibrary {
    static let all: [ReelTemplate] = [
        goldenHour, wanderlust, slowLiving, cityBeat, yearRecap, foodie, pawfect,
        hypeCut, nightOut, cleanCanvas, mainCharacter, dayInLife
    ]
    static let fallback = goldenHour

    static func template(id: String) -> ReelTemplate? {
        all.first { $0.id == id }
    }

    static func template(named name: String) -> ReelTemplate? {
        all.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    static let goldenHour = ReelTemplate(
        id: "golden-hour", name: "Golden Hour",
        bestFor: "Sunsets, summer light and warm memories.",
        symbol: "sun.max.fill", shotCount: 8, shotSeconds: 0.875,
        rhythm: [1.2, 0.85, 1.0, 0.95, 1.1, 0.85, 0.9, 1.15],
        motionPattern: [.kenBurns, .zoomIn, .panRight, .zoomOut, .kenBurns, .zoomIn, .panLeft, .zoomOut],
        transitionPattern: [.lightLeak, .cut, .zoomBlur, .cut, .flash, .cut, .matchCut, .cut],
        framePattern: [.fill, .landscapeCard, .fill, .fill, .landscapeCard, .fill, .fill, .landscapeCard],
        cardAspect: 4.0 / 3.0, grade: .warmGolden,
        hook: "GOLDEN HOUR", lowerCaption: "the light was perfect",
        endTitle: "Golden Hour", endSubtitle: "summer, kept close",
        sceneGroups: ["landscape", "nature", "warm"],
        preferredLabels: ["sunset", "sky", "beach", "nature", "cloud"],
        energy: 0.35, ordering: .bestFirst,
        preview: TemplatePreview(topHex: 0xFFB36B, bottomHex: 0xE8558A, accentHex: 0xFFE0B0),
        endCardDuration: 2.6, endingDesign: .grid)

    static let wanderlust = ReelTemplate(
        id: "wanderlust", name: "Wanderlust",
        bestFor: "Trips, cities, beaches and long roads.",
        symbol: "airplane", shotCount: 10, shotSeconds: 0.8,
        rhythm: [1.25, 1.0, 1.0, 1.0, 0.75, 1.0, 1.0, 0.75, 1.0, 1.25],
        motionPattern: [.panLeft, .zoomIn, .kenBurns, .panRight, .zoomIn, .kenBurns, .panLeft, .zoomOut, .kenBurns, .zoomIn],
        transitionPattern: [.whipPan, .slide, .cut, .matchCut, .zoomBlur, .slide, .cut, .matchCut, .lightLeak, .cut],
        framePattern: [.fill, .landscapeCard, .fill, .landscapeCard, .fill, .fill, .landscapeCard, .fill, .landscapeCard, .fill],
        cardAspect: 16.0 / 9.0, grade: .coolTravel,
        hook: "WANDERLUST", lowerCaption: "take me back",
        endTitle: "Wanderlust", endSubtitle: "places I won't forget",
        sceneGroups: ["landscape", "travel"],
        preferredLabels: ["beach", "ocean", "mountain", "city", "architecture", "sky", "landmark"],
        energy: 0.5, ordering: .bestFirst,
        preview: TemplatePreview(topHex: 0x4057D8, bottomHex: 0x1AA6A0, accentHex: 0xBDEBFF),
        endCardDuration: 2.6, endingDesign: .heroTiles)

    static let slowLiving = ReelTemplate(
        id: "slow-living", name: "Slow Living",
        bestFor: "Cozy mornings, coffee, books and quiet indoor light.",
        symbol: "cup.and.saucer.fill", shotCount: 8, shotSeconds: 1.1,
        rhythm: [1.1, 1.0, 0.9, 1.1, 0.9, 1.1, 1.0, 0.9],
        motionPattern: [.kenBurns, .zoomIn, .panRight, .zoomOut, .kenBurns, .panLeft, .zoomIn, .zoomOut],
        transitionPattern: [.slide, .cut, .cut, .matchCut, .slide, .cut, .cut, .cut],
        framePattern: [.fill, .portraitCard, .fill, .landscapeCard, .fill, .portraitCard, .fill, .landscapeCard],
        cardAspect: 4.0 / 3.0, grade: .filmWarm,
        hook: "SLOW MORNING", lowerCaption: "nowhere else to be",
        endTitle: "Slow Living", endSubtitle: "a quieter pace",
        sceneGroups: ["minimal", "warm"],
        preferredLabels: ["coffee", "cup", "book", "table", "window", "interior", "plant", "breakfast", "candle", "food"],
        energy: 0.25, ordering: .bestFirst,
        preview: TemplatePreview(topHex: 0xF3D9B8, bottomHex: 0x8E9B78, accentHex: 0xFFF3DF),
        endCardDuration: 2.8, endingDesign: .filmstrip)

    static let cityBeat = ReelTemplate(
        id: "city-beat", name: "City Beat",
        bestFor: "Streets, skylines, outfits and fast city days.",
        symbol: "building.2.fill", shotCount: 10, shotSeconds: 0.7,
        rhythm: [1.1, 0.9, 1.0, 0.8, 1.1, 0.9, 1.0, 0.8, 1.2, 1.2],
        motionPattern: [.zoomIn, .panLeft, .kenBurns, .panRight, .zoomOut, .zoomIn, .panLeft, .kenBurns, .zoomOut, .panRight],
        transitionPattern: [.whipPan, .cut, .matchCut, .cut, .slide, .cut, .zoomBlur, .cut, .matchCut, .cut],
        framePattern: [.fill, .portraitCard, .fill, .landscapeCard, .fill, .fill, .portraitCard, .fill, .landscapeCard, .fill],
        cardAspect: 16.0 / 9.0, grade: .coolTravel,
        hook: "CITY BEAT", lowerCaption: "the city never slows down",
        endTitle: "City Beat", endSubtitle: "same time tomorrow",
        sceneGroups: ["travel", "architecture"],
        preferredLabels: ["city", "street", "building", "skyline", "architecture", "car", "traffic", "neon", "urban", "crosswalk"],
        energy: 0.65, ordering: .bestFirst,
        preview: TemplatePreview(topHex: 0x2D3A8C, bottomHex: 0xFF6B5A, accentHex: 0xBDEBFF),
        endCardDuration: 2.4, endingDesign: .heroTiles)

    static let yearRecap = ReelTemplate(
        id: "year-recap", name: "Year in Review",
        bestFor: "A 2026 recap, month by month or season by season.",
        symbol: "calendar", shotCount: 12, shotSeconds: 0.8,
        rhythm: [1.25, 0.75, 1.0, 1.0, 1.0, 0.75, 1.0, 1.0, 0.75, 1.0, 1.0, 1.5],
        motionPattern: [.kenBurns, .zoomIn, .panRight, .zoomOut, .kenBurns, .zoomIn, .panLeft, .zoomOut, .kenBurns, .zoomIn, .panRight, .zoomOut],
        transitionPattern: [.lightLeak, .cut, .slide, .cut, .matchCut, .cut, .slide, .cut, .zoomBlur, .cut, .zoomPunch, .cut],
        framePattern: [.fill, .landscapeCard, .fill, .fill, .landscapeCard, .fill, .fill, .landscapeCard, .fill, .fill, .landscapeCard, .fill],
        cardAspect: 4.0 / 3.0, grade: .filmWarm,
        hook: "2026 IN PHOTOS", lowerCaption: nil,
        endTitle: "MY 2026", endSubtitle: "twelve months, kept close",
        sceneGroups: ["any"], preferredLabels: [],
        energy: 0.45, ordering: .chronological,
        preview: TemplatePreview(topHex: 0xFF7C5A, bottomHex: 0x6B3BE8, accentHex: 0xFFE2A8),
        isYearRecap: true, endCardDuration: 2.8, endingDesign: .grid)

    static let foodie = ReelTemplate(
        id: "foodie", name: "Good Taste",
        bestFor: "Food, cafes and recipes worth sharing.",
        symbol: "fork.knife", shotCount: 8, shotSeconds: 0.85,
        rhythm: [1.18, 1.0, 1.0, 0.76, 1.18, 1.0, 0.88, 1.0],
        motionPattern: [.zoomIn, .panRight, .kenBurns, .zoomOut, .zoomIn, .panLeft, .kenBurns, .zoomOut],
        transitionPattern: [.zoomPunch, .cut, .slide, .matchCut, .zoomPunch, .cut, .slide, .cut],
        framePattern: [.fill, .landscapeCard, .fill, .fill, .landscapeCard, .fill, .fill, .landscapeCard],
        grade: .punchy, hook: "GOOD TASTE", lowerCaption: "worth every bite",
        endTitle: "Good Taste", endSubtitle: "save this for later",
        sceneGroups: ["food"],
        preferredLabels: ["food", "dish", "restaurant", "coffee", "dessert", "pizza", "fruit"],
        energy: 0.55, ordering: .bestFirst,
        preview: TemplatePreview(topHex: 0xFF8A5B, bottomHex: 0xD43D6B, accentHex: 0xFFE6B0),
        endCardDuration: 2.5, endingDesign: .grid)

    static let pawfect = ReelTemplate(
        id: "pawfect", name: "Pawfect Days",
        bestFor: "Pets, dogs, cats and small chaotic moments.",
        symbol: "pawprint.fill", shotCount: 8, shotSeconds: 0.9,
        rhythm: [1.1, 1.0, 1.0, 0.9, 1.1, 1.0, 0.9, 1.0],
        motionPattern: [.kenBurns, .zoomIn, .panLeft, .zoomOut, .kenBurns, .zoomIn, .panRight, .zoomOut],
        transitionPattern: [.slide, .cut, .zoomPunch, .cut, .matchCut, .cut, .zoomPunch, .cut],
        framePattern: [.fill, .landscapeCard, .fill, .fill, .landscapeCard, .fill, .fill, .landscapeCard],
        grade: .fresh, hook: "PAWFECT DAYS", lowerCaption: "my favorite coworker",
        endTitle: "Pawfect", endSubtitle: "more of this, please",
        sceneGroups: ["pets"],
        preferredLabels: ["dog", "cat", "pet", "animal", "puppy", "kitten"],
        energy: 0.45, ordering: .bestFirst,
        preview: TemplatePreview(topHex: 0x1AA6A0, bottomHex: 0xFFB36B, accentHex: 0xF7FFE0),
        endCardDuration: 2.5, endingDesign: .filmstrip)

    static let hypeCut = ReelTemplate(
        id: "hype-cut", name: "Hype Cut",
        bestFor: "Fast action, sport, gym and high-energy edits.",
        symbol: "bolt.fill", shotCount: 12, shotSeconds: 0.5,
        rhythm: Array(repeating: 1.0, count: 12),
        motionPattern: [.zoomIn, .zoomOut, .panLeft, .panRight, .kenBurns, .zoomIn, .zoomOut, .panLeft, .panRight, .kenBurns, .zoomIn, .zoomOut],
        transitionPattern: [.zoomPunch, .cut, .whipPan, .cut, .flash, .cut, .zoomPunch, .cut, .whipPan, .cut, .flash, .cut],
        framePattern: [.fill, .fill, .landscapeCard, .fill, .fill, .landscapeCard, .fill, .fill, .landscapeCard, .fill, .fill, .landscapeCard],
        cardAspect: 16.0 / 9.0, grade: .punchy,
        hook: "HYPE CUT", lowerCaption: "turn it up",
        endTitle: "Hype Cut", endSubtitle: "run it back",
        sceneGroups: ["action"],
        preferredLabels: ["sport", "ball", "basketball", "soccer", "running", "gym", "skateboard", "bicycle", "car", "crowd", "concert"],
        energy: 0.95, ordering: .bestFirst,
        preview: TemplatePreview(topHex: 0xFF5A3C, bottomHex: 0x5B2BE8, accentHex: 0xFFE66B),
        endCardDuration: 2.2, endingDesign: .grid)

    static let nightOut = ReelTemplate(
        id: "night-out", name: "After Dark",
        bestFor: "Nights out, concerts, city lights and glow.",
        symbol: "moon.stars.fill", shotCount: 9, shotSeconds: 0.8,
        rhythm: [1.25, 1.0, 0.75, 1.0, 0.75, 1.0, 1.0, 0.75, 1.5],
        motionPattern: [.zoomIn, .kenBurns, .panRight, .zoomOut, .panLeft, .kenBurns, .zoomIn, .panRight, .zoomOut],
        transitionPattern: [.lightLeak, .zoomBlur, .cut, .flash, .cut, .zoomPunch, .cut, .matchCut, .cut],
        framePattern: [.fill, .fill, .landscapeCard, .fill, .fill, .landscapeCard, .fill, .fill, .landscapeCard],
        cardAspect: 16.0 / 9.0, grade: .neonNight,
        hook: "AFTER DARK", lowerCaption: "the night is young",
        endTitle: "After Dark", endSubtitle: "until next time",
        sceneGroups: ["night"],
        preferredLabels: ["night", "concert", "party", "city", "lights", "fireworks", "stage", "neon"],
        energy: 0.7, ordering: .bestFirst,
        preview: TemplatePreview(topHex: 0x23203A, bottomHex: 0x9F2E78, accentHex: 0x7DE8FF),
        endCardDuration: 2.4, endingDesign: .stack)

    static let cleanCanvas = ReelTemplate(
        id: "clean-canvas", name: "Clean Canvas",
        bestFor: "Minimal, architecture and quiet everyday frames.",
        symbol: "square.on.square", shotCount: 7, shotSeconds: 1.1,
        rhythm: Array(repeating: 1.0, count: 7),
        motionPattern: [.zoomIn, .panRight, .kenBurns, .zoomOut, .panLeft, .zoomIn, .kenBurns],
        transitionPattern: [.cut, .slide, .cut, .cut, .slide, .cut, .cut],
        framePattern: [.fill, .landscapeCard, .portraitCard, .fill, .landscapeCard, .fill, .portraitCard],
        grade: .clean, hook: "CLEAN CANVAS", lowerCaption: "less, but better",
        endTitle: "Clean Canvas", endSubtitle: "quiet frames",
        sceneGroups: ["minimal", "architecture"],
        preferredLabels: ["architecture", "building", "wall", "minimal", "sky", "window", "chair", "interior"],
        energy: 0.25, ordering: .bestFirst,
        preview: TemplatePreview(topHex: 0xF6E8DA, bottomHex: 0x6D9C99, accentHex: 0xFFF6EC),
        endCardDuration: 2.8, endingDesign: .stack)

    static let mainCharacter = ReelTemplate(
        id: "main-character", name: "Main Character",
        bestFor: "Friends, portraits, selfies and fun days out.",
        symbol: "person.crop.circle.fill", shotCount: 9, shotSeconds: 0.8,
        rhythm: [1.25, 1.0, 1.0, 0.75, 1.0, 0.75, 1.0, 1.0, 1.25],
        motionPattern: [.kenBurns, .zoomIn, .panLeft, .zoomOut, .zoomIn, .panRight, .kenBurns, .zoomIn, .zoomOut],
        transitionPattern: [.zoomPunch, .lightLeak, .cut, .matchCut, .cut, .zoomBlur, .cut, .flash, .matchCut],
        framePattern: [.fill, .portraitCard, .fill, .fill, .portraitCard, .fill, .fill, .portraitCard, .fill],
        grade: .filmWarm, hook: "MAIN CHARACTER", lowerCaption: "and that's on me",
        endTitle: "Main Character", endSubtitle: "today was a good day",
        sceneGroups: ["people"],
        preferredLabels: ["person", "portrait", "selfie", "friends", "smile", "face", "people"],
        energy: 0.6, ordering: .bestFirst,
        preview: TemplatePreview(topHex: 0xE8558A, bottomHex: 0x6B3BE8, accentHex: 0xFFE2B8),
        endCardDuration: 2.5, endingDesign: .heroTiles)

    static let dayInLife = ReelTemplate(
        id: "day-in-life", name: "Day in a Life",
        bestFor: "Weekends, vlogs and everyday moments in order.",
        symbol: "clock.fill", shotCount: 10, shotSeconds: 1.0,
        rhythm: [1.2, 1.0, 1.0, 0.8, 1.0, 0.8, 1.2, 1.0, 1.0, 1.0],
        motionPattern: [.kenBurns, .zoomIn, .panRight, .zoomOut, .kenBurns, .panLeft, .zoomIn, .panRight, .zoomOut, .kenBurns],
        transitionPattern: [.cut, .slide, .cut, .zoomPunch, .cut, .matchCut, .cut, .zoomPunch, .cut, .cut],
        framePattern: [.fill, .landscapeCard, .fill, .portraitCard, .fill, .landscapeCard, .fill, .portraitCard, .fill, .landscapeCard],
        grade: .natural, hook: "DAY IN A LIFE", lowerCaption: "a little slice of today",
        endTitle: "Day in a Life", endSubtitle: "see you tomorrow",
        sceneGroups: ["any"],
        preferredLabels: ["food", "sky", "street", "friends", "nature", "city", "coffee"],
        energy: 0.4, ordering: .chronological,
        preview: TemplatePreview(topHex: 0xFFB36B, bottomHex: 0x4057D8, accentHex: 0xFFF0C2),
        endCardDuration: 2.6, endingDesign: .filmstrip)
}
