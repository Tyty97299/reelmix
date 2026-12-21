import Foundation

/// Motion applied to a photo inside its shot.
enum MotionKind: String, Codable, CaseIterable, Sendable {
    case zoomIn, zoomOut, panLeft, panRight, kenBurns, kenBurnsOut, still

    var label: String {
        switch self {
        case .zoomIn: "Slow zoom in"
        case .zoomOut: "Slow zoom out"
        case .panLeft: "Pan left"
        case .panRight: "Pan right"
        case .kenBurns: "Gentle Ken Burns push"
        case .kenBurnsOut: "Gentle Ken Burns pull"
        case .still: "No added motion (motion clip)"
        }
    }
}

/// How one shot hands over to the next.
enum TransitionKind: String, Codable, CaseIterable, Sendable {
    case cut, flash, whipPan, slide, zoomPunch, matchCut, lightLeak, zoomBlur

    var label: String {
        switch self {
        case .cut: "Quick cut"
        case .flash: "Flash"
        case .whipPan: "Whip pan"
        case .slide: "Slide"
        case .zoomPunch: "Zoom punch"
        case .matchCut: "Match cut"
        case .lightLeak: "Light leak"
        case .zoomBlur: "Zoom blur"
        }
    }
}

/// How a photo is placed on the 9:16 canvas.
enum FrameStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto, fill, fit, landscapeCard, portraitCard

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: "Auto"
        case .fill: "Fill"
        case .fit: "Fit"
        case .landscapeCard: "Landscape card"
        case .portraitCard: "Portrait card"
        }
    }

    var symbolName: String {
        switch self {
        case .auto: "wand.and.stars"
        case .fill: "arrow.up.left.and.arrow.down.right"
        case .fit: "rectangle.inset.filled"
        case .landscapeCard: "rectangle"
        case .portraitCard: "rectangle.portrait"
        }
    }
}

/// A LUT-style grade built from Core Image colour controls, matrix gains and a vignette.
struct ColorGrade: Hashable, Sendable {
    let name: String
    let saturation: Double
    let contrast: Double
    let brightness: Double
    let rGain: Double
    let gGain: Double
    let bGain: Double
    let rBias: Double
    let gBias: Double
    let bBias: Double
    let vignette: Double

    static let warmGolden = ColorGrade(name: "warm golden", saturation: 1.14, contrast: 1.08, brightness: 0.01, rGain: 1.06, gGain: 1.01, bGain: 0.92, rBias: 0.03, gBias: 0.01, bBias: -0.01, vignette: 0.45)
    static let coolTravel = ColorGrade(name: "cool travel", saturation: 1.08, contrast: 1.06, brightness: 0.01, rGain: 0.96, gGain: 1.01, bGain: 1.08, rBias: 0.0, gBias: 0.01, bBias: 0.03, vignette: 0.30)
    static let punchy = ColorGrade(name: "punchy", saturation: 1.25, contrast: 1.16, brightness: 0.0, rGain: 1.03, gGain: 1.0, bGain: 0.98, rBias: 0.02, gBias: 0.0, bBias: 0.0, vignette: 0.45)
    static let clean = ColorGrade(name: "clean", saturation: 0.92, contrast: 1.02, brightness: 0.035, rGain: 1.01, gGain: 1.01, bGain: 1.02, rBias: 0.0, gBias: 0.01, bBias: 0.02, vignette: 0.12)
    static let fresh = ColorGrade(name: "fresh", saturation: 1.12, contrast: 1.04, brightness: 0.03, rGain: 1.03, gGain: 1.03, bGain: 0.98, rBias: 0.01, gBias: 0.01, bBias: 0.0, vignette: 0.20)
    static let neonNight = ColorGrade(name: "neon night", saturation: 1.18, contrast: 1.12, brightness: -0.02, rGain: 1.03, gGain: 0.98, bGain: 1.10, rBias: 0.03, gBias: 0.0, bBias: 0.05, vignette: 0.55)
    static let filmWarm = ColorGrade(name: "film warm", saturation: 1.05, contrast: 0.96, brightness: 0.02, rGain: 1.04, gGain: 1.0, bGain: 0.94, rBias: 0.04, gBias: 0.02, bBias: 0.02, vignette: 0.38)
    static let natural = ColorGrade(name: "natural warm", saturation: 1.06, contrast: 1.04, brightness: 0.01, rGain: 1.02, gGain: 1.01, bGain: 1.0, rBias: 0.01, gBias: 0.0, bBias: 0.0, vignette: 0.25)
}

enum TemplateOrdering: String, Codable, Sendable {
    /// Best matching photos first.
    case bestFirst
    /// Oldest to newest, for stories and recaps.
    case chronological
}

/// Decorative colours for a template card. The view turns these into a preview gradient.
struct TemplatePreview: Hashable, Sendable {
    let topHex: UInt32
    let bottomHex: UInt32
    let accentHex: UInt32
}

