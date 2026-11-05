import CreatureCarousel
import CreatureSimulation
import Models
import SharedUI
import SwiftUI
import TankBackground

// MARK: - The hold

/// How far the commit page's hold has got, and which way it is going: 0 a hold not begun, 1 a
/// hold complete. Named for the water the page's tank used to fill with; the page draws no tank
/// now, and the hold fills only the ring round its button, while the companion does a trick at
/// every fifth of it (`tricks`).
///
/// **A line through time rather than an animation.** It keeps the level it had when it last
/// changed course, the moment it did, and how it is moving since, and works out the level at any
/// moment from those. So the ring and the tricks read one level on every frame, and a hold let
/// go runs back from wherever it had got to - something an animation cannot say, since it only
/// knows where it is heading.
///
/// **The page's, not the reducer's**: the shell holds it, the hold button moves it, and the
/// reducer learns only that the button went down, came up, and that the hold is complete
/// (`OnboardingFeature.CommitHold`).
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

    /// Holding completes the hold in seven seconds: 1.4 for each trick before the finale, the
    /// longest of which takes under a second to play (`Reaction.duration`), so each lands and the
    /// companion swims a moment before the next is due. It was five seconds first, a trick a
    /// second, which felt too fast, then ten and nine.
    static let fillSeconds = 7.0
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

// MARK: - The tricks

/// What the companion does while the hold button is down: a trick at every fifth of the ring,
/// each bigger than the last, and a heavy haptic under each, building to
/// the finale the complete hold plays - the loop-the-loop the tank plays for a met daily goal,
/// with the tank's completion haptic (`OnboardingFeature`'s `commitFilled`).
///
/// **They have to climb**, or the hold is a row of random wiggles with no peak for the rating
/// dialog that follows it to land on: a wiggle, a boop, a burst of bubbles, a flip, a leap, then
/// the loop. Picked from the tap reactions for reading clearly at the companion's size: the dart
/// and the startle read as alarm, and the tilt and the bob are too calm to build.
///
/// **Only under a hold.** A hold let go plays nothing as it runs back, and neither does the
/// default action's rise to the end, which is not a hold and would run five tricks into half a
/// second: it plays the finale alone.
///
/// Worked out here, on the hold, rather than on the button, whose statics are the main actor's;
/// these are anyone's, and the tests read them.
extension OnboardingCommitWater {

    /// The tricks a hold plays before the finale, in order: the first as the finger lands, then
    /// one each time the ring passes another fifth.
    static let tricks: [Reaction] = [.wiggle, .boop, .fart, .flip, .leap]

    /// The trick a complete hold plays.
    static let finale: Reaction = .loop

    /// The trick the hold at `level` has reached: 0 at the start, one more at each fifth, and
    /// never past the last before the finale.
    static func trick(forLevel level: Double) -> Int {
        let level = min(1, max(0, level))
        return min(tricks.count - 1, Int((level * Double(tricks.count)).rounded(.down)))
    }

    /// The trick to play as the one reached goes from `old` to `new`, with the hold moving as
    /// `motion` says: the new one when a hold has carried the ring past a fifth, and nothing
    /// otherwise.
    static func trickToPlay(from old: Int, to new: Int, motion: Motion) -> Int? {
        guard motion == .rising, new > old, tricks.indices.contains(new) else { return nil }
        return new
    }

    /// The haptic under trick `index`: a heavy impact at full strength under every trick, by
    /// product call, the tour's own weight for its taps. They climbed from soft taps to heavy ones
    /// at first. The finale's is the reducer's, the tank's completion pattern, which adds the
    /// success pattern on top of the same heavy hit.
    static func trickFeedback(_ index: Int) -> SensoryFeedback {
        .impact(weight: .heavy, intensity: 1)
    }
}

// MARK: - The ticks

/// What the phone plays under the finger between the tricks: a tick each time the ring passes
/// another hundredth of the hold, 0.07 seconds apart, each a heavy impact firmer than the
/// last, from half strength as the hold begins to full at its end. So the hold is felt all the
/// way through, building to every trick, rather than only at the tricks.
///
/// **A trick's own hit takes its tick's place**: a fifth of the hold is a mark too, and the two
/// on one frame would be one buzz drowned in another (`holdFeedback`).
///
/// **Only under a hold**, as the tricks are: running back plays nothing, and neither does the
/// default action's rise, which would run a hundred ticks into half a second. **Not at the end**:
/// the last mark is short of it, where the complete hold plays the tank's completion pattern.
///
/// It was the hold's only haptic while the page filled a tank, twenty ticks over two seconds; it
/// went with the tricks' arrival, and came back on product call.
extension OnboardingCommitWater {

