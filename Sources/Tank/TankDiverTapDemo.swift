import ComposableArchitecture
import Diver
import SharedUI
import SwiftUI

// MARK: - Where the perch is

/// The resting diver's frame on the tank: the part of its canvas shown above the edge it peeks
/// over, so the canvas's top-left is its origin and the edge its bottom. Reported by
/// `TankDiverVisitView` and read by the creature-tap demo, which takes the diver from there and
/// brings it back.
struct DiverPerchAnchorKey: PreferenceKey {

    /// Computed rather than stored, so the key needs no `Sendable` storage.
    static var defaultValue: Anchor<CGRect>? { nil }

    /// One diver on a tank, so the first one reported is the one.
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

// MARK: - The host

/// Lays the creature-tap demo over the whole tank while the buddy's visit is demonstrating,
/// resolving the perch and the creature into its own space. Draws nothing the rest of the time,
/// and nothing where the creature scenes are switched off (the snapshot suites).
struct TankDiverTapDemoHost: View {

    let store: StoreOf<TankFeature>
    let perch: Anchor<CGRect>?

    @Environment(\.pixfinCreatureScenesEnabled) private var scenesEnabled

    var body: some View {
        GeometryReader { proxy in
            if
                scenesEnabled,
                let visit = store.diverVisit,
                visit.phase == .demonstrating,
                let perch,
                let centreY = store.simulation.bandCenterY,
                let tank = store.currentTank
            {
                let origin = proxy.frame(in: .global).origin
                TankDiverTapDemo(
                    step: visit.tapDemoStep,
                    perch: proxy[perch],
                    creatureCentre: CGPoint(
                        x: (store.simulation.creatureRestingCenterX ?? origin.x + proxy.size.width / 2) - origin.x,
                        y: centreY - origin.y
                    ),
                    creatureHeight: store.simulation.creatureDisplayHeight,
                    companionName: tank.companionName,
                    size: proxy.size,
                    reduceMotion: store.reduceMotion
                )
                // A new demo, and each step of it, starts from its first frame.
                .id(DemoIdentity(visitID: visit.id, step: visit.tapDemoStep))
            }
        }
        // To the screen's bottom edge, which the pretend sheet rises from.
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// What starts the demo's timeline over: a new visit, or the next step of the same one.
private struct DemoIdentity: Hashable {
    let visitID: Int
    let step: TankFeature.DiverVisit.TapDemoStep
}

// MARK: - The demo

/// The diving buddy showing what touching the companion does, without opening anything: it
/// climbs off its perch over the steps panel and swims up to the companion, taps it (a ring
/// spreads from the touch), and a pretend sheet - a sketch of the creature's detail sheet, its
/// name in it - rises from the bottom of the screen, catches the diver under the arms and lifts
/// it a little. The diver hangs on the sheet's top edge, its body behind the sheet and its arms
/// draped over the front, then, its body holding still, raises its elbows up and out with its
/// forearms bent down onto the edge and pushes the sheet down and off, straightening its arms.
/// It swims to the companion's side and reaches for it with its own right hand (the left on
/// screen), and, after saying so, double-taps it (two quick pokes, a ring from each), which the
/// companion answers with one of its reactions; then, after saying so, presses and holds it (a
/// ring held under the hand), which sets its bubbles streaming until the hand lets go; then it
/// swims home to its perch. The reactions and the bubbles are the scene's own, cued by the tank
/// at `doubleTapCue` and `longPressCue`.
///
/// It plays in steps (`Choreography.Step`) the tank moves it through, the diver's lines between
/// them drawn where its lines always are while it waits beside the companion.
///
/// Drawn from the time since its step began alone (`Choreography`), so a frame is a pure
/// function of the step and the time. The diver is drawn in two parts around the sheet: its arms under the body as
/// usual, and again over the sheet below its top edge, so they pass in front of the sheet while
/// the body stays behind it. Both are cut off below the perch's edge, so the diver climbs out of
/// and sinks back into the panel as it does at rest.
///
/// **Reduce Motion:** no swim, lift or slide. The diver cross-fades from its perch to hanging
/// on the sheet, to beside the companion with its hand on it, and back to its perch.
struct TankDiverTapDemo: View {

    let step: Choreography.Step
    let perch: CGRect
    let creatureCentre: CGPoint
    let creatureHeight: CGFloat
    let companionName: String
    let size: CGSize
    let reduceMotion: Bool

    /// When the step began: the host gives each step a new identity, so this restarts.
    @State private var start = Date.now

    var body: some View {
        let choreography = Choreography(
            perch: perch,
            creatureCentre: creatureCentre,
            creatureHeight: creatureHeight,
            size: size
        )
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSince(start)
            let frame = reduceMotion
                ? choreography.stillFrame(at: time, step: step)
                : choreography.frame(at: time, step: step)
            scene(frame, choreography: choreography)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func scene(_ frame: Choreography.Frame, choreography: Choreography) -> some View {
        let canvas = CGSize(width: frame.canvasWidth, height: DiverPeek.canvasHeight(canvasWidth: frame.canvasWidth))
        // The single tap is from below; the double tap and the long press from the side.
        let touch = step == .tap ? choreography.touch : choreography.sideTouch
        return ZStack(alignment: .topLeading) {
            ForEach(Array(frame.rings.enumerated()), id: \.offset) { _, ring in
                Circle()
                    .stroke(Color.white.opacity(0.8 * (1 - ring)), lineWidth: 3)
                    .frame(width: 12 + ring * 70, height: 12 + ring * 70)
                    .position(touch)
            }
            if let press = frame.pressRing {
                // Held, not spreading away: it grows to its size and stays while the hand does.
                Circle()
                    .fill(Color.white.opacity(0.18 * press))
                    .stroke(Color.white.opacity(0.8 * press), lineWidth: 3)
                    .frame(width: 12 + press * 36, height: 12 + press * 36)
                    .position(touch)
            }

            ZStack(alignment: .topLeading) {
                diver(frame, parts: .arms, canvas: canvas)
                diver(frame, parts: .body, canvas: canvas)
            }
            .mask(alignment: .topLeading) {
                // Nothing of it below the panel's edge: it climbs out of the panel and back in.
                Rectangle().frame(width: size.width, height: max(0, perch.maxY))
            }
            .opacity(frame.diverOpacity)

            PretendDetailSheet(companionName: companionName)
                .frame(width: size.width, height: size.height + 120, alignment: .top)
                .offset(y: frame.sheetTop)
                .opacity(frame.sheetOpacity)

            // The arms again, over the sheet: only what hangs below its top edge.
            diver(frame, parts: .arms, canvas: canvas)
                .mask(alignment: .topLeading) {
                    Rectangle()
                        .frame(width: size.width, height: max(0, size.height - frame.sheetTop))
                        .offset(y: frame.sheetTop)
                }
                .opacity(frame.diverOpacity * frame.sheetOpacity)
        }
    }

    private func diver(_ frame: Choreography.Frame, parts: DiverView.Parts, canvas: CGSize) -> some View {
        DiverView(pose: frame.pose, expression: frame.expression, parts: parts)
            .frame(width: canvas.width, height: canvas.height)
            .offset(x: frame.diverOrigin.x, y: frame.diverOrigin.y)
    }

    // MARK: The choreography

    /// Where everything is at each moment of the demo, in the host's points.
    struct Choreography {

        // The demo plays in steps, the tank moving it from one to the next
        // (`TankFeature.DiverVisit.TapDemoStep`); the diver speaks between them. Each step's
        // times run from its own start.

        /// The single tap and the sheet, from leaving the perch to waiting at the companion's
        /// side for the double tap's line.
        static let tapDuration = 5.7
        static let swimOut = 0.0...1.2
        static let poke = 1.2...1.5
        static let rise = 1.55...2.25
        static let lift = 2.25...3.0
        // The grip and the push each last as long as the arms' swing to a new pose.
        static let grip = 3.05...3.65
        static let push = 3.65...4.25
        static let drop = 4.25...4.75
        /// Over to the companion's side, its own right arm reaching for it.
        static let toSide = 4.75...5.6

        /// The double tap: two quick pokes, the second landing at `doubleTapCue`, then the
        /// companion's reaction watched.
        static let doubleTapDuration = 1.8
        static let firstTap = 0.15...0.3
        static let secondTap = 0.4...0.55
        /// When the second poke lands, and the companion reacts as to the reader's.
        static let doubleTapCue = (secondTap.lowerBound + secondTap.upperBound) / 2

        /// The long press: in to the touch, held there, out again, and home to the perch.
        static let longPressDuration = 3.35
        static let pressIn = 0.1...0.3
        static let pressOut = 1.8...2.0
        static let swimHome = 2.15...longPressDuration
        /// While the hand holds the companion, its bubbles streaming as for the reader's.
        static let longPressCue = pressIn.upperBound...pressOut.lowerBound

        /// How long `step` plays before the tank moves the demo on; a step with a line takes
        /// as long as the line, which the tank times.
        static func duration(of step: Step) -> Double? {
            switch step {
            case .tap: tapDuration
            case .doubleTap: doubleTapDuration
            case .longPress: longPressDuration
            case .doubleTapLine, .longPressLine: nil
            }
        }

        /// The least the sheet carries the diver up once it has caught it.
        static let minimumLift: CGFloat = 90
        /// How far down the host the sheet's top edge settles once it has lifted the diver, at
        /// most: high, as a real sheet stands, with the diver still in the water below the sky.
        static let settledShare: CGFloat = 0.3
        /// How much bigger the diver is away from its perch: it grows as it swims out to the
        /// companion, so it reads as coming forward in the water, and shrinks back on the way home.
        static let travelScale: CGFloat = 1.35
        /// How far short of the touch the diver's hand stops before the poke closes the gap.
        static let approach = CGSize(width: 8, height: 12)
        /// The same from the companion's side, across.
        static let sideApproach: CGFloat = 10
        /// How big the diver is beside the companion, as a share of its perch frame's width:
        /// smaller than on the way out, so its body stays on screen with its arm reaching across
        /// to the companion's side on a phone.
        static let sideScale: CGFloat = 1.0

        typealias Step = TankFeature.DiverVisit.TapDemoStep

        let perch: CGRect
        let creatureCentre: CGPoint
        let creatureHeight: CGFloat
        let size: CGSize

        /// What is drawn at one moment.
        struct Frame: Equatable {
            var diverOrigin: CGPoint
            /// The diver's canvas width: the perch's at home, `travelScale` times it away.
            var canvasWidth: CGFloat
            var pose: DiverPose
            var expression: DiverExpression
            var diverOpacity: Double = 1
            /// The sheet's top edge; at or below the bottom of the host while it is away.
            var sheetTop: CGFloat
            var sheetOpacity: Double = 1
            /// How far each tap's ring has spread, 0 to 1, while it shows.
            var rings: [Double] = []
            /// How far the long press's ring has grown, 0 to 1, while the hand holds the companion.
            var pressRing: Double?
        }

        /// The diver's canvas width away from its perch, by the companion and on the sheet.
        var canvasWidth: CGFloat { perch.width * Self.travelScale }

        /// The diver's canvas width beside the companion.
        var sideCanvasWidth: CGFloat { perch.width * Self.sideScale }

        /// The diver's canvas width as drawn on its perch. The perch's frame is the canvas width
        /// by the height peeking over the edge, and the diver is fitted into that height, so it
        /// is drawn narrower than the frame, centred in it.
        var homeWidth: CGFloat { perch.height / DiverPeek.canvasHeight(canvasWidth: 1) }

        /// How far the sheet carries the diver up once it has caught it: to `settledShare` down
        /// the host, and never less than `minimumLift`.
        var lift: CGFloat { max(Self.minimumLift, catchLine - size.height * Self.settledShare) }

        /// How far the arms push the sheet down before it slides away: as far as the hands go
        /// down from `brace` to `press`, so they stay on its edge.
        var pushDepth: CGFloat {
            DiverReach.rightHand(canvasWidth: canvasWidth, pose: .press).y
                - DiverReach.rightHand(canvasWidth: canvasWidth, pose: .brace).y
        }

        /// Where the diver's hand touches the companion: on its lower body, a little to the
        /// trailing side of its middle, the side the diver comes from.
        var touch: CGPoint {
            CGPoint(x: creatureCentre.x + creatureHeight * 0.06, y: creatureCentre.y + creatureHeight * 0.12)
        }

        /// The perch: the drawn canvas's top-left as the diver rests.
        var home: CGPoint { CGPoint(x: perch.midX - homeWidth / 2, y: perch.minY) }

        /// The canvas's top-left with the reaching hand just short of the touch, kept on screen.
        var tapOrigin: CGPoint {
            let hand = DiverReach.rightHand(canvasWidth: canvasWidth, pose: .highFive)
            let x = touch.x - hand.x + Self.approach.width
            let y = touch.y - hand.y + Self.approach.height
            let canvasHeight = DiverPeek.canvasHeight(canvasWidth: canvasWidth)
            return CGPoint(
                x: min(max(x, -canvasWidth * 0.2), size.width - canvasWidth * 0.8),
                y: min(max(y, -canvasHeight * 0.1), perch.minY)
            )
        }

        /// Where the diver's hand touches the companion for the double tap and the long press:
        /// on its trailing flank, the side the diver reaches from.
        var sideTouch: CGPoint {
            CGPoint(x: creatureCentre.x + creatureHeight * 0.15, y: creatureCentre.y)
        }

        /// The canvas's top-left beside the companion, its own right hand (the left on screen)
        /// just short of the side touch, kept on screen.
        var sideOrigin: CGPoint {
            let width = sideCanvasWidth
            let hand = DiverReach.leftHand(canvasWidth: width, pose: .reach)
            let x = sideTouch.x - hand.x + Self.sideApproach
            let y = sideTouch.y - hand.y
            let canvasHeight = DiverPeek.canvasHeight(canvasWidth: width)
            return CGPoint(
                x: min(max(x, -width * 0.2), size.width - width * 0.8),
                y: min(max(y, -canvasHeight * 0.1), perch.minY)
            )
        }

        /// Waiting beside the companion, reaching for it, while the diver talks.
        var besideCompanion: Frame {
            Frame(diverOrigin: sideOrigin, canvasWidth: sideCanvasWidth, pose: .reach, expression: .happy, sheetTop: sheetAway)
        }

        /// Where the rising sheet's top edge meets the diver: under its arms as it waits by the
        /// companion.
        var catchLine: CGFloat { tapOrigin.y + DiverReach.socketY(canvasWidth: canvasWidth) }

        /// Below the host, where the sheet waits and goes back to.
        var sheetAway: CGFloat { size.height + 20 }

        /// What is drawn `time` seconds into `step`.
        func frame(at time: Double, step: Step) -> Frame {
            let t = max(time, 0)
            switch step {
            case .tap: return tapFrame(at: min(t, Self.tapDuration))
            case .doubleTapLine, .longPressLine: return besideCompanion
            case .doubleTap: return doubleTapFrame(at: min(t, Self.doubleTapDuration))
            case .longPress: return longPressFrame(at: min(t, Self.longPressDuration))
            }
        }

        private func tapFrame(at t: Double) -> Frame {
            var frame = Frame(
                diverOrigin: home,
                canvasWidth: canvasWidth,
                pose: .rest,
                expression: .happy,
                sheetTop: sheetAway
            )

            // The trip out, in a gentle arc, the reaching arm going up as it nears.
            if t < Self.poke.lowerBound {
                let p = Self.ease(Self.progress(t, Self.swimOut))
                frame.diverOrigin = Self.arc(from: home, to: tapOrigin, progress: p)
                frame.canvasWidth = Self.lerp(homeWidth, canvasWidth, p)
                frame.pose = t > 0.85 ? .highFive : .rest
                return frame
            }

            frame.diverOrigin = tapOrigin
            frame.pose = .highFive

            // The tap: in to the touch and back, a ring spreading from it.
            if t < Self.rise.lowerBound {
                let bump = sin(Self.progress(t, Self.poke) * .pi)
                frame.diverOrigin.x -= Self.approach.width * bump
                frame.diverOrigin.y -= Self.approach.height * bump
            }
            if t >= 1.33, t < 1.93 {
                frame.rings = [(t - 1.33) / 0.6]
            }

            // The sheet rising to catch it under the arms, the arms going down to hang on.
            if t < Self.lift.lowerBound {
                frame.sheetTop = Self.lerp(sheetAway, catchLine, Self.easeOut(Self.progress(t, Self.rise)))
                if t > 2.05 { frame.pose = .hang }
                return frame
            }

            frame.pose = .hang
            let lifted = lift * Self.easeOutBack(Self.progress(t, Self.lift))
            frame.diverOrigin.y -= lifted
            frame.sheetTop = catchLine - lifted
            frame.expression = t < 2.9 ? .amazed : .happy
            if t < Self.grip.lowerBound { return frame }

            // From here the body holds still, its armpits where the sheet settled; only the arms
            // and the sheet move.
            // The grip: the elbows rise up and out, the forearms bent down onto the edge.
            let settled = catchLine - lift
            frame.pose = .brace
            if t < Self.push.lowerBound { return frame }

            // The push: the arms push down and out, the elbows coming down as they straighten,
            // the sheet going down under the hands; then it slides away.
            frame.pose = .press
            frame.sheetTop = settled + pushDepth * Self.easeOut(Self.progress(t, Self.push))
            if t < Self.drop.lowerBound { return frame }
            frame.expression = .cheering
            frame.sheetTop = Self.lerp(settled + pushDepth, sheetAway, Self.easeIn(Self.progress(t, Self.drop)))
            if t < Self.toSide.lowerBound { return frame }
            // Arrived: exactly where the lines are said.
            if t >= Self.toSide.upperBound { return besideCompanion }

            // Over to the companion's side, reaching for it, to show what else a touch does.
            frame.sheetTop = sheetAway
            frame.expression = .happy
            frame.pose = .reach
            let onSheet = CGPoint(x: tapOrigin.x, y: tapOrigin.y - lift)
            let p = Self.ease(Self.progress(t, Self.toSide))
            frame.diverOrigin = Self.arc(from: onSheet, to: sideOrigin, progress: p)
            frame.canvasWidth = Self.lerp(canvasWidth, sideCanvasWidth, p)
            return frame
        }

        /// The double tap from the companion's side: two quick pokes, a ring spreading from
        /// each, then the companion's reaction, the diver delighted.
        private func doubleTapFrame(at t: Double) -> Frame {
            var frame = besideCompanion
            let pokes = [Self.firstTap, Self.secondTap].map { sin(Self.progress(t, $0) * .pi) }.reduce(0, +)
            frame.diverOrigin.x -= Self.sideApproach * pokes
            frame.rings = [Self.firstTap, Self.secondTap].compactMap { tap in
                let landed = (tap.lowerBound + tap.upperBound) / 2
                return t >= landed && t < landed + 0.6 ? (t - landed) / 0.6 : nil
            }
            if t > Self.doubleTapCue { frame.expression = .amazed }
            return frame
        }

        /// The long press from the companion's side: in to the touch and held there, a ring held
        /// under the hand while the bubbles stream, out again, and home in a gentle arc, sinking
        /// back behind the panel's edge.
        private func longPressFrame(at t: Double) -> Frame {
            var frame = besideCompanion
            let pressed = Self.easeOut(Self.progress(t, Self.pressIn)) * (1 - Self.ease(Self.progress(t, Self.pressOut)))
            frame.diverOrigin.x -= Self.sideApproach * pressed
            if pressed > 0 { frame.pressRing = pressed }
            if Self.longPressCue.contains(t) { frame.expression = .cheering }
            if t < Self.swimHome.lowerBound { return frame }

            frame.pose = .rest
            frame.expression = .happy
            frame.pressRing = nil
            let p = Self.ease(Self.progress(t, Self.swimHome))
            frame.diverOrigin = Self.arc(from: sideOrigin, to: home, progress: p)
            frame.canvasWidth = Self.lerp(sideCanvasWidth, homeWidth, p)
            return frame
        }

        /// Reduce Motion's demo, `time` seconds into `step`: the diver on its perch cross-fades
        /// into the diver hanging on the sheet, which holds until the sheet would go; then into
        /// the diver beside the companion, its hand on it for the two touches (the companion
        /// still reacts; the scene draws no bubble stream under Reduce Motion); then back onto its
        /// perch.
        func stillFrame(at time: Double, step: Step) -> Frame {
            let t = max(time, 0)
            let fade = 0.4
            let perch = Frame(diverOrigin: home, canvasWidth: homeWidth, pose: .rest, expression: .happy, sheetTop: sheetAway)
            let hanging = Frame(
                diverOrigin: CGPoint(x: tapOrigin.x, y: tapOrigin.y - lift),
                canvasWidth: canvasWidth,
                pose: .hang,
                expression: .happy,
                sheetTop: catchLine - lift
            )
            var touching = besideCompanion
            touching.diverOrigin.x -= Self.sideApproach
            switch step {
            case .tap:
                if t < fade { return Self.crossFade(perch, hanging, t / fade) }
                if t < Self.drop.lowerBound { return hanging }
                return Self.crossFade(hanging, besideCompanion, min(1, (t - Self.drop.lowerBound) / fade))
            case .doubleTapLine, .longPressLine:
                return besideCompanion
            case .doubleTap:
                return touching
            case .longPress:
                let end = Self.longPressDuration
                if t < end - fade { return touching }
                return Self.crossFade(touching, perch, min(1, (t - end + fade) / fade))
            }
        }

        /// `from` fading out over the first half of `p`, then `to` fading in over the second,
        /// the sheet fading with the diver it holds.
        static func crossFade(_ from: Frame, _ to: Frame, _ p: Double) -> Frame {
            var frame = p < 0.5 ? from : to
            let opacity = p < 0.5 ? 1 - p * 2 : p * 2 - 1
            frame.diverOpacity = opacity
            frame.sheetOpacity = opacity
            return frame
        }

        // MARK: Easing

        static func progress(_ t: Double, _ range: ClosedRange<Double>) -> Double {
            min(max((t - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
        }

        static func ease(_ p: Double) -> Double { p * p * (3 - 2 * p) }
        static func easeOut(_ p: Double) -> Double { 1 - (1 - p) * (1 - p) }
        static func easeIn(_ p: Double) -> Double { p * p }
        /// Out past the end a little, then back to it.
        static func easeOutBack(_ p: Double) -> Double {
            let c = 1.6
            let q = p - 1
            return 1 + (c + 1) * q * q * q + c * q * q
        }

        static func lerp(_ a: CGFloat, _ b: CGFloat, _ p: Double) -> CGFloat { a + (b - a) * p }

        /// From `a` to `b`, rising a little above the straight line on the way.
        static func arc(from a: CGPoint, to b: CGPoint, progress p: Double) -> CGPoint {
            CGPoint(x: lerp(a.x, b.x, p), y: lerp(a.y, b.y, p) - 40 * sin(p * .pi))
        }
    }
}

// MARK: - The pretend sheet

/// A sketch of the creature's detail sheet for the demo: a rounded sheet with a close button, a
/// picture well, the companion's name in its field and soft bars where the facts would be. It
/// says nothing else, so it needs no words of its own.
private struct PretendDetailSheet: View {

    let companionName: String

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Capsule().fill(.quaternary).frame(width: 120, height: 14)
                HStack {
                    Spacer()
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(.quaternary))
                }
            }
            RoundedRectangle(cornerRadius: 20).fill(.quaternary).frame(height: 170)
            RoundedRectangle(cornerRadius: 16)
                .fill(.quaternary)
                .frame(height: 64)
                .overlay {
                    Text(verbatim: companionName)
                        .font(.title.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 16)
                }
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 16).fill(.quaternary).frame(height: 80)
                RoundedRectangle(cornerRadius: 16).fill(.quaternary).frame(height: 80)
            }
            ForEach(0..<3, id: \.self) { _ in
                Capsule().fill(.quaternary).frame(height: 12)
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 36, topTrailingRadius: 36, style: .continuous)
                .fill(.background.secondary)
                .shadow(color: .black.opacity(0.3), radius: 20, y: -4)
        )
    }
}