/// A complete, renderable recipe. Every template produces a 1080x1920, 30 fps, H.264 MP4.
struct ReelTemplate: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let bestFor: String
    let symbol: String
    let shotCount: Int
    let shotSeconds: Double
    let rhythm: [Double]
    let motionPattern: [MotionKind]
    let transitionPattern: [TransitionKind]
    let framePattern: [FrameStyle]
    let cardAspect: Double
    let grade: ColorGrade
    let hook: String
    let lowerCaption: String?
    let endTitle: String
    let endSubtitle: String
    let sceneGroups: [String]
    let preferredLabels: [String]
    let energy: Double
    let ordering: TemplateOrdering
    let preview: TemplatePreview
    let isYearRecap: Bool
    let endCardDuration: Double
    /// How the layered multi-photo ending is designed for this template.
    let endingDesign: EndingDesign

    static let outputWidth = 1080
    static let outputHeight = 1920
    static let framesPerSecond: Int32 = 30

    init(id: String,
         name: String,
         bestFor: String,
         symbol: String,
         shotCount: Int,
         shotSeconds: Double,
         rhythm: [Double],
         motionPattern: [MotionKind],
         transitionPattern: [TransitionKind],
         framePattern: [FrameStyle],
         cardAspect: Double = 4.0 / 3.0,
         grade: ColorGrade,
         hook: String,
         lowerCaption: String? = nil,
         endTitle: String,
         endSubtitle: String,
         sceneGroups: [String],
         preferredLabels: [String] = [],
         energy: Double,
         ordering: TemplateOrdering = .bestFirst,
         preview: TemplatePreview,
         isYearRecap: Bool = false,
         endCardDuration: Double = 1.0,
         endingDesign: EndingDesign = .grid) {
        self.id = id
        self.name = name
        self.bestFor = bestFor
        self.symbol = symbol
        self.shotCount = shotCount
        self.shotSeconds = shotSeconds
        self.rhythm = rhythm
        self.motionPattern = motionPattern
        self.transitionPattern = transitionPattern
        self.framePattern = framePattern
        self.cardAspect = cardAspect
        self.grade = grade
        self.hook = hook
        self.lowerCaption = lowerCaption
        self.endTitle = endTitle
        self.endSubtitle = endSubtitle
        self.sceneGroups = sceneGroups
        self.preferredLabels = preferredLabels
        self.energy = energy
        self.ordering = ordering
        self.preview = preview
        self.isYearRecap = isYearRecap
        self.endCardDuration = endCardDuration
        self.endingDesign = endingDesign
    }

    /// The template's own beat grid tempo: one default shot is one beat.
    var beatBPM: Double { BeatGrid.templateBPM(for: self) }

    /// The default length with the template's own shot count. All 10 sit between 6 and 15 seconds.
    var defaultDuration: Double { Double(shotCount) * shotSeconds + endCardDuration }

    /// The largest user count that keeps the silent edit at 15 seconds or less.
    var maxCount: Int {
        max(3, min(15, Int(floor((15.0 - endCardDuration) / shotSeconds))))
    }

    /// Shot lengths for a count. Rhythm shapes the beats while keeping the mean at shotSeconds.
    func slotDurations(count: Int, meanSeconds: Double? = nil) -> [Double] {
        guard count > 0 else { return [] }
        let mean = max(0.3, min(1.9, meanSeconds ?? shotSeconds))
        let multipliers = (0..<count).map { rhythm[$0 % max(1, rhythm.count)] }
        let average = multipliers.reduce(0, +) / Double(count)
        guard average > 0 else { return Array(repeating: mean, count: count) }
        return multipliers.map { max(0.22, mean * $0 / average) }
    }

    func motion(at index: Int) -> MotionKind {
        let pattern = motionPattern.isEmpty ? [MotionKind.kenBurns] : motionPattern
        return pattern[index % pattern.count]
    }

    func transition(after index: Int) -> TransitionKind {
        let pattern = transitionPattern.isEmpty ? [TransitionKind.cut] : transitionPattern
        return pattern[index % pattern.count]
    }

    func preferredFrame(at index: Int) -> FrameStyle {
        let pattern = framePattern.isEmpty ? [FrameStyle.fill] : framePattern
        let frame = pattern[index % pattern.count]
        return frame == .auto ? .fill : frame
    }

    func totalDuration(count: Int, meanSeconds: Double? = nil) -> Double {
        slotDurations(count: count, meanSeconds: meanSeconds).reduce(0, +) + endCardDuration
    }

    /// The whole-frame auto framing rule. Landscape photos become cards in fill slots;
    /// portrait photos in landscape slots get a smart crop that keeps faces in view.
    func autoFrame(preference: FrameStyle, imageAspect: Double) -> FrameStyle {
        let pref = preference == .auto ? .fill : preference
        switch pref {
        case .auto, .fill:
            return imageAspect > 1.25 ? .landscapeCard : .fill
        case .landscapeCard:
            return imageAspect > 1.05 ? .landscapeCard : .fill
        case .portraitCard:
            return imageAspect < 1.05 ? .portraitCard : .landscapeCard
        case .fit:
            return .fit
        }
    }

    static func resolveFrame(chosen: FrameStyle, preference: FrameStyle, imageAspect: Double, template: ReelTemplate) -> FrameStyle {
        if chosen != .auto { return chosen }
        return template.autoFrame(preference: preference, imageAspect: imageAspect)
    }
}