    /// How many marks the hold passes from its start to its end: 0.07 seconds apart under
    /// a hold of `fillSeconds`.
    static let ticksPerHold = 100

    /// How firm a tick is as the hold begins, as an impact's intensity. They firm up from here to
    /// full at its end: soft enough to build from, and never so soft that a finger misses it.
    static let floorTickIntensity = 0.5

    /// The last mark the hold at `level` has passed: 0 at the start, one more at each hundredth,
    /// and never the end.
    static func tick(forLevel level: Double) -> Int {
        let level = min(1, max(0, level))
        return min(ticksPerHold - 1, Int((level * Double(ticksPerHold)).rounded(.down)))
    }

    /// How firm a tick is with the hold at `level`: `floorTickIntensity` at the start, rising
    /// evenly to full at the end.
    static func tickIntensity(atLevel level: Double) -> Double {
        let level = min(1, max(0, level))
        return floorTickIntensity + (1 - floorTickIntensity) * level
    }

    /// What the phone plays as the last mark passed goes from `old` to `new`, with the hold at
    /// `level` and moving as `motion` says: the trick's own hit where the mark starts a trick, a
    /// tick at the hold's firmness otherwise, and nothing unless a hold has carried the ring past
    /// a mark.
    static func holdFeedback(from old: Int, to new: Int, motion: Motion, level: Double) -> SensoryFeedback? {
        guard motion == .rising, new > old else { return nil }
        let ticksPerTrick = ticksPerHold / tricks.count
        if new / ticksPerTrick > old / ticksPerTrick {
            return trickFeedback(new / ticksPerTrick)
        }
        return .impact(weight: .heavy, intensity: tickIntensity(atLevel: level))
    }
}

// MARK: - The page

