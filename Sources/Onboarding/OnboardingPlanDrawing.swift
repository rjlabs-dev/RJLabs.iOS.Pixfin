import Foundation
import Progression
import SharedUI
import SwiftUI

// MARK: - The drawing

/// The line on the plan page's "Where it goes" card drawing itself in as the page arrives, the
/// reference app's weight chart measured off its recording: the plan's start pops in with its
/// label as the line leaves it, the line climbs to 8,000 a day with its fill behind it, the end
/// pops and sends out a ring as the line gets there, and the words under the chart, which say
/// when, fade in a line at a time once the end has popped.
///
/// **Measured, not guessed.** The reference's line crossed its chart in a second and a half, the
/// badge at its end grew in over about a third of a second as the line arrived, and its caption
/// began as the badge finished, each of its two lines fading in over a fifth of a second, a
/// quarter of a second apart. Its line ran fast, slow and fast again across the three segments of
/// a curve; the plan's is one straight rise, so it eases in and out once. The badge stayed, where
/// the plan's end sends out a ring and is left the point it always was, so the finished chart is
/// the one the page drew before it moved.
///
/// **Only on the way forward, and never under Reduce Motion** (`drawsOnArrival`): a reader back
/// from the rating page has seen the line, and Reduce Motion asks for things to be there rather
/// than to arrive. Both get it drawn, which is also what the snapshot suite draws. VoiceOver
/// changes nothing: the chart is one element, read as the words under it however much has been
/// drawn, and nothing here makes a sound or a tap to talk over it.
///
/// **Once the chart is half on screen**, where the typewriter types on arrival whatever the
/// scroll: at accessibility text sizes the chart can sit below a phone's fold, and a line drawn
/// there would be over before anybody scrolled down to it.
///
/// **Read off the clock**, as the commit page's water is: a drawing is when it started, and every
/// frame is worked out from the time since, so a busy frame or a trip to the background lands the
/// line where it would have been rather than holding it back.
///
/// **That clock slows for the App Store preview's take of the page** (`VideoShot.plan`), which
/// films the app in slow motion and speeds the recording back up (`timeScale`). Read off the wall
/// clock there, the line would climb at full speed, mostly behind the take's opening clap, and
/// be a blink once sped up. Everywhere else the scale is 1 and nothing changes.
struct OnboardingPlanDrawing: Hashable, Sendable {

    /// Where the drawing is.
    enum Phase: Hashable, Sendable {
        /// Not started: the page is still arriving, or the chart is not yet half on screen. Only
        /// what the line climbs to is drawn, the target's dashed rule and its label.
        case waiting
        /// Drawing, since `since`.
        case drawing(since: Date)
        /// All of it, still: once a drawing has run its course, and from the start on a return to
        /// the page or under Reduce Motion.
        case drawn
    }

    private(set) var phase: Phase

    /// A drawing that has not started.
    static let waiting = OnboardingPlanDrawing(phase: .waiting)
    /// The chart drawn whole.
    static let drawn = OnboardingPlanDrawing(phase: .drawn)

    var isWaiting: Bool { phase == .waiting }

    /// Whether it is drawing, which is when the chart is redrawn a frame at a time.
    var isDrawing: Bool {
        if case .drawing = phase { return true }
        return false
    }

    /// Starts drawing at `date`. Only once: a drawing already running, or drawn, is left as it is.
    mutating func start(at date: Date) {
        guard phase == .waiting else { return }
        phase = .drawing(since: date)
    }

    /// Everything drawn at once: once a drawing has run its course, and when Reduce Motion comes on
    /// partway through one.
    mutating func settle() {
        phase = .drawn
    }

    /// What the chart draws at `date`. A moment before a drawing started reads as its start.
    func frame(at date: Date) -> Frame {
        switch phase {
        case .waiting: .blank
        case .drawing(let since): Self.frame(elapsed: date.timeIntervalSince(since) / Self.timeScale)
        case .drawn: .drawn
        }
    }

