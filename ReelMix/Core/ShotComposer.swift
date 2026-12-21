import Foundation
import CoreImage
import CoreGraphics
import UIKit
import ImageIO

extension UIImage.Orientation {
    var cgOrientation: CGImagePropertyOrientation {
        switch self {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}

/// Everything needed to draw one shot, prepared once before the frame loop.
struct PreparedShot {
    let index: Int
    let shot: ReelShot
    let template: ReelTemplate
    let source: CIImage?
    let imageAspect: Double
    let resolvedFrame: FrameStyle
    let focusX: Double
    let focusY: Double
    let captionOverlay: OverlayImage?
    let background: CIImage?
    let cardOuterSize: CGSize?
    let cardInnerSize: CGSize?
    let cardDecoration: CIImage?
    let cardMask: CGImage?
    /// Small exposure and white balance correction so neighbours do not flicker (v1.4.0).
    let colour: ColourAdjustment
}

/// Composes one 1080x1920 frame: framing, motion on focus, cards, grade and lower caption.
enum ShotComposer {
    static let canvasWidth = CGFloat(ReelTemplate.outputWidth)
    static let canvasHeight = CGFloat(ReelTemplate.outputHeight)
    static let canvas = CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight)
    private static let clearImage = CIImage(color: CIColor.clear).cropped(to: canvas)

    private struct MotionValues {
        let scaleBoost: CGFloat
        let offsetX: CGFloat
        let offsetY: CGFloat
    }

    private static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        min(high, max(low, value))
    }

    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }

    private static func motion(for kind: MotionKind, at u: Double) -> MotionValues {
        // Eased at both ends: slow start, gentle middle, slow finish.
        let t = CGFloat(MotionPlanner.ease(u))
        switch kind {
        case .zoomIn: return MotionValues(scaleBoost: 1.0 + 0.085 * t, offsetX: 0, offsetY: 0)
        case .zoomOut: return MotionValues(scaleBoost: 1.085 - 0.085 * t, offsetX: 0, offsetY: 0)
        case .panLeft: return MotionValues(scaleBoost: 1.11, offsetX: CGFloat(lerp(0.038, -0.038, Double(t))) * canvasWidth, offsetY: 0)
        case .panRight: return MotionValues(scaleBoost: 1.11, offsetX: CGFloat(lerp(-0.038, 0.038, Double(t))) * canvasWidth, offsetY: 0)
        case .kenBurns: return MotionValues(scaleBoost: 1.04 + 0.12 * t, offsetX: 0, offsetY: 0)
        case .kenBurnsOut: return MotionValues(scaleBoost: 1.16 - 0.12 * t, offsetX: 0, offsetY: 0)
        case .still: return MotionValues(scaleBoost: 1.0, offsetX: 0, offsetY: 0)
        }
    }

    // MARK: - Preparation

    static func uprightImage(cgImage: CGImage, orientation: CGImagePropertyOrientation) -> CIImage {
        let oriented = CIImage(cgImage: cgImage).oriented(orientation)
        let extent = oriented.extent.integral
        return oriented.transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY)).cropped(to: CGRect(origin: .zero, size: extent.size))
    }

    static func prepare(index: Int, shot: ReelShot, template: ReelTemplate, source: CIImage?, imageAspect: Double, record: AssetRecord?, captionStyle: CaptionStyle = .bold, colour: ColourAdjustment = .neutral) -> PreparedShot {
        let resolved = ReelTemplate.resolveFrame(chosen: shot.frame, preference: shot.preferredFrame, imageAspect: imageAspect, template: template)
        let focusX = clamp(record?.focusX ?? 0.5, 0.05, 0.95)
        let focusY = clamp(record?.focusY ?? 0.5, 0.05, 0.95)
        let caption = shot.lowerCaption.flatMap { TextOverlayRenderer.captionOverlay(text: $0, style: captionStyle, look: template.look) }
        var background: CIImage? = nil
        var outerSize: CGSize? = nil
        var innerSize: CGSize? = nil
        var decoration: CIImage? = nil
        var mask: CGImage? = nil
        if let source, resolved == .fit || resolved == .landscapeCard || resolved == .portraitCard {
            background = blurredBackground(from: source)
        }
        if resolved == .landscapeCard || resolved == .portraitCard {
            let isPortrait = resolved == .portraitCard
            let aspect = isPortrait ? 0.75 : CGFloat(max(0.9, min(1.78, template.cardAspect)))
            let width: CGFloat = isPortrait ? 760 : 888
            let outer = CGSize(width: width, height: (width / aspect).rounded())
            let inner = CGSize(width: outer.width - 28, height: outer.height - 28)
            outerSize = outer
            innerSize = inner
            mask = makeRoundedMask(size: inner, radius: 34)
            decoration = makeCardDecoration(outerSize: outer, cornerRadius: 46, pad: 90)
        }
        return PreparedShot(index: index, shot: shot, template: template, source: source, imageAspect: imageAspect, resolvedFrame: resolved, focusX: focusX, focusY: focusY, captionOverlay: caption, background: background, cardOuterSize: outerSize, cardInnerSize: innerSize, cardDecoration: decoration, cardMask: mask, colour: colour)
    }

    // MARK: - One frame

    static func compose(prepared: PreparedShot, localFrame: Int, shotFrames: Int) -> CIImage {
        var u = shotFrames > 1 ? max(0, min(1, Double(localFrame) / Double(shotFrames - 1))) : 0
        // A speed ramp time-warps the motion (1x to 0.5x and back) inside the same beat-timed shot.
        if let ramp = prepared.shot.speedRamp {
            u = ramp.timeWarp(at: u)
        }
        var output: CIImage
        if let source = prepared.source {
            switch prepared.resolvedFrame {
            case .fit:
                output = fitComposition(prepared, source: source, u: u)
            case .landscapeCard, .portraitCard:
                output = cardComposition(prepared, source: source, u: u)
            default:
                output = fillComposition(prepared, source: source, u: u)
            }
        } else {
            output = placeholderBackground(prepared)
        }
        output = grade(output, with: prepared.template.grade, colour: prepared.colour).cropped(to: canvas)
        if let caption = prepared.captionOverlay {
            output = over(caption.ciImage, output).cropped(to: canvas)
        }
        return output.cropped(to: canvas)
    }

    // MARK: - Fill

    private static func fillComposition(_ prepared: PreparedShot, source: CIImage, u: Double) -> CIImage {
        let extent = source.extent
        let fillScale = max(canvasWidth / extent.width, canvasHeight / extent.height)
        let userZoom = CGFloat(clamp(prepared.shot.zoom, 1.0, 3.0))
        let movement = motion(for: prepared.shot.motion, at: u)
        let totalScale = fillScale * userZoom * movement.scaleBoost
        let scaledW = extent.width * totalScale
        let scaledH = extent.height * totalScale
        var originX = canvasWidth / 2 - CGFloat(prepared.focusX) * scaledW
        var originY = canvasHeight / 2 - CGFloat(1.0 - prepared.focusY) * scaledH
        let slackX = max(0, (scaledW - canvasWidth) / 2)
        let slackY = max(0, (scaledH - canvasHeight) / 2)
        originX += CGFloat(clamp(prepared.shot.cropX, -1, 1)) * slackX
        originY -= CGFloat(clamp(prepared.shot.cropY, -1, 1)) * slackY
        originX += movement.offsetX
        originY += movement.offsetY
        originX = min(0, max(canvasWidth - scaledW, originX))
        originY = min(0, max(canvasHeight - scaledH, originY))
        let transform = CGAffineTransform(translationX: originX, y: originY).scaledBy(x: totalScale, y: totalScale)
        return source.transformed(by: transform).cropped(to: canvas)
    }

    // MARK: - Fit

    private static func fitComposition(_ prepared: PreparedShot, source: CIImage, u: Double) -> CIImage {
        let background = prepared.background ?? blurredBackground(from: source)
        let extent = source.extent
        let fitScale = min(canvasWidth / extent.width, canvasHeight / extent.height)
        let userZoom = CGFloat(clamp(prepared.shot.zoom, 1.0, 3.0))
        let movement = motion(for: prepared.shot.motion, at: u)
        let subtle = 1 + (movement.scaleBoost - 1) * 0.45
        let totalScale = fitScale * userZoom * subtle
        let scaledW = extent.width * totalScale
        let scaledH = extent.height * totalScale
        var originX: CGFloat
        var originY: CGFloat
        if scaledW <= canvasWidth + 0.5 {
            originX = (canvasWidth - scaledW) / 2
        } else {
            originX = canvasWidth / 2 - CGFloat(prepared.focusX) * scaledW + CGFloat(clamp(prepared.shot.cropX, -1, 1)) * ((scaledW - canvasWidth) / 2) + movement.offsetX * 0.4
            originX = min(0, max(canvasWidth - scaledW, originX))
        }
        if scaledH <= canvasHeight + 0.5 {
            originY = (canvasHeight - scaledH) / 2
        } else {
            originY = canvasHeight / 2 - CGFloat(1.0 - prepared.focusY) * scaledH - CGFloat(clamp(prepared.shot.cropY, -1, 1)) * ((scaledH - canvasHeight) / 2) + movement.offsetY * 0.4
            originY = min(0, max(canvasHeight - scaledH, originY))
        }
        let placed = source.transformed(by: CGAffineTransform(translationX: originX, y: originY).scaledBy(x: totalScale, y: totalScale)).cropped(to: canvas)
        return over(placed, background).cropped(to: canvas)
    }

    // MARK: - Cards

    private static func cardComposition(_ prepared: PreparedShot, source: CIImage, u: Double) -> CIImage {
        let background = prepared.background ?? blurredBackground(from: source)
        guard let outer = prepared.cardOuterSize, let inner = prepared.cardInnerSize else {
            return fillComposition(prepared, source: source, u: u)
        }
        let extent = source.extent
        let userZoom = CGFloat(clamp(prepared.shot.zoom, 1.0, 3.0))
        let movement = motion(for: prepared.shot.motion, at: u)
        let subtle = 1 + (movement.scaleBoost - 1) * 0.6
        let baseScale = max(inner.width / extent.width, inner.height / extent.height)
        let totalScale = baseScale * userZoom * subtle
        let scaledW = extent.width * totalScale
        let scaledH = extent.height * totalScale
        var originX = inner.width / 2 - CGFloat(prepared.focusX) * scaledW
        var originY = inner.height / 2 - CGFloat(1.0 - prepared.focusY) * scaledH
        let slackX = max(0, (scaledW - inner.width) / 2)
        let slackY = max(0, (scaledH - inner.height) / 2)
        originX += CGFloat(clamp(prepared.shot.cropX, -1, 1)) * slackX + movement.offsetX * 0.5
        originY -= CGFloat(clamp(prepared.shot.cropY, -1, 1)) * slackY + movement.offsetY * 0.5
        originX = min(0, max(inner.width - scaledW, originX))
        originY = min(0, max(inner.height - scaledH, originY))
        let innerRect = CGRect(origin: .zero, size: inner)
        let placed = source.transformed(by: CGAffineTransform(translationX: originX, y: originY).scaledBy(x: totalScale, y: totalScale)).cropped(to: innerRect)
        var masked = placed
        if let mask = prepared.cardMask,
           let blended = CIFilter(name: "CIBlendWithMask", parameters: [
               kCIInputImageKey: placed,
               kCIInputBackgroundImageKey: CIImage(color: CIColor.clear).cropped(to: innerRect),
               kCIInputMaskImageKey: CIImage(cgImage: mask)
           ])?.outputImage {
            masked = blended.cropped(to: innerRect)
        }
        let inset: CGFloat = (outer.width - inner.width) / 2
        let photoInBox = masked.transformed(by: CGAffineTransform(translationX: inset, y: inset))
        var cardLocal: CIImage
        if let decoration = prepared.cardDecoration {
            cardLocal = over(photoInBox, decoration)
        } else {
            let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: 1)).cropped(to: CGRect(origin: .zero, size: outer))
            cardLocal = over(photoInBox, white)
        }
        let centerX = TextOverlayRenderer.textAreaCenterX
        let centerY = canvasHeight * 0.475
        let angle: CGFloat = prepared.index % 2 == 0 ? -0.018 : 0.018
        let transform = CGAffineTransform(translationX: centerX, y: centerY)
            .rotated(by: angle)
            .translatedBy(x: -outer.width / 2, y: -outer.height / 2)
        let placedCard = cardLocal.transformed(by: transform)
        return over(placedCard, background).cropped(to: canvas)
    }

    private static func blurredBackground(from source: CIImage) -> CIImage {
        let extent = source.extent
        let fillScale = max(canvasWidth / extent.width, canvasHeight / extent.height)
        let scaledW = extent.width * fillScale
        let scaledH = extent.height * fillScale
        let tx = (canvasWidth - scaledW) / 2
        let ty = (canvasHeight - scaledH) / 2
        let placed = source.transformed(by: CGAffineTransform(translationX: tx, y: ty).scaledBy(x: fillScale, y: fillScale)).clampedToExtent()
        let blurred = placed.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 48]).cropped(to: canvas)
        let darken = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0.36)).cropped(to: canvas)
        return over(darken, blurred).cropped(to: canvas)
    }

    private static func makeCardDecoration(outerSize: CGSize, cornerRadius: CGFloat, pad: CGFloat) -> CIImage? {
        let pixelW = Int(ceil(outerSize.width + pad * 2))
        let pixelH = Int(ceil(outerSize.height + pad * 2))
        guard let context = CGContext(data: nil, width: pixelW, height: pixelH, bitsPerComponent: 8, bytesPerRow: pixelW * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: pixelW, height: pixelH))
        let rect = CGRect(x: pad, y: pad, width: outerSize.width, height: outerSize.height)
        let path = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -22), blur: 40, color: UIColor.black.withAlphaComponent(0.52).cgColor)
        context.addPath(path)
        context.setFillColor(UIColor.white.cgColor)
        context.fillPath()
        context.restoreGState()
        guard let image = context.makeImage() else { return nil }
        return CIImage(cgImage: image).transformed(by: CGAffineTransform(translationX: -pad, y: -pad))
    }

    private static func makeRoundedMask(size: CGSize, radius: CGFloat) -> CGImage? {
        let width = Int(size.width.rounded())
        let height = Int(size.height.rounded())
        guard width > 0, height > 0, let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: width, height: height), cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.setFillColor(gray: 1, alpha: 1)
        context.fillPath()
        return context.makeImage()
    }

    // MARK: - Grade and helpers

    /// Applies the small exposure and white balance match first, then the template grade.
    static func grade(_ image: CIImage, with colorGrade: ColorGrade, colour: ColourAdjustment) -> CIImage {
        guard !colour.isNeutral else { return grade(image, with: colorGrade) }
        let matched = image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: colour.rGain, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: colour.gGain, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: colour.bGain, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: colour.brightness, y: colour.brightness, z: colour.brightness, w: 0)
        ])
        return grade(matched, with: colorGrade)
    }

    static func grade(_ image: CIImage, with grade: ColorGrade) -> CIImage {
        var output = image
        output = output.applyingFilter("CIColorControls", parameters: [
            kCIInputSaturationKey: grade.saturation,
            kCIInputContrastKey: grade.contrast,
            kCIInputBrightnessKey: grade.brightness
        ])
        output = output.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: grade.rGain, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: grade.gGain, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: grade.bGain, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: grade.rBias, y: grade.gBias, z: grade.bBias, w: 0)
        ])
        if grade.vignette > 0 {
            output = output.applyingFilter("CIVignette", parameters: [
                kCIInputIntensityKey: grade.vignette,
                kCIInputRadiusKey: 1.7
            ])
        }
        return output
    }

    private static func ciColor(hex: UInt32) -> CIColor {
        CIColor(red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: 1)
    }

    private static func placeholderBackground(_ prepared: PreparedShot) -> CIImage {
        let top = ciColor(hex: prepared.template.preview.topHex)
        let bottom = ciColor(hex: prepared.template.preview.bottomHex)
        let params: [String: Any] = [
            "inputPoint0": CIVector(x: 0, y: 0),
            "inputPoint1": CIVector(x: 0, y: canvasHeight),
            "inputColor0": bottom,
            "inputColor1": top
        ]
        if let gradient = CIFilter(name: "CILinearGradient", parameters: params)?.outputImage {
            return gradient.cropped(to: canvas)
        }
        return CIImage(color: top).cropped(to: canvas)
    }

    static func over(_ top: CIImage, _ bottom: CIImage) -> CIImage {
        top.applyingFilter("CISourceOverCompositing", parameters: [kCIInputBackgroundImageKey: bottom])
    }
}
