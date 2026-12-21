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
    // TikTok safe zones: below the top bar, above the caption bar and left of the side buttons.
    static let safeTop: CGFloat = 232
    static let safeLeft: CGFloat = 48
    static let safeRight = canvasWidth * 0.84
    static let safeBottom = canvasHeight * 0.78
    static let sideMargin: CGFloat = 48
    static let textAreaMinX = sideMargin
    // The text image carries 18 pt of transparent padding on each side; the width keeps the
    // padded image inside the safe zone too.
    static let textPadAllowance: CGFloat = 36
    static let textAreaWidth = safeRight - sideMargin * 2 - textPadAllowance
    static let textAreaCenterX = (sideMargin + safeRight) / 2
    static let hookFrames = Int(2.0 * Double(ReelTemplate.framesPerSecond))

    /// The TikTok safe box every word stays inside.
    static var safeZone: SafeZone {
        SafeZone(left: Double(safeLeft), top: Double(safeTop), right: Double(safeRight), bottom: Double(safeBottom))
    }

    // MARK: - Fonts and text images

    static func typeFont(size: CGFloat, weight: UIFont.Weight, rounded: Bool) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        if rounded, let descriptor = base.fontDescriptor.withDesign(.rounded) {
            return UIFont(descriptor: descriptor, size: size)
        }
        return base
    }

    static func roundedFont(size: CGFloat, weight: UIFont.Weight) -> UIFont {
        typeFont(size: size, weight: weight, rounded: true)
    }

    private static func attributed(_ text: String,
                                   size: CGFloat,
                                   weight: UIFont.Weight,
                                   textColor: UIColor,
                                   strokeWidth: CGFloat,
                                   strokeColor: UIColor,
                                   lineSpacing: CGFloat,
                                   rounded: Bool = true,
                                   tracking: CGFloat = 0) -> NSAttributedString {
        let chosenFont = typeFont(size: size, weight: weight, rounded: rounded)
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
            NSAttributedString.Key(kCTFontAttributeName as String): chosenFont,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): textColor.cgColor,
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph
        ]
        if tracking != 0 {
            attributes[NSAttributedString.Key(kCTKernAttributeName as String)] = NSNumber(value: Double(tracking))
        }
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
                              uppercase: Bool = true,
                              rounded: Bool = true,
                              tracking: CGFloat = 0) -> CGImage? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let content = uppercase ? trimmed.uppercased() : trimmed
        var size = preferredSize
        var string = attributed(content, size: size, weight: weight, textColor: textColor, strokeWidth: strokeWidth, strokeColor: strokeColor, lineSpacing: lineSpacing, rounded: rounded, tracking: tracking)
        var measured = measure(string, maxWidth: maxWidth)
        var guardCount = 0
        while (measured.height > maxHeight || measured.width > maxWidth) && size > minSize && guardCount < 60 {
            size = max(minSize, size - 4)
            string = attributed(content, size: size, weight: weight, textColor: textColor, strokeWidth: strokeWidth, strokeColor: strokeColor, lineSpacing: lineSpacing, rounded: rounded, tracking: tracking)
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
        // CoreText draws upright in the default y-up bitmap context. Do not flip this context:
        // a flip rendered every hook, caption and end-card line upside down in the saved video.
        context.textMatrix = .identity
        context.setShadow(offset: CGSize(width: 0, height: -4), blur: shadowBlur, color: UIColor.black.withAlphaComponent(CGFloat(shadowOpacity)).cgColor)
        let path = CGPath(rect: CGRect(x: pad, y: pad, width: drawWidth, height: drawHeight), transform: nil)
        let framesetter = CTFramesetterCreateWithAttributedString(string)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), path, nil)
        CTFrameDraw(frame, context)
        return context.makeImage()
    }

    // MARK: - Slot overlays

    static func hookOverlay(text: String, style: CaptionStyle = .bold, look: ColourLook = .natural) -> OverlayImage? {
        let weight: UIFont.Weight
        let shadowBlur: CGFloat
        let shadowOpacity: Float
        let lineSpacing: CGFloat
        switch style {
        case .bold:
            weight = .black
            shadowBlur = 18
            shadowOpacity = 0.6
            lineSpacing = 2
        case .clean:
            weight = .bold
            shadowBlur = 14
            shadowOpacity = 0.5
            lineSpacing = 4
        case .editorial:
            weight = .medium
            shadowBlur = 12
            shadowOpacity = 0.45
            lineSpacing = 4
        }
        guard let image = makeTextImage(text: text,
                                        maxWidth: textAreaWidth,
                                        maxHeight: 370,
                                        preferredSize: style.hookPreferredSize * CGFloat(look.titleScale),
                                        minSize: style.hookMinSize,
                                        weight: weight,
                                        strokeWidth: style.hookStrokeWidth,
                                        shadowBlur: shadowBlur,
                                        shadowOpacity: shadowOpacity,
                                        lineSpacing: lineSpacing,
                                        uppercase: style.uppercasesText,
                                        rounded: style.usesRoundedFont,
                                        tracking: style.hookTracking + CGFloat(look.trackingBonus)) else { return nil }
        let x = textAreaCenterX - CGFloat(image.width) / 2
        return OverlayImage(image: image, x: x, y: safeTop)
    }

    static func captionOverlay(text: String, style: CaptionStyle = .bold, look: ColourLook = .natural) -> OverlayImage? {
        let weight: UIFont.Weight
        let shadowBlur: CGFloat
        let shadowOpacity: Float
        let lineSpacing: CGFloat
        switch style {
        case .bold:
            weight = .heavy
            shadowBlur = 14
            shadowOpacity = 0.6
            lineSpacing = 2
        case .clean:
            weight = .semibold
            shadowBlur = 12
            shadowOpacity = 0.5
            lineSpacing = 4
        case .editorial:
            weight = .medium
            shadowBlur = 12
            shadowOpacity = 0.45
            lineSpacing = 4
        }
        guard let image = makeTextImage(text: text,
                                        maxWidth: textAreaWidth,
                                        maxHeight: 310,
                                        preferredSize: style.captionPreferredSize * CGFloat(look.lowerThirdScale),
                                        minSize: style.captionMinSize,
                                        weight: weight,
                                        strokeWidth: style.captionStrokeWidth,
                                        shadowBlur: shadowBlur,
                                        shadowOpacity: shadowOpacity,
                                        lineSpacing: lineSpacing,
                                        uppercase: style.uppercasesText,
                                        rounded: style.usesRoundedFont,
                                        tracking: style.captionTracking + CGFloat(look.trackingBonus) * 0.6) else { return nil}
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

    /// Caption layer for the layered ending: accent bar, title and subtitle on a transparent full canvas,
    /// in the band under the photo tiles so it never covers them.
    static func endTextOverlay(plan: ReelPlan, template: ReelTemplate) -> OverlayImage? {
        let width = Int(canvasWidth), height = Int(canvasHeight)
        let style = plan.captionStyle
        let accent = color(ofHex: template.preview.accentHex)
        let titleWeight: UIFont.Weight
        let titleShadowBlur: CGFloat
        let titleShadowOpacity: Float
        let titleLineSpacing: CGFloat
        let subtitleWeight: UIFont.Weight
        let subtitleShadowBlur: CGFloat
        let subtitleShadowOpacity: Float
        let subtitleLineSpacing: CGFloat
        switch style {
        case .bold:
            titleWeight = .black
            titleShadowBlur = 20
            titleShadowOpacity = 0.5
            titleLineSpacing = 0
            subtitleWeight = .medium
            subtitleShadowBlur = 10
            subtitleShadowOpacity = 0.35
            subtitleLineSpacing = 2
        case .clean:
            titleWeight = .bold
            titleShadowBlur = 16
            titleShadowOpacity = 0.45
            titleLineSpacing = 2
            subtitleWeight = .medium
            subtitleShadowBlur = 10
            subtitleShadowOpacity = 0.35
            subtitleLineSpacing = 4
        case .editorial:
            titleWeight = .semibold
            titleShadowBlur = 14
            titleShadowOpacity = 0.4
            titleLineSpacing = 4
            subtitleWeight = .regular
            subtitleShadowBlur = 10
            subtitleShadowOpacity = 0.3
            subtitleLineSpacing = 4
        }
        let titleImage = makeTextImage(text: plan.endTitle,
                                       maxWidth: textAreaWidth,
                                       maxHeight: 230,
                                       preferredSize: style.endTitlePreferredSize,
                                       minSize: style.endTitleMinSize,
                                       weight: titleWeight,
                                       strokeWidth: style.endTitleStrokeWidth,
                                       shadowBlur: titleShadowBlur,
                                       shadowOpacity: titleShadowOpacity,
                                       lineSpacing: titleLineSpacing,
                                       uppercase: style.uppercasesText,
                                       rounded: style.usesRoundedFont,
                                       tracking: style.endTitleTracking)
        let subtitleImage = makeTextImage(text: plan.endSubtitle,
                                          maxWidth: textAreaWidth,
                                          maxHeight: 110,
                                          preferredSize: style.endSubtitlePreferredSize,
                                          minSize: style.endSubtitleMinSize,
                                          weight: subtitleWeight,
                                          strokeWidth: style.endSubtitleStrokeWidth,
                                          shadowBlur: subtitleShadowBlur,
                                          shadowOpacity: subtitleShadowOpacity,
                                          lineSpacing: subtitleLineSpacing,
                                          uppercase: style.uppercasesSubtitle,
                                          rounded: style.usesRoundedFont,
                                          tracking: style.endSubtitleTracking)
        guard titleImage != nil || subtitleImage != nil else { return nil }
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight))
        // Soft dark plate behind the words, from the caption band down, so they stay readable on any photo.
        if let plate = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [UIColor.black.withAlphaComponent(0).cgColor, UIColor.black.withAlphaComponent(0.58).cgColor] as CFArray,
                                  locations: [0, 1]) {
            context.drawLinearGradient(plate, start: CGPoint(x: 0, y: canvasHeight - 1080), end: CGPoint(x: 0, y: 0), options: [.drawsAfterEndLocation])
        }

        let barHeight: CGFloat = 10
        let barGap: CGFloat = 22
        let titleHeight = titleImage.map { CGFloat($0.height) } ?? 0
        let subtitleHeight = subtitleImage.map { CGFloat($0.height) } ?? 0
        let gap: CGFloat = (titleHeight > 0 && subtitleHeight > 0) ? 6 : 0
        let total = barHeight + barGap + titleHeight + gap + subtitleHeight
        let bandTop: CGFloat = 1112
        let bandBottom: CGFloat = 1490
        var cursorTop = bandTop + max(0, (bandBottom - bandTop - total) / 2)

        let barWidth: CGFloat = 104
        let barRectTop = CGRect(x: textAreaCenterX - barWidth / 2, y: cursorTop, width: barWidth, height: barHeight)
        context.setFillColor(accent.cgColor)
        context.addPath(CGPath(roundedRect: CGRect(x: barRectTop.minX, y: canvasHeight - barRectTop.maxY, width: barRectTop.width, height: barRectTop.height), cornerWidth: barHeight / 2, cornerHeight: barHeight / 2, transform: nil))
        context.fillPath()
        cursorTop += barHeight + barGap

        if let titleImage {
            let w = CGFloat(titleImage.width), h = CGFloat(titleImage.height)
            context.draw(titleImage, in: CGRect(x: textAreaCenterX - w / 2, y: canvasHeight - cursorTop - h, width: w, height: h))
            cursorTop += h + gap
        }
        if let subtitleImage {
            let w = CGFloat(subtitleImage.width), h = CGFloat(subtitleImage.height)
            context.draw(subtitleImage, in: CGRect(x: textAreaCenterX - w / 2, y: canvasHeight - cursorTop - h, width: w, height: h))
        }
        guard let image = context.makeImage() else { return nil }
        return OverlayImage(image: image, x: 0, y: 0)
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

        let style = plan.captionStyle
        let titleWeight: UIFont.Weight
        let titleShadowBlur: CGFloat
        let titleShadowOpacity: Float
        let titleLineSpacing: CGFloat
        let subtitleWeight: UIFont.Weight
        let subtitleShadowBlur: CGFloat
        let subtitleShadowOpacity: Float
        let subtitleLineSpacing: CGFloat
        switch style {
        case .bold:
            titleWeight = .black
            titleShadowBlur = 20
            titleShadowOpacity = 0.5
            titleLineSpacing = 0
            subtitleWeight = .medium
            subtitleShadowBlur = 10
            subtitleShadowOpacity = 0.35
            subtitleLineSpacing = 2
        case .clean:
            titleWeight = .bold
            titleShadowBlur = 16
            titleShadowOpacity = 0.45
            titleLineSpacing = 2
            subtitleWeight = .medium
            subtitleShadowBlur = 10
            subtitleShadowOpacity = 0.35
            subtitleLineSpacing = 4
        case .editorial:
            titleWeight = .semibold
            titleShadowBlur = 14
            titleShadowOpacity = 0.4
            titleLineSpacing = 4
            subtitleWeight = .regular
            subtitleShadowBlur = 10
            subtitleShadowOpacity = 0.3
            subtitleLineSpacing = 4
        }
        let titleImage = makeTextImage(text: plan.endTitle,
                                       maxWidth: textAreaWidth,
                                       maxHeight: 420,
                                       preferredSize: style.endTitlePreferredSize,
                                       minSize: style.endTitleMinSize,
                                       weight: titleWeight,
                                       strokeWidth: style.endTitleStrokeWidth,
                                       shadowBlur: titleShadowBlur,
                                       shadowOpacity: titleShadowOpacity,
                                       lineSpacing: titleLineSpacing,
                                       uppercase: style.uppercasesText,
                                       rounded: style.usesRoundedFont,
                                       tracking: style.endTitleTracking)
        let subtitleImage = makeTextImage(text: plan.endSubtitle,
                                          maxWidth: textAreaWidth,
                                          maxHeight: 250,
                                          preferredSize: style.endSubtitlePreferredSize,
                                          minSize: style.endSubtitleMinSize,
                                          weight: subtitleWeight,
                                          strokeWidth: style.endSubtitleStrokeWidth,
                                          shadowBlur: subtitleShadowBlur,
                                          shadowOpacity: subtitleShadowOpacity,
                                          lineSpacing: subtitleLineSpacing,
                                          uppercase: style.uppercasesSubtitle,
                                          rounded: style.usesRoundedFont,
                                          tracking: style.endSubtitleTracking)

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
