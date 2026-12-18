import Foundation
import CoreText
import CoreGraphics
import UIKit

/// A prerendered text image and where it sits on the 1080x1920 canvas (top-left origin).
struct OverlayImage {
    let image: CGImage
    let x: CGFloat
    let y: CGFloat

    var ciImage: CIImage {
        let base = CIImage(cgImage: image)
        let ciY = CGFloat(ReelTemplate.outputHeight) - y - CGFloat(image.height)
        return base.transformed(by: CGAffineTransform(translationX: x, y: ciY))
    }
}

/// Draws all text at full 1080x1920 pixel resolution with CoreText, keeping clear of
/// the bottom 20% and the right 15% of the frame so TikTok controls never cover words.
enum TextOverlayRenderer {
    static let canvasWidth = CGFloat(ReelTemplate.outputWidth)
    static let canvasHeight = CGFloat(ReelTemplate.outputHeight)
    static let safeRight = canvasWidth * 0.85
    static let safeBottom = canvasHeight * 0.80
    static let sideMargin: CGFloat = 58
    static let textAreaMinX = sideMargin
    static let textAreaWidth = safeRight - sideMargin * 2
    static let textAreaCenterX = safeRight / 2
    static let hookFrames = Int(2.0 * Double(ReelTemplate.framesPerSecond))

    // MARK: - Fonts and text images

    static func roundedFont(size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        if let descriptor = base.fontDescriptor.withDesign(.rounded) {
            return UIFont(descriptor: descriptor, size: size)
        }
        return base
    }

