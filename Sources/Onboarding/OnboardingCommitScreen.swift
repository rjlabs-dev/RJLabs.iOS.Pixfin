import CreatureCarousel
import CreatureSimulation
import Diver
import Models
import SharedUI
import SwiftUI

// MARK: - The hold

/// How far the commit page's hold has got, and which way it is going: 0 a hold not begun, 1 a
/// hold complete. Named for the water the page's tank used to fill with; the page draws no tank
/// now, and the hold fills only the ring around its button while the companion releases its plume.
///
/// **A line through time rather than an animation.** It keeps the level it had when it last
/// changed course, the moment it did, and how it is moving since. The ring reads its current
/// level on every frame, so releasing the button drains it from wherever it had reached.
///
/// **The page's, not the reducer's**: the shell holds it, the hold button moves it, and the
/// reducer handles presses, releases, and completion.
struct OnboardingCommitWater: Hashable, Sendable {

    /// How the hold is moving.
    enum Motion: Hashable, Sendable {
        /// Not at all: not begun, complete, or wherever a snapshot pins it.
        case still
        /// Rising under a hold, completing one not begun in `fillSeconds`.
        case rising
        /// Rising to the end by the hold button's default action, in `quickFillSeconds` from
        /// wherever it was.
        case risingQuickly
        /// Running back after a release, twice as fast as it rose.
        case draining
    }

    /// The time it takes to fill the ring from empty.
    static let fillSeconds = BubbleHoldFeedback.duration
    /// Letting go runs it back twice as fast as it rose.
    static let drainSeconds = fillSeconds / 2
    /// The rise the hold button's default action plays, from wherever the hold is: about half a
    /// second, so it completes at once and is still seen completing.
    static let quickFillSeconds = 0.5

    /// A hold not begun, as the page opens.
    static let empty = OnboardingCommitWater(still: 0)
    /// A hold complete.
    static let full = OnboardingCommitWater(still: 1)

    /// The level when the hold last changed course: 0 not begun, 1 complete.
    private(set) var level: Double
    /// When it last changed course.
    private(set) var since: Date
    private(set) var motion: Motion

    /// A hold held still at `level`, 0 to 1: the page's first frame, or a snapshot's.
    init(still level: Double) {
        self.level = min(1, max(0, level))
        self.since = .distantPast
        self.motion = .still
    }

    /// How fast the hold moves, in holds a second: positive rising, negative draining.
    private var rate: Double {
        switch motion {
        case .still:         0
        case .rising:        1 / Self.fillSeconds
        case .risingQuickly: (1 - level) / Self.quickFillSeconds
        case .draining:      -1 / Self.drainSeconds
        }
    }

    /// Whether it is moving, which is when the ring draws a frame at a time.
    var isMoving: Bool { motion != .still }

    /// The level at `date`, 0 to 1. A moment before the hold last changed course reads as that
    /// moment.
    func level(at date: Date) -> Double {
        let elapsed = max(0, date.timeIntervalSince(since))
        return min(1, max(0, level + rate * elapsed))
    }

    /// How long after `date` the hold comes to rest by itself - complete while it rises, back at
    /// the start while it drains - or `nil` while it is still.
    func secondsToRest(from date: Date) -> Double? {
        let now = level(at: date)
        switch motion {
        case .still:
            return nil
        case .rising, .risingQuickly:
            let speed = rate
            return speed > 0 ? max(0, (1 - now) / speed) : 0
        case .draining:
            return max(0, now * Self.drainSeconds)
        }
    }

    /// A hold began at `date`: the level rises from wherever it is.
    mutating func rise(at date: Date) {
        change(to: .rising, at: date)
    }

    /// The hold was let go at `date`: the level runs back from wherever it got to.
    mutating func drain(at date: Date) {
        change(to: .draining, at: date)
    }

    /// The hold button's default action at `date`: the level rises to the end from wherever it
    /// is, in `quickFillSeconds`.
    mutating func riseQuickly(at date: Date) {
        change(to: .risingQuickly, at: date)
    }

    private mutating func change(to motion: Motion, at date: Date) {
        level = level(at: date)
        since = date
        self.motion = motion
    }
}

