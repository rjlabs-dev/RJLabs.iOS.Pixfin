import SharedUI
import SwiftUI

/// The in-app launch screen: Pixfin, rising out of the water at the middle of the screen, while
/// the first weather load happens behind it so the tank opens in its final layout.
///
/// **It takes over from the system launch screen without a seam.** `PixfinLaunchScreen.storyboard`
/// draws the same still picture (`PixfinLaunchArtwork.png` there, `pixfin-launch-body` here: the
/// helmet and shoulders cropped at `LaunchArt.shownShare` of the body, fading out from
/// `LaunchArt.fadeStart`) at the same place and size (0.62 of the width, at most 300 pt, centred)
/// on the same `LaunchBackground` colour. This view opens on that picture and, on its first
/// frame, cross-fades into the live `DiverView` drawn exactly over it, which bobs and blows
/// bubbles, and a beat later (`helloDelay`) raises its right hand (the left one on screen) out of the water and waves hello with
/// a cheer on its face. The storyboard cannot animate, so the picture is what joins the two.
///
/// It never holds the app: it shows only while the root is already waiting, so a quick launch
/// sees less of it. Under Reduce Motion the diver stays still and its arm fades up instead of
/// swinging, as `DiverView` does everywhere.
public struct PixfinLaunchView: View {

    @State private var isLive: Bool
    /// Whether Pixfin has raised its hand to say hello: a beat after it comes alive, so the
    /// greeting reads as its own moment rather than a part of the cross-fade.
    @State private var saysHello: Bool
    /// Held at one end for a snapshot, instead of cross-fading on its first frame.
    private let isHeld: Bool

    /// How long after the cross-fade starts Pixfin raises its hand.
    static let helloDelay: Duration = .milliseconds(600)

    public init() {
        _isLive = State(initialValue: false)
        _saysHello = State(initialValue: false)
        isHeld = false
    }

    /// Held still or live (already waving hello), for a snapshot of either end.
    init(live: Bool) {
        _isLive = State(initialValue: live)
        _saysHello = State(initialValue: live)
        isHeld = true
    }

    public var body: some View {
        GeometryReader { proxy in
            let art = LaunchArt(screen: proxy.size)
            ZStack(alignment: .topLeading) {
                Color("launch-background", bundle: .module)

                // Behind the diver, and only once it is live: the storyboard's still has none,
                // so they fade in with the cross-fade rather than appearing in a jump.
                LaunchBubbles()
                    .opacity(isLive ? 1 : 0)

                Image("pixfin-launch-body", bundle: .module)
                    .resizable()
                    .frame(width: art.picture.width, height: art.picture.height)
                    .position(x: art.picture.midX, y: art.picture.midY)
                    .opacity(isLive ? 0 : 1)

                // At rest as it comes alive (its arms under the water, as in the still), then a
                // hand up and waving: hello.
                DiverView(pose: saysHello ? .greet : .rest, expression: saysHello ? .cheering : .happy)
                    .frame(width: art.canvas.width, height: art.canvas.height)
                    // The same fade the picture has baked in, so the waist stays under the water
                    // as the diver bobs.
                    .mask {
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: art.fadeStartShare),
                                .init(color: .clear, location: art.fadeEndShare),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                    .position(x: art.canvas.midX, y: art.canvas.midY)
                    .opacity(isLive ? 1 : 0)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .accessibilityIdentifier("pixfin.launch")
        .onLoad {
            guard !isHeld else { return }
            withAnimation(.easeInOut(duration: 0.4)) {
                isLive = true
            }
            Task { @MainActor in
                try? await Task.sleep(for: Self.helloDelay)
                saysHello = true
            }
        }
    }
}

/// Where the launch picture and the live diver go on a screen: the numbers the storyboard's
/// constraints hold too, so keep the two in step.
struct LaunchArt {

    /// How far down the body the picture runs, as a share of the body sprite's height.
    static let shownShare = 0.78
    /// Where the picture starts fading out, as a share of the body sprite's height. It is clear
    /// at `shownShare`.
    static let fadeStart = 0.60
    /// The picture's width as a share of the screen's, and its widest, in points.
    static let widthShare = 0.62
    static let maxWidth: CGFloat = 300

    /// The picture's frame, centred on the screen.
    let picture: CGRect
    /// The live diver's canvas, placed so its body lands exactly on the picture.
    let canvas: CGRect
    /// The fade's start and end, as shares of the canvas's height.
    let fadeStartShare: CGFloat
    let fadeEndShare: CGFloat

    init(screen: CGSize) {
        let unit = min(screen.width * Self.widthShare, Self.maxWidth)
        let bodyHeight = unit * DiverGeometry.bodyAspect
        let pictureHeight = bodyHeight * Self.shownShare
        picture = CGRect(
            x: (screen.width - unit) / 2,
            y: (screen.height - pictureHeight) / 2,
            width: unit,
            height: pictureHeight
        )
        let insets = DiverGeometry.canvasInsets
        let size = DiverGeometry.canvasSize
        canvas = CGRect(
            x: picture.minX - insets.leading * unit,
            y: picture.minY - insets.top * unit,
            width: size.width * unit,
            height: size.height * unit
        )
        fadeStartShare = (insets.top + Self.fadeStart * DiverGeometry.bodyAspect) / size.height
        fadeEndShare = (insets.top + Self.shownShare * DiverGeometry.bodyAspect) / size.height
    }
}

// MARK: - The bubbles

/// Bubbles rising through the launch screen's water from below its foot to above its top, each
/// at its own size, pace and wobble, spread across the width. The same set on every launch
/// (`LaunchBubbles.bubbles`), so a snapshot or a screen recording is repeatable.
///
/// Motion only: none show under Reduce Motion or with the particles switched off (the snapshot
/// suites), where the screen is the water and the diver alone.
struct LaunchBubbles: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pixfinTankParticlesEnabled) private var particlesEnabled

