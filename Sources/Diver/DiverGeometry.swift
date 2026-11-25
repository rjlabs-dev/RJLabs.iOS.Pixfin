import CoreGraphics
import SwiftUI

/// Where things are on the diver's two sprites, measured from the shipped PNGs and stored as
/// fractions of each image, so the diver can be drawn at any size. `DiverAnchorTests` measures
/// each one again from the pixels and fails if a redrawn sprite moves it.
///
/// A centre is `x` as a share of the image's width and `y` as a share of its height; a radius is
/// a share of the image's width.
enum DiverGeometry {

    /// A round part of a sprite: its centre and radius, as shares of the image.
    struct Disc: Hashable, Sendable {
        let x: Double
        let y: Double
        let radius: Double
    }

    // MARK: The body (1097 x 1116 px)

    /// The body sprite's height as a share of its width.
    static let bodyAspect = 1116.0 / 1097.0

    /// The left shoulder socket: the dark round hole on the body's lower left the left arm's
    /// plug sits in.
    static let leftSocket = Disc(x: 0.11349, y: 0.72312, radius: 0.08067)
    /// The right shoulder socket, the left's mirror on the lower right.
    static let rightSocket = Disc(x: 0.88469, y: 0.72401, radius: 0.08250)
    /// The helmet's viewport: the uniform dark navy disc the eyes are drawn in, to its inner
    /// edge.
    static let viewport = Disc(x: 0.49681, y: 0.32527, radius: 0.17046)
    /// The left lamp's lens: the white disc inside the ring on the helmet's left.
    static let leftLens = Disc(x: 0.22653, y: 0.19220, radius: 0.05424)
    /// The right lamp's lens.
    static let rightLens = Disc(x: 0.76755, y: 0.19220, radius: 0.05469)
    /// The helmet's top valve, the dark cap the bubbles rise from: the middle of its top edge.
    static let valveTop = CGPoint(x: 0.49954, y: 0.00448)

    // MARK: The arm (199 x 644 px)

    /// The arm sprite's size as a share of the body's width: the two are drawn at one pixel
    /// scale, so the plug fills the socket.
    static let armSize = CGSize(width: 199.0 / 1097.0, height: 644.0 / 1097.0)
    /// The arm's plug: the round end at its bottom, the point the arm turns about.
    static let armPlug = Disc(x: 0.46734, y: 0.85171, radius: 0.44724)
    /// The elbow: the round joint halfway up the arm, the point a bent forearm turns about.
    static let armElbow = Disc(x: 0.45477, y: 0.50776, radius: 0.27387)

    // MARK: The long upper arm (199 x 520 px, the arm's pixel scale)

    /// The long upper-arm sprite's height as a share of the arm sprite's: the same width.
    static let upperArmHeight = 520.0 / 644.0
    /// Its plug, the same as the arm's, as a unit point on the long sprite.
    static let upperArmPlug = Disc(x: 0.46482, y: 0.81635, radius: 0.45226)
    /// How far the elbow is from the plug's centre, as a share of the arm sprite's height: on
    /// the arm itself, and on the long upper arm, whose flat top end is the elbow's centre.
    static let shortUpperArm = armPlug.y - armElbow.y
    static let longUpperArm = (424.5 - 4) / 644.0
    /// The long upper arm's segment, from its left edge to its right, as shares of the width.
    static let upperArmSegment = (27.0 / 199.0)...(156.0 / 199.0)

    /// How far the elbow is from the plug's centre with the upper arm `reach` of the way from
    /// the arm's own to the long one, as a share of the arm sprite's height.
    static func upperArmLength(reach: Double) -> Double {
        shortUpperArm + (longUpperArm - shortUpperArm) * reach
    }

    // MARK: The canvas

    /// The room the diver is drawn in around its body, in body widths: wide enough on each side
    /// and below for an arm at rest, and above for the bubbles' rise. Every pose's arms stay
    /// inside it (an arm reaches half a body width from its socket, plus its own half width).
    static var canvasInsets: EdgeInsets { EdgeInsets(top: 0.2, leading: 0.37, bottom: 0.15, trailing: 0.37) }

    /// The canvas's size in body widths.
    static var canvasSize: CGSize {
        CGSize(
            width: 1 + canvasInsets.leading + canvasInsets.trailing,
            height: canvasInsets.top + bodyAspect + canvasInsets.bottom
        )
    }

    /// The canvas's width over its height.
    static var canvasAspect: CGFloat { canvasSize.width / canvasSize.height }

    /// Where the helmet's centre (the viewport's) sits down the canvas, as a share of its height:
    /// what a line beside the diver is centred on.
    static var helmetCentreShare: CGFloat {
        (canvasInsets.top + viewport.y * bodyAspect) / canvasSize.height
    }
}

/// The diver's layout at one size: every anchor in the canvas's points.
struct DiverLayout {
    /// One body width, in points.
    let unit: CGFloat

    init(canvasWidth: CGFloat) {
        unit = canvasWidth / DiverGeometry.canvasSize.width
    }

    /// The body sprite's frame.
    var body: CGRect {
        CGRect(
            x: DiverGeometry.canvasInsets.leading * unit,
            y: DiverGeometry.canvasInsets.top * unit,
            width: unit,
            height: unit * DiverGeometry.bodyAspect
        )
    }