extension OnboardingCommitWater {

    /// Only the physical hold plays the bubble ticks.
    static func holdFeedback(from old: Int, to new: Int, motion: Motion, level: Double) -> SensoryFeedback? {
        guard motion == .rising else { return nil }
        return BubbleHoldFeedback.feedback(from: old, to: new, level: level)
    }
}

// MARK: - The page

/// The tour's last page for a new reader: the companion grown up, floating in the page's water,
/// with Pixfin the diving buddy under it talking the reader through a round button they hold down
/// to release the companion's plume (`OnboardingCommitDiverBeat`). Held to the end, the phone plays
/// the tank's completion haptic and Pixfin cheers "Pip loves walking with you!". Let's go then
/// takes the button's place and finishes the tour, into the companion's tank.
///
/// **It asks for no rating** (from 2026-11-21). Apple's rating dialog was asked for a second after
/// the hold completed, and through 3.1.3 on a page of its own before this one; the tour now asks
/// for none.
///
/// **No tank around it.** The companion floats in the page's water, which is the water of its
/// carousel tank, in the square the carousel's tank would take (`CreatureCarouselTankLayout`),
/// resting in the middle of it (`creatureFrame`), and its plume spills past the square by the room
/// they need (`OnboardingMeetLayout.motionRoom`), as the meet page's do. The page drew the carousel's tank
/// round it at first, which boxed the companion in and cut its leaps and flips off at the glass.
/// The companion is grown up because the meet page has already shown it growing.
///
/// With Reduce Motion, the animation is hidden and the sound, haptics, and copy still accompany
/// the hold.
///
/// **One small act of commitment just before the price**, taken from the second reference app,
/// whose last page is a button held down to the same end. It is optional in all but name: the
/// hold takes seven seconds, and VoiceOver, Switch Control, Voice Control and a keyboard complete
/// it at once through the button's default action.
struct OnboardingCommitScreen: View {

    /// The companion the tour kept. `nil` only for a page opened without one, which the tour
    /// never does: it draws no creature.
    let companion: Species?
    /// The name the tour kept, or `nil` for the page's no-name copy.
    let name: String?
    /// Whether the companion is releasing its plume during the hold.
    let emitsPlume: Bool
    /// Whether the hold is complete, the reducer's word: Pixfin says "Pip loves walking with
    /// you!".
    let isFull: Bool
    /// The hold as the shell moves it, which Pixfin follows a frame at a time while it moves.
    let water: OnboardingCommitWater
    let reduceMotion: Bool
    /// The height of the whole screen, its safe areas included, which the companion's square is
    /// at most a third of: the carousel tank's size.
    let screenHeight: CGFloat
    /// The screen's trailing safe area, the folded iPhone Duo's column down the right, which
    /// Pixfin stands into.
    var trailingInset: CGFloat = 0
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    /// What the square's side is rounded to, as on the carousel (`CreatureCarouselGeometry.side`).
    ///
    /// Not `private`, as on the pitch pages: a private stored property can make the memberwise
    /// initializer private too, out of reach of the shell that builds the page.
    @Environment(\.displayScale) var displayScale

