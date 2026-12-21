import SwiftUI

// MARK: - Glass surfaces

/// UI test hook: `-mediapics.plainGlass` draws the opaque surface instead of Liquid Glass.
/// The CI simulators share a slow software renderer, where the Liquid Glass compositor can
/// stall the app for minutes (XCUITest then fails with "Timed out while evaluating UI query").
enum GlassRendering {
    static let plain = ProcessInfo.processInfo.arguments.contains("-mediapics.plainGlass")
}

extension View {
    /// Floating chrome surface. Real Liquid Glass on iOS 26, a frosted material on iOS 18-25,
    /// and an opaque surface when Reduce Transparency is on.
    func glassPanel(cornerRadius: CGFloat = Theme.Radius.card,
                    tint: Color? = nil,
                    interactive: Bool = true,
                    shadow: Bool = true) -> some View {
        modifier(GlassPanelModifier(cornerRadius: cornerRadius, tint: tint, interactive: interactive, shadow: shadow))
    }

    /// A frosted surface for fields and small chips inside a card.
    func chipSurface(cornerRadius: CGFloat = Theme.Radius.control) -> some View {
        modifier(ChipSurfaceModifier(cornerRadius: cornerRadius))
    }

    /// Opaque card for list-like content. Never glass on a plain row.
    func solidCard(cornerRadius: CGFloat = Theme.Radius.card, fill: Color = Theme.surface) -> some View {
        background(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
    }
}

struct GlassPanelModifier: ViewModifier {
    var cornerRadius: CGFloat
    var tint: Color?
    var interactive: Bool
    var shadow: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Group {
            if #available(iOS 26.0, *), !reduceTransparency, !GlassRendering.plain {
                glassContent(content, shape: shape)
            } else {
                fallbackContent(content, shape: shape)
            }
        }
        .clipShape(shape)
        .compositingGroup()
    }

    @available(iOS 26.0, *)
    @ViewBuilder
    private func glassContent(_ content: Content, shape: RoundedRectangle) -> some View {
        if let tint {
            if interactive {
                content.glassEffect(.regular.tint(tint.opacity(0.06)).interactive(), in: shape)
            } else {
                content.glassEffect(.regular.tint(tint.opacity(0.06)), in: shape)
            }
        } else {
            if interactive {
                content.glassEffect(.regular.interactive(), in: shape)
            } else {
                content.glassEffect(.regular, in: shape)
            }
        }
    }

    @ViewBuilder
    private func fallbackContent(_ content: Content, shape: RoundedRectangle) -> some View {
        if reduceTransparency || GlassRendering.plain {
            content
                .background(shape.fill(Theme.surface))
                .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
        } else {
            content
                .background {
                    ZStack {
                        shape.fill(.ultraThinMaterial)
                        shape.fill((tint ?? Theme.accent).opacity(colorScheme == .dark ? 0.07 : 0.05))
                        shape.fill(LinearGradient(colors: [Theme.glassFill, .clear], startPoint: .top, endPoint: .center))
                    }
                }
                .overlay(edge(shape))
                .shadow(color: shadow ? Theme.fallbackShadow : .clear, radius: 16, x: 0, y: 8)
        }
    }

    private func edge(_ shape: RoundedRectangle) -> some View {
        shape.strokeBorder(
            LinearGradient(colors: [Theme.glassEdgeTop, Theme.glassEdgeSoft, Theme.glassEdgeSoft],
                           startPoint: .top, endPoint: .bottom),
            lineWidth: 1
        )
        .allowsHitTesting(false)
    }
}

struct ChipSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(shape.fill(reduceTransparency ? Theme.surface : Theme.chipFill))
            .overlay(shape.strokeBorder(Theme.chipStroke, lineWidth: 0.7))
    }
}

// MARK: - Press feedback

/// Quick spring press feedback for every tappable surface.
struct PressableButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(reduceMotion ? nil : Theme.Motion.quick, value: configuration.isPressed)
    }
}
