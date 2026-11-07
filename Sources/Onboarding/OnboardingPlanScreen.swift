import Charts
import CreatureCarousel
import Models
import Progression
import SharedUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The page after the loader, and the thing the reader is about to pay for: "Your plan: 4,800
/// steps a day", then where the plan goes if they walk it, what it buys the companion, the
/// answers it was built from, and how it is set. A new reader goes on from it to the rating
/// page; in the Settings replay it follows the Health page and is the last page. Its controls -
/// Continue, or Open Health with "Not now" beside it - are in the shell's pinned bar below the
/// page (`OnboardingStepControls`).
///
/// **A plan for every reader.** With a week of steps the plan is the tank's own goal, the
/// week's average plus about five minutes of walking (`StepPace`); with too little of the week
/// to read, or no steps at all, it is the starting goal the tank sets from how active the
/// reader said their days are (`DailyWalkGoal.starterSteps`), so the plan before the price and
/// the goal under the steps bar the next day cannot disagree. It used to be the pace page,
/// which showed the plan only with a week and said "You're all set" without one.
///
/// **Every number on it is arithmetic the app does.** Where it goes is the goal's own rise,
/// read at its most cautious (`WalkPlanProjection`); how soon the companion grows up is
/// `StepPace`'s rule; the first three creatures are the first three tanks' budgets at the
/// rising plan. The 8,000 a day it rises toward is cited, under "How we set it".
///
/// **Not a lock when no steps come back**, and that is deliberate: Health does not tell an app
/// whether read access was granted, so a page that let nobody past without steps would also
/// trap people who allowed access but have none to give - an iPad, a phone with Fitness
/// Tracking off - and App Review, whose devices have never returned a step. The page shows the
/// plan the reader would get, asks for Steps with the Health app as the way there, and keeps
/// "Not now" beside it.
///
/// **Nothing on it leaves the device**: the plan, the reader's usual steps and the days are
/// all HealthKit-derived or read from answers about their body.
///
/// **It scrolls**, the reference's results page's way: a phone shows the plan and where it goes,
/// and the rest is below.
///
/// **Where it goes draws itself in** on the way forward: the line climbs from the plan's start to
/// 8,000 a day and the day it gets there fades in under it (`OnboardingPlanDrawing`).
struct OnboardingPlanScreen: View {

    /// Which of the three plans the page draws: the week's, the answers' with Health readable,
    /// or the answers' with no steps and the ask for them.
    let content: OnboardingFeature.State.PlanContent
    let plan: OnboardingFeature.Plan
    /// The day the plan starts, which the day it reaches its target is counted from: today,
    /// read by the shell as the page is drawn, and pinned in snapshots.
    let today: Date
    /// Stills the particles in the companion's tank.
    let reduceMotion: Bool
    /// Whether the line on "Where it goes" draws itself in as the page arrives, or is simply there
    /// (`OnboardingPlanDrawing.drawsOnArrival`).
    let drawsLine: Bool
    /// Whether "How we set it" is open.
    @Binding var showsHowWeSetIt: Bool
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    /// Forces the iPad wording of the ask in snapshots. `nil` reads the real device, which is
    /// what ships.
    var forcedIsPad: Bool?
    /// Opens the page scrolled to this point of its content in snapshots, so a capture can show
    /// the cards below a phone's fold. `nil` opens it at the top, which is what ships.
    var forcedScrollAnchor: UnitPoint?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// What the day the plan reaches its target is counted and written in: the environment's,
    /// as a `Text` of a date would read them. The locale's clock also picks the reminder row's
    /// words (`reminderLine`).
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    /// The goals' and the reminder's symbols, in a column as wide as the text beside them is
    /// large, so the rows start at one edge.
    @ScaledMetric(relativeTo: .body) private var rowSymbolWidth: CGFloat = 24
    /// The companion's tank beside what the plan buys it.
    @ScaledMetric(relativeTo: .headline) private var tankSide: CGFloat = 64

