import SwiftUI
import UIKit

/// Every colour role in MediaPics. Views use these names only, never raw colours.
enum Theme {
    // MARK: Canvas and surfaces
    static let background = Color(light: 0xFFF8F3, dark: 0x0D0908)
    static let backgroundDeep = Color(light: 0xFFE7DA, dark: 0x1C100C)
    static let surface = Color(light: 0xFFFFFF, dark: 0x1A1210)
    static let surfaceRaised = Color(light: 0xFFFFFF, dark: 0x241916)

    // MARK: Text
    static let textPrimary = Color(light: 0x1E1411, dark: 0xFFF7F2)
    static let textSecondary = Color(light: 0x6A5852, dark: 0xC5B5AD)
    static let textTertiary = Color(light: 0x8C7A73, dark: 0x9C8B84)

    // MARK: Accent
    static let accent = Color(light: 0xC83A16, dark: 0xFF8A6B)
    static let accentOn = Color(light: 0xFFFFFF, dark: 0x2A0D05)
    static let accentBright = Color(light: 0xFF6B45, dark: 0xFF9F7F)
    static let accentDeep = Color(light: 0x9F2E78, dark: 0xE06AA8)
    static let accentAlt = Color(light: 0x6B3BE8, dark: 0xA88CFF)
    static let accentSoft = Color(light: 0xFFE2D5, dark: 0x4A241B)
    static let accentWash = Color(light: 0xFFF0E8, dark: 0x2B1812)

    // MARK: Status
    static let success = Color(light: 0x0B7A5C, dark: 0x4CE3B8)
    static let warning = Color(light: 0x9A5B00, dark: 0xFFB340)
    static let danger = Color(light: 0xB32636, dark: 0xFF6B7A)

    // MARK: Glass and surfaces
    static let glassEdgeTop = Color(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.92, darkAlpha: 0.26)
    static let glassEdgeSoft = Color(light: 0x2B140B, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.06)
    static let glassFill = Color(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.68, darkAlpha: 0.06)
    static let fallbackShadow = Color(light: 0x5A2412, dark: 0x000000, lightAlpha: 0.12, darkAlpha: 0.5)
    static let hairline = Color(light: 0x2B140B, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.12)
    static let chipFill = Color(light: 0x2B140B, dark: 0xFFFFFF, lightAlpha: 0.06, darkAlpha: 0.08)
    static let chipStroke = Color(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.85, darkAlpha: 0.14)
    static let skeleton = Color(light: 0x2B140B, dark: 0xFFFFFF, lightAlpha: 0.09, darkAlpha: 0.10)
    static let skeletonSoft = Color(light: 0x2B140B, dark: 0xFFFFFF, lightAlpha: 0.05, darkAlpha: 0.06)

    // MARK: Photo overlays (fixed, because they sit over photos)
    static let photoOverlayText = Color.white
    static let photoOverlayScrim = Color.black.opacity(0.62)
    static let photoCardFill = Color.white.opacity(0.16)

    // MARK: Template preview colours (decorative)
    static let previewWarm = Color(light: 0xFFB16B, dark: 0xD97B45)
    static let previewCoral = Color(light: 0xFF6B5A, dark: 0xE2554B)
    static let previewRose = Color(light: 0xE8558A, dark: 0xC9477A)
    static let previewViolet = Color(light: 0x7C5CF0, dark: 0x8068E0)
    static let previewIndigo = Color(light: 0x4057D8, dark: 0x5166D8)
    static let previewTeal = Color(light: 0x1AA6A0, dark: 0x2A9C97)
    static let previewInk = Color(light: 0x23203A, dark: 0x4B4468)

    // MARK: Gradients
    static var brandGradient: LinearGradient {
        LinearGradient(colors: [Color(light: 0xFF7C5A, dark: 0xFF8A6B), Color(light: 0xEC4172, dark: 0xE04A85), Color(light: 0x6B3BE8, dark: 0x7D62F0)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var accentGradient: LinearGradient {
        LinearGradient(colors: [accentBright, accent, accentDeep], startPoint: .leading, endPoint: .trailing)
    }

    static var softBackground: LinearGradient {
        LinearGradient(colors: [background, backgroundDeep.opacity(0.55), background], startPoint: .top, endPoint: .bottom)
    }
}

/// System, Light or Dark. System follows the iPhone.
enum Appearance: String, CaseIterable, Identifiable, Codable {
    case system, light, dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(uiColor: UIColor(hex: hex, alpha: alpha))
    }

    /// A dynamic colour that follows the iPhone's light or dark appearance.
    init(light: UInt32, dark: UInt32, lightAlpha: Double = 1, darkAlpha: Double = 1) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkAlpha)
                : UIColor(hex: light, alpha: lightAlpha)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: Double = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0,
            alpha: CGFloat(alpha)
        )
    }
}

/// The app's appearance choice, stored as a plain string in UserDefaults.
final class AppearanceStore {
    static let key = "mediapics.appearance"

    static func load() -> Appearance {
        guard let raw = UserDefaults.standard.string(forKey: key), let value = Appearance(rawValue: raw) else { return .system }
        return value
    }

    static func save(_ appearance: Appearance) {
        UserDefaults.standard.set(appearance.rawValue, forKey: key)
    }
}
