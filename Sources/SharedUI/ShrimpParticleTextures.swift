#if os(iOS) || os(watchOS)
import Foundation
import SpriteKit
import UIKit

/// The live field animates these frames; cards, widgets and the watch use the
/// same first frame through ParticleEmitterFactory. Every frame faces right.
@MainActor
enum ShrimpParticleTextures {
    static let frames: [SKTexture] = (0..<8).map { frame in
        let phase = CGFloat(frame) / 8 * .pi * 2
        let size = CGSize(width: 56, height: 34)
        let image = ProceduralImage.draw(size: size) { context in
            // Two passes over the same lines: a dark halo, then the pale shell
            // on top. Golden Shallows' water is pale straw in Light mode and
            // deep amber in Dark mode, so no single shell colour reads on both;
            // a light line on a dark one reads on either, the way a caption
            // with a shadow does. The halo pass strokes only, so the body's
            // tint is never darkened.
            ShrimpParticleTextures.draw(in: context, phase: phase, halo: true)
            ShrimpParticleTextures.draw(in: context, phase: phase, halo: false)
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }

    /// Stroke widths grow by this much on the halo pass.
    static let haloWidening: CGFloat = 1.6

    private static func draw(in context: CGContext, phase: CGFloat, halo: Bool) {
        context.setLineCap(.round)
        context.setLineJoin(.round)

        let haloColor = UIColor(red: 0.27, green: 0.17, blue: 0.08, alpha: 0.78)
        let widen: CGFloat = halo ? haloWidening : 0
        let shell = halo ? haloColor : UIColor(red: 1.0, green: 0.98, blue: 0.90, alpha: 0.95)
        let detail = UIColor(red: 0.42, green: 0.20, blue: 0.10, alpha: 0.7)

        // Five swimmerets paddle beneath the abdomen, with a small phase
        // offset along the body rather than all beating together.
        shell.setStroke()
        context.setLineWidth(1.05 + widen)
        for leg in 0..<5 {
            let offset = CGFloat(leg)
            let paddle = sin(phase - offset * 0.9) * 2.2
            let root = CGPoint(x: 16 + offset * 3.5, y: 20 - offset * 0.35)
            let joint = CGPoint(x: root.x - 1.5 + paddle, y: root.y + 3.7)
            let tip = CGPoint(x: root.x + 1.2 + paddle, y: root.y + 7.5)
            context.move(to: root)
            context.addQuadCurve(to: joint, control: CGPoint(x: root.x - 2, y: root.y + 2))
            context.addLine(to: tip)
            context.move(to: joint)
            context.addLine(to: CGPoint(x: tip.x - 2.8, y: tip.y - 0.6))
            context.strokePath()
        }

        // A folded tail fan leads into a curved, segmented abdomen.
        let fan = UIBezierPath()
        fan.move(to: CGPoint(x: 11, y: 21))
        fan.addLine(to: CGPoint(x: 5, y: 19))
        fan.addLine(to: CGPoint(x: 2.5, y: 21))
        fan.addLine(to: CGPoint(x: 6, y: 24))
        fan.addLine(to: CGPoint(x: 3.5, y: 27))
        fan.addLine(to: CGPoint(x: 6, y: 29))
        fan.addLine(to: CGPoint(x: 12, y: 24))
        fan.close()
        if !halo {
            shell.withAlphaComponent(0.35).setFill()
            fan.fill()
        }
        shell.setStroke()
        fan.lineWidth = 1.1 + widen
        fan.stroke()

        let body = UIBezierPath()
        body.move(to: CGPoint(x: 37, y: 11))
        body.addCurve(to: CGPoint(x: 27, y: 9),
                      controlPoint1: CGPoint(x: 34, y: 7), controlPoint2: CGPoint(x: 30, y: 7.5))
        body.addCurve(to: CGPoint(x: 18, y: 13),
                      controlPoint1: CGPoint(x: 23, y: 8.5), controlPoint2: CGPoint(x: 20, y: 10))
        body.addCurve(to: CGPoint(x: 11, y: 20),
                      controlPoint1: CGPoint(x: 15, y: 15), controlPoint2: CGPoint(x: 13, y: 18))
        body.addCurve(to: CGPoint(x: 8, y: 23),
                      controlPoint1: CGPoint(x: 10, y: 22), controlPoint2: CGPoint(x: 9, y: 22))
        body.addCurve(to: CGPoint(x: 12, y: 24),
                      controlPoint1: CGPoint(x: 9, y: 25), controlPoint2: CGPoint(x: 11, y: 25))
        body.addCurve(to: CGPoint(x: 22, y: 19),
                      controlPoint1: CGPoint(x: 15, y: 23), controlPoint2: CGPoint(x: 18, y: 20))
        body.addCurve(to: CGPoint(x: 31, y: 19),
                      controlPoint1: CGPoint(x: 25, y: 19), controlPoint2: CGPoint(x: 29, y: 20))
        body.addCurve(to: CGPoint(x: 38, y: 16),
                      controlPoint1: CGPoint(x: 36, y: 19), controlPoint2: CGPoint(x: 39, y: 17))
        body.addCurve(to: CGPoint(x: 37, y: 11),
                      controlPoint1: CGPoint(x: 39, y: 14), controlPoint2: CGPoint(x: 38, y: 12))
        body.close()
        // A cherry-shrimp coral, a hue the sand and its amber depths don't
        // carry, so the body reads as an animal rather than a ripple.
        if !halo {
            UIColor(red: 0.96, green: 0.52, blue: 0.40, alpha: 0.6).setFill()
            body.fill()
        }
        shell.setStroke()
        body.lineWidth = 1.25 + widen
        body.stroke()

        // Dark internal marks hold the body together over the bright upper
        // water. The pale outer shell carries it over the darker depths.
        // The halo pass skips them, since they sit inside the body.
        if !halo {
            context.saveGState()
            body.addClip()
            detail.setStroke()
            context.setLineWidth(0.9)
            for segment in 0..<5 {
                let x = 14 + CGFloat(segment) * 3.6
                context.move(to: CGPoint(x: x, y: 9))
                context.addQuadCurve(to: CGPoint(x: x + 3.5, y: 25),
                                     control: CGPoint(x: x - 2, y: 18))
                context.strokePath()
            }
            context.move(to: CGPoint(x: 11, y: 23))
            context.addCurve(to: CGPoint(x: 36, y: 17.5),
                             control1: CGPoint(x: 21, y: 16), control2: CGPoint(x: 27, y: 20))
            context.strokePath()
            context.restoreGState()
        }

        // Long antennae and the pointed rostrum make the heading legible.
        shell.setStroke()
        context.setLineWidth(1 + widen)
        context.move(to: CGPoint(x: 37, y: 12))
        context.addCurve(to: CGPoint(x: 53, y: 3.5 + sin(phase) * 0.7),
                         control1: CGPoint(x: 41, y: 5), control2: CGPoint(x: 48, y: 2))
        context.move(to: CGPoint(x: 38, y: 13.5))
        context.addCurve(to: CGPoint(x: 54, y: 10 + cos(phase) * 0.7),
                         control1: CGPoint(x: 44, y: 10), control2: CGPoint(x: 49, y: 8))
        context.move(to: CGPoint(x: 36, y: 11))
        context.addLine(to: CGPoint(x: 44, y: 10))
        context.addLine(to: CGPoint(x: 38, y: 14))
        context.strokePath()

        let reach = sin(phase + 0.7)
        context.move(to: CGPoint(x: 35, y: 17))
        context.addLine(to: CGPoint(x: 38 + reach, y: 21))
        context.addLine(to: CGPoint(x: 43 + reach, y: 22))
        context.strokePath()

        if halo { return }
        shell.setFill()
        context.fillEllipse(in: CGRect(x: 35.9, y: 10.9, width: 3.3, height: 3.3))
        UIColor(red: 0.12, green: 0.08, blue: 0.05, alpha: 0.95).setFill()
        context.fillEllipse(in: CGRect(x: 36.6, y: 11.5, width: 2, height: 2))
    }
}
#endif
