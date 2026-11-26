import Models
import SharedUI
import SwiftUI

// MARK: - Poses and expressions

/// How the diver holds its arms. Every change between two poses animates: the arms swing about
/// their shoulders to the new pose (a short cross-fade under Reduce Motion).
public enum DiverPose: String, CaseIterable, Hashable, Sendable {
    /// Both arms down and out, the diver standing at ease.
    case rest
    /// Both arms up, cheering.
    case raised
    /// One arm up, swinging gently back and forth; the other at rest.
    case wave
    /// One arm reaching up and inward for a high five; the other at rest.
    case highFive
    /// `wave` with the other hand: the diver's own right hand (the left one on screen, as the
    /// diver faces out) up and swinging, the other at rest. The launch screen's hello.
    case greet
    /// Both arms down and a little out, as hung over an edge by the armpits: the tank's
    /// creature-tap demo hangs the diver on the top edge of a pretend sheet, the arms draped
    /// over its front (`DiverView.Parts`).
    case hang
    /// Elbows raised up and out above the shoulders, the forearms bent straight down to hands
    /// on an edge just below the armpits, ready to push it down: the creature-tap demo's grip
    /// on the pretend sheet's top edge. The upper arms are the long ones (`reach`), so the
    /// elbows stand well clear of the body.
    case brace
    /// The push that follows `brace`: the elbows come down to about shoulder height and open
    /// out as the hands push down, the same distance out from the shoulders, the body still.
    case press
    /// The diver's own right arm (the left one on screen, as the diver faces out) held out to
    /// the side and a little up, touching something beside it; the other at rest: the
    /// creature-tap demo's double tap and long press, from the companion's side.
    case reach
    /// Peeking in from the screen's right edge, as someone leans out from behind a door to call
    /// a friend over: the top of the diver tipped toward the screen's left, the bottom where it
    /// was, and the arm on that side scooping the reader in, "come over here": stretched out
    /// straight to the side, then the elbow lifting and folding so the hand sweeps in to the
    /// helmet, then out straight again (`leftSwing` and `leftBendSwing` together, one unhurried
    /// scoop a `swingPeriod`). A forearm flicking on a still upper arm reads as a goodbye wave instead.
    /// The other arm rests (the host has half the body past the edge). The paywall's last recap line, after the creature chosen
    /// for the next tank has swum on ahead. No lean under Reduce Motion (`lean`), where the
    /// arm alone says it.
    case beckon

    /// The left arm's turn from upright about its plug, in degrees clockwise; negative turns it
    /// outward, as the arm is the right one mirrored.
    var leftAngle: Double {
        switch self {
        case .rest, .wave, .highFive: -Self.restAngle
        // `wave`'s arm mirrored: up and a little out, the swing going either side of it.
        case .greet: -20
        case .raised: -Self.raisedAngle
        // Halfway through the scoop: between out straight (-75) and the elbow lifted (-35).
        case .beckon: -55
        // Out to the side and a little up.
        case .reach: -70
        case .hang: -Self.hangAngle
        case .brace: -Self.braceAngle
        case .press: -Self.pressAngle
        }
    }

    /// The right arm's turn from upright about its plug, in degrees clockwise; positive turns it
    /// outward.
    var rightAngle: Double {
        switch self {
        case .rest, .reach, .greet: Self.restAngle
        case .raised: Self.raisedAngle
        // Up and a little out, the swing going either side of it.
        case .wave: 20
        // Up and across toward the helmet, as a hand held up to meet another.
        case .highFive: -14
        case .beckon: Self.restAngle
        case .hang: Self.hangAngle
        case .brace: Self.braceAngle
        case .press: Self.pressAngle
        }
    }

    /// How far the left forearm turns at the elbow from straight on, in degrees, toward the
    /// body's side below the elbow (the right arm's way, mirrored); negative folds it up and in.
    /// Both arms of `brace` and `press` bend, and a beckon's left arm is halfway through its
    /// scoop, between straight (0) and folded in to the helmet (-140), about which it swings
    /// (`leftBendSwing`).
    var leftBend: Double {
        switch self {
        case .beckon: -70
        default: rightBend
        }
    }

