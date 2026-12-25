import Foundation

/// Scores every candidate photo before the pick. The score uses real measured tags:
/// sharpness, exposure, faces with eyes open, no motion blur, no heavy text overlay,
/// resolution and Apple's aesthetics score. Higher is better.
enum PhotoScorer {
    static let heavyTextThreshold = 0.12

    static func qualityScore(_ record: AssetRecord) -> Double {
        let tags = record.tags
        let aesthetics = max(0, min(1, (Double(record.aestheticsScore) + 1.0) / 2.0))
        var score = 0.45 + (aesthetics - 0.5) * 0.30

        // Sharpness and focus.
        if let sharpness = tags?.sharpness {
            score += (sharpness - 0.5) * 0.42
        }
        if tags?.quality.contains(.blurry) == true { score -= 0.22 }
        else if tags?.quality.contains(.soft) == true { score -= 0.06 }
        if tags?.motionBlur == true { score -= 0.30 }

        // Exposure: best around mid brightness, penalise dark and blown-out shots.
        if let exposure = tags?.exposure {
            let target = 0.5
            score += (0.12 * (1.0 - min(1.0, abs(exposure - target) * 2.0))) - 0.02
            if exposure < 0.16 || exposure > 0.88 { score -= 0.10 }
        }
        if tags?.quality.contains(.dark) == true || tags?.quality.contains(.bright) == true { score -= 0.08 }
        if tags?.quality.contains(.lowResolution) == true { score -= 0.10 }

        // Faces with eyes open. Closed eyes lower the score; open eyes on real faces lift it.
        if let faces = tags?.faces, faces > 0 {
            if let closed = tags?.closedEyes {
                if closed > 0 {
                    score -= 0.28 * Double(min(closed, faces)) / Double(max(1, faces))
                } else {
                    score += 0.08
                }
            }
            if let capture = tags?.faceCaptureQuality {
                score += (capture - 0.5) * 0.16
            }
        } else if record.hasFace {
            score += 0.02
        }

        // Heavy text overlay (captions, memes, screenshots of text).
        if let share = tags?.textOverlayShare {
            if share >= heavyTextThreshold { score -= 0.30 }
            else if share >= 0.06 { score -= 0.10 }
        }

        // Heavy screen, document or flat synthetic look never outranks a real camera photo
        // of the same subject.
        if tags?.isGraphic == true { score -= 0.50 }
        if tags?.subject == .document || tags?.subject == .screenshot { score -= 0.40 }
        if record.isScreenshot || record.isDocument || record.isUtility { score -= 0.35 }
        if let flat = tags?.flatColorShare, flat >= 0.55 { score -= 0.22 }
        else if let flat = tags?.flatColorShare, flat >= 0.34 { score -= 0.10 }
        if let quality = tags?.quality {
            if quality.contains(.lowResolution) { score -= 0.08 }
        }
        return max(0, min(1.5, score))
    }

    /// True when the tag set says a face had closed eyes.
    static func hasClosedEyes(_ tags: PhotoTags?) -> Bool {
        (tags?.closedEyes ?? 0) > 0
    }

    /// True when the pixels show directional motion blur.
    static func hasMotionBlur(_ tags: PhotoTags?) -> Bool {
        tags?.motionBlur == true
    }

    /// True when text boxes cover enough of the image to call it a heavy overlay.
    static func hasHeavyTextOverlay(_ tags: PhotoTags?) -> Bool {
        (tags?.textOverlayShare ?? 0) >= heavyTextThreshold
    }

    /// True when the photo has a face and the tag set confirms the eyes are open.
    static func facesHaveOpenEyes(_ tags: PhotoTags?) -> Bool {
        guard let tags, let faces = tags.faces, faces > 0 else { return false }
        return (tags.closedEyes ?? 0) == 0
    }
}