    /// How long after `date`, in real seconds, the drawing has run its course, or `nil` when
    /// none is running.
    func secondsToDrawn(from date: Date) -> TimeInterval? {
        guard case .drawing(let since) = phase else { return nil }
        return max(0, Self.duration * Self.timeScale - date.timeIntervalSince(since))
    }

    /// How many times slower than real time the drawing runs: the time scale of a take recorded
    /// for the App Store preview (`TimeScale`), and 1 on every other launch.
    static var timeScale: Double {
        #if DEBUG
        TimeScale.factor
        #else
        1
        #endif
    }

    /// Whether the line draws itself in on this arrival at the page, or is simply there.
    static func drawsOnArrival(direction: OnboardingFeature.Direction, reduceMotion: Bool) -> Bool {
        direction == .forward && !reduceMotion
    }
}

// MARK: - A frame

extension OnboardingPlanDrawing {

    /// What the chart draws at one moment of a drawing.
    struct Frame: Hashable, Sendable {
        /// How far along the plan's days the line and its fill have got: 0 nothing, 1 all the way.
        var line: Double
        /// The start's point as a share of its size: 0 not there, past 1 as it pops, then 1.
        var start: Double
        /// The "Start: 4,800" label's opacity.
        var startLabel: Double
        /// The end's point, as the start's.
        var end: Double
        /// How far the ring the end sends out has spread, 0 to 1, or `nil` when there is none.
        var ring: Double?
        /// How long the words under the chart have been fading in: `wordsSeconds`, every line of
        /// them there.
        var words: TimeInterval

        /// Nothing of the plan drawn, only the target it climbs to.
        static let blank = Frame(line: 0, start: 0, startLabel: 0, end: 0, ring: nil, words: 0)
        /// All of it.
        static let drawn = Frame(
            line: 1,
            start: 1,
            startLabel: 1,
            end: 1,
            ring: nil,
            words: OnboardingPlanDrawing.wordsSeconds
        )
    }

    /// What a drawing draws `elapsed` seconds in. Everything past its duration, and a time before
    /// it started reads as its start.
    static func frame(elapsed: TimeInterval) -> Frame {
        let seconds = max(0, elapsed)
        guard seconds < duration else { return .drawn }
        // How long since the line reached the end, and less than nothing before it does.
        let arrived = seconds - lineSeconds
        return Frame(
            line: eased(share(of: seconds, over: lineSeconds)),
            start: pop(share(of: seconds, over: popSeconds)),
            startLabel: share(of: seconds, over: labelSeconds),
            end: pop(share(of: arrived, over: popSeconds)),
            ring: (0..<ringSeconds).contains(arrived) ? arrived / ringSeconds : nil,
            words: min(wordsSeconds, max(0, arrived - wordsDelay))
        )
    }
}

// MARK: - The timing

extension OnboardingPlanDrawing {

    /// How long after the page arrives the drawing may start: the push onto the page and a beat,
    /// the typewriter's lead-in, so the line draws on a page that has landed.
    static let leadIn: Duration = .seconds(OnboardingScreenContent.moveDuration) + .milliseconds(100)

    /// The line's climb from the start to the end: the reference's second and a half.
    static let lineSeconds: TimeInterval = 1.5

    /// A point popping in: the reference's badge's third of a second.
    static let popSeconds: TimeInterval = 0.35

    /// The start's label fading in as its point pops.
    static let labelSeconds: TimeInterval = 0.25

    /// The ring the end sends out, spreading and fading.
    static let ringSeconds: TimeInterval = 0.6

    /// Each line of the words fading in: the reference's fifth of a second.
    static let wordsLineSeconds: TimeInterval = 0.2

    /// From one line of the words starting to fade in to the next: the reference's quarter of a
    /// second.
    static let wordsLineStagger: TimeInterval = 0.25

    /// How many lines of the words each take a full stagger. The words run to two on a phone; a
    /// longer run, at the largest text sizes, takes no longer, its lines closer together.
    static let wordsStaggeredLines = 3

