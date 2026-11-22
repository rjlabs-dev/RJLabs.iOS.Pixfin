#if os(iOS)
import CoreGraphics
import Testing
import UIKit

@testable import Diver

/// Holds the diver's two sprites to what the app assumes about them: that they
/// ship in the `Diver` bundle under the names `DiverArt` gives, that they are
/// cut out, that the shell and the gunmetal never share a brightness, and that
/// the arm fits the body's sockets.
struct DiverArtTests {

    @Test("every sprite resolves from the Diver bundle", arguments: [
        DiverArt.bodyAssetName,
        DiverArt.armAssetName,
        DiverArt.upperArmAssetName,
    ])
    func resolves(assetName: String) {
        #expect(UIImage(named: assetName, in: DiverArt.bundle, with: nil) != nil)
    }

    @Test("every sprite is cut out, with fully transparent corners", arguments: [
        DiverArt.bodyAssetName,
        DiverArt.armAssetName,
        DiverArt.upperArmAssetName,
    ])
    func transparentCorners(assetName: String) throws {
        let pixels = try #require(Pixels(assetName: assetName))
        #expect(pixels.hasAlphaChannel)
        let last = (x: pixels.width - 1, y: pixels.height - 1)
        for (x, y) in [(0, 0), (last.x, 0), (0, last.y), (last.x, last.y)] {
            #expect(pixels.alpha(x: x, y: y) == 0, "corner (\(x), \(y))")
        }
    }

    // The app tells the recolourable shell from the gunmetal parts by brightness
    // alone: everything brighter than the gap is shell, everything darker is
    // metal. An opaque pixel inside the gap would be recoloured as one or the
    // other at random, so a redraw that puts any there must fail here rather
    // than show up as a smudge on screen.
    @Test("no opaque pixel falls in the brightness gap between gunmetal and shell", arguments: [
        DiverArt.bodyAssetName,
        DiverArt.armAssetName,
        DiverArt.upperArmAssetName,
    ])
    func brightnessGap(assetName: String) throws {
        let pixels = try #require(Pixels(assetName: assetName))
        var offenders = 0
        for y in 0..<pixels.height {
            for x in 0..<pixels.width where pixels.isOpaque(x: x, y: y) {
                let luminance = pixels.luminance(x: x, y: y)
                if luminance > Luminance.gunmetalCeiling, luminance < Luminance.shellFloor {
                    offenders += 1
                }
            }
        }
        #expect(offenders == 0)
    }

    // The arm's plug is the widest opaque row in its bottom quarter. Each socket
    // is the widest unbroken run of dark pixels in the outer quarter of the
    // body's width on its side, between 60% and 85% of its height. The outer
    // quarter keeps the collar and the chest plate, which are dark too and cross
    // the middle, out of the measurement.
    @Test("the arm's shoulder plug matches both of the body's shoulder sockets")
    func shoulderFit() throws {
        let arm = try #require(Pixels(assetName: DiverArt.armAssetName))
        let body = try #require(Pixels(assetName: DiverArt.bodyAssetName))

        let plug = (arm.height * 3 / 4..<arm.height)
            .map { y in arm.widestRun(y: y, columns: 0..<arm.width) { arm.isOpaque(x: $0, y: $1) } }
            .max() ?? 0

        let rows = Int(Double(body.height) * 0.60)..<Int(Double(body.height) * 0.85)
        let isDark: (Int, Int) -> Bool = { x, y in
            body.isOpaque(x: x, y: y) && body.luminance(x: x, y: y) < Luminance.gunmetalCeiling
        }
        let leftSocket = rows
            .map { body.widestRun(y: $0, columns: 0..<body.width / 4, where: isDark) }
            .max() ?? 0
        let rightSocket = rows
            .map { body.widestRun(y: $0, columns: body.width * 3 / 4..<body.width, where: isDark) }
            .max() ?? 0

        try #require(plug > 0)
        for socket in [leftSocket, rightSocket] {
            let mismatch = abs(Double(socket) - Double(plug)) / Double(plug)
            #expect(mismatch <= 0.05, "plug \(plug) px, socket \(socket) px")
        }
    }
}

/// The gap the recolouring relies on, as Rec. 601 luminance on a 0-255 scale.
enum Luminance {
    /// #5F6870, the brightest the gunmetal may be.
    static let gunmetalCeiling = of(red: 0x5F, green: 0x68, blue: 0x70)
    /// #9AA3AA, the darkest the shell may be.
    static let shellFloor = of(red: 0x9A, green: 0xA3, blue: 0xAA)

    static func of(red: Double, green: Double, blue: Double) -> Double {
        0.299 * red + 0.587 * green + 0.114 * blue
    }
}

/// A sprite decoded to straight (not premultiplied) 8-bit RGBA. Shared by the suites that read
/// the sprites' pixels.
struct Pixels {
    let width: Int
    let height: Int
    let hasAlphaChannel: Bool
    private let bytes: [UInt8]

    init?(assetName: String) {
        guard
            let image = UIImage(named: assetName, in: DiverArt.bundle, with: nil)?.cgImage,
            let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)
        else { return nil }
        let width = image.width
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        // Core Graphics only draws into premultiplied RGBA; undone below.
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        for index in stride(from: 0, to: bytes.count, by: 4) {
            let alpha = Int(bytes[index + 3])
            guard alpha > 0, alpha < 255 else { continue }
            for channel in 0..<3 {
                bytes[index + channel] = UInt8(min(255, (Int(bytes[index + channel]) * 255 + alpha / 2) / alpha))
            }
        }
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: hasAlphaChannel = false
        default: hasAlphaChannel = true
        }
        self.width = width
        self.height = height
        self.bytes = bytes
    }

    func alpha(x: Int, y: Int) -> UInt8 {
        bytes[(y * width + x) * 4 + 3]
    }

    func isOpaque(x: Int, y: Int) -> Bool {
        alpha(x: x, y: y) >= 250
    }

    /// The pixel's straight colour, 0-255 a channel.
    func rgb(x: Int, y: Int) -> (red: Int, green: Int, blue: Int) {
        let index = (y * width + x) * 4
        return (Int(bytes[index]), Int(bytes[index + 1]), Int(bytes[index + 2]))
    }

    func luminance(x: Int, y: Int) -> Double {
        let index = (y * width + x) * 4
        return Luminance.of(
            red: Double(bytes[index]),
            green: Double(bytes[index + 1]),
            blue: Double(bytes[index + 2])
        )
    }

    /// The longest unbroken run of pixels in row `y`, within `columns`, that
    /// satisfy `matches`.
    func widestRun(y: Int, columns: Range<Int>, where matches: (Int, Int) -> Bool) -> Int {
        var widest = 0
        var current = 0
        for x in columns {
            current = matches(x, y) ? current + 1 : 0
            widest = max(widest, current)
        }
        return widest
    }
}
#endif