    /// How far the right forearm turns at the elbow from straight on, in degrees, toward the
    /// body's side below the elbow (clockwise). Only `brace` and `press` bend it.
    var rightBend: Double {
        switch self {
        case .rest, .raised, .wave, .highFive, .greet, .hang, .reach, .beckon: 0
        case .brace: Self.braceBend
        case .press: Self.pressBend
        }
    }

    /// How far the left forearm swings either side of `leftBend`, in degrees, in step with the
    /// arm's own swing (`leftSwing`): only a beckon's scoop. Negative, so the elbow folds as the
    /// upper arm lifts, and straightens as it reaches out.
    var leftBendSwing: Double {
        self == .beckon ? -70 : 0
    }

    /// How far the left arm swings either side of its angle, in degrees: a beckon's scoop, the
    /// upper arm lifting as the forearm folds in and lowering as it stretches out, and a greet's
    /// wave.
    var leftSwing: Double {
        switch self {
        case .beckon: 20
        // A wave's swing, on the other arm.
        case .greet: 14
        default: 0
        }
    }

    /// How far the upper arms are drawn toward the long ones, 0 to 1: 0 is the arm sprite's own
    /// short upper arm, 1 the long upper-arm sprite. Only the push's poses reach; the arm
    /// slides out to it as a pose swings there, and back in after.
    var reach: Double {
        switch self {
        case .rest, .raised, .wave, .highFive, .greet, .hang, .reach, .beckon: 0
        case .brace, .press: 1
        }
    }

    /// How far the right arm swings either side of its angle, in degrees: only a wave swings it.
    var rightSwing: Double {
        self == .wave ? 14 : 0
    }

    /// One swing, there and back, in seconds: a wave's, and a beckon's slower scoop.
    var swingPeriod: Double {
        self == .beckon ? 1.8 : 1.2
    }

    /// How far the whole diver leans, in degrees clockwise about the bottom of its body: only a
    /// beckon leans, its top toward the screen's left, peeking in.
    var lean: Double {
        self == .beckon ? -14 : 0
    }

    /// How far the whole diver sways sideways either side of its place, in body widths, in step
    /// with the arms' swing: only a beckon's, pulling back toward the screen's right as the hand
    /// folds in and coming out into the page as the arm reaches, so the body scoops with it.
    var bodySway: Double {
        self == .beckon ? 0.1 : 0
    }

    /// How far the lean swings either side of `lean`, in degrees, with `bodySway`: a beckon
    /// stands a little straighter as it pulls back and leans further in as it reaches.
    var leanSwing: Double {
        self == .beckon ? 5 : 0
    }

    /// Where the swings (`rightSwing`, `leftSwing`, `leftBendSwing`, `bodySway`) are at `time`,
    /// as an angle for `sin`: one turn a `swingPeriod`.
    func swingPhase(at time: Double) -> Double {
        time.truncatingRemainder(dividingBy: swingPeriod) / swingPeriod * 2 * .pi
    }

    /// Down and out: far enough from the body that the arm reads as an arm, not so far that the
    /// diver looks startled.
    private static let restAngle = 130.0
    /// Up and a little out, a cheer.
    private static let raisedAngle = 28.0
    /// Down and a little out, hanging: the hands just reach the canvas's bottom edge.
    private static let hangAngle = 150.0
    /// The upper arm up and out, the elbow well above the shoulder, the forearm folded back to
    /// straight down: the hand a fifth of an arm's length below the shoulder.
    private static let braceAngle = 63.0
    private static let braceBend = 117.0
    /// The upper arm out and a little down, the elbow opened to a wide bend: the hand the same
    /// distance out from the shoulder as in `brace`, about two-thirds of an arm's length lower.
    private static let pressAngle = 122.0
    private static let pressBend = 56.0
}

/// The face the diver's eyes make in its viewport. Every change animates: the old face fades out
/// as the new one fades in (without the slight grow under Reduce Motion).
public enum DiverExpression: String, CaseIterable, Hashable, Sendable {
    /// Upright oval eyes and a small smile.
    case happy
    /// Round eyes and a small round mouth.
    case amazed
    /// Eyes closed in upward arcs and an open grin.
    case cheering
    /// Eyes closed in low, flat arcs.
    case sleepy
}

// MARK: - The diver

