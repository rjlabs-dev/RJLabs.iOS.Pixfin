import ComposableArchitecture
import Diver
import Models
import SharedUI
import SwiftUI

// MARK: - Where the perch and the camera are

/// What the creature-tap demo reads off the tank: the resting diver's frame (the part of its
/// canvas shown above the edge it peeks over, so the canvas's top-left is its origin and the edge
/// its bottom), reported by `TankDiverVisitView`, which the demo takes the diver from and brings
/// it back to; and the memory button's, reported by the tank's top chrome, which the diver taps.
struct DiverTapDemoAnchors {
    var perch: Anchor<CGRect>?
    var camera: Anchor<CGRect>?

    init(perch: Anchor<CGRect>? = nil, camera: Anchor<CGRect>? = nil) {
        self.perch = perch
        self.camera = camera
    }
}

struct DiverTapDemoAnchorsKey: PreferenceKey {

    /// Computed rather than stored, so the key needs no `Sendable` storage.
    static var defaultValue: DiverTapDemoAnchors { DiverTapDemoAnchors() }

    /// One diver and one memory button on a tank, so the first of each reported is the one.
    static func reduce(value: inout DiverTapDemoAnchors, nextValue: () -> DiverTapDemoAnchors) {
        let next = nextValue()
        value.perch = value.perch ?? next.perch
        value.camera = value.camera ?? next.camera
    }
}

// MARK: - The host

/// Lays the creature-tap demo over the whole tank while the buddy's visit is demonstrating,
/// resolving the perch and the creature into its own space. Draws nothing the rest of the time,
/// and nothing where the creature scenes are switched off (the snapshot suites).
struct TankDiverTapDemoHost: View {

    let store: StoreOf<TankFeature>
    let anchors: DiverTapDemoAnchors

    @Environment(\.pixfinCreatureScenesEnabled) private var scenesEnabled

