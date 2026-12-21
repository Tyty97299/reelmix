import Foundation
import CoreImage

/// Blends outgoing and incoming frames for every shot handover. All work stays at 1080x1920.
enum Transitions {
    static let canvas = CGRect(x: 0, y: 0, width: CGFloat(ReelTemplate.outputWidth), height: CGFloat(ReelTemplate.outputHeight))
    static let black = CIImage(color: CIColor(red: 0, green: 0, blue: 0)).cropped(to: canvas)
    static let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: canvas)
    static let clear = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: canvas)

    static func frameCount(for kind: TransitionKind) -> Int {
        switch kind {
        case .cut: return 0
        case .flash: return 6
        case .slide: return 8
        case .whipPan: return 7
        case .zoomPunch: return 6
        case .matchCut: return 6
        case .lightLeak: return 8
        case .zoomBlur: return 7
        }
    }

    static func blend(outgoing: CIImage, incoming: CIImage, kind: TransitionKind, progress: Double) -> CIImage {
        let p = max(0, min(1, progress))
        let a = outgoing.cropped(to: canvas)
        let b = incoming.cropped(to: canvas)
        let width = canvas.width
        switch kind {
        case .cut:
            return p < 0.5 ? a : b
        case .flash:
            let eased = p < 0.5 ? (p * 2) * (p * 2) : (1 - p) * 2 * ((1 - p) * 2)
            if p < 0.5 {
                return dissolve(a, white, t: eased)
            }
            return dissolve(white, b, t: 1 - eased)
        case .slide:
            let ease = p * p * (3 - 2 * p)
            let outX = -width * CGFloat(ease)
            let inX = width * CGFloat(1 - ease)
            let outImage = a.transformed(by: CGAffineTransform(translationX: outX, y: 0)).cropped(to: canvas)
            let inImage = b.transformed(by: CGAffineTransform(translationX: inX, y: 0)).cropped(to: canvas)
            return over(inImage, over(outImage, black)).cropped(to: canvas)
        case .whipPan:
            let ease = p * p * (3 - 2 * p)
            let blurRadius = max(0.01, 30 * sin(Double.pi * p))
            let blurredOut = a.applyingFilter("CIMotionBlur", parameters: [kCIInputRadiusKey: blurRadius, kCIInputAngleKey: 0])
            let blurredIn = b.applyingFilter("CIMotionBlur", parameters: [kCIInputRadiusKey: blurRadius, kCIInputAngleKey: 0])
            let outImage = blurredOut.transformed(by: CGAffineTransform(translationX: -width * CGFloat(ease), y: 0)).cropped(to: canvas)
            let inImage = blurredIn.transformed(by: CGAffineTransform(translationX: width * CGFloat(1 - ease), y: 0)).cropped(to: canvas)
            return over(inImage, over(outImage, black)).cropped(to: canvas)
        case .zoomPunch:
            let outScale: CGFloat = 1 + 0.24 * CGFloat(p)
            let inScale: CGFloat = 1.16 - 0.16 * CGFloat(p)
            let outImage = scaleAboutCenter(a, outScale)
            let inImage = scaleAboutCenter(b, inScale)
            return dissolve(outImage, inImage, t: p)
        case .matchCut:
            // Matched framing: the outgoing frame pushes in while the incoming frame settles from the same push.
            let outScale: CGFloat = 1 + 0.06 * CGFloat(p)
            let inScale: CGFloat = 1.06 - 0.06 * CGFloat(p)
            let outImage = scaleAboutCenter(a, outScale)
            let inImage = scaleAboutCenter(b, inScale)
            return dissolve(outImage, inImage, t: p)
        case .zoomBlur:
            // Fast push into the next shot: both frames zoom and blur, strongest in the middle.
            let outScale: CGFloat = 1 + 0.34 * CGFloat(p)
            let inScale: CGFloat = 0.84 + 0.16 * CGFloat(p)
            let blur = max(0.1, 46 * sin(Double.pi * p))
            let center = CIVector(x: canvas.midX, y: canvas.midY)
            let outImage = zoomBlurred(fullCanvas(a, scale: outScale), blur: blur, center: center)
            let inImage = zoomBlurred(fullCanvas(b, scale: inScale), blur: blur, center: center)
            let eased = p * p * (3 - 2 * p)
            return dissolve(outImage, inImage, t: eased).cropped(to: canvas)
        case .lightLeak:
            // A warm sweep of light crosses the frame while one shot dissolves into the next.
            let eased = p * p * (3 - 2 * p)
            let base = dissolve(a, b, t: eased)
            return over(lightLeakLayer(progress: p), base).cropped(to: canvas)
        }
    }

    /// Warm orange light sweep used by the light leak transition, strongest in the middle.
    static func lightLeakLayer(progress: Double) -> CIImage {
        let p = max(0, min(1, progress))
        let strength = sin(Double.pi * p)
        let centerX = canvas.width * CGFloat(0.06 + 0.88 * p)
        let parameters: [String: Any] = [
            "inputCenter": CIVector(x: centerX, y: canvas.midY),
            "inputRadius0": 30,
            "inputRadius1": 780,
            "inputColor0": CIColor(red: 1.0, green: 0.80, blue: 0.44, alpha: CGFloat(0.72 * strength)),
            "inputColor1": CIColor(red: 1.0, green: 0.46, blue: 0.28, alpha: 0)
        ]
        if let leak = CIFilter(name: "CIRadialGradient", parameters: parameters)?.outputImage {
            // A radial gradient has a finite extent bounded by its outer radius, so it is
            // composited over a transparent full-canvas layer to always cover 1080x1920.
            return over(leak.cropped(to: canvas), clear).cropped(to: canvas)
        }
        return CIImage(color: CIColor(red: 1.0, green: 0.80, blue: 0.44, alpha: CGFloat(0.32 * strength))).cropped(to: canvas)
    }

    static func scaleAboutCenter(_ image: CIImage, _ scale: CGFloat) -> CIImage {
        image.transformed(by: centerTransform(scale)).cropped(to: canvas)
    }

    private static func centerTransform(_ scale: CGFloat) -> CGAffineTransform {
        let cx = canvas.midX
        let cy = canvas.midY
        return CGAffineTransform(translationX: cx, y: cy)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -cx, y: -cy)
    }

    /// Blurs and zooms the image around the centre and always returns a full 1080x1920 frame.
    /// When a zoom below 1 would leave the frame short at the edges, the missing area is black.
    static func zoomBlurred(_ image: CIImage, blur: Double, center: CIVector) -> CIImage {
        let blurred = image.clampedToExtent()
            .applyingFilter("CIZoomBlur", parameters: [kCIInputCenterKey: center, kCIInputAmountKey: blur])
        return fillCanvas(blurred)
    }

    /// Scales around the centre and fills any uncovered edge so the frame stays 1080x1920.
    static func fullCanvas(_ image: CIImage, scale: CGFloat) -> CIImage {
        fillCanvas(image.transformed(by: centerTransform(scale)))
    }

    /// Crops to the canvas. If the image does not cover the whole canvas, the rest is filled black.
    static func fillCanvas(_ image: CIImage) -> CIImage {
        let cropped = image.cropped(to: canvas)
        let extent = cropped.extent
        let covers = extent.width >= canvas.width - 0.5 && extent.height >= canvas.height - 0.5
        if covers { return cropped }
        return over(cropped, black).cropped(to: canvas)
    }

    static func dissolve(_ from: CIImage, _ to: CIImage, t: Double) -> CIImage {
        let clamped = max(0, min(1, t))
        if clamped <= 0.001 { return from.cropped(to: canvas) }
        if clamped >= 0.999 { return to.cropped(to: canvas) }
        let parameters: [String: Any] = [
            kCIInputImageKey: from.cropped(to: canvas),
            kCIInputTargetImageKey: to.cropped(to: canvas),
            kCIInputTimeKey: clamped
        ]
        if let output = CIFilter(name: "CIDissolveTransition", parameters: parameters)?.outputImage {
            return output.cropped(to: canvas)
        }
        return to.cropped(to: canvas)
    }

    /// Proper premultiplied fade for overlays and accents.
    static func fade(_ image: CIImage, _ alpha: Double) -> CIImage {
        let a = CGFloat(max(0, min(1, alpha)))
        guard a < 0.999 else { return image }
        return image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: a, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: a, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: a, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: a),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
        ])
    }

    static func over(_ top: CIImage, _ bottom: CIImage) -> CIImage {
        top.applyingFilter("CISourceOverCompositing", parameters: [kCIInputBackgroundImageKey: bottom])
    }

    /// Applies the first-2-seconds hook text with a quick fade in and out.
    static func hook(_ overlay: OverlayImage, on image: CIImage, frame: Int) -> CIImage {
        guard frame >= 0, frame < TextOverlayRenderer.hookFrames else { return image }
        let fadeIn = min(1, Double(frame + 1) / 5.0)
        let fadeOutStart = TextOverlayRenderer.hookFrames - 6
        let fadeOut = frame >= fadeOutStart ? max(0, Double(TextOverlayRenderer.hookFrames - frame) / 6.0) : 1.0
        let alpha = min(fadeIn, fadeOut)
        return over(fade(overlay.ciImage, alpha), image).cropped(to: canvas)
    }
}
