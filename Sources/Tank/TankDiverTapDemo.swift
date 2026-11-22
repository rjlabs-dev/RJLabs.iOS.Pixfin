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
                    perch: proxy[perch],
                    creatureCentre: CGPoint(x: proxy.size.width / 2, y: centreY - origin.y),
                    creatureHeight: store.simulation.creatureDisplayHeight,
                    companionName: tank.companionName,
                    size: proxy.size,
                    reduceMotion: store.reduceMotion
                )
                // A new demo starts from its first frame.
                .id(visit.id)
            }
        }
        // To the screen's bottom edge, which the pretend sheet rises from.
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - The demo

/// The diving buddy showing that one tap on the companion opens its details, without opening
/// them: it climbs off its perch over the steps panel and swims up to the companion, taps it
/// (a ring spreads from the touch), and a pretend sheet - a sketch of the creature's detail
/// sheet, its name in it - rises from the bottom of the screen, catches the diver under the
/// arms and lifts it a little. The diver hangs on the sheet's top edge, its body behind the
/// sheet and its arms draped over the front, then, its body holding still, raises its elbows up
/// and out with its forearms bent down onto the edge and pushes the sheet down and off,
/// straightening its arms; it lets go and swims home to its perch.
///
/// Drawn from the time since it appeared alone (`Choreography`), so a frame is a pure function
/// of the time. The diver is drawn in two parts around the sheet: its arms under the body as
/// usual, and again over the sheet below its top edge, so they pass in front of the sheet while
/// the body stays behind it. Both are cut off below the perch's edge, so the diver climbs out of
/// and sinks back into the panel as it does at rest.
///
/// **Reduce Motion:** no swim, lift or slide. The diver on its perch cross-fades into the
/// diver hanging on the sheet, which holds, then cross-fades back.
struct TankDiverTapDemo: View {

    let perch: CGRect
    let creatureCentre: CGPoint
    let creatureHeight: CGFloat
    let companionName: String
    let size: CGSize
    let reduceMotion: Bool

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
            let frame = reduceMotion ? choreography.stillFrame(at: time) : choreography.frame(at: time)
            scene(frame, choreography: choreography)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func scene(_ frame: Choreography.Frame, choreography: Choreography) -> some View {
        let canvas = CGSize(width: frame.canvasWidth, height: DiverPeek.canvasHeight(canvasWidth: frame.canvasWidth))
        return ZStack(alignment: .topLeading) {
            if let ring = frame.ring {
                Circle()
                    .stroke(Color.white.opacity(0.8 * (1 - ring)), lineWidth: 3)
                    .frame(width: 12 + ring * 70, height: 12 + ring * 70)
                    .position(choreography.touch)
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

        /// The whole demo, from leaving the perch to being back on it.
        static let duration = 6.0

        // When each beat starts and ends, in seconds.
        static let swimOut = 0.0...1.2
        static let poke = 1.2...1.5
        static let rise = 1.55...2.25
        static let lift = 2.25...3.0
        // The grip and the push each last as long as the arms' swing to a new pose.
        static let grip = 3.05...3.65
        static let push = 3.65...4.25
        static let drop = 4.25...4.75
        static let swimHome = 4.8...duration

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
            /// How far the tap's ring has spread, 0 to 1, while it shows.
            var ring: Double?
        }

        /// The diver's canvas width away from its perch, by the companion and on the sheet.
        var canvasWidth: CGFloat { perch.width * Self.travelScale }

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

        /// Where the rising sheet's top edge meets the diver: under its arms as it waits by the
        /// companion.
        var catchLine: CGFloat { tapOrigin.y + DiverReach.socketY(canvasWidth: canvasWidth) }

        /// Below the host, where the sheet waits and goes back to.
        var sheetAway: CGFloat { size.height + 20 }

        func frame(at time: Double) -> Frame {
            let t = min(max(time, 0), Self.duration)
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
                frame.ring = (t - 1.33) / 0.6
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
            if t < Self.swimHome.lowerBound { return frame }

            // Home again, in a gentle arc, sinking back behind the panel's edge.
            let away = frame.diverOrigin
            frame.pose = .rest
            frame.expression = .happy
            frame.sheetTop = sheetAway
            let p = Self.ease(Self.progress(t, Self.swimHome))
            frame.diverOrigin = Self.arc(from: away, to: home, progress: p)
            frame.canvasWidth = Self.lerp(canvasWidth, homeWidth, p)
            return frame
        }

        /// Reduce Motion's demo: the diver on its perch cross-fades into the diver hanging on
        /// the sheet at its height, which holds, then cross-fades back.
        func stillFrame(at time: Double) -> Frame {
            let t = min(max(time, 0), Self.duration)
            let fade = 0.4
            let shown = min(1, t / fade, (Self.duration - fade - t) / fade)
            let hanging = max(0, shown)
            if hanging < 0.5 {
                return Frame(
                    diverOrigin: home,
                    canvasWidth: homeWidth,
                    pose: .rest,
                    expression: .happy,
                    diverOpacity: 1 - hanging * 2,
                    sheetTop: catchLine - lift,
                    sheetOpacity: hanging
                )
            }
            var origin = tapOrigin
            origin.y -= lift
            return Frame(
                diverOrigin: origin,
                canvasWidth: canvasWidth,
                pose: .hang,
                expression: .happy,
                diverOpacity: hanging * 2 - 1,
                sheetTop: catchLine - lift,
                sheetOpacity: hanging
            )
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