/// The tour's last page for a new reader: "Ready to walk with Pip?" under the companion grown up,
/// floating in the page's water, with a round button in the pinned bar the reader holds down to watch it do
/// tricks. Held to the end, the companion loops the loop, the phone plays the tank's completion
/// haptic, the page says "Pip loves walking with you", and a second later Apple's own rating
/// dialog is asked for. Let's go then takes the button's place and finishes the tour - into the
/// paywall, whose walk page carries the companion in its tank on its card.
///
/// **It is the tour's rating moment as well as its last small act of commitment.** A page of its
/// own asked for the rating until 3.1.3, a second after it arrived and before the reader had done
/// anything there: the dialog covered a page with nothing happening on it. Now the dialog follows
/// a peak the reader has just made happen (`OnboardingFeature`'s `askForRating`).
///
/// **No tank around it.** The companion floats in the page's water, which is the water of its
/// carousel tank, in the square the carousel's tank would take (`CreatureCarouselTankLayout`),
/// resting in the middle of it (`creatureFrame`), and its tricks spill past the square by the room
/// they need (`OnboardingMeetLayout.motionRoom`), as the meet page's do. The page drew the carousel's tank
/// round it at first, which boxed the companion in and cut its leaps and flips off at the glass.
/// Grown up rather than at its first stage, because the tricks read best at full size, and the
/// meet page has already shown it growing.
///
/// **The tricks are the shell's to hand in** (`cue`), sent as the hold button reaches each one
/// (`OnboardingCommitWater`'s tricks), so the showcase plays them through the same
/// `CreatureReactionAnimation` a tap on the tank runs. None under Reduce Motion: they leap, flip
/// and loop, which is motion for its own sake. The haptics still climb there, and the copy still
/// changes.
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
    /// The trick the companion is playing, handed in as the hold reaches it; `nil` before the
    /// first.
    let cue: CreatureShowcaseView.Cue?
    /// Whether the hold is complete, the reducer's word: the page says "Pip loves walking with
    /// you".
    let isFull: Bool
    let reduceMotion: Bool
    /// The height of the whole screen, its safe areas included, which the companion's square is
    /// at most a third of: the carousel tank's size.
    let screenHeight: CGFloat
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
            // scrolls. It does not clip: the companion's tricks spill past its square.
            ScrollView {
                CreatureCarouselTankLayout(
                    pageHeight: viewport.size.height,
                    maxTankSide: companion == nil
                        ? 0
                        : CreatureCarouselGeometry.side(forScreenHeight: screenHeight, displayScale: displayScale),
                    displayScale: displayScale
                ) {
                    picture
                    copy
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollClipDisabled()
        }
        .onChange(of: isFull) { _, full in
            // The hold button VoiceOver was on goes as the hold completes, and Let's go takes its
            // place: VoiceOver moves to the title instead, which now says "Pip loves walking with
            // you".
            if full { focusedStep.wrappedValue = .commit }
        }
    }

    // MARK: The picture

    /// Where the companion rests in its square: the middle seven tenths of it, so the bubbles of
    /// its third trick, which leave its rear and drift off, have water around it to show in.
    /// Filling the square, a long creature reached nearly across the page, and the burst was hard
    /// to see.
    static let creatureFrame = CGRect(x: 0.15, y: 0.15, width: 0.7, height: 0.7)

    /// How large the celebration aura is drawn as the hold completes, as a share of the
    /// companion's square's side: half as large again, so its halo rings the companion with room
    /// to spare, centred on the square rather than on the page.
    static let auraScale: CGFloat = 1.5

    /// The companion grown up, in the middle of the square the layout gives it, doing the trick it
    /// is handed, with the room its tricks need past the square's edges. Always a view, never an
    /// empty one: the layout places its two children by position.
    @ViewBuilder
    private var picture: some View {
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
                        room: OnboardingMeetLayout.motionRoom(forCreature: proxy.size),
                        reduceMotion: reduceMotion,
                        cue: reduceMotion ? nil : cue,
                        onGesture: { _, _ in }
                    )
                    .overlay {
                        // The tank's completion aura round the companion as the hold completes:
                        // its rim halo and its one-shot burst ring, with the rays, bubbles and
                        // glints, in a square half as large again as the companion's, centred on
                        // it. Not over the whole page, which would draw a dark box: no wash and no
                        // vignette (`fillsScreen: false`). Mounted when the hold completes, so its
                        // burst plays then; under Reduce Motion it is there, still.
                        if isFull {
                            TankAuraView(
                                palette: companion.theme.galleryGradientColors,
                                reduceMotion: reduceMotion,
                                fillsScreen: false
                            )
                            .frame(
                                width: Self.auraScale * proxy.size.width,
                                height: Self.auraScale * proxy.size.width
                            )
                            .transition(.opacity)
                        }
                    }
                    .animation(.easeOut(duration: 0.3), value: isFull)
                }
            }
            // Decorative to VoiceOver: the title names the companion, and the hold button says
            // what it does.
            .accessibilityHidden(true)
        } else {
            Color.clear
        }
    }

    // MARK: The copy

    /// The headline and the line under it, centred: as the hold completes, "Ready to walk with
    /// Pip?" becomes "Pip loves walking with you".
    ///
    /// **As tall as the taller of the two from the start**, both laid out hidden under the one on
    /// screen, so nothing on the page moves when the words change - the companion above them least
    /// of all, whose size is the room they leave it.
    private var copy: some View {
        ZStack(alignment: .top) {
            copyBlock(full: false, focus: nil)
                .hidden()
            copyBlock(full: true, focus: nil)
                .hidden()
            copyBlock(full: isFull, focus: focusedStep)
        }
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 0.3), value: isFull)
    }

    /// The copy for the hold not yet complete or `full`. Only the one on screen carries the focus
    /// the shell moves to the title as the page arrives; the two laid out hidden carry none.
    private func copyBlock(
        full: Bool,
        focus: AccessibilityFocusState<OnboardingFeature.Step?>.Binding?
    ) -> some View {
        VStack(spacing: 12) {
            title(full: full)
                .font(.largeTitle.bold())
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .padding(.horizontal, CreatureCarouselTankLayout.Metrics.horizontalMargin)
                .accessibilityAddTraits(.isHeader)
                .modifier(OnboardingCommitTitleFocus(focus: focus))

            line(full: full)
                .font(.body)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .padding(.horizontal, CreatureCarouselTankLayout.Metrics.lineMargin)
        }
    }

    /// "Ready to walk with Pip?", or with no name kept "Ready to start walking?"; once the hold is
    /// complete "Pip loves walking with you", or with no name "Let's go!". The name is the
    /// reader's own text, so it goes in as an argument, never as part of a key.
    private func title(full: Bool) -> Text {
        switch (full, name) {
        case (false, let name?): Text("Onboarding.Commit.Title \(name)", bundle: .module)
        case (false, nil):       Text("Onboarding.Commit.Title.NoName", bundle: .module)
        case (true, let name?):  Text("Onboarding.Commit.Done.Title \(name)", bundle: .module)
        case (true, nil):        Text("Onboarding.Commit.Done.Title", bundle: .module)
        }
    }

    /// "Hold to see what Pip can do.", or "Hold to see a few tricks."; once the hold is complete,
    /// "Your first walk with Pip starts today.", or "Your first walk starts today."
    private func line(full: Bool) -> Text {
        switch (full, name) {
        case (false, let name?): Text("Onboarding.Commit.Line \(name)", bundle: .module)
        case (false, nil):       Text("Onboarding.Commit.Line.NoName", bundle: .module)
        case (true, let name?):  Text("Onboarding.Commit.Done.Line \(name)", bundle: .module)
        case (true, nil):        Text("Onboarding.Commit.Done.Line.NoName", bundle: .module)
        }
    }
}