    /// A point on the body, given as shares of the body sprite.
    func onBody(x: Double, y: Double) -> CGPoint {
        CGPoint(x: body.minX + x * body.width, y: body.minY + y * body.height)
    }

    /// A disc on the body: its centre and its radius in points.
    func onBody(_ disc: DiverGeometry.Disc) -> (centre: CGPoint, radius: CGFloat) {
        (onBody(x: disc.x, y: disc.y), disc.radius * body.width)
    }

    /// The arm sprite's size.
    var armSize: CGSize {
        CGSize(width: DiverGeometry.armSize.width * unit, height: DiverGeometry.armSize.height * unit)
    }
}

// MARK: - Peeking over an edge

/// The diver peeking over something - the tank's steps panel, its stats card - with that edge
/// cropping its body: how much of the canvas shows above the edge, and where the helmet sits in
/// that part, for a host laying the diver and its line out around the crop.
///
/// The crop runs a little above the shoulder sockets, so the helmet and its lamps show whole,
/// an arm held up shows from the elbow, and arms at rest are out of sight.
public enum DiverPeek {

    /// How far down the body the edge crops it, as a share of the body sprite's height.
    public static let bodyShownShare = 0.62

    /// The height of the canvas a diver `canvasWidth` wide shows above the edge.
    public static func shownHeight(canvasWidth: CGFloat) -> CGFloat {
        let unit = canvasWidth / DiverGeometry.canvasSize.width
        return (DiverGeometry.canvasInsets.top + bodyShownShare * DiverGeometry.bodyAspect) * unit
    }

    /// How far the helmet's centre sits above the edge, for a diver `canvasWidth` wide: what a
    /// line beside it is centred on, room allowing.
    public static func helmetHeightAboveEdge(canvasWidth: CGFloat) -> CGFloat {
        let unit = canvasWidth / DiverGeometry.canvasSize.width
        return (bodyShownShare - DiverGeometry.viewport.y) * DiverGeometry.bodyAspect * unit
    }

    /// The whole canvas's height for a diver `canvasWidth` wide, which keeps its own shape.
    public static func canvasHeight(canvasWidth: CGFloat) -> CGFloat {
        canvasWidth / DiverGeometry.canvasAspect
    }
}

// MARK: - Reaching

/// Where the diver's shoulders and hands are on its canvas, for a host moving the diver about:
/// the tank's creature-tap demo puts a hand on the creature, and hangs the diver on an edge by
/// its armpits. Points are canvas-relative, from its top-left corner, without the idle bob.
public enum DiverReach {

    /// The helmet's viewport, where the face is: its centre and radius. The tap tip's ghost
    /// finger taps it.
    public static func viewport(canvasWidth: CGFloat) -> (centre: CGPoint, radius: CGFloat) {
        DiverLayout(canvasWidth: canvasWidth).onBody(DiverGeometry.viewport)
    }

    /// How far down the canvas the shoulder sockets' centres sit: the armpit line.
    public static func socketY(canvasWidth: CGFloat) -> CGFloat {
        DiverLayout(canvasWidth: canvasWidth).onBody(DiverGeometry.rightSocket).centre.y
    }

    /// The centre of the right elbow in `pose`, at rest in the pose (a wave's swing left out).
    public static func rightElbow(canvasWidth: CGFloat, pose: DiverPose) -> CGPoint {
        let layout = DiverLayout(canvasWidth: canvasWidth)
        let socket = layout.onBody(DiverGeometry.rightSocket).centre
        // From the plug's centre to the elbow's.
        let upperArm = DiverGeometry.upperArmLength(reach: pose.reach) * layout.armSize.height
        let shoulder = pose.rightAngle * .pi / 180
        return CGPoint(x: socket.x + upperArm * sin(shoulder), y: socket.y - upperArm * cos(shoulder))
    }

    /// The tip of the left hand (the diver's own right) in `pose`, at rest in the pose. The left
    /// arm is the right one mirrored: its angle turns the other way, and so does its bend.
    public static func leftHand(canvasWidth: CGFloat, pose: DiverPose) -> CGPoint {
        let layout = DiverLayout(canvasWidth: canvasWidth)
        let socket = layout.onBody(DiverGeometry.leftSocket).centre
        let height = layout.armSize.height
        let upperArm = DiverGeometry.upperArmLength(reach: pose.reach) * height
        let forearm = DiverGeometry.armElbow.y * height
        let shoulder = pose.leftAngle * .pi / 180
        let hand = (pose.leftAngle - pose.leftBend) * .pi / 180
        return CGPoint(
            x: socket.x + upperArm * sin(shoulder) + forearm * sin(hand),
            y: socket.y - upperArm * cos(shoulder) - forearm * cos(hand)
        )
    }

    /// The tip of the right hand in `pose`, at rest in the pose (a wave's swing left out).
    public static func rightHand(canvasWidth: CGFloat, pose: DiverPose) -> CGPoint {
        let elbow = rightElbow(canvasWidth: canvasWidth, pose: pose)
        // From the elbow's centre to the sprite's top edge, where the fingers end.
        let forearm = DiverGeometry.armElbow.y * DiverLayout(canvasWidth: canvasWidth).armSize.height
        let hand = (pose.rightAngle + pose.rightBend) * .pi / 180
        return CGPoint(x: elbow.x + forearm * sin(hand), y: elbow.y - forearm * cos(hand))
    }
}
