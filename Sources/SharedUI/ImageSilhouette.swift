#if os(iOS) || os(watchOS)
import CoreGraphics

/// Compact, normalized rectangles covering an image's visible pixels. These
/// describe occupancy without retaining or modifying the source artwork.
public enum ImageSilhouette {
    public static func unitRects(in image: CGImage) -> [CGRect] {
        let resolution = 64
        var pixels = [UInt8](repeating: 0, count: resolution * resolution * 4)
        let didDraw = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: resolution, height: resolution,
                bitsPerComponent: 8, bytesPerRow: resolution * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: resolution, height: resolution))
            return true
        }
        let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
        guard didDraw else { return [whole] }

        // Join equal runs on adjacent rows, keeping the exclusion list short
        // while preserving the water around fins, tails and transparent edges.
        var rectangles: [CGRect] = []
        var previousRuns: [Range<Int>: Int] = [:]
        let step = 1 / CGFloat(resolution)
        for y in 0..<resolution {
            var currentRuns: [Range<Int>: Int] = [:]
            var x = 0
            while x < resolution {
                guard pixels[(y * resolution + x) * 4 + 3] > 0 else {
                    x += 1
                    continue
                }
                let start = x
                while x < resolution, pixels[(y * resolution + x) * 4 + 3] > 0 { x += 1 }
                let run = start..<x
                if let index = previousRuns[run] {
                    rectangles[index].size.height += step
                    currentRuns[run] = index
                } else {
                    currentRuns[run] = rectangles.count
                    rectangles.append(CGRect(
                        x: CGFloat(start) * step, y: CGFloat(y) * step,
                        width: CGFloat(run.count) * step, height: step
                    ))
                }
            }
            previousRuns = currentRuns
        }
        return rectangles
    }
}
#endif