    /// How long the words take to fade in, however many lines they run to.
    static var wordsSeconds: TimeInterval {
        wordsLineStagger * Double(wordsStaggeredLines - 1) + wordsLineSeconds
    }

    /// When the words start, after the line arrives: once the end has popped, as the reference's
    /// caption waited for its badge.
    static var wordsDelay: TimeInterval { popSeconds }

    /// The whole drawing, from the start popping to the last of the words.
    static var duration: TimeInterval {
        lineSeconds + max(popSeconds, ringSeconds, wordsDelay + wordsSeconds)
    }

    /// How far `elapsed` has got through `seconds`, 0 to 1.
    static func share(of elapsed: TimeInterval, over seconds: TimeInterval) -> Double {
        min(1, max(0, elapsed / seconds))
    }

    /// The line's progress as it climbs: SwiftUI's own ease in and out, exactly 0 and 1 at the
    /// ends, so a line all the way along is the whole of it.
    static func eased(_ progress: Double) -> Double {
        guard progress > 0 else { return 0 }
        guard progress < 1 else { return 1 }
        return UnitCurve.easeInOut.value(at: progress)
    }

    /// A point popping in as `progress` runs from 0 to 1: from nothing to a quarter past its size
    /// and back to it, easing out.
    static func pop(_ progress: Double) -> Double {
        guard progress > 0 else { return 0 }
        guard progress < 1 else { return 1 }
        let back = progress - 1
        return 1 + (popOvershoot + 1) * back * back * back + popOvershoot * back * back
    }

    /// How far a point overshoots as it pops: an ease back out this strong peaks at a quarter past
    /// the point's size, halfway through. The points are small, and the usual tenth past would
    /// barely show on them.
    static let popOvershoot = 3.0

    /// The opacity of line `index` of the `count` lines the words run to, `elapsed` seconds into
    /// their fading in. Every line is there once the words' time is up, whatever the stagger's
    /// rounding leaves.
    static func wordsOpacity(line index: Int, of count: Int, after elapsed: TimeInterval) -> Double {
        guard elapsed < wordsSeconds else { return 1 }
        let stagger = count > 1
            ? min(wordsLineStagger, (wordsSeconds - wordsLineSeconds) / Double(count - 1))
            : 0
        return share(of: elapsed - Double(index) * stagger, over: wordsLineSeconds)
    }
}

// MARK: - The line so far

extension OnboardingPlanDrawing {

    /// A point on the line as drawn: `day` days from today and the goal then. Fractions, since the
    /// line drawn so far ends wherever its tip has got to.
    struct LinePoint: Hashable, Sendable {
        let day: Double
        let steps: Double
    }

    /// The plan's line drawn `fraction` of the way along its days: its own points short of the tip,
    /// then the tip, on the segment it has reached, so the line so far lies on the whole one.
    /// Nothing at 0, and every point at 1.
    ///
    /// **A tip on one of the plan's points takes its place** rather than joining it: the chart
    /// names its points by day.
    static func line(of points: [WalkPlanProjection.Point], drawnTo fraction: Double) -> [LinePoint] {
        let whole = points.map { LinePoint(day: Double($0.day), steps: Double($0.steps)) }
        guard fraction < 1 else { return whole }
        guard fraction > 0, let first = whole.first, let last = whole.last else { return [] }
        let tip = first.day + (last.day - first.day) * fraction
        var soFar = whole.filter { $0.day < tip }
        if let before = soFar.last, let after = whole.first(where: { $0.day >= tip }) {
            let along = (tip - before.day) / (after.day - before.day)
            soFar.append(LinePoint(day: tip, steps: before.steps + (after.steps - before.steps) * along))
        }
        return soFar
    }

