import CreatureCarousel
import CreatureSimulation
import Models
import SharedUI
import SwiftUI

// MARK: - The water

/// The commit page's water: how full the companion's tank is, and which way it is going.
///
/// **A line through time rather than an animation.** It keeps the level it had when it last
/// changed course, the moment it did, and how it is moving since, and works out the level at any
/// moment from those. So the tank and the ring around the hold button read one level on every
/// frame, and a hold let go drains from wherever the water had got to - something an animation
/// cannot say, since it only knows where it is heading.
///
/// **The page's, not the reducer's**: the shell holds it, the hold button moves it, and the
/// reducer learns only that the button went down, came up, and that the tank is full
/// (`OnboardingFeature.CommitHold`).
struct OnboardingCommitWater: Hashable, Sendable {

    /// How the water is moving.
    enum Motion: Hashable, Sendable {
        /// Not at all: empty, full, or wherever a snapshot pins it.
        case still
        /// Rising under a hold, filling an empty tank in `fillSeconds`.
        case rising
        /// Rising to the top by the hold button's default action, in `quickFillSeconds` from
        /// wherever it was.
        case risingQuickly
        /// Draining after a release, twice as fast as it rose.
        case draining
    }

    /// Holding fills an empty tank in two seconds.
    static let fillSeconds = 2.0
    /// Letting go drains it twice as fast as it rose.
    static let drainSeconds = fillSeconds / 2
    /// The rise the hold button's default action plays, from wherever the water is: about half a
    /// second, so the tank fills at once and is still seen filling.
    static let quickFillSeconds = 0.5

    /// An empty tank, as the page opens.
    static let empty = OnboardingCommitWater(still: 0)
    /// A full tank.
    static let full = OnboardingCommitWater(still: 1)

    /// The level when the water last changed course: 0 an empty tank, 1 a full one.
    private(set) var level: Double
    /// When it last changed course.
    private(set) var since: Date
    private(set) var motion: Motion

    /// Water held still at `level`, 0 empty to 1 full: the page's first frame, or a snapshot's.
    init(still level: Double) {
        self.level = min(1, max(0, level))
        self.since = .distantPast
        self.motion = .still
    }

    /// How fast the water moves, in tanks a second: positive rising, negative draining.
    private var rate: Double {
        switch motion {
        case .still:         0
        case .rising:        1 / Self.fillSeconds
        case .risingQuickly: (1 - level) / Self.quickFillSeconds
        case .draining:      -1 / Self.drainSeconds
        }
    }

    /// Whether it is moving, which is when the page and the ring draw a frame at a time.
    var isMoving: Bool { motion != .still }

    /// The level at `date`, 0 to 1. A moment before the water last changed course reads as that
    /// moment.
    func level(at date: Date) -> Double {
        let elapsed = max(0, date.timeIntervalSince(since))
        return min(1, max(0, level + rate * elapsed))
    }

    /// How long after `date` the water comes to rest by itself - full while it rises, empty while
    /// it drains - or `nil` while it is still.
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

    /// A hold began at `date`: the water rises from wherever it is.
    mutating func rise(at date: Date) {
        change(to: .rising, at: date)
    }

    /// The hold was let go at `date`: the water drains from wherever it got to.
    mutating func drain(at date: Date) {
        change(to: .draining, at: date)
    }

    /// The hold button's default action at `date`: the water rises to the top from wherever it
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

// MARK: - The ticks

/// What the phone plays while the hold button is down: a tick each time the water passes
/// another mark on its way up, and one as the finger lands, each firmer than the last as the
/// tank fills, so the hold is felt all the way to the payoff the full tank plays.
///
/// **Only under a hold.** The water draining plays nothing, and neither does the default
/// action's rise to the top, which is not a hold and would run twenty ticks into half a second.
///
/// **Not at the brim**: the last mark is short of it, where the tank filling plays the payoff
/// instead, a heavier cue than any tick.
///
/// Worked out here, on the water, rather than on the button, whose statics are the main
/// actor's; these are anyone's, and the tests read them.
extension OnboardingCommitWater {

    /// How many marks the water passes on its way from the floor to the brim: every twentieth of
    /// the tank, a tenth of a second apart under a hold, which fills an empty tank in two seconds.
    static let ticksPerTank = 20

    /// How firm a tick is at an empty tank, as an impact's intensity. They firm up from here to
    /// full as the tank fills: soft enough at the floor to build from, and never so soft that a
    /// finger misses it.
    static let floorTickIntensity = 0.5

    /// The last mark the water at `level` has passed: 0 at the floor, one more at each twentieth,
    /// and never the brim.
    static func tick(forLevel level: Double) -> Int {
        let level = min(1, max(0, level))
        return min(ticksPerTank - 1, Int((level * Double(ticksPerTank)).rounded(.down)))
    }