/// The diving buddy, drawn whole from its two sprites: the body, and the arm twice - mirrored
/// for the left side - behind the body, each turned about its plug, which sits in its shoulder
/// socket (`DiverGeometry`). The shell is painted in the appearance's suit colour
/// (`diverShellPaint`); the eyes and the lamps' light are drawn in code over the sprite.
///
/// It keeps its own shape (`DiverGeometry.canvasAspect`) and fills the width it is given: the
/// canvas has room around the body for the arms in every pose and for the bubbles above, so
/// nothing it draws is cut by its frame.
///
/// **Idle motion:** a gentle bob, a wave's swing, and a few bubbles rising from the helmet's top
/// valve. None of it plays under Reduce Motion, and none of it in the snapshot suites: the bob
/// and the swing stop with the creature scenes' switch (`pixfinCreatureScenesEnabled`), the
/// bubbles with the tank particles' (`pixfinTankParticlesEnabled`), so a baseline is still.
///
/// **Decorative to VoiceOver** unless the host gives it a label.
public struct DiverView: View {

    let appearance: DiverAppearance
    let pose: DiverPose
    let expression: DiverExpression
    let lampBrightness: Double
    let label: Text?
    let parts: Parts

    /// Which of the diver's parts are drawn. A host that puts something between the body and its
    /// arms (the creature-tap demo's pretend sheet, which the body hangs behind and the arms
    /// drape over) draws the diver twice, once for each, at the same frame.
    public enum Parts: Sendable {
        /// The whole diver.
        case all
        /// The helmet and suit, with the lamps, the face and the bubbles, but no arms.
        case body
        /// The arms alone, where they would be under the body.
        case arms
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pixfinCreatureScenesEnabled) private var scenesEnabled
    @Environment(\.pixfinTankParticlesEnabled) private var particlesEnabled

    /// - Parameters:
    ///   - appearance: The suit and lamp colours.
    ///   - pose: How the arms are held.
    ///   - expression: The face in the viewport.
    ///   - lampBrightness: How brightly the lamps shine: 0 is off, 1 their usual glow; a host
    ///     flashing them (on a high five) animates it above 1, up to 2.
    ///   - accessibilityLabel: What VoiceOver reads for the diver, or `nil` to leave it out as
    ///     decoration.
    public init(
        appearance: DiverAppearance = .default,
        pose: DiverPose = .rest,
        expression: DiverExpression = .happy,
        lampBrightness: Double = 1,
        accessibilityLabel: Text? = nil,
        parts: Parts = .all
    ) {
        self.appearance = appearance
        self.pose = pose
        self.expression = expression
        self.lampBrightness = lampBrightness
        self.label = accessibilityLabel
        self.parts = parts
    }