    private static func attributed(_ text: String,
                                   size: CGFloat,
                                   weight: UIFont.Weight,
                                   textColor: UIColor,
                                   strokeWidth: CGFloat,
                                   strokeColor: UIColor,
                                   lineSpacing: CGFloat) -> NSAttributedString {
        let font = roundedFont(size: size, weight: weight)
        var alignment = CTTextAlignment.center
        var spacing = lineSpacing
        var lineBreak = CTLineBreakMode.byWordWrapping
        let settings = [
            CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: &alignment),
            CTParagraphStyleSetting(spec: .lineSpacingAdjustment, valueSize: MemoryLayout<CGFloat>.size, value: &spacing),
            CTParagraphStyleSetting(spec: .lineBreakMode, valueSize: MemoryLayout<CTLineBreakMode>.size, value: &lineBreak)
        ]
        let paragraph = CTParagraphStyleCreate(settings, settings.count)
        var attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): textColor.cgColor,
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph
        ]
        if strokeWidth > 0 {
            attributes[NSAttributedString.Key(kCTStrokeWidthAttributeName as String)] = -strokeWidth
            attributes[NSAttributedString.Key(kCTStrokeColorAttributeName as String)] = strokeColor.cgColor
        }
        return NSAttributedString(string: text, attributes: attributes)
    }

    private static func measure(_ string: NSAttributedString, maxWidth: CGFloat) -> CGSize {
        let framesetter = CTFramesetterCreateWithAttributedString(string)
        var fitRange = CFRange()
        let size = CTFramesetterSuggestFrameSizeWithConstraints(framesetter, CFRange(location: 0, length: 0), nil, CGSize(width: maxWidth, height: 4000), &fitRange)
        return CGSize(width: min(maxWidth, ceil(size.width) + 2), height: ceil(size.height) + 2)
    }

    /// Renders centered, wrapped text at the largest size that fits the given box.
    static func makeTextImage(text: String,
                              maxWidth: CGFloat,
                              maxHeight: CGFloat,
                              preferredSize: CGFloat,
                              minSize: CGFloat,
                              weight: UIFont.Weight,
                              strokeWidth: CGFloat,
                              textColor: UIColor = .white,
                              strokeColor: UIColor = .black,
                              shadowBlur: CGFloat = 12,
                              shadowOpacity: Float = 0.55,
                              lineSpacing: CGFloat = 4,
                              uppercase: Bool = true) -> CGImage? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let content = uppercase ? trimmed.uppercased() : trimmed
        var size = preferredSize
        var string = attributed(content, size: size, weight: weight, textColor: textColor, strokeWidth: strokeWidth, strokeColor: strokeColor, lineSpacing: lineSpacing)
        var measured = measure(string, maxWidth: maxWidth)
        var guardCount = 0
        while (measured.height > maxHeight || measured.width > maxWidth) && size > minSize && guardCount < 60 {
            size = max(minSize, size - 4)
            string = attributed(content, size: size, weight: weight, textColor: textColor, strokeWidth: strokeWidth, strokeColor: strokeColor, lineSpacing: lineSpacing)
            measured = measure(string, maxWidth: maxWidth)
            guardCount += 1
        }
        let pad: CGFloat = 18
        let drawWidth = min(maxWidth, max(1, measured.width))
        let drawHeight = max(4, measured.height + 4)
        let pixelWidth = Int(ceil(drawWidth + pad * 2))
        let pixelHeight = Int(ceil(min(maxHeight + pad * 2, drawHeight + pad * 2)))
        guard pixelWidth > 0, pixelHeight > 0 else { return nil }
        guard let context = CGContext(data: nil,
                                      width: pixelWidth,
                                      height: pixelHeight,
                                      bitsPerComponent: 8,
                                      bytesPerRow: pixelWidth * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        context.textMatrix = .identity
        context.translateBy(x: 0, y: CGFloat(pixelHeight))
        context.scaleBy(x: 1, y: -1)
        context.setShadow(offset: CGSize(width: 0, height: -4), blur: shadowBlur, color: UIColor.black.withAlphaComponent(CGFloat(shadowOpacity)).cgColor)
        let path = CGPath(rect: CGRect(x: pad, y: pad, width: drawWidth, height: drawHeight), transform: nil)
        let framesetter = CTFramesetterCreateWithAttributedString(string)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), path, nil)
        CTFrameDraw(frame, context)
        return context.makeImage()
    }

    // MARK: - Slot overlays

    static func hookOverlay(text: String) -> OverlayImage? {
        guard let image = makeTextImage(text: text,
                                        maxWidth: textAreaWidth,
                                        maxHeight: 370,
                                        preferredSize: 104,
                                        minSize: 44,
                                        weight: .black,
                                        strokeWidth: 3.4,
                                        shadowBlur: 18,
                                        shadowOpacity: 0.6,
                                        lineSpacing: 2,
                                        uppercase: true) else { return nil }
        let x = textAreaCenterX - CGFloat(image.width) / 2
        return OverlayImage(image: image, x: x, y: 166)
    }

    static func captionOverlay(text: String) -> OverlayImage? {
        guard let image = makeTextImage(text: text,
                                        maxWidth: textAreaWidth,
                                        maxHeight: 310,
                                        preferredSize: 64,
                                        minSize: 32,
                                        weight: .heavy,
                                        strokeWidth: 2.6,
                                        shadowBlur: 14,
                                        shadowOpacity: 0.6,
                                        lineSpacing: 2,
                                        uppercase: true) else { return nil }
        let x = textAreaCenterX - CGFloat(image.width) / 2
        let y = safeBottom - 42 - CGFloat(image.height)
        return OverlayImage(image: image, x: x, y: y)
    }

    // MARK: - End card

    private static func components(ofHex hex: UInt32) -> (CGFloat, CGFloat, CGFloat) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return (r, g, b)
    }

    private static func color(ofHex hex: UInt32, alpha: CGFloat = 1) -> UIColor {
        let (r, g, b) = components(ofHex: hex)
        return UIColor(red: r, green: g, blue: b, alpha: alpha)
    }

    private static func image(of color: UIColor, in rect: CGRect) -> CGImage? {
        let w = Int(ceil(rect.width)), h = Int(ceil(rect.height))
        guard w > 0, h > 0, let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(color.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }

    static func endCardImage(plan: ReelPlan, template: ReelTemplate) -> CGImage? {
        let width = Int(canvasWidth), height = Int(canvasHeight)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let top = color(ofHex: template.preview.topHex)
        let bottom = color(ofHex: template.preview.bottomHex)
        let accent = color(ofHex: template.preview.accentHex)
        let fullRect = CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight)

        context.setFillColor(bottom.cgColor)
        context.fill(fullRect)
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: [bottom.cgColor, top.cgColor] as CFArray, locations: [0, 1]) {
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: canvasHeight), options: [])
        }

        // Soft accent glows.
        if let glow = CGGradient(colorsSpace: colorSpace,
                                 colors: [accent.withAlphaComponent(0.55).cgColor, accent.withAlphaComponent(0).cgColor] as CFArray,
                                 locations: [0, 1]) {
            context.drawRadialGradient(glow, startCenter: CGPoint(x: canvasWidth * 0.18, y: canvasHeight * 0.80), startRadius: 0, endCenter: CGPoint(x: canvasWidth * 0.18, y: canvasHeight * 0.80), endRadius: 760, options: [])
            context.drawRadialGradient(glow, startCenter: CGPoint(x: canvasWidth * 0.92, y: canvasHeight * 0.16), startRadius: 0, endCenter: CGPoint(x: canvasWidth * 0.92, y: canvasHeight * 0.16), endRadius: 620, options: [])
        }
        // Gentle darkening at the edges for readable type.
        if let shade = CGGradient(colorsSpace: colorSpace,
                                  colors: [UIColor.black.withAlphaComponent(0).cgColor, UIColor.black.withAlphaComponent(0.34).cgColor] as CFArray,
                                  locations: [0.45, 1]) {
            let center = CGPoint(x: canvasWidth * 0.42, y: canvasHeight * 0.52)
            context.drawRadialGradient(shade, startCenter: center, startRadius: 0, endCenter: center, endRadius: 1250, options: [.drawsAfterEndLocation])
        }

        let titleImage = makeTextImage(text: plan.endTitle,
                                       maxWidth: textAreaWidth,
                                       maxHeight: 420,
                                       preferredSize: 132,
                                       minSize: 54,
                                       weight: .black,
                                       strokeWidth: 2.8,
                                       shadowBlur: 20,
                                       shadowOpacity: 0.5,
                                       lineSpacing: 0,
                                       uppercase: true)
        let subtitleImage = makeTextImage(text: plan.endSubtitle,
                                          maxWidth: textAreaWidth,
                                          maxHeight: 250,
                                          preferredSize: 50,
                                          minSize: 28,
                                          weight: .medium,
                                          strokeWidth: 1.2,
                                          shadowBlur: 10,
                                          shadowOpacity: 0.35,
                                          lineSpacing: 2,
                                          uppercase: false)

        let barHeight: CGFloat = 10
        let barGap: CGFloat = 30
        let titleHeight = titleImage.map { CGFloat($0.height) } ?? 0
        let subtitleHeight = subtitleImage.map { CGFloat($0.height) } ?? 0
        let gap: CGFloat = (titleHeight > 0 && subtitleHeight > 0) ? 8 : 0
        let total = barHeight + barGap + titleHeight + gap + subtitleHeight
        var cursorTop = (canvasHeight - total) / 2 - 36

        // Accent bar above the title.
        let barWidth: CGFloat = 104
        let barRectTop = CGRect(x: textAreaCenterX - barWidth / 2, y: cursorTop, width: barWidth, height: barHeight)
        context.setFillColor(accent.cgColor)
        context.addPath(CGPath(roundedRect: CGRect(x: barRectTop.minX, y: canvasHeight - barRectTop.maxY, width: barRectTop.width, height: barRectTop.height), cornerWidth: barHeight / 2, cornerHeight: barHeight / 2, transform: nil))
        context.fillPath()
        cursorTop += barHeight + barGap

        if let titleImage {
            let w = CGFloat(titleImage.width), h = CGFloat(titleImage.height)
            let rect = CGRect(x: textAreaCenterX - w / 2, y: canvasHeight - cursorTop - h, width: w, height: h)
            context.draw(titleImage, in: rect)
            cursorTop += h + gap
        }
        if let subtitleImage {
            let w = CGFloat(subtitleImage.width), h = CGFloat(subtitleImage.height)
            let rect = CGRect(x: textAreaCenterX - w / 2, y: canvasHeight - cursorTop - h, width: w, height: h)
            context.draw(subtitleImage, in: rect)
        }
        return context.makeImage()
    }
}