    var body: some View {
        GeometryReader { proxy in
            if
                scenesEnabled,
                let visit = store.diverVisit,
                visit.phase == .demonstrating,
                let perch = anchors.perch,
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
                    camera: anchors.camera.map { proxy[$0] }.map { CGPoint(x: $0.midX, y: $0.midY) },
                    cameraFromPerch: visit.tapDemoCameraFromPerch,
                    panelCentreX: store.simulation.panelCenterX.map { $0 - origin.x },
                    companionName: tank.companionName,
                    memoryCard: PretendMemoryCard.Content(
                        scene: visit.memoryCardScene,
                        theme: tank.companionSpecies.theme,
                        steps: store.dailyWalk?.steps
                    ),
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
/// ring held under the hand), which sets its bubbles streaming until the hand lets go. Then,
/// after saying so, it swims up to the tank's camera button and taps it: a pretend memory card -
/// a sketch of a shared memory's card, a park in its picture - comes up, the diver jumps into the
/// park and strikes a pose, a flash takes the picture with a shutter's click, the diver jumps
/// back out straight home to its perch (leaving the park as it was), and the card fades away. The
/// reactions and the bubbles are the scene's own, cued by the tank at `doubleTapCue` and
/// `longPressCue`; the shutter is cued at `flashCue`. Where the tank shows no camera button the
/// diver swims home after the long press (`swimHome`).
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
/// **Reduce Motion:** no swim, lift, jump or slide. The diver cross-fades from its perch to
/// hanging on the sheet, to beside the companion with its hand on it, to under the camera
/// button, into the card's picture (the card fading in and out, the flash softer), and back to
/// its perch.
struct TankDiverTapDemo: View {

    let step: Choreography.Step
    let perch: CGRect
    let creatureCentre: CGPoint
    let creatureHeight: CGFloat
    let camera: CGPoint?
    /// Whether the camera step leaves from the perch: a demo cut off earlier picking up there.
    var cameraFromPerch: Bool = false
    let panelCentreX: CGFloat?
    let companionName: String
    let memoryCard: PretendMemoryCard.Content
    let size: CGSize
    let reduceMotion: Bool

    /// When the step began: the host gives each step a new identity, so this restarts.
    @State private var start = Date.now

    var body: some View {
        let choreography = Choreography(
            perch: perch,
            creatureCentre: creatureCentre,
            creatureHeight: creatureHeight,
            camera: camera,
            cameraFromPerch: cameraFromPerch,
            panelCentreX: panelCentreX,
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
        // The single tap is from below; the double tap and the long press from the side; the
        // camera's tap on the button.
        let touch = switch step {
        case .tap: choreography.touch
        case .memory: choreography.cameraPoint
        default: choreography.sideTouch
        }
        let card = choreography.cardRect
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

            if frame.cardOpacity > 0 {
                memoryCardLayer(frame, choreography: choreography)
                    .scaleEffect(
                        frame.cardScale,
                        anchor: UnitPoint(x: card.midX / max(size.width, 1), y: card.midY / max(size.height, 1))
                    )
                    .opacity(frame.cardOpacity)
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

            // The camera's flash, over everything.
            if frame.flash > 0 {
                Color.white
                    .opacity(frame.flash)
                    .frame(width: size.width, height: size.height)
            }
        }
    }

    /// The pretend memory card, at its place on the tank.
    private func memoryCardLayer(_ frame: Choreography.Frame, choreography: Choreography) -> some View {
        let card = choreography.cardRect
        return PretendMemoryCard(content: memoryCard, cardWidth: card.width)
            .frame(width: card.width, height: card.height)
            .offset(x: card.minX, y: card.minY)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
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

        /// The long press: in to the touch, held there, and out again, beside the companion.
        static let longPressDuration = 2.15
        static let pressIn = 0.1...0.3
        static let pressOut = 1.8...2.0
        /// While the hand holds the companion, its bubbles streaming as for the reader's.
        static let longPressCue = pressIn.upperBound...pressOut.lowerBound

        /// The camera: up to the button and a tap on it, the card up, into its picture, the
        /// flash, out again, the card away, and home to the perch.
        static let memoryDuration = 6.6
        static let toCamera = 0.0...1.3
        static let cameraPoke = 1.3...1.6
        static let cardIn = 1.65...2.15
        static let jumpIn = 2.35...3.15
        /// When the flash takes the picture, and the shutter sounds.
        static let flashCue = 3.55
        static let flash = flashCue...(flashCue + 0.5)
        /// The diver holds its pose in the picture a while after the flash, so the card can be
        /// looked at, then jumps straight out of it home to its perch.
        static let jumpOut = 5.55...memoryDuration
        static let cardOut = 6.05...memoryDuration

        /// Home from the companion's side, where the tank shows no camera.
        static let swimHomeDuration = 1.35
        static let swimHomeTrip = 0.15...swimHomeDuration

        /// Off the perch to the companion's side, the way home played backwards: a demo cut off
        /// earlier picking up at the double tap or the long press.
        static let swimOutDuration = 1.35
        static let swimOutTrip = 0.0...1.2

        /// How long `step` plays before the tank moves the demo on; a step with a line takes
        /// as long as the line, which the tank times.
        static func duration(of step: Step) -> Double? {
            switch step {
            case .tap: tapDuration
            case .doubleTap: doubleTapDuration
            case .longPress: longPressDuration
            case .memory: memoryDuration
            case .swimHome: swimHomeDuration
            case .swimOut: swimOutDuration
            case .doubleTapLine, .longPressLine, .memoryLine: nil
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
        /// The memory button's centre; `nil` where it was not measured, which stands it at the
        /// top trailing corner of the water.
        let camera: CGPoint?
        /// Whether the camera step leaves from the perch rather than the companion's side.
        let cameraFromPerch: Bool
        /// The steps panel's middle, across: where the memory card is centred. `nil` where it was
        /// not measured, which centres the card on the host.
        let panelCentreX: CGFloat?
        let size: CGSize

        init(
            perch: CGRect,
            creatureCentre: CGPoint,
            creatureHeight: CGFloat,
            camera: CGPoint? = nil,
            cameraFromPerch: Bool = false,
            panelCentreX: CGFloat? = nil,
            size: CGSize
        ) {
            self.perch = perch
            self.creatureCentre = creatureCentre
            self.creatureHeight = creatureHeight
            self.camera = camera
            self.cameraFromPerch = cameraFromPerch
            self.panelCentreX = panelCentreX
            self.size = size
        }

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
            /// The pretend memory card: how much of it shows, and its size around its centre.
            var cardOpacity: Double = 0
            var cardScale: CGFloat = 1
            /// How bright the camera's flash is over everything, 0 to 1.
            var flash: Double = 0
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

        // MARK: The camera and the card

        /// The memory button's centre, or where it stands when it was not measured.
        var cameraPoint: CGPoint { camera ?? CGPoint(x: size.width - 48, y: size.height * 0.2) }

        /// The canvas's top-left under the memory button, its reaching hand just short of it,
        /// kept on screen.
        var cameraOrigin: CGPoint {
            let width = sideCanvasWidth
            let hand = DiverReach.rightHand(canvasWidth: width, pose: .highFive)
            let x = cameraPoint.x - hand.x + Self.approach.width
            let y = cameraPoint.y - hand.y + Self.approach.height
            let canvasHeight = DiverPeek.canvasHeight(canvasWidth: width)
            return CGPoint(
                x: min(max(x, -width * 0.2), size.width - width * 0.8),
                y: min(max(y, -canvasHeight * 0.1), perch.minY)
            )
        }

        /// Under the memory button, reaching up to it.
        var atCamera: Frame {
            Frame(diverOrigin: cameraOrigin, canvasWidth: sideCanvasWidth, pose: .highFive, expression: .happy, sheetTop: sheetAway)
        }

        /// The card's frame: a shared memory's 4:5, as wide as a phone allows (at most 300 pt),
        /// centred over the steps panel, in the water between the memory button and it, smaller
        /// where that is short.
        ///
        /// On a wide screen (an iPad, an open iPhone Duo) it grows as the tank's diver does
        /// (`DiverSizing`, the tank's share and cap). Wherever it clears the button sideways (a
        /// wide screen, a folded Duo) it starts level with the button's top rather than under it
        /// and reaches down to the panel's edge through the empty perch, so the card has the height
        /// to grow into; so does a wide screen's card that does not clear it. Centred on the steps
        /// panel, kept on screen.
        var cardRect: CGRect {
            let phoneWidth = min(size.width - 80, 300)
            let wantedWidth = DiverSizing.canvasWidth(
                phoneWidth: phoneWidth,
                pageWidth: size.width,
                share: DiverSizing.tankPageShare,
                maxWidth: DiverSizing.tankMaxWidth
            )
            let wide = wantedWidth > phoneWidth
            let centreX = panelCentreX ?? size.width / 2
            // A folded iPhone Duo stands the button in the tab bar's column, beside the tank
            // rather than over it, so the card clears it sideways there too.
            let clearsCamera = centreX + wantedWidth / 2 + 12 < cameraPoint.x - 27
            let top = clearsCamera ? cameraPoint.y - 27 : cameraPoint.y + 44
            // The perch is empty while the card is up (the diver is at the button or in the
            // picture), so where the card needs the room (a wide tank, whose diver is drawn big,
            // or a button standing low beside the tank) it may reach down to the panel's edge,
            // the perch's foot; it is fading by the time the diver lands home.
            let bottom = wide || clearsCamera ? perch.maxY : perch.minY
            let available = max(160, bottom - 24 - top)
            var width = wantedWidth
            var height = width * 1.25
            if height > available {
                height = available
                width = height / 1.25
            }
            let x = min(max(centreX - width / 2, 16), size.width - 16 - width)
            return CGRect(x: x, y: top + (available - height) / 2, width: width, height: height)
        }

        /// The picture's frame on the card (`PretendMemoryCard`'s layout).
        var photoRect: CGRect { PretendMemoryCard.photoRect(in: cardRect) }

        /// The diver's canvas width in the picture: as big as fits, standing in the park.
        var photoDiverWidth: CGFloat {
            let aspect = DiverPeek.canvasHeight(canvasWidth: 1)
            return min(photoRect.width * 0.5, photoRect.height * 0.85 / aspect)
        }

        /// The canvas's top-left in the picture: a little right of its middle, on the grass.
        var photoDiverOrigin: CGPoint {
            let width = photoDiverWidth
            let height = DiverPeek.canvasHeight(canvasWidth: width)
            return CGPoint(
                x: photoRect.midX - width / 2 + photoRect.width * 0.12,
                y: photoRect.maxY - height - photoRect.height * 0.02
            )
        }

        /// In the picture, arms up for it.
        var inPhoto: Frame {
            Frame(
                diverOrigin: photoDiverOrigin,
                canvasWidth: photoDiverWidth,
                pose: .raised,
                expression: .cheering,
                sheetTop: sheetAway,
                cardOpacity: 1
            )
        }


        /// What is drawn `time` seconds into `step`.
        func frame(at time: Double, step: Step) -> Frame {
            let t = max(time, 0)
            switch step {
            case .tap: return tapFrame(at: min(t, Self.tapDuration))
            case .doubleTapLine, .longPressLine: return besideCompanion
            case .doubleTap: return doubleTapFrame(at: min(t, Self.doubleTapDuration))
            case .longPress: return longPressFrame(at: min(t, Self.longPressDuration))
            case .memoryLine: return besideCompanion
            case .memory: return memoryFrame(at: min(t, Self.memoryDuration))
            case .swimHome: return swimHomeFrame(at: min(t, Self.swimHomeDuration))
            case .swimOut: return swimOutFrame(at: min(t, Self.swimOutDuration))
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
        /// under the hand while the bubbles stream, and out again.
        private func longPressFrame(at t: Double) -> Frame {
            var frame = besideCompanion
            let pressed = Self.easeOut(Self.progress(t, Self.pressIn)) * (1 - Self.ease(Self.progress(t, Self.pressOut)))
            frame.diverOrigin.x -= Self.sideApproach * pressed
            if pressed > 0 { frame.pressRing = pressed }
            if Self.longPressCue.contains(t) { frame.expression = .cheering }
            return frame
        }

        /// Home from `from` (a canvas `width` wide) in a gentle arc, `p` of the way, shrinking
        /// to its perch size and sinking back behind the panel's edge.
        private func homeward(from: CGPoint, width: CGFloat, progress p: Double, height: CGFloat = 40) -> Frame {
            let eased = Self.ease(p)
            return Frame(
                diverOrigin: Self.arc(from: from, to: home, progress: eased, height: height),
                canvasWidth: Self.lerp(width, homeWidth, eased),
                pose: .rest,
                expression: .happy,
                sheetTop: sheetAway
            )
        }

        /// Home from the companion's side, where the tank shows no camera.
        private func swimHomeFrame(at t: Double) -> Frame {
            if t < Self.swimHomeTrip.lowerBound { return besideCompanion }
            return homeward(from: sideOrigin, width: sideCanvasWidth, progress: Self.progress(t, Self.swimHomeTrip))
        }

        /// Off the perch to the companion's side in a gentle arc, growing to its size there and
        /// reaching for the companion as it arrives.
        private func swimOutFrame(at t: Double) -> Frame {
            if t >= Self.swimOutTrip.upperBound { return besideCompanion }
            let p = Self.ease(Self.progress(t, Self.swimOutTrip))
            return Frame(
                diverOrigin: Self.arc(from: home, to: sideOrigin, progress: p),
                canvasWidth: Self.lerp(homeWidth, sideCanvasWidth, p),
                pose: t > 0.85 ? .reach : .rest,
                expression: .happy,
                sheetTop: sheetAway
            )
        }

        /// On the perch, as the diver rests.
        var onPerch: Frame {
            Frame(diverOrigin: home, canvasWidth: homeWidth, pose: .rest, expression: .happy, sheetTop: sheetAway)
        }

        /// The camera: up to the memory button in an arc and a tap on it, a ring spreading from
        /// it; the card comes up; the diver jumps into its picture, arms up; the flash takes it;
        /// the diver jumps back out straight home to its perch, the card fading away.
        private func memoryFrame(at t: Double) -> Frame {
            var frame = cameraFromPerch ? onPerch : besideCompanion
            frame.pose = .rest

            // Up to the button, reaching up for it as it nears: from the companion's side, or
            // from the perch, growing to its size away from it.
            if t < Self.cameraPoke.lowerBound {
                let p = Self.ease(Self.progress(t, Self.toCamera))
                frame.diverOrigin = Self.arc(from: cameraFromPerch ? home : sideOrigin, to: cameraOrigin, progress: p)
                if cameraFromPerch { frame.canvasWidth = Self.lerp(homeWidth, sideCanvasWidth, p) }
                frame.pose = t > 0.9 ? .highFive : .rest
                return frame
            }

            // The tap, and the card coming up behind it.
            if t < Self.jumpIn.lowerBound {
                frame = atCamera
                let bump = sin(Self.progress(t, Self.cameraPoke) * .pi)
                frame.diverOrigin.x -= Self.approach.width * bump
                frame.diverOrigin.y -= Self.approach.height * bump
                if t >= 1.43, t < 2.03 { frame.rings = [(t - 1.43) / 0.6] }
                let p = Self.progress(t, Self.cardIn)
                frame.cardOpacity = Self.easeOut(p)
                frame.cardScale = Self.lerp(0.85, 1, Self.easeOutBack(p))
                if t > Self.cardIn.lowerBound { frame.expression = .amazed }
                return frame
            }

            // Into the picture, a high arc, shrinking to fit the park; arms up as it lands.
            if t < Self.jumpOut.lowerBound {
                if t >= Self.jumpIn.upperBound {
                    frame = inPhoto
                } else {
                    let p = Self.ease(Self.progress(t, Self.jumpIn))
                    frame = atCamera
                    frame.cardOpacity = 1
                    frame.diverOrigin = Self.arc(from: cameraOrigin, to: photoDiverOrigin, progress: p, height: 90)
                    frame.canvasWidth = Self.lerp(sideCanvasWidth, photoDiverWidth, p)
                    frame.pose = p > 0.8 ? .raised : .rest
                }
                frame.flash = Self.flashAmount(at: t)
                if t >= Self.flash.upperBound { frame.expression = .happy }
                return frame
            }

            // Out of the picture in one jump, straight home to its perch at its perch size, the
            // card fading away behind it.
            var homeFrame = homeward(from: photoDiverOrigin, width: photoDiverWidth, progress: Self.progress(t, Self.jumpOut), height: 70)
            homeFrame.cardOpacity = 1 - Self.ease(Self.progress(t, Self.cardOut))
            return homeFrame
        }

        /// The flash at `t`: up at once, then fading out.
        static func flashAmount(at t: Double) -> Double {
            guard flash.contains(t) else { return 0 }
            let p = progress(t, flash)
            return 0.9 * (p < 0.08 ? p / 0.08 : 1 - easeOut((p - 0.08) / 0.92))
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
                return touching
            case .memoryLine:
                return besideCompanion
            case .swimHome:
                return Self.crossFade(besideCompanion, perch, min(1, t / fade))
            case .swimOut:
                return Self.crossFade(perch, besideCompanion, min(1, t / fade))
            case .memory:
                var frame: Frame
                let pictured = inPhoto
                let start = cameraFromPerch ? perch : besideCompanion
                if t < Self.jumpIn.lowerBound {
                    frame = t < fade ? Self.crossFade(start, atCamera, t / fade) : atCamera
                } else if t < Self.jumpOut.lowerBound {
                    let p = min(1, (t - Self.jumpIn.lowerBound) / fade)
                    frame = Self.crossFade(atCamera, pictured, p)
                } else {
                    frame = Self.crossFade(pictured, perch, min(1, (t - Self.jumpOut.lowerBound) / fade))
                }
                // The card fades in and out on its own, at its size; the flash is softer.
                frame.cardScale = 1
                frame.cardOpacity = Self.progress(t, Self.cardIn) * (1 - Self.progress(t, Self.cardOut))
                frame.flash = Self.flashAmount(at: t) * 0.5
                return frame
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
        static func arc(from a: CGPoint, to b: CGPoint, progress p: Double, height: CGFloat = 40) -> CGPoint {
            CGPoint(x: lerp(a.x, b.x, p), y: lerp(a.y, b.y, p) - height * sin(p * .pi))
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

// MARK: - The pretend memory card

/// A sketch of a shared memory's card (`MemoryShareCard`) for the demo's camera: on the tank's
/// water, the walking figure and today's steps where the card's headline is, a park in the
/// picture, a soft bar where the reader's line would be, and today's date beside the wordmark.
/// It says nothing else, so it needs no words of its own; the diver is drawn into its picture by
/// the demo.
struct PretendMemoryCard: View {

    /// What the card is drawn from.
    struct Content: Equatable {
        /// The tank's journey at the creature's stage, as a shared memory's water; `nil` falls
        /// back to the theme's.
        var scene: JourneyScene?
        var theme: SpeciesTheme
        /// Today's steps, or `nil` while there are none to show, which leaves a soft bar.
        var steps: Int?
    }

    let content: Content
    let cardWidth: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    // The layout, in shares of the card's width, which `photoRect(in:)` follows.
    private nonisolated static let paddingShare: CGFloat = 0.06
    private nonisolated static let headerShare: CGFloat = 0.1
    private nonisolated static let gapShare: CGFloat = 0.035
    private nonisolated static let footerShare: CGFloat = 0.14

    /// The picture's frame in a card filling `card`. Nonisolated, like the constants it reads, so
    /// the demo's choreography (not on the main actor) can lay the diver into it.
    nonisolated static func photoRect(in card: CGRect) -> CGRect {
        let w = card.width
        let top = (paddingShare + headerShare + gapShare) * w
        let bottom = (gapShare + footerShare + paddingShare) * w
        return CGRect(
            x: card.minX + paddingShare * w,
            y: card.minY + top,
            width: w * (1 - 2 * paddingShare),
            height: max(0, card.height - top - bottom)
        )
    }

    nonisolated static func photoCornerRadius(cardWidth: CGFloat) -> CGFloat { cardWidth * 0.06 }

    private var ink: ShareCardInk {
        ShareCardInk.resolve(scene: content.scene, theme: content.theme, colorScheme: colorScheme)
    }

    var body: some View {
        let w = cardWidth
        VStack(alignment: .leading, spacing: Self.gapShare * w) {
            header
                .frame(height: Self.headerShare * w, alignment: .leading)
            PretendParkPicture()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: Self.photoCornerRadius(cardWidth: w), style: .continuous))
            footer
                .frame(height: Self.footerShare * w, alignment: .top)
        }
        .padding(Self.paddingShare * w)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ShareWaterBackdrop(scene: content.scene, theme: content.theme, showsParticles: false))
        .clipShape(RoundedRectangle(cornerRadius: w * 0.08, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 6)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: cardWidth * 0.025) {
            Image(systemName: "figure.walk")
                .font(.system(size: cardWidth * 0.065, weight: .bold))
            if let steps = content.steps, steps > 0 {
                Text(steps, format: .number)
                    .font(.system(size: cardWidth * 0.08, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
            } else {
                Capsule().fill(ink.tier(0.35)).frame(width: cardWidth * 0.3, height: cardWidth * 0.04)
            }
        }
        .foregroundStyle(ink.tier())
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: cardWidth * 0.025) {
            Capsule().fill(ink.tier(0.35)).frame(width: cardWidth * 0.55, height: cardWidth * 0.035)
            HStack(alignment: .firstTextBaseline) {
                Text(Date.now, format: .dateTime.day().month(.wide).year())
                    .font(.system(size: cardWidth * 0.045, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink.tier(0.85))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(verbatim: "Pixfin")
                    .font(.system(size: cardWidth * 0.042, weight: .semibold, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(ink.wordmark)
            }
        }
    }
}

/// The pretend card's picture: a park on a sunny day - a sky with the sun and a cloud, a far
/// hill, two trees, the grass and a path winding off into it. Drawn in the light appearance
/// whatever the app's, as a photo would be.
private struct PretendParkPicture: View {

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let rect = CGRect(origin: .zero, size: size)

            context.fill(Path(rect), with: .color(.white))
            context.fill(
                Path(rect),
                with: .linearGradient(
                    Gradient(colors: [Color.cyan.opacity(0.75), Color.cyan.opacity(0.25)]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: h * 0.7)
                )
            )

            // The sun and a cloud.
            context.fill(
                Path(ellipseIn: CGRect(x: w * 0.12, y: h * 0.1, width: w * 0.17, height: w * 0.17)),
                with: .color(.yellow)
            )
            for (x, y, r) in [(0.58, 0.18, 0.07), (0.66, 0.15, 0.09), (0.75, 0.19, 0.065)] {
                context.fill(
                    Path(ellipseIn: CGRect(x: w * (x - r), y: h * y - w * r * 0.7, width: w * r * 2, height: w * r * 1.4)),
                    with: .color(.white.opacity(0.95))
                )
            }

            func hill(baseline: CGFloat, amplitude: CGFloat, phase: CGFloat) -> Path {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: h))
                for step in stride(from: 0, through: w, by: max(2, w / 40)) {
                    path.addLine(to: CGPoint(x: step, y: baseline + amplitude * sin(step / w * .pi * 2 + phase)))
                }
                path.addLine(to: CGPoint(x: w, y: h))
                path.closeSubpath()
                return path
            }
            context.fill(hill(baseline: h * 0.58, amplitude: h * 0.04, phase: 1), with: .color(.green.mix(with: .white, by: 0.35)))

            // Two trees on the far hill.
            for (x, scale) in [(0.2, 1.0), (0.82, 0.8)] {
                let trunk = CGRect(x: w * x - w * 0.015 * scale, y: h * 0.5, width: w * 0.03 * scale, height: h * 0.16 * scale)
                context.fill(Path(trunk), with: .color(.brown))
                let r = w * 0.09 * scale
                context.fill(
                    Path(ellipseIn: CGRect(x: w * x - r, y: h * 0.5 - r * 1.5, width: r * 2, height: r * 2)),
                    with: .color(.green.mix(with: .black, by: 0.25))
                )
            }

            context.fill(hill(baseline: h * 0.76, amplitude: h * 0.03, phase: 3), with: .color(.green))

            // A path winding off into the park.
            var path = Path()
            path.move(to: CGPoint(x: w * 0.3, y: h))
            path.addQuadCurve(to: CGPoint(x: w * 0.47, y: h * 0.74), control: CGPoint(x: w * 0.55, y: h * 0.9))
            path.addLine(to: CGPoint(x: w * 0.5, y: h * 0.74))
            path.addQuadCurve(to: CGPoint(x: w * 0.62, y: h), control: CGPoint(x: w * 0.72, y: h * 0.88))
            path.closeSubpath()
            context.fill(path, with: .color(.brown.mix(with: .white, by: 0.45)))
        }
        .environment(\.colorScheme, .light)
    }
}
