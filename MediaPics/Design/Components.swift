import SwiftUI
import UIKit

// MARK: - Haptic button

/// A button that always gives light haptic feedback and quick press spring.
struct HapticButton<Label: View>: View {
    let action: () -> Void
    var feedback: SensoryFeedback = .impact(weight: .light)
    @ViewBuilder let label: () -> Label
    @State private var tick = 0

    var body: some View {
        Button {
            tick += 1
            action()
        } label: {
            label()
        }
        .buttonStyle(PressableButtonStyle())
        .sensoryFeedback(feedback, trigger: tick)
    }
}

// MARK: - Buttons

struct PrimaryButton: View {
    let title: String
    var systemImage: String?
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        HapticButton(action: action) {
            HStack(spacing: Theme.Space.tight) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 17, weight: .semibold))
                }
                Text(title)
                    .font(Theme.TypeScale.headline)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(Theme.accentOn)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 54)
            .padding(.horizontal, Theme.Space.large)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.pill, style: .continuous).fill(Theme.accent))
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.pill, style: .continuous))
        }
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.42)
        .accessibilityLabel(title)
    }
}

struct SecondaryButton: View {
    let title: String
    var systemImage: String?
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        HapticButton(action: action) {
            HStack(spacing: Theme.Space.tight) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 16, weight: .semibold))
                }
                Text(title)
                    .font(Theme.TypeScale.headline)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 52)
            .padding(.horizontal, Theme.Space.large)
            .glassPanel(cornerRadius: Theme.Radius.pill, shadow: false)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.pill, style: .continuous))
        }
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.42)
        .accessibilityLabel(title)
    }
}

struct IconButton: View {
    let systemName: String
    let label: String
    var tint: Color = Theme.textPrimary
    let action: () -> Void

    var body: some View {
        HapticButton(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: Theme.Space.tap, height: Theme.Space.tap)
                .glassPanel(cornerRadius: Theme.Radius.pill, shadow: false)
                .contentShape(Circle())
        }
        .accessibilityLabel(label)
    }
}

struct GlassChip: View {
    let title: String
    var systemImage: String?
    var isSelected: Bool = false
    let action: () -> Void

    var body: some View {
        HapticButton(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .semibold))
                }
                Text(title)
                    .font(Theme.TypeScale.secondaryMedium)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Theme.accent : Theme.textPrimary)
            .padding(.horizontal, 14)
            .frame(minHeight: Theme.Space.tap)
            .glassPanel(cornerRadius: Theme.Radius.pill, tint: isSelected ? Theme.accent : nil, shadow: false)
            .overlay {
                if isSelected {
                    Capsule().strokeBorder(Theme.accent, lineWidth: 1.5)
                }
            }
            .contentShape(Capsule())
        }
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Headings and empty states

struct SectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.hair) {
            Text(title)
                .font(Theme.TypeScale.section)
                .foregroundStyle(Theme.textPrimary)
            if let subtitle {
                Text(subtitle)
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One symbol, one sentence, one button. Used for every empty state.
struct EmptyStateView: View {
    let symbol: String
    let sentence: String
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: Theme.Space.medium) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 72, height: 72)
                .background(Circle().fill(Theme.accentSoft))
                .accessibilityHidden(true)
            Text(sentence)
                .font(Theme.TypeScale.bodyMedium)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryButton(title: buttonTitle, action: action)
                .frame(maxWidth: 280)
        }
        .padding(Theme.Space.xlarge)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Skeletons

struct SkeletonBlock: View {
    var height: CGFloat? = nil
    var cornerRadius: CGFloat = Theme.Radius.small
    var soft: Bool = false

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(soft ? Theme.skeletonSoft : Theme.skeleton)
            .frame(height: height)
            .accessibilityHidden(true)
    }
}

/// A skeleton that matches the three-column gallery grid.
struct SkeletonGrid: View {
    var count: Int = 18
    private let columns = Array(repeating: GridItem(.flexible(), spacing: Theme.Layout.gallerySpacing), count: Theme.Layout.gridColumns)

    var body: some View {
        LazyVGrid(columns: columns, spacing: Theme.Layout.gallerySpacing) {
            ForEach(0..<count, id: \.self) { _ in
                SkeletonBlock(cornerRadius: Theme.Radius.thumbnail)
                    .aspectRatio(1, contentMode: .fit)
            }
        }
        .accessibilityLabel("Loading photos")
    }
}

// MARK: - Progress and badges

struct GlassProgressBar: View {
    let value: Double
    var height: CGFloat = 10

    var body: some View {
        GeometryReader { proxy in
            let clamped = max(0, min(1, value))
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.chipFill)
                Capsule()
                    .fill(Theme.accentGradient)
                    .frame(width: max(clamped > 0 ? height : 0, proxy.size.width * clamped))
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int((max(0, min(1, value)) * 100).rounded())) percent")
    }
}

struct BadgePill: View {
    let text: String
    var systemImage: String?
    var tint: Color = Theme.textSecondary

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
            }
            Text(text)
                .font(Theme.TypeScale.label)
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Theme.chipFill))
        .overlay(Capsule().strokeBorder(Theme.chipStroke, lineWidth: 0.7))
    }
}

// MARK: - Wrapping chip layout

/// Places chips left to right and wraps to the next line instead of clipping them
/// inside a horizontal scroll view.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widestRow: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widestRow = max(widestRow, x - spacing)
        }
        let width = maxWidth.isFinite ? maxWidth : widestRow
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Share sheet

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.popoverPresentationController?.sourceView = controller.view
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Formatting helpers

enum FormatText {
    static func duration(_ seconds: Double) -> String {
        if seconds < 10 {
            return String(format: "%.1f s", seconds)
        }
        return "\(Int(seconds.rounded())) s"
    }

    static func secondsLeft(_ seconds: Double) -> String {
        if seconds <= 1.2 { return "Almost done" }
        if seconds < 60 { return "About \(Int(seconds.rounded())) s left" }
        let minutes = Int((seconds / 60).rounded(.up))
        return "About \(minutes) min left"
    }

    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    static func shortDay(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }
}
