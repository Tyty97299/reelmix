import Foundation
import CoreGraphics

/// How the last 2 to 3 seconds of a reel are designed: a layered multi-photo finish, not one still.
enum EndingDesign: String, Codable, CaseIterable, Sendable {
    case grid, heroTiles, filmstrip, stack

    var label: String {
        switch self {
        case .grid: return "Photo grid finish"
        case .heroTiles: return "Hero tile finish"
        case .filmstrip: return "Filmstrip finish"
        case .stack: return "Stacked cards finish"
        }
    }

    var symbolName: String {
        switch self {
        case .grid: return "square.grid.2x2.fill"
        case .heroTiles: return "rectangle.grid.2x2.fill"
        case .filmstrip: return "film.fill"
        case .stack: return "rectangle.stack.fill"
        }
    }

    /// How many photos the finish can show at most.
    var capacity: Int {
        switch self {
        case .grid: return 4
        case .heroTiles: return 4
        case .filmstrip: return 3
        case .stack: return 3
        }
    }

    var tileCountRange: ClosedRange<Int> {
        switch self {
        case .grid, .heroTiles: return 3...4
        case .filmstrip, .stack: return 1...3
        }
    }
}

/// One photo tile in the ending collage. Rects are in Core Image canvas coordinates (1080x1920, origin bottom-left).
struct EndingTile: Hashable, Sendable {
    let shotOffsetFromEnd: Int
    let rect: CGRect
    let appearsFrame: Int
    let popFrames: Int
}

