import Foundation
import CoreGraphics

/// Silent on-video type presets. Style changes font design, weight, case, stroke
/// and tracking only; ReelMix never adds stickers, sound or effects.
enum CaptionStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case bold
    case clean
    case editorial

    var id: String { rawValue }

    var name: String {
        switch self {
        case .bold: return "Bold"
        case .clean: return "Clean"
        case .editorial: return "Editorial"
        }
    }

    var symbol: String {
        switch self {
        case .bold: return "bold"
        case .clean: return "textformat"
        case .editorial: return "textformat.alt"
        }
    }

    var blurb: String {
        switch self {
        case .bold: return "Thick rounded caps with a strong outline. Made for fast scrolling."
        case .clean: return "Calm sentence case with a soft shadow. Lets the photo speak."
        case .editorial: return "Spaced caps with a fine outline. A magazine cover feel."
        }
    }

    var uppercasesText: Bool {
        switch self {
        case .bold, .editorial: return true
        case .clean: return false
        }
    }

    var uppercasesSubtitle: Bool {
        switch self {
        case .editorial: return true
        case .bold, .clean: return false
        }
    }

    var usesRoundedFont: Bool {
        switch self {
        case .bold: return true
        case .clean, .editorial: return false
        }
    }

    // MARK: - Hook type

    var hookPreferredSize: CGFloat {
        switch self {
        case .bold: return 104
        case .clean: return 82
        case .editorial: return 82
        }
    }

    var hookMinSize: CGFloat {
        switch self {
        case .bold: return 44
        case .clean: return 38
        case .editorial: return 38
        }
    }

    var hookStrokeWidth: CGFloat {
        switch self {
        case .bold: return 3.4
        case .clean: return 0.8
        case .editorial: return 1.1
        }
    }

    var hookTracking: CGFloat {
        switch self {
        case .bold: return 0
        case .clean: return 0.4
        case .editorial: return 4.0
        }
    }

    // MARK: - Lower captions

    var captionPreferredSize: CGFloat {
        switch self {
        case .bold: return 64
        case .clean: return 52
        case .editorial: return 48
        }
    }

    var captionMinSize: CGFloat {
        switch self {
        case .bold: return 32
        case .clean: return 28
        case .editorial: return 26
        }
    }

    var captionStrokeWidth: CGFloat {
        switch self {
        case .bold: return 2.6
        case .clean: return 0.6
        case .editorial: return 0.9
        }
    }

    var captionTracking: CGFloat {
        switch self {
        case .bold: return 0
        case .clean: return 0.2
        case .editorial: return 2.6
        }
    }

    // MARK: - End card

    var endTitlePreferredSize: CGFloat {
        switch self {
        case .bold: return 132
        case .clean: return 112
        case .editorial: return 104
        }
    }

    var endTitleMinSize: CGFloat {
        switch self {
        case .bold: return 54
        case .clean: return 46
        case .editorial: return 44
        }
    }

    var endTitleStrokeWidth: CGFloat {
        switch self {
        case .bold: return 2.8
        case .clean: return 0.6
        case .editorial: return 0.9
        }
    }

    var endTitleTracking: CGFloat {
        switch self {
        case .bold: return 0
        case .clean: return 0.3
        case .editorial: return 4.5
        }
    }

    var endSubtitlePreferredSize: CGFloat {
        switch self {
        case .bold: return 50
        case .clean: return 44
        case .editorial: return 38
        }
    }

    var endSubtitleMinSize: CGFloat {
        switch self {
        case .bold: return 28
        case .clean: return 26
        case .editorial: return 24
        }
    }

    var endSubtitleStrokeWidth: CGFloat {
        switch self {
        case .bold: return 1.2
        case .clean: return 0
        case .editorial: return 0.6
        }
    }

    var endSubtitleTracking: CGFloat {
        switch self {
        case .bold: return 0
        case .clean: return 0.2
        case .editorial: return 2.2
        }
    }
}