    /// How strong the fill is at the top of the line drawn so far, `drawnTop`, as a share of its
    /// strength at the top of the whole line, `wholeTop`, over the chart's `floor`: 1 once the line
    /// is drawn to its top.
    ///
    /// **The fill fades over its own height**, from the line down to the floor, so a fill cut short
    /// at a low tip would otherwise be as strong under it as the finished fill is at the target, and
    /// then dim as the line rose. Scaled to where the tip is, every stretch of the fill is drawn at
    /// the strength it keeps, and only its reach changes.
    static func fillStrength(atTop drawnTop: Double, of wholeTop: Double, over floor: Double) -> Double {
        guard wholeTop > floor else { return 1 }
        return min(1, max(0, (drawnTop - floor) / (wholeTop - floor)))
    }
}

// MARK: - The line on the card

/// The chart on the "Where it goes" card and the words under it, drawn in as the page arrives
/// (`OnboardingPlanDrawing`) or simply there.
///
/// **The drawing is this view's**, as the typewriter's typing is its header's: state that starts
/// afresh on every arrival, since the shell builds a page anew each time it shows it, and tasks
/// that end with the page whichever way the reader leaves it.
///
/// **To VoiceOver the chart is one element, read as the words under it**, which say what it
/// shows; the words are hidden there, where they would be read twice.
struct OnboardingPlanLine: View {

    let dailyGoal: Int
    /// "8,000 steps a day by Sunday, November 8, if you walk your plan".
    let words: Text
    /// Whether the line draws itself in (`OnboardingPlanDrawing.drawsOnArrival`). A page that
    /// loses it on the way, Reduce Motion coming on, finishes at once.
    let drawsIn: Bool

    @State private var drawing: OnboardingPlanDrawing

    /// Whether the push onto the page has landed (`OnboardingPlanDrawing.leadIn`).
    @State private var hasLanded = false

    /// Whether the chart is half on screen. Taken to be until the scroll view says otherwise, so a
    /// chart it never reports on still draws, at worst unseen.
    @State private var isOnScreen = true

    /// Spelled out because the private state above would otherwise make the memberwise
    /// initializer private, out of reach of the page that builds the line.
    init(dailyGoal: Int, words: Text, drawsIn: Bool) {
        self.dailyGoal = dailyGoal
        self.words = words
        self.drawsIn = drawsIn
        self._drawing = State(initialValue: drawsIn ? .waiting : .drawn)
    }

    var body: some View {
        TimelineView(.animation(paused: !drawing.isDrawing)) { context in
            let frame = drawing.frame(at: context.date)
            VStack(alignment: .leading, spacing: Self.spacing) {
                OnboardingPlanChart(dailyGoal: dailyGoal, frame: frame)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(words)
                    .accessibilityIdentifier(AccessibilityID.Onboarding.planChart)

                words
                    .font(.subheadline)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .fixedSize(horizontal: false, vertical: true)
                    .onboardingPlanWords(fadedInFor: frame.words)
                    .opacity(Self.showsWords ? 1 : 0)
                    .accessibilityHidden(true)
            }
        }
        .onScrollVisibilityChange(threshold: 0.5) { isVisible in
            isOnScreen = isVisible
            startIfDue()
        }
        .task {
            guard drawing.isWaiting else { return }
            do {
                try await waitToLand()
            } catch {
                return
            }
            hasLanded = true
            startIfDue()
        }
        // Keyed to the drawing, so starting it starts the wait for its end.
        .task(id: drawing) { await settleOnceDrawn() }
        .onChange(of: drawsIn) { _, drawsIn in
            if !drawsIn { drawing.settle() }
        }
    }

    /// Waits for the push onto the page to land (`OnboardingPlanDrawing.leadIn`), at the drawing's
    /// own pace.
    ///
    /// In the App Store preview's take of the page (`VideoShot.plan`) it waits for the take
    /// instead: for the clap to come down, which is where the take starts, and then for
    /// `VideoShot.planLineHold` seconds of it, so the shot opens on the page at rest and the line
    /// climbs as far into every take whatever the launch cost.
    private func waitToLand() async throws {
        #if DEBUG && os(iOS)
        if VideoShot.launched == .plan {
            if TakeMarks.isRecording {
                while TakeMarks.launchedAt == nil {
                    try await Task.sleep(for: .milliseconds(16))
                }
            }
            try await Task.sleep(for: .seconds(VideoShot.planLineHold * OnboardingPlanDrawing.timeScale))
            return
        }
        #endif
        try await Task.sleep(for: OnboardingPlanDrawing.leadIn * OnboardingPlanDrawing.timeScale)
    }