    public var body: some View {
        let moves = scenesEnabled && !reduceMotion
        let bubbles = moves && particlesEnabled && parts != .arms
        GeometryReader { proxy in
            let layout = DiverLayout(canvasWidth: proxy.size.width)
            TimelineView(.animation(paused: !moves)) { timeline in
                // Still at its first frame wherever nothing moves, so a snapshot is the same on
                // every run.
                let time = moves ? timeline.date.timeIntervalSinceReferenceDate : 0
                ZStack(alignment: .topLeading) {
                    diver(layout: layout, time: time)
                        .offset(y: Self.bob(at: time) * layout.unit)
                    if bubbles {
                        DiverBubbles(time: time)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                // About the bottom of the body, so the top leans over and the feet stay; the
                // bubbles lean with the helmet they rise from. Upright under Reduce Motion.
                .modifier(DiverSway(
                    offset: pose.bodySway * layout.unit,
                    lean: pose.leanSwing,
                    phase: pose.swingPhase(at: time),
                    anchor: Self.leanAnchor(layout: layout, size: proxy.size)
                ))
                .rotationEffect(
                    .degrees(reduceMotion ? 0 : pose.lean),
                    anchor: Self.leanAnchor(layout: layout, size: proxy.size)
                )
                .animation(.spring(duration: 0.8, bounce: 0.3), value: pose.lean)
            }
        }
        // Drawn left to right whatever the language: the sprites and the face are pictures, not
        // a layout, and mirroring their positions without their pixels would take the diver
        // apart. A layout around the diver still mirrors.
        .environment(\.layoutDirection, .leftToRight)
        .aspectRatio(DiverGeometry.canvasAspect, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label ?? Text(verbatim: ""))
        .accessibilityAddTraits(.isImage)
        .accessibilityHidden(label == nil)
    }

    /// The bottom middle of the body, which the diver leans and sways about.
    private static func leanAnchor(layout: DiverLayout, size: CGSize) -> UnitPoint {
        UnitPoint(x: layout.body.midX / max(1, size.width), y: layout.body.maxY / max(1, size.height))
    }

    // MARK: The parts

    private func diver(layout: DiverLayout, time: Double) -> some View {
        let bodyFrame = layout.body
        return ZStack(alignment: .topLeading) {
            // Behind the body, so each plug sits inside its socket.
            if parts != .body {
                arms(layout: layout, time: time)
            }
            if parts != .arms {
                DiverArt.body
                    .resizable()
                    .diverShellPaint(appearance.suit)
                    .frame(width: bodyFrame.width, height: bodyFrame.height)
                    .position(x: bodyFrame.midX, y: bodyFrame.midY)
                lamps(layout: layout)
                face(layout: layout)
            }
        }
    }

    private func arms(layout: DiverLayout, time: Double) -> some View {
        let phase = pose.swingPhase(at: time)
        return ZStack {
            ZStack(alignment: .topLeading) {
                arm(.left, angle: pose.leftAngle, swing: pose.leftSwing, bend: pose.leftBend, bendSwing: pose.leftBendSwing, phase: phase, layout: layout)
                arm(.right, angle: pose.rightAngle, swing: pose.rightSwing, bend: pose.rightBend, bendSwing: 0, phase: phase, layout: layout)
            }
            // Under Reduce Motion the arms do not travel to a new pose; the old pose fades into
            // the new one instead.
            .id(reduceMotion ? AnyHashable(pose) : AnyHashable(Self.armsIdentity))
            .transition(.opacity)
        }
        .animation(
            reduceMotion ? .easeInOut(duration: Self.crossFade) : .spring(duration: 0.6, bounce: 0.35),
            value: pose
        )
    }

    private func arm(
        _ side: DiverArm.Side,
        angle: Double,
        swing: Double,
        bend: Double,
        bendSwing: Double,
        phase: Double,
        layout: DiverLayout
    ) -> some View {
        let socket = layout.onBody(side == .left ? DiverGeometry.leftSocket : DiverGeometry.rightSocket).centre
        let size = layout.armSize
        let plug = side.plug
        // The arm's frame stands so its plug lands on the socket's centre.
        return DiverArm(
            angle: angle,
            bend: bend,
            reach: pose.reach,
            swing: swing,
            bendSwing: bendSwing,
            phase: phase,
            side: side,
            suit: appearance.suit
        )
            .frame(width: size.width, height: size.height)
            .position(
                x: socket.x - (plug.x - 0.5) * size.width,
                y: socket.y - (plug.y - 0.5) * size.height
            )
    }

    private func lamps(layout: DiverLayout) -> some View {
        let light = DiverPalette.light(for: appearance.lamp).color
        return ForEach([DiverGeometry.leftLens, DiverGeometry.rightLens], id: \.self) { lens in
            let (centre, radius) = layout.onBody(lens)
            DiverLampGlow(light: light, brightness: lampBrightness)
                .frame(width: radius * DiverLampGlow.reach * 2, height: radius * DiverLampGlow.reach * 2)
                .position(centre)
        }
    }

    private func face(layout: DiverLayout) -> some View {
        let (centre, radius) = layout.onBody(DiverGeometry.viewport)
        return ZStack {
            DiverFace(expression: expression, glow: radius * 0.06)
                .id(expression)
                .transition(
                    reduceMotion ? AnyTransition.opacity : AnyTransition.opacity.combined(with: .scale(scale: 0.85))
                )
        }
        .animation(.easeInOut(duration: Self.crossFade), value: expression)
        .frame(width: radius * 2, height: radius * 2)
        .clipShape(Circle())
        .position(centre)
    }

    // MARK: Motion

    /// How far the diver bobs at `time`, in body widths: a slow, small rise and fall.
    static func bob(at time: Double) -> Double {
        sin(time.truncatingRemainder(dividingBy: bobPeriod) / bobPeriod * 2 * .pi) * 0.012
    }

    private static let bobPeriod = 3.4
    /// A pose's or a face's cross-fade under Reduce Motion, and a face's change at any time.
    private static let crossFade = 0.25
    private static let armsIdentity = "arms"
}

// MARK: - The body's sway

/// The whole diver moved `offset` points either side of its place and turned `lean` degrees
/// either side of its lean, with `sin(phase)`. The amounts are animatable, so a pose starting or
/// ending a sway eases it in and out; the `phase` is not, so its ticking on never cuts that
/// short. Still at its middle wherever the phase is (time stopped under Reduce Motion and in
/// snapshots).
struct DiverSway: ViewModifier, Animatable {
    var offset: Double
    var lean: Double
    let phase: Double
    let anchor: UnitPoint

    /// `nonisolated` because `Animatable` is not main-actor-bound and this modifier is. It only
    /// reads and writes two `Double`s.
    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(offset, lean) }
        set {
            offset = newValue.first
            lean = newValue.second
        }
    }