    /// One bubble: where it rises, how big it is, how long a rise takes, where in its rise it
    /// starts, and how far it wobbles.
    struct Bubble: Hashable {
        let xShare: Double
        let radius: Double
        let rise: Double
        let phase: Double
        let wobble: Double
    }

    /// The set, spread by the golden ratio so no two rise in one column.
    static let bubbles: [Bubble] = (0..<16).map { index in
        let spread = (Double(index) * 0.618_034 + 0.13).truncatingRemainder(dividingBy: 1)
        return Bubble(
            xShare: 0.06 + 0.88 * spread,
            radius: 3 + Double((index * 7) % 5) * 2.2,
            rise: 7 + Double((index * 5) % 6),
            phase: (Double(index) * 0.377).truncatingRemainder(dividingBy: 1),
            wobble: 6 + Double(index % 3) * 5
        )
    }

    var body: some View {
        if particlesEnabled && !reduceMotion {
            TimelineView(.animation) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    let rim = Color("launch-bubble", bundle: .module)
                    for bubble in Self.bubbles {
                        let progress = (time / bubble.rise + bubble.phase).truncatingRemainder(dividingBy: 1)
                        let radius = bubble.radius * (0.8 + 0.4 * progress)
                        let x = size.width * bubble.xShare + sin(progress * .pi * 3 + bubble.phase * 6) * bubble.wobble
                        let y = size.height + radius - progress * (size.height + radius * 2)
                        // In over the first tenth of the rise and out over the last fifth.
                        let opacity = min(1, progress / 0.1, (1 - progress) / 0.2)
                        let circle = Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                        context.fill(circle, with: .color(.white.opacity(0.35 * opacity)))
                        context.stroke(circle, with: .color(rim.opacity(opacity)), lineWidth: max(1, radius * 0.18))
                        // A small highlight up and to the left, as light catches a bubble.
                        let glint = Path(ellipseIn: CGRect(
                            x: x - radius * 0.55, y: y - radius * 0.55, width: radius * 0.4, height: radius * 0.4
                        ))
                        context.fill(glint, with: .color(.white.opacity(0.9 * opacity)))
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