    /// Starts the drawing once the page has landed and the chart is half on screen, whichever
    /// comes second.
    private func startIfDue() {
        guard hasLanded, isOnScreen, drawing.isWaiting else { return }
        drawing.start(at: .now)
        #if DEBUG && os(iOS)
        TakeMarks.record(.planLine)
        #endif
    }

    /// Settles a running drawing once it has run its course, which stops the chart being redrawn a
    /// frame at a time. Leaving the page stops the wait.
    private func settleOnceDrawn() async {
        guard let seconds = drawing.secondsToDrawn(from: .now) else { return }
        do {
            try await Task.sleep(for: .seconds(seconds))
        } catch {
            return
        }
        drawing.settle()
    }

    /// Between the chart and the words under it: the card's own spacing, so the two sit in it as
    /// they did as rows of the card.
    static let spacing: CGFloat = 12

    /// Whether the words under the chart are drawn: everywhere but the App Store preview's take of
    /// the page (`VideoShot.plan`). They name a date, which a preview shown for months would show
    /// out of date. They keep their place either way, laid out whole from the first frame as they
    /// always are, so nothing on the card moves for their absence.
    static var showsWords: Bool {
        #if DEBUG
        VideoShot.launched != .plan
        #else
        true
        #endif
    }
}

// MARK: - The words

/// Draws the words under the chart a line at a time, each fading in a beat after the one above it,
/// as the reference's caption does (`OnboardingPlanDrawing.wordsOpacity`). The words are laid out
/// whole from the first frame, so nothing moves as they appear.
struct OnboardingPlanWordsRenderer: TextRenderer, Equatable {

    /// How long the words have been fading in.
    let elapsed: TimeInterval

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for (index, line) in layout.enumerated() {
            var lineContext = context
            lineContext.opacity *= OnboardingPlanDrawing.wordsOpacity(line: index, of: layout.count, after: elapsed)
            lineContext.draw(line)
        }
    }
}

extension View {

    /// The text in this view faded in a line at a time, `elapsed` seconds in, or drawn as any other
    /// text is once every line of it is there.
    @ViewBuilder
    func onboardingPlanWords(fadedInFor elapsed: TimeInterval) -> some View {
        if elapsed < OnboardingPlanDrawing.wordsSeconds {
            textRenderer(OnboardingPlanWordsRenderer(elapsed: elapsed))
        } else {
            self
        }
    }
}

// MARK: - The ring

/// The ring the end's point sends out as the line reaches it: the reference's badge at the end of
/// its line, as a ripple rather than a mark that stays, so the finished chart is the one the page
/// always drew.
struct OnboardingPlanRing: View {

    /// How far it has spread: 0 as the line arrives, 1 as it is gone.
    let spread: Double

    var body: some View {
        let grown = UnitCurve.easeOut.value(at: spread)
        let diameter = Metrics.startDiameter + (Metrics.endDiameter - Metrics.startDiameter) * CGFloat(grown)
        Circle()
            .stroke(Color.accentColor, lineWidth: Metrics.lineWidth)
            .frame(width: diameter, height: diameter)
            .opacity(Metrics.opacity * (1 - spread))
            .accessibilityHidden(true)
    }

    enum Metrics {
        /// About the size of the end's point, which it leaves from.
        static let startDiameter: CGFloat = 9
        /// Two and a half times it: clear of the point, and inside the card's padding at the
        /// chart's trailing edge.
        static let endDiameter: CGFloat = 22
        static let lineWidth: CGFloat = 1.5
        /// As it leaves the point, fading to nothing as it spreads.
        static let opacity: Double = 0.6
    }
}
