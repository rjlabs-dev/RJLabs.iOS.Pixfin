#if DEBUG && os(iOS)
import UIKit

/// Dev only: a stand-in "photo" for a memory where there is no real one (the memories a DEBUG
/// launch seeds, and the stand-in camera of a DEBUG build in the simulator, which has none): a
/// landscape at some hour of the day (a sky gradient, a sun or moon, two rolling hills and a
/// path), 1600 x 1200 like a phone camera's 4:3, different for each `variant` so a row of cards
/// reads as different pictures.
public enum MemoryStandInPicture {

    public static func draw(variant: Int) -> UIImage {
        let size = CGSize(width: 1_600, height: 1_200)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        // Dawn, noon, dusk, night, overcast, golden hour: sky top, sky bottom, near hill.
        let palettes: [(UIColor, UIColor, UIColor)] = [
            (UIColor(red: 0.98, green: 0.72, blue: 0.62, alpha: 1), UIColor(red: 1.00, green: 0.90, blue: 0.75, alpha: 1), UIColor(red: 0.36, green: 0.55, blue: 0.36, alpha: 1)),
            (UIColor(red: 0.30, green: 0.60, blue: 0.95, alpha: 1), UIColor(red: 0.75, green: 0.88, blue: 1.00, alpha: 1), UIColor(red: 0.30, green: 0.62, blue: 0.30, alpha: 1)),
            (UIColor(red: 0.42, green: 0.27, blue: 0.55, alpha: 1), UIColor(red: 0.98, green: 0.55, blue: 0.40, alpha: 1), UIColor(red: 0.20, green: 0.30, blue: 0.28, alpha: 1)),
            (UIColor(red: 0.05, green: 0.08, blue: 0.22, alpha: 1), UIColor(red: 0.18, green: 0.25, blue: 0.45, alpha: 1), UIColor(red: 0.08, green: 0.14, blue: 0.16, alpha: 1)),
            (UIColor(red: 0.62, green: 0.66, blue: 0.70, alpha: 1), UIColor(red: 0.85, green: 0.87, blue: 0.88, alpha: 1), UIColor(red: 0.40, green: 0.48, blue: 0.40, alpha: 1)),
            (UIColor(red: 0.95, green: 0.62, blue: 0.25, alpha: 1), UIColor(red: 1.00, green: 0.85, blue: 0.50, alpha: 1), UIColor(red: 0.45, green: 0.50, blue: 0.22, alpha: 1)),
        ]
        let (top, bottom, hill) = palettes[variant % palettes.count]
        let isNight = variant % palettes.count == 3
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let sky = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [top.cgColor, bottom.cgColor] as CFArray,
                locations: [0, 1]
            )!
            cg.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: size.height * 0.7), options: [.drawsAfterEndLocation])

            // The sun or the moon, somewhere along the top third.
            let x = size.width * (0.2 + 0.6 * Double((variant * 37) % 100) / 100)
            let body = isNight ? UIColor(white: 0.95, alpha: 1) : UIColor(red: 1, green: 0.95, blue: 0.70, alpha: 0.95)
            body.setFill()
            cg.fillEllipse(in: CGRect(x: x - 90, y: size.height * 0.18, width: 180, height: 180))

            // A far hill, lighter, then a near one.
            func hillPath(baseline: CGFloat, amplitude: CGFloat, phase: CGFloat) -> UIBezierPath {
                let path = UIBezierPath()
                path.move(to: CGPoint(x: 0, y: size.height))
                for step in stride(from: 0, through: size.width, by: 20) {
                    let y = baseline + amplitude * sin(step / size.width * .pi * 2 + phase)
                    path.addLine(to: CGPoint(x: step, y: y))
                }
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.close()
                return path
            }
            hill.withAlphaComponent(0.55).setFill()
            hillPath(baseline: size.height * 0.62, amplitude: 50, phase: CGFloat(variant)).fill()
            hill.setFill()
            hillPath(baseline: size.height * 0.75, amplitude: 40, phase: CGFloat(variant) + 2).fill()

            // A path winding off into the hills.
            let path = UIBezierPath()
            path.move(to: CGPoint(x: size.width * 0.42, y: size.height))
            path.addQuadCurve(to: CGPoint(x: size.width * 0.55, y: size.height * 0.74),
                              controlPoint: CGPoint(x: size.width * 0.70, y: size.height * 0.88))
            path.addLine(to: CGPoint(x: size.width * 0.57, y: size.height * 0.74))
            path.addQuadCurve(to: CGPoint(x: size.width * 0.62, y: size.height),
                              controlPoint: CGPoint(x: size.width * 0.80, y: size.height * 0.88))
            path.close()
            UIColor(red: 0.85, green: 0.78, blue: 0.62, alpha: isNight ? 0.35 : 0.9).setFill()
            path.fill()
        }
    }
}
#endif
