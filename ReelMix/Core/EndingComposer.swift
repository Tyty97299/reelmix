import Foundation
import CoreImage
import CoreGraphics
import UIKit

/// One ending tile, already cropped, graded, masked and placed in canvas coordinates.
struct EndingTileSource {
    let tile: EndingTile
    let image: CIImage
}

/// Builds the layered multi-photo ending: a blurred background, rounded photo tiles that pop in
/// one after another, then the caption layer fades in and the finished frame holds.
enum EndingComposer {
    static let canvas = EndingRecipe.canvas

    /// Blurred, darkened last shot when available, otherwise the template gradient.
    static func background(from lastImage: CIImage?, template: ReelTemplate) -> CIImage {
        if let lastImage {
            let extent = lastImage.extent
            if extent.width > 1, extent.height > 1 {
                let fillScale = max(canvas.width / extent.width, canvas.height / extent.height)
                let scaledW = extent.width * fillScale
                let scaledH = extent.height * fillScale
                let placed = lastImage
                    .transformed(by: CGAffineTransform(translationX: (canvas.width - scaledW) / 2, y: (canvas.height - scaledH) / 2).scaledBy(x: fillScale, y: fillScale))
                    .clampedToExtent()
                let blurred = placed.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 46]).cropped(to: canvas)
                let darken = CIImage(color: CIColor(red: 0.03, green: 0.03, blue: 0.05, alpha: 0.60)).cropped(to: canvas)
                return Transitions.over(darken, blurred).cropped(to: canvas)
            }
        }
        let top = color(hex: template.preview.topHex)
        let bottom = color(hex: template.preview.bottomHex)
        let parameters: [String: Any] = [
            "inputPoint0": CIVector(x: 0, y: 0),
            "inputPoint1": CIVector(x: 0, y: canvas.height),
            "inputColor0": bottom,
            "inputColor1": top
        ]
        if let gradient = CIFilter(name: "CILinearGradient", parameters: parameters)?.outputImage {
            return gradient.cropped(to: canvas)
        }
        return CIImage(color: top).cropped(to: canvas)
    }

    /// Crops the photo around its focus point (smart crop), grades it, rounds the corners and
    /// places it at its tile rectangle.
    static func makeTile(source: CIImage, tile: EndingTile, focusX: Double, focusY: Double, grade: ColorGrade) -> CIImage? {
        let width = tile.rect.width
        let height = tile.rect.height
        let extent = source.extent
        guard width > 1, height > 1, extent.width > 1, extent.height > 1 else { return nil }
        let scale = max(width / extent.width, height / extent.height)
        let scaledW = extent.width * scale
        let scaledH = extent.height * scale
        let fx = CGFloat(max(0.05, min(0.95, focusX)))
        let fy = CGFloat(max(0.05, min(0.95, focusY)))
        var originX = width / 2 - fx * scaledW
        var originY = height / 2 - (1 - fy) * scaledH
        originX = min(0, max(width - scaledW, originX))
        originY = min(0, max(height - scaledH, originY))
        let placed = source.transformed(by: CGAffineTransform(translationX: originX, y: originY).scaledBy(x: scale, y: scale))
        let local = CGRect(x: 0, y: 0, width: width, height: height)
        let cropped = placed.cropped(to: local)
        let graded = ShotComposer.grade(cropped, with: grade).cropped(to: local)
        let size = CGSize(width: width, height: height)
        var masked = graded
        if let mask = roundedMask(size: size, radius: 42),
           let blended = CIFilter(name: "CIBlendWithMask", parameters: [
               kCIInputImageKey: graded,
               kCIInputBackgroundImageKey: CIImage(color: CIColor.clear).cropped(to: local),
               kCIInputMaskImageKey: CIImage(cgImage: mask)
           ])?.outputImage {
            masked = blended.cropped(to: local)
        }
        if let border = borderImage(size: size, radius: 42) {
            masked = Transitions.over(CIImage(cgImage: border), masked).cropped(to: local)
        }
        return masked.transformed(by: CGAffineTransform(translationX: tile.rect.origin.x, y: tile.rect.origin.y))
    }

    /// One ending frame. Tiles pop in staggered around their centre; the caption fades in after them;
    /// from holdStartFrame on the same finished frame is returned every time.
    static func frame(recipe: EndingRecipe,
                      tiles: [EndingTileSource],
                      background: CIImage,
                      textLayer: CIImage?,
                      localFrame: Int) -> CIImage {
        var output = background.cropped(to: canvas)
        for item in tiles {
            let tile = item.tile
            guard localFrame >= tile.appearsFrame else { continue }
            let span = Double(max(1, tile.popFrames))
            let progress = max(0, min(1, Double(localFrame - tile.appearsFrame + 1) / span))
            let eased = progress * progress * (3 - 2 * progress)
            let scale = CGFloat(0.92 + 0.08 * eased)
            let center = CGPoint(x: tile.rect.midX, y: tile.rect.midY)
            let transform = CGAffineTransform(translationX: center.x, y: center.y)
                .scaledBy(x: scale, y: scale)
                .translatedBy(x: -center.x, y: -center.y)
            let moved = item.image.transformed(by: transform)
            output = Transitions.over(Transitions.fade(moved, eased), output).cropped(to: canvas)
        }
        if let textLayer, localFrame >= recipe.textStartFrame {
            let raw = max(0, min(1, Double(localFrame - recipe.textStartFrame + 1) / 8.0))
            let eased = raw * raw * (3 - 2 * raw)
            output = Transitions.over(Transitions.fade(textLayer, eased), output).cropped(to: canvas)
        }
        return output.cropped(to: canvas)
    }

    // MARK: - Masks and borders

    private static func color(hex: UInt32) -> CIColor {
        CIColor(red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: 1)
    }

    private static func roundedMask(size: CGSize, radius: CGFloat) -> CGImage? {
        let width = Int(size.width.rounded())
        let height = Int(size.height.rounded())
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: width, height: height), cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.setFillColor(gray: 1, alpha: 1)
        context.fillPath()
        return context.makeImage()
    }

    private static func borderImage(size: CGSize, radius: CGFloat) -> CGImage? {
        let width = Int(size.width.rounded())
        let height = Int(size.height.rounded())
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        let inset: CGFloat = 3
        let rect = CGRect(x: 0, y: 0, width: width, height: height).insetBy(dx: inset, dy: inset)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: max(0, radius - inset), cornerHeight: max(0, radius - inset), transform: nil))
        context.setStrokeColor(UIColor.white.withAlphaComponent(0.92).cgColor)
        context.setLineWidth(6)
        context.strokePath()
        return context.makeImage()
    }
}