    func body(content: Content) -> some View {
        let swing = sin(phase)
        content
            .rotationEffect(.degrees(lean * swing), anchor: anchor)
            .offset(x: offset * swing)
    }
}

// MARK: - An arm

/// One arm, turned `angle` plus `swing` either side of it about its plug, its forearm turned a
/// further `bend` plus `bendSwing` either side of it at the elbow (in step with the swing) and
/// its upper arm drawn `reach` of the way to the long one. All are animatable, so a new pose
/// swings the arm there; the swing's `phase` is not, so the idle swing ticking on never cuts a
/// pose's animation short.
///
/// A straight arm of its own length is the arm sprite once. Any other is jointed: the long
/// upper-arm sprite, cut off at the elbow (so the upper arm slides out and in as `reach`
/// changes, its rivets never stretched), under the arm sprite's forearm with the whole elbow
/// ball, moved up to that elbow and turned about the ball's centre. The ball covers the cut at
/// any bend.
struct DiverArm: View, Animatable {

    enum Side {
        case left, right

        /// The plug's centre on the arm as drawn for this side, as a unit point.
        var plug: UnitPoint {
            let x = self == .left ? 1 - DiverGeometry.armPlug.x : DiverGeometry.armPlug.x
            return UnitPoint(x: x, y: DiverGeometry.armPlug.y)
        }
    }

    var angle: Double
    var bend: Double
    var reach: Double
    var swing: Double
    var bendSwing: Double = 0
    let phase: Double
    let side: Side
    let suit: DiverAppearance.Suit

    /// `nonisolated` because `Animatable` is not main-actor-bound and this view is. It only reads
    /// and writes `Double`s.
    nonisolated var animatableData: AnimatablePair<
        AnimatablePair<Double, Double>,
        AnimatablePair<AnimatablePair<Double, Double>, Double>
    > {
        get { AnimatablePair(AnimatablePair(angle, swing), AnimatablePair(AnimatablePair(bend, bendSwing), reach)) }
        set {
            angle = newValue.first.first
            swing = newValue.first.second
            bend = newValue.second.first.first
            bendSwing = newValue.second.first.second
            reach = newValue.second.second
        }
    }

    /// The forearm's turn at the elbow this frame: `bend`, and the curl either side of it.
    private var elbowTurn: Double {
        bend + bendSwing * sin(phase)
    }

    var body: some View {
        sprite
            // The sprite is a right arm; the left is its mirror.
            .scaleEffect(x: side == .left ? -1 : 1, y: 1)
            .rotationEffect(.degrees(angle + swing * sin(phase)), anchor: side.plug)
    }

    @ViewBuilder private var sprite: some View {
        if bend == 0, bendSwing == 0, reach == 0 {
            // Straight and its own length: the sprite once, as every pose but the push draws it.
            painted(DiverArt.arm)
        } else {
            GeometryReader { proxy in
                jointed(in: proxy.size)
            }
        }
    }