/// The pure, testable recipe for the ending: layout, timings and the hold at the end.
struct EndingRecipe: Hashable, Sendable {
    static let canvasWidth: CGFloat = 1080
    static let canvasHeight: CGFloat = 1920
    static let canvas = CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight)

    let design: EndingDesign
    let frames: Int
    let dissolveFrames: Int
    let holdStartFrame: Int
    let textStartFrame: Int
    let tiles: [EndingTile]

    var tileCount: Int { tiles.count }

    /// True when the last part of the ending is a frozen frame: nothing changes after holdStartFrame.
    var holdsLastFrame: Bool { holdStartFrame >= 0 && holdStartFrame < frames }

    /// Frame where the last tile has fully landed (appeared and finished popping in).
    var lastLandingFrame: Int {
        tiles.map { $0.appearsFrame + $0.popFrames }.max() ?? 0
    }

    /// Builds the recipe for a real reel: `endFrames` is the number of frames the template gives the ending.
    static func make(design: EndingDesign, shotCount: Int, endFrames: Int) -> EndingRecipe {
        make(design: design, shotCount: shotCount, endFrames: endFrames, lastBeatFrame: nil)
    }

    /// Builds the recipe on the beat grid: when `lastBeatFrame` (an ending-local frame) is given,
    /// the last tile finishes popping in exactly on that final beat. The caption fades in after
    /// it and the finished frame then holds.
    static func make(design: EndingDesign, shotCount: Int, endFrames: Int, lastBeatFrame: Int?) -> EndingRecipe {
        let frames = max(1, endFrames)
        let dissolve = min(10, max(3, frames / 6))
        let hold = max(6, Int((Double(frames) * 0.26).rounded()))
        let holdStart = frames - hold
        let buildFrames = max(6, frames - dissolve - hold - 6)
        let maxTiles = max(0, min(design.capacity, shotCount, buildFrames / 4 + 1))
        let count: Int
        if shotCount >= 3 {
            count = max(1, min(maxTiles, max(design.tileCountRange.lowerBound, min(design.capacity, shotCount))))
        } else {
            count = maxTiles
        }
        let rects = layout(design: design, count: count)
        let pop = 6
        let earliestLanding = dissolve + pop + (count > 1 ? 2 * (count - 1) : 0)
        let landing: Int
        if let lastBeatFrame {
            landing = min(max(earliestLanding, lastBeatFrame), max(earliestLanding, holdStart))
        } else {
            landing = min(max(dissolve + pop, frames - hold - 3), max(dissolve + pop, frames - 2))
        }
        let stagger: Int
        if count > 1 {
            stagger = max(2, (landing - pop - dissolve) / (count - 1))
        } else {
            stagger = 2
        }
        var tiles: [EndingTile] = []
        for (index, rect) in rects.enumerated() {
            let appears = max(dissolve, landing - pop - (count - 1 - index) * stagger)
            tiles.append(EndingTile(shotOffsetFromEnd: index, rect: rect, appearsFrame: appears, popFrames: pop))
        }
        let lastAppear = tiles.map(\.appearsFrame).max() ?? dissolve
        let textStart = min(max(dissolve, frames - hold - 3), max(dissolve, lastAppear + 2))
        return EndingRecipe(design: design,
                            frames: frames,
                            dissolveFrames: dissolve,
                            holdStartFrame: holdStart,
                            textStartFrame: textStart,
                            tiles: tiles)
    }

    // MARK: - Layouts

    /// Tile rectangles in Core Image coordinates. All layouts stay in the top part of the canvas
    /// (above the caption band) and never overlap each other.
    static func layout(design: EndingDesign, count: Int) -> [CGRect] {
        guard count > 0 else { return [] }
        switch design {
        case .grid:
            return gridLayout(count: count)
        case .heroTiles:
            return heroLayout(count: count)
        case .filmstrip:
            return filmstripLayout(count: count)
        case .stack:
            return stackLayout(count: count)
        }
    }

    private static func topRect(x: CGFloat, top: CGFloat, width: CGFloat, height: CGFloat) -> CGRect {
        CGRect(x: x, y: canvasHeight - top - height, width: width, height: height)
    }

    private static func gridLayout(count: Int) -> [CGRect] {
        let margin: CGFloat = 64
        switch count {
        case 1:
            return [topRect(x: margin, top: 240, width: 952, height: 720)]
        case 2:
            return [topRect(x: margin, top: 150, width: 952, height: 400),
                    topRect(x: margin, top: 572, width: 952, height: 400)]
        case 3:
            return [topRect(x: margin, top: 120, width: 952, height: 420),
                    topRect(x: margin, top: 562, width: 465, height: 470),
                    topRect(x: 551, top: 562, width: 465, height: 470)]
        default:
            return [topRect(x: margin, top: 120, width: 465, height: 470),
                    topRect(x: 551, top: 120, width: 465, height: 470),
                    topRect(x: margin, top: 612, width: 465, height: 470),
                    topRect(x: 551, top: 612, width: 465, height: 470)]
        }
    }

    private static func heroLayout(count: Int) -> [CGRect] {
        let margin: CGFloat = 64
        switch count {
        case 1:
            return [topRect(x: margin, top: 240, width: 952, height: 720)]
        case 2:
            return [topRect(x: 140, top: 120, width: 800, height: 560),
                    topRect(x: margin, top: 702, width: 952, height: 310)]
        case 3:
            return [topRect(x: 180, top: 120, width: 720, height: 560),
                    topRect(x: margin, top: 702, width: 465, height: 330),
                    topRect(x: 551, top: 702, width: 465, height: 330)]
        default:
            return [topRect(x: 220, top: 120, width: 640, height: 520),
                    topRect(x: margin, top: 662, width: 304, height: 330),
                    topRect(x: 388, top: 662, width: 304, height: 330),
                    topRect(x: 712, top: 662, width: 304, height: 330)]
        }
    }

    private static func filmstripLayout(count: Int) -> [CGRect] {
        let margin: CGFloat = 64
        switch count {
        case 1:
            return [topRect(x: 240, top: 160, width: 600, height: 820)]
        case 2:
            return [topRect(x: margin, top: 210, width: 465, height: 760),
                    topRect(x: 551, top: 130, width: 465, height: 840)]
        default:
            return [topRect(x: margin, top: 210, width: 304, height: 740),
                    topRect(x: 388, top: 130, width: 304, height: 840),
                    topRect(x: 712, top: 210, width: 304, height: 740)]
        }
    }

    private static func stackLayout(count: Int) -> [CGRect] {
        switch count {
        case 1:
            return [topRect(x: 110, top: 300, width: 860, height: 430)]
        case 2:
            return [topRect(x: 110, top: 180, width: 860, height: 420),
                    topRect(x: 110, top: 620, width: 860, height: 420)]
        default:
            return [topRect(x: 110, top: 120, width: 820, height: 310),
                    topRect(x: 150, top: 460, width: 820, height: 310),
                    topRect(x: 110, top: 800, width: 820, height: 310)]
        }
    }
}