    var body: some View {
        GeometryReader { viewport in
            // A scroll view for the largest text sizes, where the copy alone outgrows the page,
            // and everywhere else a layout that reports exactly the page's height, so nothing
            // scrolls. The companion's plume can drift past its square.
            let maxTankSide = companion == nil
                ? 0
                : Self.maxCompanionSide(
                    carouselSide: CreatureCarouselGeometry.side(forScreenHeight: screenHeight, displayScale: displayScale),
                    page: viewport.size
                )
            ScrollView {
                CreatureCarouselTankLayout(
                    pageHeight: viewport.size.height,
                    maxTankSide: maxTankSide,
                    displayScale: displayScale
                ) {
                    picture(pageWidth: viewport.size.width)
                    copy(pageWidth: viewport.size.width, pageHeight: viewport.size.height, maxTankSide: maxTankSide)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollClipDisabled()
        }
        .onChange(of: isFull) { _, full in
            // The hold button VoiceOver was on goes as the hold completes, and Let's go takes its
            // place: VoiceOver moves to Pixfin instead, who now says "Pip loves walking with
            // you!".
            if full { focusedStep.wrappedValue = .commit }
        }
    }

    // MARK: The picture

    /// The middle seven tenths of the square, leaving room for the plume to drift.
    static let creatureFrame = CGRect(x: 0.15, y: 0.15, width: 0.7, height: 0.7)

    /// The largest the companion's square is drawn: the carousel's tank, so a reader meets the
    /// creature they tapped at the size they tapped it - and on a page wider than it is tall (an
    /// iPhone Duo opened out or an iPad in landscape), where a third of the screen's height left
    /// the companion small in a lot of water, `landscapeHeightShare` of the page's height; the
    /// copy under it still comes first (`CreatureCarouselTankLayout`).
    static func maxCompanionSide(carouselSide: CGFloat, page: CGSize) -> CGFloat {
        guard page.width > page.height else { return carouselSide }
        return max(carouselSide, (page.height * landscapeHeightShare).rounded(.down))
    }

    static let landscapeHeightShare: CGFloat = 0.6

    /// How far past the companion's square its creature is drawn: the canvas's own motion room,
    /// and across, out to the page's edges, so the ink cloud the plume leaves, drifting off with
    /// the water, is never cut at a line beside the square.
    static func plumeRoom(square: CGSize, pageWidth: CGFloat) -> EdgeInsets {
        var room = OnboardingMeetLayout.motionRoom(forCreature: square)
        let toEdge = max(0, (pageWidth - square.width) / 2)
        room.leading = max(room.leading, toEdge)
        room.trailing = max(room.trailing, toEdge)
        return room
    }

    /// The companion grown up, with room for its plume to drift past the square's edges.
    /// The layout always needs a view here because it places its two children by position.
    @ViewBuilder
    private func picture(pageWidth: CGFloat) -> some View {
        if let companion, let stage = companion.growthStages.last {
            GeometryReader { proxy in
                if proxy.size.width > 0, proxy.size.height > 0 {
                    OnboardingCreatureCanvas(
                        creatures: [
                            CreatureShowcaseView.Creature(
                                species: companion,
                                stage: stage,
                                frame: Self.creatureFrame
                            ),
                        ],
                        room: Self.plumeRoom(square: proxy.size, pageWidth: pageWidth),
                        reduceMotion: reduceMotion,
                        emitsPlume: emitsPlume && !reduceMotion,
                        celebratesCompletion: isFull,
                        onGesture: { _, _ in }
                    )
                }
            }
            // Decorative to VoiceOver: Pixfin's line names the companion, and the hold button says
            // what it does.
            .accessibilityHidden(true)
        } else {
            Color.clear
        }
    }

    // MARK: Pixfin

    /// Pixfin under the companion, its line on its leading side, following the hold a frame at a
    /// time while it moves (`OnboardingCommitDiverBeat`): its words, arms and face change with how
    /// far the hold has got, its lamps brighten as it fills, and it hops, faster as the ring
    /// fills, the whole time the button is held.
    ///
    /// **As tall as its tallest line from the start** (`reservesRoomFor`), so nothing on the page
    /// moves as the lines change - the companion above least of all, whose size is the room they
    /// leave it.
    ///
    /// **VoiceOver** reads it as one header, "Pixfin says: …", where focus lands as the page
    /// arrives and again once the hold is complete. With no name kept, which the tour cannot
    /// reach, Pixfin waves without a line.
    private func copy(pageWidth: CGFloat, pageHeight: CGFloat, maxTankSide: CGFloat) -> some View {
        let contentWidth = max(0, pageWidth - 2 * CreatureCarouselTankLayout.Metrics.horizontalMargin)
        let diverWidth = Self.diverWidth(
            forContentWidth: contentWidth,
            pageWidth: pageWidth,
            roomUnderCompanion: Self.roomUnderCompanion(pageHeight: pageHeight, maxTankSide: maxTankSide)
        )
        return TimelineView(.animation(paused: !water.isMoving)) { timeline in
            let level = water.level(at: timeline.date)
            let beat = OnboardingCommitDiverBeat(level: level, motion: water.motion, isFull: isFull)
            let time = timeline.date.timeIntervalSinceReferenceDate
            diver(beat: beat, level: level, time: time, diverWidth: diverWidth)
        }
        .padding(.horizontal, CreatureCarouselTankLayout.Metrics.horizontalMargin)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityFocused(focusedStep, equals: .commit)
    }

    @ViewBuilder
    private func diver(beat: OnboardingCommitDiverBeat, level: Double, time: Double, diverWidth: CGFloat) -> some View {
        let lamps = OnboardingCommitDiverBeat.lampBrightness(level: level, isFull: isFull, time: time, moves: !reduceMotion)
        Group {
            if let name {
                DiverWithLine(
                    line: beat.line(name: name),
                    pose: beat.pose,
                    expression: beat.expression,
                    lampBrightness: lamps,
                    reveals: !reduceMotion,
                    diverWidth: diverWidth,
                    reservesRoomFor: OnboardingCommitDiverBeat.allCases.map { $0.line(name: name) }
                )
            } else {
                DiverView(pose: beat.pose, expression: beat.expression, lampBrightness: lamps)
                    .frame(width: diverWidth)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        // The page's margin from the screen's edge rather than from the page's: through a folded
        // iPhone Duo's side column, so Pixfin is not stranded a column in from the side.
        .padding(.trailing, -trailingInset)
        .offset(y: reduceMotion ? 0 : -OnboardingCommitDiverBeat.hop(level: level, motion: water.motion, time: time))
        .animation(.spring(duration: 0.35, bounce: 0.3), value: beat)
    }

    /// Pixfin's canvas: about a third of the room under the companion, held to a small corner's
    /// worth on a large phone, so its line keeps most of the width; on an iPad, grown by the
    /// diver's wide-page rule (`DiverSizing`), where the line still has the rest of the width.
    ///
    /// **The companion comes first.** It is the page's picture and takes the height the copy
    /// leaves it, so the grown diver is held to `roomUnderCompanion`, the height left once the
    /// companion has its full size: on a wide, short page (an iPhone Duo opened out in
    /// landscape, an iPad in landscape) 40% of the width made Pixfin taller than the companion's
    /// room allowed and shrank the companion to a speck. It never goes below the phone size.
    static func diverWidth(forContentWidth width: CGFloat, pageWidth: CGFloat, roomUnderCompanion: CGFloat = .infinity) -> CGFloat {
        let phone = min(width * 0.34, 150)
        let grown = DiverSizing.canvasWidth(phoneWidth: phone, pageWidth: pageWidth)
        let tallest = roomUnderCompanion / DiverPeek.canvasHeight(canvasWidth: 1)
        return max(phone, min(grown, tallest))
    }

    /// The height left for the copy once the companion has its full size: the page, less the
    /// companion's square and the layout's room above, between and below them.
    static func roomUnderCompanion(pageHeight: CGFloat, maxTankSide: CGFloat) -> CGFloat {
        guard maxTankSide > 0 else { return .infinity }
        return max(0, pageHeight - maxTankSide - 3 * CreatureCarouselTankLayout.Metrics.spacing)
    }
}

// MARK: - Pixfin's beats

/// What Pixfin says and does at a moment of the commit page's hold, read from the hold's level and
/// how it is moving. It talks to the reader and names the companion in the third person.
///
/// - **ready**: the hold not begun. Waving: "Ready to walk with Pip? Hold the button and watch!"
/// - **holding**, **halfway**, **almost**: the hold under way (or pinned there in a snapshot), by
///   the thirds of the ring - "Keep holding! Pip is warming up.", "Look at Pip go! Don't let
///   go.", "Almost there! Hold on tight!" - both arms up, the face going from happy to amazed to
///   cheering.
/// - **letGo**: the button let go before the hold was complete, while the ring runs back and
///   after. Waving, never a reproach: "Hold again! Pip was just getting started."
/// - **done**: the hold complete. Cheering, arms up: "Pip loves walking with you! Your first walk
///   starts today."
enum OnboardingCommitDiverBeat: CaseIterable, Hashable, Sendable {
    case ready, holding, halfway, almost, letGo, done

    init(level: Double, motion: OnboardingCommitWater.Motion, isFull: Bool) {
        if isFull {
            self = .done
        } else if motion == .draining {
            self = .letGo
        } else if motion == .still, level <= 0 {
            self = .ready
        } else if level < Self.halfwayLevel {
            self = .holding
        } else if level < Self.almostLevel {
            self = .halfway
        } else {
            self = .almost
        }
    }

    /// Where the ring has to get for the hold's second line, and for its last.
    static let halfwayLevel = 1.0 / 3
    static let almostLevel = 2.0 / 3

    func line(name: String) -> DiverLine {
        switch self {
        case .ready:   .commitReady(name: name)
        case .holding: .commitHolding(name: name)
        case .halfway: .commitHalfway(name: name)
        case .almost:  .commitAlmost
        case .letGo:   .commitLetGo(name: name)
        case .done:    .commitDone(name: name)
        }
    }

    var pose: DiverPose {
        switch self {
        case .ready, .letGo: .wave
        case .holding, .halfway, .almost, .done: .raised
        }
    }

    var expression: DiverExpression {
        switch self {
        case .ready, .holding, .letGo: .happy
        case .halfway: .amazed
        case .almost, .done: .cheering
        }
    }

    /// The lamps: their usual glow before the hold, brightening with the ring as it fills and
    /// flickering while it moves, and at their brightest once it is complete. Steady under Reduce
    /// Motion (`moves: false`).
    static func lampBrightness(level: Double, isFull: Bool, time: Double, moves: Bool) -> Double {
        if isFull { return 2 }
        let flicker = moves && level > 0 ? 0.15 * sin(time * 2 * .pi * 3) : 0
        return min(2, max(0, 1 + 0.8 * level + flicker))
    }

    /// How high Pixfin hops, in points, while the button is held: a bounce that quickens and
    /// rises as the ring fills. Nothing while the hold is not rising.
    static func hop(level: Double, motion: OnboardingCommitWater.Motion, time: Double) -> Double {
        guard motion == .rising else { return 0 }
        let beatsPerSecond = 1.5 + 2 * level
        return abs(sin(time * .pi * beatsPerSecond)) * (4 + 6 * level)
    }
}

// MARK: - The pinned bar

/// The commit page's controls: the hold button until the hold is complete, and Let's go in its
/// place once it is, which finishes the tour. No auto-advance: the step into the paywall is the
/// reader's.
///
/// **One height for both**, the hold button's, so the page above does not move as the one
/// replaces the other - its companion is sized to the room the bar leaves it.
struct OnboardingCommitControls: View {

    /// Whether the hold is complete: the reducer's word, and what swaps the hold button for Let's
    /// go.
    let isFull: Bool
    /// The name the tour kept, which the hold button's VoiceOver label says.
    let name: String?
    /// How far the hold has got, which the hold button moves.
    @Binding var water: OnboardingCommitWater
    let reduceMotion: Bool
    var species: Species? = nil
    let onPressBegan: () -> Void
    let onPressEnded: () -> Void
    let onFilled: () -> Void
    let onLetsGo: () -> Void

    var body: some View {
        ZStack {
            if isFull {
                // Tinted, like every forward control in the tour, and the shell's own id, which
                // every page built for the question tour takes.
                OnboardingForwardButton(
                    titleKey: "Onboarding.Commit.LetsGo",
                    accessibilityID: AccessibilityID.Onboarding.continueButton,
                    species: species,
                    reduceMotion: reduceMotion,
                    action: onLetsGo
                )
                .transition(swap)
            } else {
                OnboardingCommitHoldButton(
                    name: name,
                    species: species,
                    reduceMotion: reduceMotion,
                    water: $water,
                    onPressBegan: onPressBegan,
                    onPressEnded: onPressEnded,
                    onFilled: onFilled
                )
                .transition(swap)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: OnboardingCommitHoldButton.Metrics.outerDiameter)
        .animation(.smooth(duration: OnboardingScreenContent.moveDuration), value: isFull)
    }

    /// The one control giving way to the other: a cross-fade, with a little scale under it where
    /// motion is welcome.
    private var swap: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.85))
    }
}

/// The commit page's hold button: a 64 pt glass circle, accent-tinted like every forward control
/// in the tour, with the chosen creature on it and a ring that fills as the hold goes on. Held
/// down, the ring fills and the companion releases its plume. Let go and the ring
/// runs back, twice as fast; held again, it fills from wherever it got to. When the ring is full
/// the hold is complete, and the page's Let's go takes the button's place.
///
/// **The tour's one forward control that is not a capsule**, because it is held rather than
/// tapped. It carries no attention pulse: the filling ring is progress, not a cue.
///
/// **The phone ticks under the finger for as long as the ring fills**: a heavy impact as the
/// finger lands, then a tick every 0.07 seconds, firmer as the hold goes on
/// (`BubbleHoldFeedback`), and a full-strength hit at each fifth, up to the
/// completion pattern the complete hold plays. Running back is silent.
///
/// **Nothing is a lock.** Its default action completes the hold at once, the ring filling over
/// about half a second, and that is what VoiceOver's double tap, Switch Control, Voice Control and
/// a keyboard use. The default action plays the completion haptic without a hold.
///
/// **A backgrounded app counts as a release**, and so does any move away from the foreground: a
/// hold does not go on playing to a page nobody is looking at.
struct OnboardingCommitHoldButton: View {

    let name: String?
    let species: Species?
    let reduceMotion: Bool
    @Binding var water: OnboardingCommitWater
    /// A finger came down, and the ring started filling.
    let onPressBegan: () -> Void
    /// The finger came up, or the app left the foreground, and the ring started running back.
    let onPressEnded: () -> Void
    /// The ring is full: the hold is complete. The default action's rise ends here too, and is not
    /// reported before: it is not a press.
    let onFilled: () -> Void

    /// Whether a finger is down on the button. Reset by the system whenever the touch ends or is
    /// cancelled, which is what makes a release reliable.
    @GestureState private var isPressed = false

    /// Counts the presses that set the ring filling so each gets an immediate haptic.
    @State private var holds = 0

    @Environment(\.scenePhase) private var scenePhase

    enum Metrics {
        /// The glass circle's diameter.
        static let diameter: CGFloat = 64
        /// The gap between the circle and its ring.
        static let ringGap: CGFloat = 6
        /// The ring's thickness.
        static let ringWidth: CGFloat = 4
        /// The whole control, ring and all: the height the pinned bar keeps for the page.
        static var outerDiameter: CGFloat { diameter + 2 * (ringGap + ringWidth) }
        /// The fallback glyph's point size.
        static let glyphSize: CGFloat = 26
        /// How far the circle gives under a finger.
        static let pressedScale: CGFloat = 0.94
    }

    /// Spelled out because the private state and environment above would otherwise make the
    /// memberwise initializer private, out of reach of the controls that build it.
    init(
        name: String?,
        species: Species? = nil,
        reduceMotion: Bool = false,
        water: Binding<OnboardingCommitWater>,
        onPressBegan: @escaping () -> Void,
        onPressEnded: @escaping () -> Void,
        onFilled: @escaping () -> Void
    ) {
        self.name = name
        self.species = species
        self.reduceMotion = reduceMotion
        self._water = water
        self.onPressBegan = onPressBegan
        self.onPressEnded = onPressEnded
        self.onFilled = onFilled
    }

    var body: some View {
        TimelineView(.animation(paused: !water.isMoving)) { context in
            let level = water.level(at: context.date)
            face(level: level)
                // A tick each time the held ring passes another hundredth, on the frame it does,
                // firmer as the hold goes on, with a full-strength hit at every fifth
                // (`BubbleHoldFeedback`).
                .sensoryFeedback(trigger: BubbleHoldFeedback.tick(forLevel: level)) { old, new in
                    OnboardingCommitWater.holdFeedback(from: old, to: new, motion: water.motion, level: level)
                }
        }
        .sensoryFeedback(BubbleHoldFeedback.milestoneFeedback, trigger: holds)
        .frame(width: Metrics.outerDiameter, height: Metrics.outerDiameter)
        // The whole control takes the touch, ring included: a thumb that lands a little wide
        // still holds it.
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($isPressed) { _, pressed, _ in pressed = true }
        )
        .onChange(of: isPressed) { _, pressed in
            if pressed { press() } else { release() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { release() }
        }
        // The hold comes to rest by itself - complete while it rises, back at the start while it
        // runs back - and the moment it completes is what the reducer hears. Keyed to the hold,
        // so every change of course starts the wait afresh.
        .task(id: water) { await restWhenDone() }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(label)
        .accessibilityValue(species?.displayNameText ?? Text(verbatim: ""))
        .accessibilityHint(Text("Onboarding.Commit.Hold.Hint", bundle: .module))
        .accessibilityAction { fillQuickly() }
        .accessibilityIdentifier(AccessibilityID.Onboarding.commitHold)
    }

    /// "Watch Pip's tricks", or "Watch a few tricks" with no name kept.
    private var label: Text {
        guard let name else { return Text("Onboarding.Commit.Hold.Label.NoName", bundle: .module) }
        return Text("Onboarding.Commit.Hold.Label \(name)", bundle: .module)
    }

    /// The circle and its ring, the ring filled to `level` from the top, clockwise. In the
    /// backdrop's own ink, as the tour's progress bar is: the accent would sink into the water.
    private func face(level: Double) -> some View {
        ZStack {
            Circle()
                .inset(by: Metrics.ringWidth / 2)
                .stroke(lineWidth: Metrics.ringWidth)
                .opacity(0.25)
            Circle()
                .inset(by: Metrics.ringWidth / 2)
                .trim(from: 0, to: level)
                .stroke(style: StrokeStyle(lineWidth: Metrics.ringWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                // A trim of nothing still draws its round cap, as a dot at the top.
                .opacity(level > 0 ? 1 : 0)

            Group {
                if let species {
                    ChosenCreatureButtonArtwork(species: species, reduceMotion: reduceMotion)
                } else {
                    Image(systemName: "drop.fill")
                        .font(.system(size: Metrics.glyphSize, weight: .semibold))
                }
            }
            .frame(width: Metrics.diameter, height: Metrics.diameter)
            .glassSurface(in: Circle(), interactive: true, clear: true, tint: .accentColor)
            .scaleEffect(isPressed ? Metrics.pressedScale : 1)
            .animation(.smooth(duration: 0.2), value: isPressed)
        }
        .sceneOverlayForegroundStyle()
    }

    /// A foreground press starts filling from the ring's current level.
    private func press() {
        guard scenePhase == .active, water.motion == .still || water.motion == .draining else { return }
        water.rise(at: .now)
        holds += 1
        onPressBegan()
    }

    /// The finger came up, or the app left the foreground: the ring runs back from wherever it got
    /// to. Only a hold lets go - a rise under the default action runs on to the end - and nothing
    /// at all once the hold has come to rest complete.
    private func release() {
        guard water.motion == .rising else { return }
        water.drain(at: .now)
        onPressEnded()
    }

    /// The default action: the ring fills to the end from wherever it is, in about half a second.
    /// The reducer hears of it when the hold is complete.
    private func fillQuickly() {
        guard water.motion != .risingQuickly else { return }
        water.riseQuickly(at: .now)
    }

    /// Waits for the hold to come to rest by itself, then holds it there: complete, or back at the
    /// start.
    ///
    /// **Only for the hold it was started for.** A change of course starts a fresh wait, but the
    /// old one is cancelled only on the next render, and one waking in between would otherwise
    /// read the new course - a press that has just set the ring filling again - and complete the
    /// hold on the spot.
    private func restWhenDone() async {
        let waitingFor = water
        guard let wait = waitingFor.secondsToRest(from: .now) else { return }
        if wait > 0 {
            try? await Task.sleep(for: .seconds(wait))
        }
        guard !Task.isCancelled, water == waitingFor else { return }
        switch waitingFor.motion {
        case .still:
            return
        case .draining:
            water = .empty
        case .rising, .risingQuickly:
            water = .full
            onFilled()
        }
    }
}
