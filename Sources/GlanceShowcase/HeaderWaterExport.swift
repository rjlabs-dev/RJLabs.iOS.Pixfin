#if DEBUG && os(iOS)
import Models
import SharedUI
import SwiftUI
import UIKit

/// The water behind the App Store product page's header, rendered offscreen at the header's own
/// pixel size and written to a file, for the studio to draw the header over.
///
/// **Rendered, not captured.** The header is 3840 x 1646, 21:9, and no simulator screen is that
/// shape or that large: a landscape iPad cropped to 21:9 is half the width. So the water is drawn
/// by `ImageRenderer` at exactly the header's size, from the pieces a share card's water is drawn
/// with (`ShareWaterBackdrop`), which are the ones that survive an offscreen render: the keyframe's
/// gradient and hue shift, a storm's broken surface, and `StaticParticleField`, a still frame of
/// the journey's particles. The particle count follows the same coverage rule for this canvas, at
/// the density every still carries (`StaticParticleMetrics.stillFrameDensityScale`).
///
/// **No light rays**, whatever the keyframe has: the header is open water around one creature.
///
/// **At scale 3, as the share cards are**: 1280 points across, the width of a large iPad on its
/// side, so a particle is the size the app draws it on a wide screen. 1646 is not a multiple of 3,
/// so the render is drawn once more into a context of exactly 3840 x 1646 with no alpha, which is
/// what App Store Connect takes and what the studio checks.
///
/// **Dark**, as every store asset is, pinned rather than read from the screen: `ImageRenderer`
/// inherits no trait.
///
/// Marketing-only: `RootView` swaps the whole app for this when `UITestLaunchValue.headerWater`
/// names a path, and the screenshot suite reads the one element's label to know the file is there.
public struct HeaderWaterExport: View {

    /// The header's size in pixels, App Store Connect's 21:9.
    public static let pixelSize = CGSize(width: 3840, height: 1646)
    /// The scale it is rendered at.
    public static let scale: CGFloat = 3

    private let scene: JourneyScene
    private let theme: SpeciesTheme
    private let ambient: AmbientScene?
    private let path: String

    @State private var status = "rendering"

    /// `ambient`, when given, is drawn in place of the journey: its gradient, with no hue shift,
    /// and its own particles.
    public init(scene: JourneyScene, theme: SpeciesTheme, ambient: AmbientScene? = nil, path: String) {
        self.scene = scene
        self.theme = theme
        self.ambient = ambient
        self.path = path
    }

    public var body: some View {
        Color.black
            .ignoresSafeArea()
            .statusBarHidden(true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: status))
            .accessibilityIdentifier(AccessibilityID.HeaderWater.root)
            .task { status = write() }
    }

    /// Renders the water, writes it to `path`, and returns `HeaderWater.written` or what went wrong.
    @MainActor
    private func write() -> String {
        let points = CGSize(width: Self.pixelSize.width / Self.scale, height: Self.pixelSize.height / Self.scale)
        let renderer = ImageRenderer(
            content: HeaderWater(scene: scene, theme: theme, ambient: ambient)
                .frame(width: points.width, height: points.height)
                .environment(\.colorScheme, .dark)
        )
        renderer.scale = Self.scale
        renderer.isOpaque = true
        guard let rendered = renderer.cgImage else { return "the water didn't render" }

        // Exactly the header's pixels, opaque: a PNG with no alpha channel.
        let width = Int(Self.pixelSize.width)
        let height = Int(Self.pixelSize.height)
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return "no context to draw the water into" }
        context.interpolationQuality = .high
        context.draw(rendered, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage(),
              let png = UIImage(cgImage: image).pngData() else { return "the water didn't encode" }

        let url = URL(fileURLWithPath: path)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try png.write(to: url, options: .atomic)
        } catch {
            return "couldn't write \(path): \(error.localizedDescription)"
        }
        return AccessibilityID.HeaderWater.written
    }
}

/// The header's water itself: a share card's water with no rays and no wash.
private struct HeaderWater: View {

    let scene: JourneyScene
    let theme: SpeciesTheme
    let ambient: AmbientScene?

    var body: some View {
        ZStack {
            TankWaterGradient(palette: palette, hueShiftDegrees: ambient == nil ? scene.keyframe.hueShiftDegrees : 0)
            if ambient == nil, let depth = SurfaceShimmerView.depthFraction(for: scene.keyframe.particleConfig) {
                SurfaceShimmerView(depthFraction: depth)
            }
            if let particle = ambient?.particle ?? scene.keyframe.particleConfig {
                StaticParticleField(
                    config: particle,
                    seed: StaticParticleField.seed(for: ambient?.rawValue ?? scene.journeyID),
                    densityScale: StaticParticleMetrics.stillFrameDensityScale,
                    spawnRegions: Self.openWater
                )
            }
        }
    }

    /// Where the particles are born: everywhere but the box the studio draws Bubbles and the line
    /// in (`HEADER_SAFE_AREA` in marketing/studio/src/header.ts, 2000 x 760 at (920, 443) on the
    /// 3840 x 1646 canvas), grown by 60 px so a particle born at its edge doesn't reach in. In unit
    /// space. Scattered over the whole canvas, a silhouette landed against the German line.
    static let openWater: [CGRect] = {
        let canvas = HeaderWaterExport.pixelSize
        let box = CGRect(x: 920, y: 443, width: 2000, height: 760).insetBy(dx: -60, dy: -60)
        let left = box.minX / canvas.width, right = box.maxX / canvas.width
        let top = box.minY / canvas.height, bottom = box.maxY / canvas.height
        return [
            CGRect(x: 0, y: 0, width: 1, height: top),
            CGRect(x: 0, y: bottom, width: 1, height: 1 - bottom),
            CGRect(x: 0, y: top, width: left, height: bottom - top),
            CGRect(x: right, y: top, width: 1 - right, height: bottom - top),
        ]
    }()

    private var palette: [Color] {
        if let ambient { return ambient.palette }
        let ids = scene.keyframe.gradientColorIDs
        return ids.isEmpty ? theme.galleryGradientColors : ids.map { Color($0, bundle: .sharedUI) }
    }
}
#endif