    /// How firm a tick is with the water at `level`: `floorTickIntensity` at the floor, rising
    /// evenly to full at the brim.
    static func tickIntensity(atLevel level: Double) -> Double {
        let level = min(1, max(0, level))
        return floorTickIntensity + (1 - floorTickIntensity) * level
    }

    /// A tick with the water at `level`: a heavy impact at `tickIntensity(atLevel:)`. Heavy, as
    /// the tour's other taps are - its forward buttons' and its typing words' - by product call:
    /// a medium one read as slight beside them.
    static func tickFeedback(atLevel level: Double) -> SensoryFeedback {
        .impact(weight: .heavy, intensity: tickIntensity(atLevel: level))
    }

    /// What the phone plays as the last mark passed goes from `old` to `new`, with the water at
    /// `level` and moving as `motion` says: a tick when a hold has raised it past a mark, and
    /// nothing otherwise.
    static func tickFeedback(from old: Int, to new: Int, motion: Motion, level: Double) -> SensoryFeedback? {
        guard motion == .rising, new > old else { return nil }
        return tickFeedback(atLevel: level)
    }
}

// MARK: - The page

/// The tour's last page for a new reader: "Ready to walk with Pip?" over the companion's tank,
/// empty, with a round button in the pinned bar the reader holds down to fill it. Filled, the
/// page says "Let's go!", and Let's go takes the button's place and finishes the tour - into the
/// paywall, whose walk page carries this very tank on its card.
///
/// **The tank is the companion's carousel tank**, at the carousel's size and laid out above its
/// copy (`CreatureCarouselTankLayout`), with the companion at its first stage where a tank that
/// draws its own creature rests it (`CreatureCarouselRoster.creatureFrame`). So the tank the
/// reader fills is the one they chose on the companion page, and the paywall's walk page, next,
/// carries it smaller on its card.
///
/// **Empty, it is the tank's shape and edge as clear glass** over the tour's water. Held, its
/// water rises from the floor, masked up to the level under a surface that waves
/// (`CreatureCarouselTankFill`), and the companion shows wherever the water has reached, cut off
/// at the surface by the same mask: it rises into view with the water from its lowest part up,
/// and is all there once the tank is full. Let go, the water drains twice as fast as it rose,
/// taking the companion down with it; held again, it rises from wherever it got to. The level is
/// the page's (`OnboardingCommitWater`); the reducer learns only that the button went down, came
/// up, and that the tank is full.
///
/// **No fade on top of the water.** The companion used to wait for the water to pass the middle
/// of the tank, where it rests, and fade in over the next stretch of it, so everything below the
/// surface arrived at once instead of rising with the water.
///
/// **The phone ticks while the button is held**: once as the finger lands, then each time the
/// water passes another mark on its way up, firmer as the tank fills (`OnboardingCommitWater`'s
/// ticks), and the tank's payoff when it is full, which the reducer plays. Draining is silent.
///
/// **Reduce Motion**: the water rises and drains flat, with no wave on its surface, and the
/// tank's particles are still.
///
/// **One small act of commitment just before the price**, taken from the second reference app,
/// whose last page is a button held down to the same end. It is optional in all but name: the
/// hold takes two seconds, and VoiceOver, Switch Control, Voice Control and a keyboard fill the
/// tank at once through the button's default action.
struct OnboardingCommitScreen: View {

    /// The companion the tour kept. `nil` only for a page opened without one, which the tour
    /// never does: it draws no tank.
    let companion: Species?
    /// The name the tour kept, or `nil` for the page's no-name copy.
    let name: String?
    /// The tank's water, which the hold button in the pinned bar moves.
    let water: OnboardingCommitWater
    /// Whether the tank is full, the reducer's word: the page says "Let's go!", and draws the
    /// water at the top whatever the level reads.
    let isFull: Bool
    let reduceMotion: Bool
    /// The height of the whole screen, its safe areas included, which the tank is at most a
    /// third of: the carousel's size.
    let screenHeight: CGFloat
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    /// What the tank's side is rounded to, as on the carousel (`CreatureCarouselGeometry.side`).
    ///
    /// Not `private`, as on the pitch pages: a private stored property can make the memberwise
    /// initializer private too, out of reach of the shell that builds the page.
    @Environment(\.displayScale) var displayScale

    enum Metrics {
        /// How tall the surface's wave stands at its crest, as a share of the tank's side: a
        /// few points on a phone's tank.
        static let waveHeight = 0.025
        /// How long the wave takes to run across the surface, in seconds.
        static let wavePeriod = 1.6
    }