/// Puts the shell's focus on the commit page's title - on the copy on screen, and not on the two
/// laid out hidden under it to size the block. Which one a copy is never changes while it is
/// drawn, so neither ever gains or loses the modifier.
private struct OnboardingCommitTitleFocus: ViewModifier {

    let focus: AccessibilityFocusState<OnboardingFeature.Step?>.Binding?

    func body(content: Content) -> some View {
        if let focus {
            content.accessibilityFocused(focus, equals: .commit)
        } else {
            content
        }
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
    /// The hold reached trick `index` (`OnboardingCommitWater.tricks`).
    let onTrick: (Int) -> Void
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
                    onTrick: onTrick,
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
/// down, the ring fills and the companion does a trick at every fifth of it; let go, the ring
/// runs back, twice as fast; held again, it fills from wherever it got to. When the ring is full
/// the hold is complete, and the page's Let's go takes the button's place.
///
/// **The tour's one forward control that is not a capsule**, because it is held rather than
/// tapped. It carries no attention pulse: the filling ring is progress, not a cue.
///
/// **The phone ticks under the finger for as long as the ring fills**: a heavy impact as the
/// finger lands, then a tick every 0.07 seconds, firmer as the hold goes on
/// (`OnboardingCommitWater`'s ticks), and a full-strength hit under each trick, up to the
/// completion pattern the complete hold plays. Running back is silent.
///
/// **Nothing is a lock.** Its default action completes the hold at once, the ring filling over
/// about half a second, and that is what VoiceOver's double tap, Switch Control, Voice Control and
/// a keyboard use. It is not a press, so it counts none, and plays no tricks before the finale.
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
    /// The hold reached trick `index`: as the finger lands, and each time the ring passes a fifth
    /// under a hold.
    let onTrick: (Int) -> Void
    /// The ring is full: the hold is complete. The default action's rise ends here too, and is not
    /// reported before: it is not a press.
    let onFilled: () -> Void

    /// Whether a finger is down on the button. Reset by the system whenever the touch ends or is
    /// cancelled, which is what makes a release reliable.
    @GestureState private var isPressed = false

    /// Counts the presses that set the ring filling, each of which plays the trick it lands on, and
    /// its haptic, so the hold answers at once rather than at the first fifth.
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
        onTrick: @escaping (Int) -> Void = { _ in },
        onFilled: @escaping () -> Void
    ) {
        self.name = name
        self.species = species
        self.reduceMotion = reduceMotion
        self._water = water
        self.onPressBegan = onPressBegan
        self.onPressEnded = onPressEnded
        self.onTrick = onTrick
        self.onFilled = onFilled
    }

    var body: some View {
        TimelineView(.animation(paused: !water.isMoving)) { context in
            let level = water.level(at: context.date)
            let trick = OnboardingCommitWater.trick(forLevel: level)
            face(level: level)
                // A tick each time the held ring passes another hundredth, on the frame it does,
                // firmer as the hold goes on, and a trick's full-strength hit at every fifth
                // (`OnboardingCommitWater`'s ticks).
                .sensoryFeedback(trigger: OnboardingCommitWater.tick(forLevel: level)) { old, new in
                    OnboardingCommitWater.holdFeedback(from: old, to: new, motion: water.motion, level: level)
                }
                // And the next trick each time it passes another fifth.
                .onChange(of: trick) { old, new in
                    if let index = OnboardingCommitWater.trickToPlay(from: old, to: new, motion: water.motion) {
                        onTrick(index)
                    }
                }
        }
        // And the trick the finger lands on, as the ring starts to fill: the first on a hold not
        // begun, or the one a hold let go had got back to.
        .sensoryFeedback(trigger: holds) { _, _ in
            OnboardingCommitWater.trickFeedback(OnboardingCommitWater.trick(forLevel: water.level(at: .now)))
        }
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

    /// A finger came down: the ring fills from wherever it is, and the companion does the trick it
    /// lands on. Not while it already fills - under the default action, or a press already
    /// counted.
    private func press() {
        guard water.motion == .still || water.motion == .draining else { return }
        water.rise(at: .now)
        holds += 1
        onPressBegan()
        onTrick(OnboardingCommitWater.trick(forLevel: water.level(at: .now)))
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