    private func jointed(in size: CGSize) -> some View {
        let plug = CGPoint(x: DiverGeometry.armPlug.x * size.width, y: DiverGeometry.armPlug.y * size.height)
        let elbow = CGPoint(
            x: DiverGeometry.armElbow.x * size.width,
            y: plug.y - DiverGeometry.upperArmLength(reach: reach) * size.height
        )
        let upperArm = CGSize(width: size.width, height: size.height * DiverGeometry.upperArmHeight)
        let upperPlug = DiverGeometry.upperArmPlug
        // The forearm as drawn on the arm sprite, moved so its elbow lands on this one.
        let lift = elbow.y - DiverGeometry.armElbow.y * size.height
        return ZStack(alignment: .topLeading) {
            // The long upper arm, its plug on the arm's, shown from the elbow down.
            ZStack {
                painted(DiverArt.upperArm)
                    .frame(width: upperArm.width, height: upperArm.height)
                    .position(
                        x: plug.x + (0.5 - upperPlug.x) * upperArm.width,
                        y: plug.y + (0.5 - upperPlug.y) * upperArm.height
                    )
            }
            .frame(width: size.width, height: size.height)
            .mask(alignment: .topLeading) { DiverUpperArmCut(elbowY: elbow.y) }

            // The forearm and the whole elbow ball.
            painted(DiverArt.arm)
                .mask { DiverForearmCut() }
                .frame(width: size.width, height: size.height)
                .offset(y: lift)
                .rotationEffect(
                    .degrees(elbowTurn),
                    anchor: UnitPoint(x: elbow.x / size.width, y: elbow.y / size.height)
                )
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func painted(_ image: Image) -> some View {
        image
            .resizable()
            .diverShellPaint(suit)
    }
}

/// The arm sprite's forearm and the whole elbow ball, in the sprite's frame: everything above
/// the ball's centre, and the ball.
struct DiverForearmCut: Shape {
    func path(in rect: CGRect) -> Path {
        let elbow = DiverGeometry.armElbow
        let cut = rect.minY + elbow.y * rect.height
        // A hair wider than the ball, so its soft edge is not clipped.
        let radius = elbow.radius * rect.width * 1.04
        let centre = CGPoint(x: rect.minX + elbow.x * rect.width, y: cut)
        let ball = CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2)
        return Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: cut - rect.minY))
            .union(Path(ellipseIn: ball))
    }
}

/// The long upper arm from the elbow down, in the arm sprite's frame. The segment starts a
/// little below the elbow ball's centre with its top corners rounded, so it tucks under the
/// ball as the arm sprite's own segments do instead of showing square corners beside it; the
/// shoulder plug below is kept whole.
struct DiverUpperArmCut: Shape {
    /// The elbow's centre, in points from the frame's top.
    let elbowY: CGFloat

    func path(in rect: CGRect) -> Path {
        let pixel = rect.width / 199
        let segment = DiverGeometry.upperArmSegment
        let top = rect.minY + elbowY + 40 * pixel
        let plugTop = rect.minY + DiverGeometry.armPlug.y * rect.height
            - DiverGeometry.armPlug.radius * rect.width * 1.04
        let arm = CGRect(
            x: rect.minX + segment.lowerBound * rect.width - pixel,
            y: top,
            width: (segment.upperBound - segment.lowerBound) * rect.width + 2 * pixel,
            height: max(0, rect.maxY - top)
        )
        let corner = 30 * pixel
        return UnevenRoundedRectangle(topLeadingRadius: corner, topTrailingRadius: corner)
            .path(in: arm)
            .union(Path(CGRect(x: rect.minX, y: plugTop, width: rect.width, height: rect.maxY - plugTop)))
    }
}

// MARK: - The face

/// The diver's eyes (and, for most faces, its mouth): a soft glowing cyan drawn in a square the
/// viewport's diameter across, which the diver clips to the viewport.
struct DiverFace: View {
    let expression: DiverExpression
    /// How far the glow spreads, in points.
    let glow: CGFloat