    var body: some View {
        GeometryReader { viewport in
            // A scroll view for the largest text sizes, where the copy alone outgrows the page,
            // and everywhere else a layout that reports exactly the page's height, so nothing
            // scrolls. The tank's scene stays inside its tank, so the
            // scroll view's clipping costs it nothing.
            ScrollView {
                CreatureCarouselTankLayout(
                    pageHeight: viewport.size.height,
                    maxTankSide: companion == nil
                        ? 0
                        : CreatureCarouselGeometry.side(forScreenHeight: screenHeight, displayScale: displayScale),
                    displayScale: displayScale
                ) {
                    tank
                    copy
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onChange(of: isFull) { _, full in
            // The hold button VoiceOver was on goes as the tank fills, and Let's go takes its
            // place: VoiceOver moves to the title instead, which now says "Let's go!".
            if full { focusedStep.wrappedValue = .commit }
        }
    }

    // MARK: The tank

    /// The companion at its first stage in its tank, filled to the water's level on every frame
    /// while the water moves. Always a view, never an empty one: the layout places its two
    /// children by position.
    @ViewBuilder
    private var tank: some View {
        if let companion, let stage = companion.growthStages.first {
            TimelineView(.animation(paused: isFull || !water.isMoving)) { context in
                let level = isFull ? 1 : water.level(at: context.date)
                let tankFill = fill(level: level, at: context.date)
                CreatureCarouselTank(
                    species: companion,
                    reduceMotion: reduceMotion,
                    fill: tankFill
                ) {
                    CreatureShowcaseView(
                        creatures: [
                            CreatureShowcaseView.Creature(
                                species: companion,
                                stage: stage,
                                frame: CreatureCarouselRoster.creatureFrame
                            ),
                        ],
                        reduceMotion: reduceMotion,
                        // Shown wherever the water has reached and nowhere else, by the
                        // water's own clip, so the companion rises into view with the water from
                        // its lowest part up. Handed to the scene rather than put round it:
                        // SwiftUI does not clip a `SpriteView` by a path that moves
                        // (`SceneClip`), and left the companion showing above the surface with
                        // the foot of its stalk cut off at a line that never moved.
                        clip: tankFill.clip
                    )
                }
            }
        } else {
            Color.clear
        }
    }

    /// The tank's fill at `level`, its wave at the point in its travel `date` puts it. Flat under
    /// Reduce Motion.
    private func fill(level: Double, at date: Date) -> CreatureCarouselTankFill {
        guard !reduceMotion else { return CreatureCarouselTankFill(level: level) }
        let period = Metrics.wavePeriod
        let travel = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
        return CreatureCarouselTankFill(level: level, waveHeight: Metrics.waveHeight, wavePhase: 2 * .pi * travel)
    }

    // MARK: The copy

    /// The headline and the line under it, centred: as the tank fills, "Ready to walk with Pip?"
    /// becomes "Let's go!".
    ///
    /// **As tall as the taller of the two from the start**, both laid out hidden under the one on
    /// screen, so nothing on the page moves when the words change - the tank above them least of
    /// all, whose size is the room they leave it.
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

    /// The copy for the tank empty or `full`. Only the one on screen carries the focus the shell
    /// moves to the title as the page arrives; the two laid out hidden carry none.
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

    /// "Ready to walk with Pip?", or with no name kept "Ready to start walking?"; "Let's go!" once
    /// the tank is full, which says no name either way. The name is the reader's own text, so it
    /// goes in as an argument, never as part of a key.
    private func title(full: Bool) -> Text {
        if full { return Text("Onboarding.Commit.Done.Title", bundle: .module) }
        guard let name else { return Text("Onboarding.Commit.Title.NoName", bundle: .module) }
        return Text("Onboarding.Commit.Title \(name)", bundle: .module)
    }

    /// "Hold to fill Pip's tank.", or "Hold to fill your first tank."; once the tank is full,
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

/// The commit page's controls: the hold button until the tank is full, and Let's go in its place
/// once it is, which finishes the tour. No auto-advance: the step into the paywall is the
/// reader's.
///
/// **One height for both**, the hold button's, so the page above does not move as the one
/// replaces the other - its tank is sized to the room the bar leaves it.
struct OnboardingCommitControls: View {

    /// Whether the tank is full: the reducer's word, and what swaps the hold button for Let's go.
    let isFull: Bool
    /// The name the tour kept, which the hold button's VoiceOver label says.
    let name: String?
    /// The tank's water, which the hold button moves.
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
/// in the tour, with the chosen creature on it and a ring that fills as the tank's water rises.
/// Held down, the water rises; let go, it drains, twice as fast; held again, it rises from
/// wherever it got to. When the water reaches the top the tank is full, and the page's Let's go
/// takes the button's place.
///
/// **The tour's one forward control that is not a capsule**, because it is held rather than
/// tapped. It carries no attention pulse: the filling ring is progress, not a cue.
///
/// **The phone ticks under the finger for as long as the water rises**: once as the finger lands,
/// then at every twentieth of the tank the water passes, each tick firmer than the last
/// (`OnboardingCommitWater`'s ticks), up to the payoff the full tank plays. A hold felt through
/// its whole length rather than only at its end. Draining is silent.
///
/// **Nothing is a lock.** Its default action fills the tank at once, the rise playing over about
/// half a second, and that is what VoiceOver's double tap, Switch Control, Voice Control and a
/// keyboard use. It is not a press, so it counts none, and ticks none: only the payoff plays.
///
/// **A backgrounded app counts as a release**, and so does any move away from the foreground: a
/// hold does not go on filling a tank nobody is looking at.
struct OnboardingCommitHoldButton: View {

    let name: String?
    let species: Species?
    let reduceMotion: Bool
    @Binding var water: OnboardingCommitWater
    /// A finger came down, and the water started rising.
    let onPressBegan: () -> Void
    /// The finger came up, or the app left the foreground, and the water started draining.
    let onPressEnded: () -> Void
    /// The water reached the top: the tank is full. The default action's rise ends here too, and
    /// is not reported before: it is not a press.
    let onFilled: () -> Void

    /// Whether a finger is down on the button. Reset by the system whenever the touch ends or is
    /// cancelled, which is what makes a release reliable.
    @GestureState private var isPressed = false

    /// Counts the presses that set the water rising, each of which plays a tick as the finger
    /// lands, so the hold answers at once rather than at the first mark.
    @State private var holds = 0

    @Environment(\.scenePhase) private var scenePhase

    enum Metrics {
        /// The glass circle's diameter.
        static let diameter: CGFloat = 64
        /// The water between the circle and its ring.
        static let ringGap: CGFloat = 6
        /// The ring's thickness.
        static let ringWidth: CGFloat = 4
        /// The whole control, ring and all: the height the pinned bar keeps for the page.
        static var outerDiameter: CGFloat { diameter + 2 * (ringGap + ringWidth) }
        /// The drop's point size.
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
                // A tick each time the held water passes another mark on its way up, on the
                // frame it does, firmer as the tank fills (`OnboardingCommitWater`'s ticks).
                .sensoryFeedback(trigger: OnboardingCommitWater.tick(forLevel: level)) { old, new in
                    OnboardingCommitWater.tickFeedback(from: old, to: new, motion: water.motion, level: level)
                }
        }
        // And one as the finger lands and the water starts to rise, at the water's firmness.
        .sensoryFeedback(trigger: holds) { _, _ in
            OnboardingCommitWater.tickFeedback(atLevel: water.level(at: .now))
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
        // The water comes to rest by itself - at the top while it rises, at the floor while it
        // drains - and the moment it reaches the top is the tank filling. Keyed to the water, so
        // every change of course starts the wait afresh.
        .task(id: water) { await restWhenDone() }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(label)
        .accessibilityValue(species?.displayNameText ?? Text(verbatim: ""))
        .accessibilityHint(Text("Onboarding.Commit.Hold.Hint", bundle: .module))
        .accessibilityAction { fillQuickly() }
        .accessibilityIdentifier(AccessibilityID.Onboarding.commitHold)
    }

    /// "Fill Pip's tank", or "Fill your first tank" with no name kept.
    private var label: Text {
        guard let name else { return Text("Onboarding.Commit.Hold.Label.NoName", bundle: .module) }
        return Text("Onboarding.Commit.Hold.Label \(name)", bundle: .module)
    }

    /// The circle and its ring, the ring filled to `level` from the top, clockwise. In the water's
    /// own ink, as the tour's progress bar is: the accent would sink into the water.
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

    /// A finger came down: the water rises from wherever it is. Not while it already rises -
    /// under the default action, or a press already counted.
    private func press() {
        guard water.motion == .still || water.motion == .draining else { return }
        water.rise(at: .now)
        holds += 1
        onPressBegan()
    }

    /// The finger came up, or the app left the foreground: the water drains from wherever it got
    /// to. Only a hold lets go - a rise under the default action runs on to the top - and nothing
    /// at all once the water has come to rest at the top.
    private func release() {
        guard water.motion == .rising else { return }
        water.drain(at: .now)
        onPressEnded()
    }

    /// The default action: the water rises to the top from wherever it is, in about half a
    /// second. The reducer hears of it when the tank is full.
    private func fillQuickly() {
        guard water.motion != .risingQuickly else { return }
        water.riseQuickly(at: .now)
    }

    /// Waits for the water to come to rest by itself, then holds it there: at the top, which is
    /// the tank filling, or at the floor.
    ///
    /// **Only for the water it was started for.** A change of course starts a fresh wait, but the
    /// old one is cancelled only on the next render, and one waking in between would otherwise
    /// read the new course - a press that has just set the water rising again - and fill the tank
    /// on the spot.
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
