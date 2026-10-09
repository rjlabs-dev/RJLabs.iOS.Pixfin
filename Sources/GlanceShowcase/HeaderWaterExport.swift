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
    private let path: String

    @State private var status = "rendering"

    public init(scene: JourneyScene, theme: SpeciesTheme, path: String) {
        self.scene = scene
        self.theme = theme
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
            content: HeaderWater(scene: scene, theme: theme)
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

    var body: some View {
        ZStack {
            TankWaterGradient(palette: palette, hueShiftDegrees: scene.keyframe.hueShiftDegrees)
            if let depth = SurfaceShimmerView.depthFraction(for: scene.keyframe.particleConfig) {
                SurfaceShimmerView(depthFraction: depth)
            }
            if let particle = scene.keyframe.particleConfig {
                StaticParticleField(
                    config: particle,
                    seed: StaticParticleField.seed(for: scene.journeyID),
                    densityScale: StaticParticleMetrics.stillFrameDensityScale
                )
            }
        }
    }

    private var palette: [Color] {
        let ids = scene.keyframe.gradientColorIDs
        return ids.isEmpty ? theme.galleryGradientColors : ids.map { Color($0, bundle: .sharedUI) }
    }
}
#endif