    /// Spelled out because the private environment and metrics above would otherwise make the
    /// memberwise initializer private, out of reach of the shell that builds this screen.
    init(
        content: OnboardingFeature.State.PlanContent,
        plan: OnboardingFeature.Plan,
        today: Date,
        reduceMotion: Bool,
        drawsLine: Bool,
        showsHowWeSetIt: Binding<Bool>,
        focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding,
        forcedIsPad: Bool? = nil,
        forcedScrollAnchor: UnitPoint? = nil
    ) {
        self.content = content
        self.plan = plan
        self.today = today
        self.reduceMotion = reduceMotion
        self.drawsLine = drawsLine
        self._showsHowWeSetIt = showsHowWeSetIt
        self.focusedStep = focusedStep
        self.forcedIsPad = forcedIsPad
        self.forcedScrollAnchor = forcedScrollAnchor
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Self.cardSpacing) {
                header

                if content == .noSteps {
                    ask
                }

                whereItGoes

                // Without steps nothing grows, so a number of days would be a promise the tank
                // cannot keep: the ask above says what the companion is waiting for instead.
                if content != .noSteps {
                    companion
                }

                answers

                howWeSetIt
            }
            .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)
            .padding(.top, OnboardingQuestionMetrics.topPadding)
            .padding(.bottom, OnboardingQuestionMetrics.bottomGap)
            // About a card's width on an iPad, where the page's width would stretch the chart
            // and the cards into strips.
            .frame(maxWidth: Self.maxWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        // The initial offset only: a page shorter than the screen still sits at the top.
        .defaultScrollAnchor(forcedScrollAnchor, for: .initialOffset)
        // A phone shows the plan and where it goes; the rest is below the pinned bar, and this
        // is the one thing that says so before the reader scrolls.
        .scrollIndicatorsFlash(onAppear: true)
    }

    // MARK: The plan

    private var header: some View {
        VStack(spacing: 12) {
            // Dropped at accessibility sizes, where the plan needs the room - the pitch pages
            // drop their pictures on the same rule.
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "figure.walk")
                    .font(.system(size: 56, weight: .regular))
                    .foregroundStyle(.orange)
                    .symbolRenderingMode(.hierarchical)
                    .accessibilityHidden(true)
            }

            // Formatted by the environment's locale, so the grouping separator follows the
            // language the rest of the tour is drawn in.
            Text("Onboarding.Plan.Title \(plan.dailyGoal, format: .number)", bundle: .module)
                .font(.largeTitle.bold())
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(focusedStep, equals: .plan)

            subtitle
                .font(.body)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
    }

    /// What the plan costs, against the reader's usual week - or, set from their answers, that it
    /// is a place to start and moves with them once Health has their week.
    @ViewBuilder
    private var subtitle: some View {
        if let usual = plan.usualSteps {
            Text("Onboarding.Plan.Usual \(usual, format: .number)", bundle: .module)
                .accessibilityIdentifier(AccessibilityID.Onboarding.planAverage)
        } else {
            Text("Onboarding.Plan.Start", bundle: .module)
        }
    }

    // MARK: The ask

    /// No steps came back: the reader either declined or allowed access on a device with none to
    /// give, and the page cannot tell which, so it says only what is true of both. Its Open
    /// Health and Not now are in the pinned bar.
    private var ask: some View {
        OnboardingPlanCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Onboarding.Plan.NoSteps.Title", bundle: .module)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                askDetail
                    .font(.subheadline)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// An iPad has no step counter, so its steps can only arrive from an iPhone or a Watch
    /// through Health - the phone's "turn on Steps" would send the reader to a switch that cannot
    /// help. Read here rather than threaded through state because it is a device constant, not an
    /// input that changes. The tank's own notice makes the same split (`StepsAccessNoticeView`).
    private var askDetail: Text {
        isPad
            ? Text("Onboarding.Plan.NoSteps.Pad", bundle: .module)
            : Text("Onboarding.Plan.NoSteps.Subtitle", bundle: .module)
    }

    private var isPad: Bool {
        if let forcedIsPad { return forcedIsPad }
        #if os(iOS)
        return UIDevice.current.userInterfaceIdiom == .pad
        #else
        return false
        #endif
    }

    // MARK: Where it goes

    /// Where the plan goes: its line toward 8,000 a day and the day it gets there - or, for a plan
    /// already at 8,000 a day or past it, the plan against the target on a scale, under "Already
    /// past the target".
    ///
    /// **A plan with no way to go is not drawn as a line.** Its line ran flat over the target's
    /// dashed rule, its own number at the top left and 8,000 at the bottom right, and a reader
    /// takes that left to right, as the plan falling to 8,000. On the scale nothing reads as time,
    /// and the plan's pointer is simply past the target's (`WalkPlanTargetScale`).
    ///
    /// **To VoiceOver** the line is one element, read as the words under it, which say what it
    /// shows; the words are hidden there, where they would be read twice (`OnboardingPlanLine`).
    /// The scale is one element of its own, its two labels, and the words under it follow: the
    /// labels say where the plan is, and the words what that means.
    ///
    /// **The line draws itself in** as the page arrives, the reference's chart's way, and the words
    /// under it fade in once it gets there (`OnboardingPlanDrawing`). The scale is simply there:
    /// nothing on it climbs.
    private var whereItGoes: some View {
        OnboardingPlanCard {
            VStack(alignment: .leading, spacing: 12) {
                if plan.hasReachedTarget {
                    reachedTitle

                    WalkPlanTargetScale(
                        goal: plan.dailyGoal,
                        target: WalkPlanProjection.targetSteps,
                        ink: .overWater
                    )
                    .font(.subheadline)
                    .accessibilityIdentifier(AccessibilityID.Onboarding.planChart)

                    targetLine
                        .font(.subheadline)
                        .sceneOverlayForegroundStyle(secondary: true)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    cardTitle("Onboarding.Plan.Where.Title")

                    OnboardingPlanLine(dailyGoal: plan.dailyGoal, words: targetLine, drawsIn: drawsLine)
                }
            }
        }
    }

    /// "Already past the target", or "Already at the target" for a plan of exactly 8,000 a day,
    /// behind the check today's walk wears on the tank once its goal is met. A header to
    /// VoiceOver, as the card's other title is; the check is decorative.
    private var reachedTitle: some View {
        let title: LocalizedStringKey = plan.dailyGoal > WalkPlanProjection.targetSteps
            ? "Onboarding.Plan.Where.PastTarget"
            : "Onboarding.Plan.Where.AtTarget"
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.white, Color.green)
                .accessibilityHidden(true)
            Text(title, bundle: .module)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .font(.title3.bold())
    }

    /// "8,000 steps a day by Sunday, November 8, if you walk your plan", or, for a plan already
    /// past 8,000 a day, "Your plan is already above 8,000 steps a day. Walk it to stay there." -
    /// "already at" for a plan of exactly 8,000.
    ///
    /// The Progress tab's Your plan card says the same sentence every day after, so it is one
    /// sentence in `SharedUI` (`WalkPlanWords`), counted here from the day the page is drawn.
    private var targetLine: Text {
        WalkPlanWords.targetLine(
            goal: plan.dailyGoal,
            target: WalkPlanProjection.targetSteps,
            daysToTarget: plan.daysToTarget,
            from: today,
            locale: locale,
            calendar: calendar,
            timeZone: timeZone
        )
    }

    // MARK: The companion

    /// The companion, grown up, beside how soon walking the plan grows it up - and, on a first
    /// run, how soon the first three creatures would be.
    private var companion: some View {
        OnboardingPlanCard {
            HStack(alignment: .center, spacing: 16) {
                // The creature grown up, in its own water: what the days beside it buy. None
                // without a companion to name, which is the replay with no tank running.
                if let species = plan.companion {
                    CreatureCarouselTank(species: species, reduceMotion: reduceMotion)
                        .frame(width: tankSide, height: tankSide)
                }

                VStack(alignment: .leading, spacing: 4) {
                    growsUpLine
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    if let weeks = plan.firstThreeWeeks {
                        Text("Onboarding.Plan.FirstThree \(weeks)", bundle: .module)
                            .font(.subheadline)
                            .sceneOverlayForegroundStyle(secondary: true)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        // One element, its lines read together: the tank is a picture of the creature the first
        // line names.
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.Onboarding.planCompanion)
    }

    /// "Pip grows up in about 8 days", or "Your companion grows up in about 8 days" without a
    /// name - and past two weeks the encouragement instead, since "about 27 days" tells somebody
    /// who walks very little to give up.
    ///
    /// **The days are a phrase of their own** ("in about 8 days"), put into a line that says
    /// the name, so the plural is chosen by the number alone. The name is the reader's own text,
    /// so it goes in as an argument, never as part of a key; no line ends on a word that would
    /// agree with it.
    private var growsUpLine: Text {
        guard let days = plan.daysToGrowUp else {
            guard let name = plan.name else {
                return Text("Onboarding.Plan.Companion.Encouragement.NoName", bundle: .module)
            }
            return Text("Onboarding.Plan.Companion.Encouragement \(name)", bundle: .module)
        }
        let inDays = Text("Onboarding.Plan.Companion.Days \(days)", bundle: .module)
        guard let name = plan.name else {
            return Text("Onboarding.Plan.Companion.NoName \(inDays)", bundle: .module)
        }
        return Text("Onboarding.Plan.Companion \(name) \(inDays)", bundle: .module)
    }

    // MARK: The answers

    /// What the plan is built on: the reader's week, what they told the tour, or a typical day -
    /// and the answers it hands back, a row each: the goals ticked on the goal page, with the
    /// symbols they were ticked beside, and the reminder the reminders page set.
    ///
    /// **Without an answer to hand back** - the Settings replay of an install that was never asked
    /// its goals - the card says only what the plan is built on.
    @ViewBuilder
    private var answers: some View {
        if plan.goals.isEmpty && plan.reminderTime == nil {
            OnboardingPlanCard {
                row(symbol: basisSymbol, text: basisLine)
            }
        } else {
            OnboardingPlanCard {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        cardTitle("Onboarding.Plan.Answers.Title")
                        basisLine
                            .font(.subheadline)
                            .sceneOverlayForegroundStyle(secondary: true)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    ForEach(plan.goals, id: \.self) { goal in
                        row(symbol: goal.symbol, text: goal.label, detail: goal.planLine(dailyGoal: plan.dailyGoal))
                    }

                    if let reminder = plan.reminderTime {
                        row(symbol: "bell.fill", text: reminderLine(reminder))
                            .accessibilityIdentifier(AccessibilityID.Onboarding.planReminder)
                    }
                }
            }
        }
    }

    /// "A nudge at 12:30": the reminder the reminders page set, in the reader's own clock.
    ///
    /// **A time whose hour that clock shows as 1 takes the one-o'clock key**, for the languages
    /// whose article before the time agrees with the hour: "a la 1:30", "all’1:30", "à 1:30",
    /// where every other hour takes "a las", "alle", "às". Picked from the locale the time is
    /// drawn in (`OnboardingWalkTimeClock.showsOneOClock`), so 13:30 takes it on a 12-hour
    /// clock, which draws it as 1:30 PM, and not on a 24-hour one.
    private func reminderLine(_ reminder: Date) -> Text {
        if OnboardingWalkTimeClock.showsOneOClock(at: reminder, locale: locale) {
            return Text("Onboarding.Plan.Reminder.OneOClock \(reminder, format: .dateTime.hour().minute())", bundle: .module)
        }
        return Text("Onboarding.Plan.Reminder \(reminder, format: .dateTime.hour().minute())", bundle: .module)
    }

    /// "Based on your last 7 days", "Based on what you told us" or "Based on a typical day".
    private var basisLine: Text {
        switch plan.basis {
        case .week:    Text("Onboarding.Plan.Basis.Week \(StepPace.windowDays)", bundle: .module)
        case .answers: Text("Onboarding.Plan.Basis.Answers", bundle: .module)
        case .typical: Text("Onboarding.Plan.Basis.Typical", bundle: .module)
        }
    }

    private var basisSymbol: String {
        switch plan.basis {
        case .week:    "calendar"
        case .answers: "person.fill"
        case .typical: "figure.walk"
        }
    }

    /// One row on the answers card: its symbol, then its words, and under them what the plan
    /// does for that answer where it has a `detail` (a goal's `planLine`). One element to
    /// VoiceOver, the words alone: the symbol is decorative.
    private func row(symbol: String, text: Text, detail: Text? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol)
                .font(.body)
                .symbolRenderingMode(.hierarchical)
                .frame(width: rowSymbolWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                text
                    .font(detail == nil ? .body : .body.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    detail
                        .font(.subheadline)
                        .sceneOverlayForegroundStyle(secondary: true)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: How we set it

    /// How the daily goal is worked out, and the study behind the 8,000 a day it rises toward:
    /// the reference's "How we make recommendations", open only when the reader opens it. The
    /// Progress tab's Your plan card opens onto the same words (`WalkPlanHowWeSetIt`), drawn here
    /// in the water's ink.
    private var howWeSetIt: some View {
        OnboardingPlanCard {
            WalkPlanHowWeSetIt(
                isExpanded: $showsHowWeSetIt,
                goalWindowDays: StepPace.windowDays,
                target: WalkPlanProjection.targetSteps,
                ink: .overWater
            )
            .accessibilityIdentifier(AccessibilityID.Onboarding.planHowWeSetIt)
        }
    }

    // MARK: Pieces

    /// A card's title, a size above its lines, and a header to VoiceOver, so the rotor finds each
    /// card.
    private func cardTitle(_ key: LocalizedStringKey) -> some View {
        Text(key, bundle: .module)
            .font(.title3.bold())
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    static let cardSpacing: CGFloat = 16
    /// The widest the page's column is drawn, on an iPad.
    static let maxWidth: CGFloat = 560
}

// MARK: - A card

/// One card on the plan page: the tour's cards' clear glass and thin stroke over the water, as
/// the how-it-helps, different and building pages' cards have. It states something rather than
/// asking, so nothing about it may read as a choice.
struct OnboardingPlanCard<Content: View>: View {

    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .sceneOverlayForegroundStyle()
            .padding(16)
            .glassSurface(in: shape, clear: true)
            .overlay {
                shape.strokeBorder(Color.secondary.opacity(0.2), lineWidth: 0.5)
            }
    }
}

// MARK: - The line

/// The line on the "Where it goes" card: the reader's daily goal from today, rising 500 a week
/// to 8,000 a day (`WalkPlanProjection.curve`). The target is a dashed rule, "Target: 8,000", and
/// the plan starts at a point, "Start: 4,800".
///
/// **No axes.** The line says one thing - up to here, by then - and the words under it say when;
/// a grid of dates and step counts would only be more numbers to read. **So every number carries
/// its name** (`WalkPlanBarLabel`): bare, two numbers read as the two ends of one journey.
///
/// **For a plan short of the target.** One already there has no line to draw: the page draws it
/// against the target on a scale instead (`WalkPlanTargetScale`). Handed one anyway, the chart
/// holds it flat above the rule, with the labels swapped to the sides the line leaves clear.
///
/// **Drawn a frame at a time while the page draws it in** (`OnboardingPlanDrawing.Frame`): the
/// line as far as the tip has got, its fill under it at the strength it keeps
/// (`OnboardingPlanDrawing.fillStrength`), each point as far as it has popped, and the ring the end
/// sends out. The rule and its label are there throughout, as what the line climbs to. Days and
/// steps are plotted as fractions, since the tip lands between the plan's days.
struct OnboardingPlanChart: View {

    let dailyGoal: Int
    /// How much of the chart is drawn: all of it, but while the page draws the line in.
    var frame: OnboardingPlanDrawing.Frame = .drawn

    var body: some View {
        let points = WalkPlanProjection.curve(startingAt: dailyGoal)
        let target = WalkPlanProjection.targetSteps
        // Past the target the plan's line runs above the rule, so the two labels swap sides to
        // stay clear of the line they would otherwise sit on.
        let isPastTarget = dailyGoal >= target
        let low = min(dailyGoal, target)
        let high = max(dailyGoal, target)
        let margin = max(Self.minimumMargin, (high - low) / 4)
        let bottom = Double(max(0, low - margin))
        let lastDay = Double(points.last?.day ?? WalkPlanProjection.flatDays)
        let line = OnboardingPlanDrawing.line(of: points, drawnTo: frame.line)
        let fillTop = Self.fillTopOpacity(
            strength: OnboardingPlanDrawing.fillStrength(
                atTop: line.map(\.steps).max() ?? bottom,
                of: Double(points.map(\.steps).max() ?? 0),
                over: bottom
            )
        )

        Chart {
            ForEach(line, id: \.day) { point in
                AreaMark(
                    x: .value(WalkPlanWords.chartDay, point.day),
                    yStart: .value(WalkPlanWords.chartFloor, bottom),
                    yEnd: .value(WalkPlanWords.chartSteps, point.steps)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.accentColor.opacity(fillTop), Color.accentColor.opacity(Self.fillFloorOpacity)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value(WalkPlanWords.chartDay, point.day),
                    y: .value(WalkPlanWords.chartSteps, point.steps)
                )
                .foregroundStyle(Color.accentColor)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }

            RuleMark(y: .value(WalkPlanWords.chartTarget, Double(target)))
                .foregroundStyle(.secondary)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .annotation(position: isPastTarget ? .bottom : .top, alignment: .trailing, spacing: 4) {
                    WalkPlanBarLabel(.target, value: target, ink: .overWater)
                        .font(.caption)
                }

            // Always a mark, even before it pops, so its label keeps its place: the label fades
            // in where it will stay.
            if let first = points.first {
                PointMark(
                    x: .value(WalkPlanWords.chartDay, Double(first.day)),
                    y: .value(WalkPlanWords.chartSteps, Double(first.steps))
                )
                .foregroundStyle(Color.accentColor)
                .symbolSize(Self.symbolSize(popped: frame.start))
                .opacity(frame.start > 0 ? 1 : 0)
                .annotation(position: isPastTarget ? .top : .bottom, alignment: .leading, spacing: 4) {
                    WalkPlanBarLabel(.start, value: first.steps, ink: .overWater)
                        .font(.caption)
                        .opacity(frame.startLabel)
                }
            }

            if !isPastTarget, let last = points.last {
                PointMark(
                    x: .value(WalkPlanWords.chartDay, Double(last.day)),
                    y: .value(WalkPlanWords.chartSteps, Double(last.steps))
                )
                .foregroundStyle(Color.accentColor)
                .symbolSize(Self.symbolSize(popped: frame.end))
                .opacity(frame.end > 0 ? 1 : 0)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        // Room at both ends for the points, which would otherwise be cut in half at the edges.
        .chartXScale(domain: 0...lastDay, range: .plotDimension(padding: 8))
        .chartYScale(domain: bottom...Double(high + margin))
        // The ring the end sends out as the line reaches it. Behind the chart, so the target's
        // label stays readable over it, and outside it, so nothing clips it at the chart's edge.
        .chartBackground { proxy in
            if let spread = frame.ring, !isPastTarget, let last = points.last {
                GeometryReader { geometry in
                    if let plot = proxy.plotFrame,
                       let x = proxy.position(forX: Double(last.day)),
                       let y = proxy.position(forY: Double(last.steps)) {
                        let origin = geometry[plot].origin
                        OnboardingPlanRing(spread: spread)
                            .position(x: origin.x + x, y: origin.y + y)
                    }
                }
            }
        }
        .sceneOverlayForegroundStyle()
        .frame(height: Self.height)
    }

    /// A point's symbol size as it pops: `pointSize` at rest, and nothing before it starts. The
    /// size is an area, so it grows with the square of how far the point has popped.
    private static func symbolSize(popped: Double) -> CGFloat {
        pointSize * CGFloat(popped * popped)
    }

    /// How strong the accent is at the top of the fill, for a fill `strength` of the way up to
    /// the top of the whole line (`OnboardingPlanDrawing.fillStrength`): `fillFullOpacity` for
    /// the finished line.
    private static func fillTopOpacity(strength: Double) -> Double {
        guard strength < 1 else { return fillFullOpacity }
        return fillFloorOpacity + (fillFullOpacity - fillFloorOpacity) * strength
    }

    /// The fill's accent at the top of the finished line, fading to `fillFloorOpacity` at the floor.
    private static let fillFullOpacity = 0.35
    private static let fillFloorOpacity = 0.02

    static let height: CGFloat = 120
    /// The least room above and below the line and the rule, in steps: a plan a hundred steps
    /// short of the target still draws two lines, not one.
    static let minimumMargin = 400
    static let pointSize: CGFloat = 60
}

// MARK: - What the page draws

extension OnboardingFeature {

    /// Everything the plan page draws, worked out from what the tour knows as the page is drawn
    /// (`State.plan`).
    struct Plan: Hashable, Sendable {

        /// What the plan is set from.
        enum Basis: Hashable, Sendable {
            /// The reader's last week in Health: its average plus about five minutes of walking.
            case week
            /// Too little of the week to read, and the reader said how active their days are:
            /// the starting goal for that answer.
            case answers
            /// Too little of the week to read, and nothing said about the reader's days - the
            /// Settings replay of an install whose tour never asked: 5,000, about what most
            /// people walk.
            case typical
        }

        /// The daily goal the page leads with.
        let dailyGoal: Int
        /// The reader's usual steps a day, the week's average; `nil` for a plan set from the
        /// answers.
        let usualSteps: Int?
        let basis: Basis
        /// How soon the creature the page names grows up walking the plan, or `nil` past two
        /// weeks (`StepPace.daysToGrowUp`).
        let daysToGrowUp: Int?
        /// How many weeks the first three creatures take at the rising plan, or `nil` where the
        /// page does not say: in the Settings replay, where they are not the reader's first, and
        /// wherever `daysToGrowUp` is too far off to name.
        let firstThreeWeeks: Int?
        /// The goals the reader ticked, in the goal page's order.
        let goals: [OnboardingProfile.Goal]
        /// When the walk reminder this run of the tour set fires, or `nil` when it set none.
        let reminderTime: Date?
        /// The companion's name, or `nil` for the page's no-name copy.
        let name: String?
        /// The creature the page names, drawn grown up beside its days, or `nil` for none.
        let companion: Species?

        /// How many days from today the plan reaches 8,000 a day, or `nil` for a plan already
        /// there (`WalkPlanProjection.daysToTarget`).
        var daysToTarget: Int? {
            WalkPlanProjection.daysToTarget(fromGoal: dailyGoal)
        }

        /// Whether the plan is already at 8,000 a day or past it, with nowhere to rise: the page
        /// draws it against the target on a scale rather than as a line rising toward it.
        var hasReachedTarget: Bool {
            daysToTarget == nil
        }
    }
}

extension OnboardingFeature.State {

    /// Which plan the plan page draws, from what is known when it is drawn.
    enum PlanContent: Hashable {
        /// A week came back: the plan it sets.
        case week(StepPace)
        /// Steps are readable, but the last week holds too little to say anything honest - a
        /// phone that stayed on a desk, or a new one: the plan from the reader's answers.
        case noWeek
        /// No steps came back: declined, or granted on a device with none to give. The page
        /// cannot tell those apart. It shows the plan from the reader's answers, as what they
        /// would get, and asks for Steps.
        case noSteps
    }

    /// Mid-read after a return from the Health app, the page keeps its Open Health ask rather
    /// than trading it for Continue for the moment before the week's plan replaces it - one
    /// change, not two.
    var planContent: PlanContent {
        if let stepPace { return .week(stepPace) }
        return healthKitConnected && !isLoadingPace ? .noWeek : .noSteps
    }

    /// What the plan page draws (`OnboardingFeature.Plan`).
    ///
    /// **The plan is the goal the tank sets**: the week's, or without one the starting goal for
    /// how active the reader said their days are, 5,000 for a reader never asked
    /// (`DailyWalkGoal.starterSteps`).
    ///
    /// **The first three creatures only on a first run**: the Settings replay's reader has raised
    /// some already, and "your first three" would be wrong about them.
    var plan: OnboardingFeature.Plan {
        let dailyGoal = stepPace?.dailyGoal ?? DailyWalkGoal.starterSteps(for: profile.activity)
        let basis: OnboardingFeature.Plan.Basis = if stepPace != nil {
            .week
        } else if profile.activity != nil {
            .answers
        } else {
            .typical
        }
        let daysToGrowUp = StepPace.daysToGrowUp(steps: planStepsToGrowUp, goal: dailyGoal)
        let firstThreeWeeks: Int? = if !showsCloseButton, lifetimeTanksStarted == 0, daysToGrowUp != nil {
            WalkPlanProjection.weeks(
                forDays: WalkPlanProjection.days(toWalk: Self.firstThreeTanksSteps, startingAt: dailyGoal)
            )
        } else {
            nil
        }
        return OnboardingFeature.Plan(
            dailyGoal: dailyGoal,
            usualSteps: stepPace?.dailyAverage,
            basis: basis,
            daysToGrowUp: daysToGrowUp,
            firstThreeWeeks: firstThreeWeeks,
            goals: keptGoals,
            reminderTime: planReminderTime,
            name: readersCompanionName,
            companion: readersCompanion
        )
    }

    /// The steps the creature the plan page names still has to walk before it grows up: in the
    /// Settings replay with a tank running, what that tank has left; otherwise a whole tank, the
    /// one the reader starts next - the tank `loadPace` projects the week onto too.
    var planStepsToGrowUp: Int {
        if showsCloseButton, let tank = currentTank, !tank.isCompleted {
            let walked = ProgressionBudgets.creditedStepDelta(
                stepDelta: currentLifetimeSteps - tank.tankStartStepsSnapshot,
                tankOrdinal: tank.tankOrdinal
            )
            return ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal) - walked
        }
        return ProgressionBudgets.stepsBudget(forTankOrdinal: lifetimeTanksStarted + 1)
    }

    /// The first three tanks' steps together: 40,000, 50,000 and 60,000.
    static var firstThreeTanksSteps: Int {
        (1...3).map(ProgressionBudgets.stepsBudget(forTankOrdinal:)).reduce(0, +)
    }

    /// The goals the goal page's Continue kept, in that page's order: what the plan page hands
    /// back. Empty before they are kept.
    var keptGoals: [OnboardingProfile.Goal] {
        let kept = profile.goals ?? []
        return OnboardingProfile.Goal.allCases.filter(kept.contains)
    }

    /// When the reminder the reminders page set fires, on the clock's fixed day
    /// (`OnboardingWalkTimeClock`), or `nil` when this run of the tour set none: declined, "It
    /// changes day to day", or the Settings replay, whose reminders are set in the app's sheet.
    var planReminderTime: Date? {
        guard remindersGranted == true, let time = keptWalkTimeOfDay else { return nil }
        return OnboardingWalkTimeClock.date(hour: time.hour, minute: time.minute)
    }

    /// The creature the plan page names: the one the tour kept, and in the Settings replay the
    /// running tank's, whose name the page says there (`readersCompanionName`). `nil` in a replay
    /// with no tank running, which takes the page's no-name copy. The weather page draws its tank
    /// from it too, so the picture and the name agree.
    var readersCompanion: Species? {
        guard showsCloseButton else { return keptCompanion }
        guard let tank = currentTank, !tank.isCompleted else { return nil }
        return tank.companionSpecies
    }
}