    var body: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) / 2
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            func at(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: centre.x + x * radius, y: centre.y + y * radius)
            }
            let ink = GraphicsContext.Shading.color(DiverPalette.eyes.color)
            let line = StrokeStyle(lineWidth: 0.08 * radius, lineCap: .round, lineJoin: .round)
            let eyes = [-0.34, 0.34]

            switch expression {
            case .happy:
                for x in eyes {
                    let eye = at(x, -0.1)
                    context.fill(Path(ellipseIn: CGRect(
                        x: eye.x - 0.1 * radius, y: eye.y - 0.17 * radius,
                        width: 0.2 * radius, height: 0.34 * radius
                    )), with: ink)
                }
                var smile = Path()
                smile.move(to: at(-0.17, 0.32))
                smile.addQuadCurve(to: at(0.17, 0.32), control: at(0, 0.48))
                context.stroke(smile, with: ink, style: line)

            case .amazed:
                for x in eyes {
                    let eye = at(x, -0.1)
                    context.fill(Path(ellipseIn: CGRect(
                        x: eye.x - 0.14 * radius, y: eye.y - 0.14 * radius,
                        width: 0.28 * radius, height: 0.28 * radius
                    )), with: ink)
                }
                let mouth = at(0, 0.4)
                context.stroke(Path(ellipseIn: CGRect(
                    x: mouth.x - 0.07 * radius, y: mouth.y - 0.09 * radius,
                    width: 0.14 * radius, height: 0.18 * radius
                )), with: ink, style: line)

            case .cheering:
                for x in eyes {
                    var arc = Path()
                    arc.move(to: at(x - 0.14, -0.02))
                    arc.addQuadCurve(to: at(x + 0.14, -0.02), control: at(x, -0.3))
                    context.stroke(arc, with: ink, style: line)
                }
                var grin = Path()
                grin.move(to: at(-0.24, 0.22))
                grin.addLine(to: at(0.24, 0.22))
                grin.addQuadCurve(to: at(-0.24, 0.22), control: at(0, 0.66))
                grin.closeSubpath()
                context.fill(grin, with: ink)

            case .sleepy:
                for x in eyes {
                    var arc = Path()
                    arc.move(to: at(x - 0.14, 0.06))
                    arc.addQuadCurve(to: at(x + 0.14, 0.06), control: at(x, 0.14))
                    context.stroke(arc, with: ink, style: line)
                }
            }
        }
        // A faint glow, as a screen behind dark glass.
        .shadow(color: DiverPalette.eyes.color.opacity(0.7), radius: glow)
        .accessibilityHidden(true)
    }
}

// MARK: - A lamp

/// A lamp's light over its lens: the lens washed in the lamp's colour, brightest in the middle,
/// and a soft glow around it, both as strong as `brightness`.
struct DiverLampGlow: View {
    let light: Color
    let brightness: Double

    /// How far the glow reaches, in lens radii.
    static let reach = 2.4

    var body: some View {
        let strength = min(2, max(0, brightness))
        GeometryReader { proxy in
            let lens = min(proxy.size.width, proxy.size.height) / 2 / Self.reach
            ZStack {
                Circle()
                    .fill(RadialGradient(
                        colors: [light.opacity(0.5 * strength), light.opacity(0)],
                        center: .center,
                        startRadius: lens * 0.8,
                        endRadius: lens * Self.reach
                    ))
                Circle()
                    .fill(RadialGradient(
                        colors: [.white, light],
                        center: .center,
                        startRadius: 0,
                        endRadius: lens
                    ))
                    .frame(width: lens * 2, height: lens * 2)
                    .opacity(min(1, 0.35 + 0.65 * strength))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - The bubbles

/// A few bubbles rising from the helmet's top valve and drifting a little as they go, each
/// fading in and out over its rise, one following another. Drawn over the whole canvas.
struct DiverBubbles: View {
    let time: Double

    private static let count = 4
    /// How long one bubble takes to rise and fade.
    private static let rise = 3.8
    /// How far a bubble rises, in body widths: into the room the canvas keeps above the helmet.
    private static let height = 0.19

    var body: some View {
        Canvas { context, size in
            let layout = DiverLayout(canvasWidth: size.width)
            let valve = layout.onBody(x: DiverGeometry.valveTop.x, y: DiverGeometry.valveTop.y)
            let unit = layout.unit
            for index in 0..<Self.count {
                let offset = Double(index) * Self.rise / Double(Self.count)
                let progress = (time + offset).truncatingRemainder(dividingBy: Self.rise) / Self.rise
                let drift = sin(progress * .pi * 2.4 + Double(index) * 1.7) * 0.025
                let x: CGFloat = valve.x + CGFloat(drift) * unit
                let y: CGFloat = valve.y - CGFloat(progress * Self.height) * unit
                let size = (0.013 + 0.006 * Double(index % 2)) * (0.7 + 0.5 * progress)
                let radius: CGFloat = CGFloat(size) * unit
                let opacity = sin(progress * .pi) * 0.85
                let bubble = Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                context.fill(bubble, with: .color(.white.opacity(0.18 * opacity)))
                context.stroke(bubble, with: .color(.white.opacity(0.75 * opacity)), lineWidth: max(1, 0.004 * unit))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
