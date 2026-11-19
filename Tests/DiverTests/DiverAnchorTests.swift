#if os(iOS)
import CoreGraphics
import Testing
import UIKit

@testable import Diver

/// Measures every anchor `DiverGeometry` stores from the shipped sprites' pixels again, and fails
/// if a redrawn sprite has moved one: the arms would no longer sit in their sockets, or the eyes
/// and the lamps' light would no longer land on the viewport and the lenses.
///
/// Each part is measured as the one connected region of matching pixels around its stored centre:
/// its centre is the middle of the region's bounds, its radius half the bounds' width. A part
/// that has moved off its stored centre altogether fails to be found at all.
struct DiverAnchorTests {

    /// How far a measured value may sit from the stored one, as a share of the image: about five
    /// pixels across the body, one across the arm.
    private static let tolerance = 0.005

    private static func isDark(_ pixels: Pixels) -> (Int, Int) -> Bool {
        { x, y in pixels.isOpaque(x: x, y: y) && pixels.luminance(x: x, y: y) < Luminance.gunmetalCeiling }
    }

    @Test("each shoulder socket is where the arms are plugged in", arguments: [
        ("left", DiverGeometry.leftSocket),
        ("right", DiverGeometry.rightSocket),
    ])
    func sockets(side: String, socket: DiverGeometry.Disc) throws {
        let body = try #require(Pixels(assetName: DiverArt.bodyAssetName))
        let measured = try #require(body.disc(around: socket, where: Self.isDark(body)), "no socket at its centre")
        Self.expect(measured, matches: socket, side)
    }

    @Test("the arm's plug, its pivot, is where the arm is turned about")
    func plug() throws {
        let arm = try #require(Pixels(assetName: DiverArt.armAssetName))
        let stored = DiverGeometry.armPlug
        let measured = try #require(arm.disc(around: stored, where: Self.isDark(arm)), "no plug at its centre")
        Self.expect(measured, matches: stored, "plug")
    }

    /// The viewport is one flat dark navy; its inner edge is where that colour stops.
    @Test("the viewport the eyes are drawn in is where they are drawn")
    func viewport() throws {
        let body = try #require(Pixels(assetName: DiverArt.bodyAssetName))
        let navy = (red: 0x0F, green: 0x24, blue: 0x33)
        let isNavy: (Int, Int) -> Bool = { x, y in
            guard body.isOpaque(x: x, y: y) else { return false }
            let pixel = body.rgb(x: x, y: y)
            return abs(pixel.red - navy.red) <= 24
                && abs(pixel.green - navy.green) <= 24
                && abs(pixel.blue - navy.blue) <= 24
        }
        let stored = DiverGeometry.viewport
        let measured = try #require(body.disc(around: stored, where: isNavy), "no viewport at its centre")
        Self.expect(measured, matches: stored, "viewport")
    }

    /// Each lens is the pure white disc inside its lamp's ring; the ring is shaded grey.
    @Test("each lamp's lens is where its light is drawn", arguments: [
        ("left", DiverGeometry.leftLens),
        ("right", DiverGeometry.rightLens),
    ])
    func lenses(side: String, lens: DiverGeometry.Disc) throws {
        let body = try #require(Pixels(assetName: DiverArt.bodyAssetName))
        let isWhite: (Int, Int) -> Bool = { x, y in
            guard body.isOpaque(x: x, y: y) else { return false }
            let pixel = body.rgb(x: x, y: y)
            return min(pixel.red, pixel.green, pixel.blue) >= 245
        }
        let measured = try #require(body.disc(around: lens, where: isWhite), "no lens at its centre")
        Self.expect(measured, matches: lens, side)
    }

    /// The bubbles rise from the middle of the top valve's top edge.
    @Test("the top valve is where the bubbles rise from")
    func valve() throws {
        let body = try #require(Pixels(assetName: DiverArt.bodyAssetName))
        let stored = DiverGeometry.valveTop
        // Just under the stored top edge, inside the cap.
        let seed = (x: Int(stored.x * Double(body.width)), y: Int(stored.y * Double(body.height)) + 10)
        let bounds = try #require(body.region(from: seed, where: Self.isDark(body)), "no valve under its top")
        let centre = Double(bounds.minX + bounds.maxX + 1) / 2 / Double(body.width)
        let top = Double(bounds.minY) / Double(body.height)
        #expect(abs(centre - stored.x) <= Self.tolerance, "valve centre \(centre)")
        #expect(abs(top - stored.y) <= Self.tolerance, "valve top \(top)")
    }

    private static func expect(_ measured: DiverGeometry.Disc, matches stored: DiverGeometry.Disc, _ name: String) {
        #expect(abs(measured.x - stored.x) <= tolerance, "\(name) x: measured \(measured.x), stored \(stored.x)")
        #expect(abs(measured.y - stored.y) <= tolerance, "\(name) y: measured \(measured.y), stored \(stored.y)")
        #expect(
            abs(measured.radius - stored.radius) <= tolerance,
            "\(name) radius: measured \(measured.radius), stored \(stored.radius)"
        )
    }
}

extension Pixels {

    /// The bounds, in pixels, of the 4-connected region of pixels matching `matches` that holds
    /// `seed`, or `nil` where the seed itself does not match.
    func region(
        from seed: (x: Int, y: Int),
        where matches: (Int, Int) -> Bool
    ) -> (minX: Int, maxX: Int, minY: Int, maxY: Int)? {
        guard (0..<width).contains(seed.x), (0..<height).contains(seed.y), matches(seed.x, seed.y) else {
            return nil
        }
        var visited = [Bool](repeating: false, count: width * height)
        var stack = [(seed.x, seed.y)]
        visited[seed.y * width + seed.x] = true
        var bounds = (minX: seed.x, maxX: seed.x, minY: seed.y, maxY: seed.y)
        while let point = stack.popLast() {
            let (x, y) = point
            bounds.minX = min(bounds.minX, x)
            bounds.maxX = max(bounds.maxX, x)
            bounds.minY = min(bounds.minY, y)
            bounds.maxY = max(bounds.maxY, y)
            for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]
            where (0..<width).contains(nx) && (0..<height).contains(ny) && !visited[ny * width + nx] {
                visited[ny * width + nx] = true
                if matches(nx, ny) { stack.append((nx, ny)) }
            }
        }
        return bounds
    }

    /// The disc of matching pixels around `stored`'s centre, measured as `DiverGeometry` stores
    /// it: the middle of its bounds as shares of the image, and half its width as a share of the
    /// image's width.
    func disc(around stored: DiverGeometry.Disc, where matches: (Int, Int) -> Bool) -> DiverGeometry.Disc? {
        let seed = (x: Int(stored.x * Double(width)), y: Int(stored.y * Double(height)))
        guard let bounds = region(from: seed, where: matches) else { return nil }
        return DiverGeometry.Disc(
            x: Double(bounds.minX + bounds.maxX + 1) / 2 / Double(width),
            y: Double(bounds.minY + bounds.maxY + 1) / 2 / Double(height),
            radius: Double(bounds.maxX - bounds.minX + 1) / 2 / Double(width)
        )
    }
}
#endif
