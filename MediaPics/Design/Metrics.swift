import SwiftUI

/// One spacing scale, one set of radii, one type scale and one motion language.
extension Theme {
    enum Space {
        static let hair: CGFloat = 4
        static let tight: CGFloat = 8
        static let small: CGFloat = 12
        static let medium: CGFloat = 16
        static let large: CGFloat = 20
        static let xlarge: CGFloat = 24
        static let huge: CGFloat = 32
        static let giant: CGFloat = 40
        /// Screen edge margin.
        static let screen: CGFloat = 20
        /// Gap between cards.
        static let gutter: CGFloat = 14
        /// Inner padding in a card.
        static let card: CGFloat = 18
        /// Minimum size for any tap target.
        static let tap: CGFloat = 44
    }

    enum Radius {
        /// Big cards and panels.
        static let card: CGFloat = 28
        /// Cards nested in another card step down by 6.
        static let nested: CGFloat = 22
        /// Pills.
        static let pill: CGFloat = 22
        /// Sheets.
        static let sheet: CGFloat = 32
        /// Buttons, chips, fields and small controls.
        static let control: CGFloat = 16
        static let small: CGFloat = 12
        static let thumbnail: CGFloat = 14
    }

    enum TypeScale {
        static let display = Font.system(.largeTitle, design: .rounded, weight: .bold)
        static let title = Font.system(.title, design: .rounded, weight: .bold)
        static let title2 = Font.system(.title2, design: .rounded, weight: .bold)
        static let section = Font.system(.title3, design: .rounded, weight: .semibold)
        static let headline = Font.system(.headline, design: .rounded, weight: .semibold)
        static let body = Font.system(.body, design: .rounded, weight: .regular)
        static let bodyMedium = Font.system(.body, design: .rounded, weight: .medium)
        static let secondary = Font.system(.subheadline, design: .rounded, weight: .regular)
        static let secondaryMedium = Font.system(.subheadline, design: .rounded, weight: .medium)
        static let caption = Font.system(.footnote, design: .rounded, weight: .regular)
        static let captionMedium = Font.system(.footnote, design: .rounded, weight: .medium)
        static let label = Font.system(.caption, design: .rounded, weight: .semibold)

        /// Monospaced digits so numbers do not jump.
        static func figure(_ style: Font.TextStyle = .title3) -> Font {
            .system(style, design: .rounded, weight: .semibold).monospacedDigit()
        }
    }

    enum Motion {
        /// Standard spring for glass and layout changes.
        static let spring = Animation.spring(response: 0.35, dampingFraction: 0.85)
        /// Quick spring for taps and chips.
        static let quick = Animation.spring(response: 0.25, dampingFraction: 0.82)
        /// Bouncy spring for success and swaps.
        static let bouncy = Animation.spring(response: 0.32, dampingFraction: 0.72)

        static func animation(_ reduceMotion: Bool, _ base: Animation = spring) -> Animation? {
            reduceMotion ? nil : base
        }
    }

    enum Layout {
        static let gridColumns = 3
        static let gallerySpacing: CGFloat = 4
        static let maxContentWidth: CGFloat = 560
        static let safeBottomFraction = 0.20
        static let safeRightFraction = 0.15
    }
}
