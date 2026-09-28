import AppDependencies
import Charts
import CreatureSimulation
import Models
import Progression
import SharedUI
import SwiftUI
import TankBackground

// MARK: - The screen for a slide

/// The screen inside page one's phone for `slide`, laid out at `PhoneMockupGeometry.screen`:
/// Pixfin's own tank, Progress tab and Gallery, drawn from the example reader in `sample`, each
/// under the app's tab bar with its own tab selected.
///
/// **Drawn rather than pictured.** Like the widget how-to's pictures of iOS, the screens are
/// views, so they follow the reader's language and appearance where a screenshot is one of each.
///
/// **The tank and the Gallery move as the app's do, the Progress tab is still.** The tank is the
/// app's front door and the thing the reader will open every day, so it moves as it will: its water
/// drifts and its betta swims (`OnboardingConceptTankScreen`). The Gallery's bubbles rise through
/// its water as they do in the app (`OnboardingConceptGalleryWater`). The Progress tab is still, as
/// it is between a reader's taps.
///
/// **Its glass is drawn, not real** (`OnboardingConceptPhoneGlass`), since real Liquid Glass does
/// not turn with the wheel. It falls back where the app's glass does, so under Reduce
/// Transparency and in a snapshot the pills, the morph button, the panel and the tab bar are
/// the opaque surfaces the app's own are.
struct OnboardingConceptPhoneScreen: View {

    let slide: OnboardingConceptSlide
    /// The example reader, dated from the moment the phone is drawn.
    let sample: OnboardingConceptSample
    /// The page's Reduce Motion, which the tank's water and creature, and the Gallery's bubbles, take
    /// as the app's do.
    let reduceMotion: Bool

    var body: some View {
        switch slide {
        case .tank:       OnboardingConceptTankScreen(sample: sample, reduceMotion: reduceMotion)
        case .plan:       OnboardingConceptProgressScreen(sample: sample)
        case .collection: OnboardingConceptGalleryScreen(gallery: OnboardingConceptSample.gallery, reduceMotion: reduceMotion)
        }
    }
}

// MARK: - The tank

/// The tank tab with page one's betta in it, as the app draws it: the tank's water with its
/// duckweed drifting and the betta swimming in it, and over them the tank's chrome - the
/// creature's name and day beside the reminders, sound and share pills, the morph button, and
/// the steps bar with today's walk in a glass panel above the tab bar. Nine days into its tank
/// and a stage short of grown, with the sound on and the tour's reminder set.
///
/// **The water and the creature are the tank's own views.** `TankBackgroundView` draws the
/// journey's water, particles and far-plane blobs, and `CreatureShowcaseView` swims the betta on
/// the tank's own motion, at the tank's own size for a screen this big, so what the reader sees
/// here is what their tank will do.
///
/// **The chrome is drawn to the tank's measurements** (`ActiveTankScreenContent`,
/// `QuickStatPillsView`, `MorphButton`, `DailyWalkView`), which live in the Tank module this one
/// does not link: the same fonts, paddings and ink, its glass drawn to look like the tank's, and
/// nothing in it a control. When the tank's chrome changes, this is the copy to change with it.
struct OnboardingConceptTankScreen: View {

    let reduceMotion: Bool

    private let sample: OnboardingConceptSample
    private let snapshot: WatchTankSnapshot

    init(sample: OnboardingConceptSample, reduceMotion: Bool) {
        self.sample = sample
        self.reduceMotion = reduceMotion
        self.snapshot = sample.tank
    }

    var body: some View {
        OnboardingConceptPhoneFrame(tab: .tank) {
            ZStack {
                water
                creature
            }
        } content: {
            chrome
        }
    }

    // MARK: The tank

    private var tank: Tank? { snapshot.tank }

    private var species: Species? { tank?.companionSpecies }

    private var stage: GrowthStage? { snapshot.creature?.stage }

    private var budget: Int {
        tank.map { ProgressionBudgets.stepsBudget(forTankOrdinal: $0.tankOrdinal) } ?? 0
    }

    private var steps: Int { min(snapshot.tankStepDelta, budget) }

    private var journeyID: Journey.ID { tank?.journeyID ?? BundledJourneyRepository.JourneyID.quietPond }

    /// Whether the water is bright in Light mode, which the steps bar's empty track and the
    /// walk's ring read, as the tank's do.
    private var backdropIsBright: Bool { SceneOverlay.isBrightInLightMode(journeyID: journeyID) }

    // MARK: Water and creature

    /// The tank's water at the keyframe its bar has reached, with the particles drifting and the
    /// far-plane blobs behind them, which the tank draws from its creature scene.
    private var water: some View {
        TankBackgroundView(
            keyframe: keyframe,
            progress: budget > 0 ? Double(steps) / Double(budget) : 0,
            reduceMotion: reduceMotion,
            showsDepthLayer: true
        )
    }

    private var keyframe: Keyframe? {
        guard case let .journey(scene, _) = snapshot.glanceWater else { return nil }
        return scene.keyframe
    }

    /// The betta, swimming where the tank rests it. Nothing on the page touches it: the wheel
    /// takes no taps.
    @ViewBuilder
    private var creature: some View {
        if let species, let stage {
            CreatureShowcaseView(
                creatures: [
                    CreatureShowcaseView.Creature(species: species, stage: stage, frame: Self.creatureFrame),
                ],
                reduceMotion: reduceMotion
            )
        }
    }

    /// Where the tank rests its creature on this screen, as unit coordinates of it: centred across
    /// it and halfway down the water between the foot of the top row and the top of the steps
    /// panel, the band the tank centres its creature in, in a square of the longest edge the tank
    /// draws a creature at on a screen this big.
    static var creatureFrame: CGRect {
        let screen = PhoneMockupGeometry.screen
        let side = CreatureShowcaseView.tankCreatureLongestEdge(onScreenOfSize: screen)
        let centreY = (Chrome.topRowBottom + Chrome.panelTop) / 2
        return CGRect(
            x: (screen.width - side) / 2 / screen.width,
            y: (centreY - side / 2) / screen.height,
            width: side / screen.width,
            height: side / screen.height
        )
    }

    // MARK: Chrome

    /// Where the tank's chrome sits on this screen at the default text size, read off a recording
    /// of the app: the top row ends 136 pt down, and the panel is 115 pt tall, 30 pt above the
    /// tab bar.
    enum Chrome {
        static let topPadding: CGFloat = 8
        static let bottomPadding: CGFloat = 30
        static let topRowBottom: CGFloat = 136
        static let panelHeight: CGFloat = 115
        static var panelTop: CGFloat {
            PhoneMockupGeometry.screen.height - OnboardingConceptPhoneMetrics.safeAreaBottom
                - bottomPadding - panelHeight
        }
    }

    /// The top row pinned to the top and the morph button and panel to the bottom, with the
    /// water between them: the tank's own stack and paddings.
    private var chrome: some View {
        VStack(spacing: 12) {
            topRow
            Spacer(minLength: 8)
            VStack(alignment: .leading, spacing: 24) {
                morphButton
                panel
            }
        }
        .padding(.top, Chrome.topPadding)
        .padding(.bottom, Chrome.bottomPadding)
    }

    /// The creature's name with its chevron and the three pills on one line, the day under them:
    /// the tank's single-row arrangement, which every phone draws at the default text size. Dark
    /// in Light mode over this bright water, as the tank's top row is.
    private var topRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                name
                Spacer(minLength: 0)
                OnboardingConceptTankPills()
            }
            dayLine
                .padding(.top, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sceneOverlayBackdrop(journeyID: journeyID)
    }

    /// The species' name, which an unnamed creature carries on its tank, and the chevron that
    /// says it opens the creature's sheet.
    private var name: some View {
        HStack(spacing: 4) {
            if let species {
                species.displayNameText
                    .font(.headline)
                    .sceneOverlayForegroundStyle()
                    .lineLimit(1)
            }
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .sceneOverlayForegroundStyle(secondary: true)
        }
        .padding(.vertical, 8)
    }

    /// "Day 9 · Sub-adult", the tank's own line.
    private var dayLine: some View {
        let stageName = stage.map { Text(LocalizedStringKey($0.nameKey), bundle: .sharedUI) } ?? Text(verbatim: "")
        return Text("Onboarding.Concept.Phone.DayStage \(snapshot.dayNumber) \(stageName)", bundle: .module)
            .font(.subheadline.weight(.bold))
            .sceneOverlayForegroundStyle(secondary: true)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The creature's hero in a clear glass circle, the button that changes its colours.
    private var morphButton: some View {
        Group {
            if let species, let hero = species.image(.hero) {
                hero
                    .resizable()
                    .scaledToFit()
            } else if let species {
                Image(systemName: species.symbolPlaceholder)
                    .font(.title2.weight(.semibold))
                    .symbolRenderingMode(.hierarchical)
                    .sceneOverlayForegroundStyle(secondary: true)
            }
        }
        .padding(9)
        .frame(width: 56, height: 56)
        .onboardingConceptPhoneGlass(in: Circle(), .clear)
    }

    /// The steps bar, and today's walk under it, in the tank's clear glass panel. White over the
    /// bottom of the water, which is dark on every journey, as the tank's panel is.
    private var panel: some View {
        VStack(spacing: 14) {
            StepsBarView(
                stepDelta: steps,
                stepBudget: budget,
                segmentsPerBar: tank?.growthSegmentsPerBar ?? 1,
                backdropIsBright: backdropIsBright
            )
            walkRow
        }
        .padding(16)
        .onboardingConceptPhoneGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), .clear)
        .sceneOverlayBackdrop(brightInLightMode: false)
    }

    /// Today's walk as the tank writes it: the ring, "Today 3,120 / 6,300" and the time left,
    /// and under them what keeping it up buys the betta.
    private var walkRow: some View {
        let walk = sample.walk
        return HStack(alignment: .top, spacing: 10) {
            DailyWalkRing(fraction: walk.fraction, isMet: walk.isMet, ground: .overWater(isBright: backdropIsBright))
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        todayText(walk)
                        Spacer(minLength: 8)
                        statusText(walk)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        todayText(walk)
                        statusText(walk)
                    }
                }
                if let projection = OnboardingConceptSample.projection(for: snapshot) {
                    projectionText(projection)
                        .font(.caption)
                        .sceneOverlayForegroundStyle(secondary: true)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func todayText(_ walk: DailyWalk) -> some View {
        DailyWalkWords.today(walk)
            .font(.footnote.weight(.semibold).monospacedDigit())
            .sceneOverlayForegroundStyle()
    }

    private func statusText(_ walk: DailyWalk) -> some View {
        DailyWalkStatusText(isMet: walk.isMet, minutesLeft: walk.minutesLeft)
            .font(walk.isMet ? Font.footnote.weight(.semibold) : Font.footnote)
            .sceneOverlayForegroundStyle(secondary: !walk.isMet)
    }

    /// "Keep it up and Betta finishes growing tomorrow."
    private func projectionText(_ projection: DailyWalkProjection) -> Text {
        let name = species?.displayNameText ?? Text(verbatim: "")
        let when = whenText(daysFromToday: projection.daysFromToday)
        switch projection.milestone {
        case .nextStage:
            return Text("Onboarding.Concept.Phone.Walk.NextStage \(name) \(when)", bundle: .module)
        case .growsUp:
            return Text("Onboarding.Concept.Phone.Walk.GrowsUp \(name) \(when)", bundle: .module)
        }
    }

    private func whenText(daysFromToday days: Int) -> Text {
        switch days {
        case ...0:
            return Text("Onboarding.Concept.Phone.Walk.Today", bundle: .module)
        case 1:
            return Text("Onboarding.Concept.Phone.Walk.Tomorrow", bundle: .module)
        default:
            let date = sample.calendar.date(byAdding: .day, value: days, to: sample.now) ?? sample.now
            return Text("Onboarding.Concept.Phone.Walk.Weekday \(date, format: .dateTime.weekday(.wide))", bundle: .module)
        }
    }
}

/// The tank's three quick-stat pills: the reminders bell carrying the tour's one reminder, the
/// sound on, and share. Drawn to `QuickStatPillsView`'s measurements: a 22 pt line in 8 pt of
/// padding, a count pill 52 pt wide, the others circles, 10 pt apart, each in clear glass.
private struct OnboardingConceptTankPills: View {

    private enum Metrics {
        static let contentHeight: CGFloat = 22
        static let padding: CGFloat = 8
        static let iconWidth: CGFloat = 20
        static let iconSpacing: CGFloat = 6
        static let countPillWidth: CGFloat = 52
        static let spacing: CGFloat = 10
        static var height: CGFloat { contentHeight + 2 * padding }
    }

    var body: some View {
        HStack(spacing: Metrics.spacing) {
            pill(icon: "bell.fill", tint: .teal, count: 1)
            pill(icon: "speaker.wave.2.fill", tint: .indigo, count: nil)
            pill(icon: "square.and.arrow.up", tint: .accentColor, count: nil)
        }
    }

    private func pill(icon: String, tint: Color, count: Int?) -> some View {
        HStack(spacing: Metrics.iconSpacing) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: Metrics.iconWidth)
            if let count {
                Text(count, format: .number)
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .sceneOverlayForegroundStyle()
                    .lineLimit(1)
            }
        }
        .frame(height: Metrics.contentHeight)
        .padding(Metrics.padding)
        .frame(width: count == nil ? Metrics.height : Metrics.countPillWidth)
        .onboardingConceptPhoneGlass(in: Capsule(), .clear)
    }
}

// MARK: - The plan

/// The Progress tab scrolled down to the plan, as a reader sees it five weeks into one: the title in
/// the navigation bar with the share button beside it, Your plan, Plan progress, Your companion, and
/// the top of Your steps running on under the tab bar.
///
/// **Drawn to the tab's measurements** (`ProgressContent`, `YourPlanCard`, `PlanProgressCard`,
/// `PlanProgressChart`, `CompanionCard`, `YourStepsCard`), which live in the Progress module this one
/// does not link: the same fonts, spacing and ink, on the plain fill the phone gives a card where the
/// tab uses a material. The words the tab shares with onboarding's plan page are the shared ones
/// (`WalkPlanWords`, `WalkPlanHowWeSetIt`), and every number is `OnboardingConceptSample`'s: the tab's
/// own arithmetic on the example reader's steps. When the tab's cards change, this is the copy to
/// change with them.
///
/// **Scrolled past Goals met**, with the title in the bar rather than large, as the tab looks once a
/// reader has looked down it: the plan is what the slide is about, and the count above it would push
/// the chart and the companion off the phone.
struct OnboardingConceptProgressScreen: View {

    /// The example reader, dated from the moment the phone is drawn.
    let sample: OnboardingConceptSample

    private enum Metrics {
        /// The tab's margin, and the space between its cards.
        static let margin: CGFloat = 16
        static let cardSpacing: CGFloat = 24
        /// How far under the navigation bar's hairline the first card starts.
        static let cardsTop: CGFloat = 12
        /// Your steps under its title: its average and its week of bars, which fall past the foot
        /// of the screen.
        static let stepsCardRest: CGFloat = 200
    }

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        let plan = sample.plan
        OnboardingConceptPhoneFrame(tab: .progress, margin: 0, runsUnderTabBar: true) {
            Color(.systemBackground)
        } content: {
            VStack(spacing: 0) {
                OnboardingConceptNavigationBar(title: Text("Onboarding.Concept.Phone.Tab.Progress", bundle: .module))
                VStack(alignment: .leading, spacing: Metrics.cardSpacing) {
                    planCard(plan)
                    planProgressCard(plan)
                    if let companion = sample.companion {
                        OnboardingConceptCompanionCard(companion: companion, sample: sample)
                    }
                    stepsCard
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.top, Metrics.cardsTop)
            }
            // At its own height, running on past the foot of the screen as the tab's scrolling
            // content does, rather than squeezed into it.
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Your plan

    /// "6,300 steps a day" under the title and the time today's walk has left, the plan's bar from
    /// where it started to 8,000, the day it gets there, and how it is set.
    private func planCard(_ plan: OnboardingConceptSample.Plan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    planTitle
                    Spacer(minLength: 8)
                    todayPill(plan.walk)
                }
                VStack(alignment: .leading, spacing: 8) {
                    planTitle
                    todayPill(plan.walk)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                WalkPlanWords.dailyGoal(
                    Text(plan.todayGoal, format: .number).font(.largeTitle.weight(.bold).monospacedDigit())
                )
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 8) {
                    OnboardingConceptPlanBar(fraction: plan.barFraction)
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        WalkPlanWords.barStart(Self.emphasized(plan.startGoal))
                        Spacer(minLength: 0)
                        WalkPlanWords.barTarget(Self.emphasized(WalkPlanProjection.targetSteps))
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                targetLine(plan)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // The card's own disclosure, held closed. Nothing in the phone takes a tap.
            WalkPlanHowWeSetIt(
                isExpanded: .constant(false),
                goalWindowDays: StepPace.windowDays,
                target: WalkPlanProjection.targetSteps,
                ink: .plain
            )
        }
        .onboardingConceptCard()
    }

    private var planTitle: some View {
        Text("Onboarding.Concept.Phone.YourPlan", bundle: .module)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }

    /// Today's walk in the tank's own words: "about 35 min left", or "Goal met" behind a check.
    private func todayPill(_ walk: DailyWalk) -> some View {
        OnboardingConceptPill {
            HStack(spacing: 5) {
                if walk.isMet {
                    Image(systemName: "checkmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Color.white, Color.green)
                }
                DailyWalkStatusText(isMet: walk.isMet, minutesLeft: walk.minutesLeft)
                    .foregroundStyle(walk.isMet ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary)
            }
        }
    }

    /// "8,000 steps a day by Friday, 2 February, if you walk your plan", counted from today.
    private func targetLine(_ plan: OnboardingConceptSample.Plan) -> Text {
        WalkPlanWords.targetLine(
            target: WalkPlanProjection.targetSteps,
            daysToTarget: plan.daysToTarget,
            from: plan.walk.day.start(in: counting) ?? sample.now,
            locale: locale,
            calendar: calendar,
            timeZone: timeZone
        )
    }

    // MARK: Plan progress

    /// "45% of the way" beside the title, over the goal on every day of the plan and the rise from
    /// today to 8,000.
    private func planProgressCard(_ plan: OnboardingConceptSample.Plan) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    planProgressTitle
                    Spacer(minLength: 8)
                    percentPill(plan)
                }
                VStack(alignment: .leading, spacing: 8) {
                    planProgressTitle
                    percentPill(plan)
                }
            }
            OnboardingConceptPlanChart(
                walked: plan.walked,
                rise: plan.rise,
                todayIndex: plan.todayIndex,
                arrivalIndex: plan.arrivalIndex,
                startDate: plan.startDay.start(in: counting) ?? sample.now,
                locale: locale,
                calendar: counting
            )
        }
        .onboardingConceptCard()
    }

    private var planProgressTitle: some View {
        Text("Onboarding.Concept.Phone.PlanProgress", bundle: .module)
            .font(.title3.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
    }

    /// "45% of the way", behind a flag.
    @ViewBuilder
    private func percentPill(_ plan: OnboardingConceptSample.Plan) -> some View {
        if let percent = plan.percentOfTheWay {
            OnboardingConceptPill {
                HStack(spacing: 5) {
                    Image(systemName: "flag")
                    Text(
                        "Onboarding.Concept.Phone.PlanProgress.Percent \(Text(percent, format: .percent).fontWeight(.semibold).foregroundStyle(.primary))",
                        bundle: .module
                    )
                }
                .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Your steps

    /// The top of Your steps, its title and week menu, which is as far as the screen reaches: the
    /// tab bar floats over it, and the rest of the card runs on past the foot of the screen.
    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Onboarding.Concept.Phone.YourSteps", bundle: .module)
                    .font(.title3.weight(.semibold))
                Spacer(minLength: 8)
                // The week menu, as the tab's picker draws it.
                HStack(spacing: 4) {
                    Text("Onboarding.Concept.Phone.YourSteps.ThisWeek", bundle: .module)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.footnote.weight(.semibold))
                }
                .foregroundStyle(.tint)
            }
            Color.clear
                .frame(height: Metrics.stepsCardRest)
        }
        .onboardingConceptCard()
    }

    // MARK: Pieces

    /// The calendar the days are counted in, with the environment's time zone, as the tab counts
    /// them.
    private var counting: Calendar {
        var counting = calendar
        counting.timeZone = timeZone
        return counting
    }

    /// A number the label around it is read with, the Progress tab's "Start: **4,900**".
    private static func emphasized(_ value: Int) -> Text {
        Text(value, format: .number)
            .fontWeight(.semibold)
            .foregroundStyle(.primary)
    }
}

/// The navigation bar of a tab whose content has scrolled under it: the title in the middle, the
/// tab's buttons in glass at the trailing end, and a hairline under the bar. Measured off
/// recordings of the app's Progress tab and Gallery: the bar is 54 pt tall under the status bar, its
/// items centred in its top 44 pt, and each button 44 pt across, the last 20 pt in from the screen's
/// edge and the Gallery's two 12 pt apart.
private struct OnboardingConceptNavigationBar: View {

    let title: Text
    /// The buttons' symbols, leading to trailing: the Progress tab's share button, or the
    /// Gallery's encyclopedia and share buttons.
    var symbols: [String] = ["square.and.arrow.up"]

    private enum Metrics {
        static let height: CGFloat = 54
        static let itemsHeight: CGFloat = 44
        static let buttonDiameter: CGFloat = 44
        static let buttonInset: CGFloat = 20
        /// Between two buttons, which the Gallery splits into a glass circle each.
        static let buttonSpacing: CGFloat = 12
        static let glyphSize: CGFloat = 19
        static let hairline: CGFloat = 0.5
    }

    /// The bar's height under the status bar. `nonisolated` because a view's statics are on the main
    /// actor and the Gallery's layout metrics, which read this one, are not.
    nonisolated static var height: CGFloat { Metrics.height }

    var body: some View {
        ZStack {
            title
                .font(.headline)
                .lineLimit(1)
                // Clear of the buttons on either side, as a bar keeps its title centred.
                .padding(.horizontal, titleClearance)
            HStack(spacing: Metrics.buttonSpacing) {
                Spacer(minLength: 0)
                ForEach(symbols, id: \.self) { symbol in
                    Image(systemName: symbol)
                        .font(.system(size: Metrics.glyphSize, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: Metrics.buttonDiameter, height: Metrics.buttonDiameter)
                        .onboardingConceptPhoneGlass(in: Circle(), .regular)
                }
            }
            .padding(.trailing, Metrics.buttonInset)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Metrics.itemsHeight)
        .frame(height: Metrics.height, alignment: .top)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color(.separator))
                .frame(height: Metrics.hairline)
        }
    }

    /// How far in from each side the title keeps: past the buttons at the trailing end, and as far
    /// at the leading end, which keeps it in the middle of the screen.
    private var titleClearance: CGFloat {
        let count = CGFloat(symbols.count)
        return Metrics.buttonInset + count * Metrics.buttonDiameter + max(0, count - 1) * Metrics.buttonSpacing + 8
    }
}

/// The Progress tab's pill: a short fact in a grey capsule at a card's top-right (`PlanPill`).
private struct OnboardingConceptPill<Content: View>: View {

    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .font(.subheadline)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color(.tertiarySystemFill)))
    }
}

/// Your plan's bar: a track from the start's goal to 8,000, filled to today's, never narrower than
/// it is tall (`PlanBar`).
private struct OnboardingConceptPlanBar: View {

    let fraction: Double

    private static let height: CGFloat = 8

    var body: some View {
        Capsule()
            .fill(Color(.tertiarySystemFill))
            .frame(height: Self.height)
            .overlay(alignment: .leading) {
                if fraction > 0 {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(Color.accentColor)
                            .frame(width: max(Self.height, proxy.size.width * fraction))
                    }
                }
            }
    }
}

/// The line on Plan progress, drawn as the tab draws it (`PlanProgressChart`): the goal each day from
/// the plan's first day to today, solid, over a soft fill; from today the rise to 8,000 a day,
/// dashed; the target as a dashed rule; the start labelled with its number and the rule with its;
/// and dates only at the start, today and the day the plan arrives.
private struct OnboardingConceptPlanChart: View {

    /// The goal each day from the plan's first day through today, `day` counted from the first.
    let walked: [WalkPlanProjection.Point]
    /// From today to the day the goal reaches the target; empty once it has.
    let rise: [WalkPlanProjection.Point]
    let todayIndex: Int
    let arrivalIndex: Int?
    /// The plan's first day, which `day` `0` is.
    let startDate: Date
    let locale: Locale
    /// The calendar the days are counted and written in, its time zone set.
    let calendar: Calendar

    private static let height: CGFloat = 150
    private static let minimumMargin = 400
    private static let pointSize: CGFloat = 60

    var body: some View {
        let target = WalkPlanProjection.targetSteps
        let steps = walked.map(\.steps) + rise.map(\.steps) + [target]
        let low = steps.min() ?? target
        let high = steps.max() ?? target
        let margin = max(Self.minimumMargin, (high - low) / 4)
        let bottom = max(0, low - margin)
        let lastDay = max(1, arrivalIndex ?? todayIndex)
        let start = walked.first
        let today = walked.last
        let startIsPastTarget = (start?.steps ?? 0) >= target
        let endsOnTheRule = rise.isEmpty && (today?.steps ?? 0) >= target

        Chart {
            ForEach(walked, id: \.day) { point in
                AreaMark(
                    x: .value("Day", point.day),
                    yStart: .value("Floor", bottom),
                    yEnd: .value("Steps", point.steps)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.accentColor.opacity(0.3), Color.accentColor.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value("Day", point.day),
                    y: .value("Steps", point.steps),
                    series: .value("Plan", "walked")
                )
                .foregroundStyle(Color.accentColor)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }

            ForEach(rise, id: \.day) { point in
                LineMark(
                    x: .value("Day", point.day),
                    y: .value("Steps", point.steps),
                    series: .value("Plan", "rise")
                )
                .foregroundStyle(Color.accentColor.opacity(0.6))
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round, dash: [5, 6]))
            }

            RuleMark(y: .value("Target", target))
                .foregroundStyle(.secondary)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .annotation(position: endsOnTheRule ? .bottom : .top, alignment: .trailing, spacing: 4) {
                    Text(target, format: .number)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

            if let start {
                PointMark(
                    x: .value("Day", start.day),
                    y: .value("Steps", start.steps)
                )
                .foregroundStyle(Color.accentColor)
                .symbolSize(Self.pointSize)
                .annotation(position: startIsPastTarget ? .top : .bottom, alignment: .leading, spacing: 4) {
                    Text(start.steps, format: .number)
                        .font(.caption.weight(.semibold))
                }
            }

            if let today, today.day != start?.day {
                PointMark(
                    x: .value("Day", today.day),
                    y: .value("Steps", today.steps)
                )
                .foregroundStyle(Color.accentColor)
                .symbolSize(Self.pointSize)
            }
        }
        .chartXAxis {
            AxisMarks(values: labelDays) { value in
                if let day = value.as(Int.self) {
                    AxisValueLabel(
                        anchor: anchor(for: day, lastDay: lastDay),
                        collisionResolution: .greedy(priority: priority(for: day))
                    ) {
                        Text(verbatim: label(for: day))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .chartYAxis(.hidden)
        .chartXScale(domain: 0...lastDay, range: .plotDimension(padding: 8))
        .chartYScale(domain: bottom...(high + margin))
        .frame(height: Self.height)
    }

    /// The days that carry a date: the plan's first, today, and the day it arrives.
    private var labelDays: [Int] {
        Array(Set([0, todayIndex] + (arrivalIndex.map { [$0] } ?? []))).sorted()
    }

    /// Where a colliding label gives way: today's stays, then the start's, then the arrival's.
    private func priority(for day: Int) -> Double {
        if day == todayIndex { return 3 }
        if day == 0 { return 2 }
        return 1
    }

    /// The first day's label runs right from its point and the last's left from it.
    private func anchor(for day: Int, lastDay: Int) -> UnitPoint {
        if day == 0 { return .topLeading }
        if day >= lastDay { return .topTrailing }
        return .top
    }

    /// "Dec 5", "5. Dez.", "12月5日": the day `day` days into the plan.
    private func label(for day: Int) -> String {
        let date = calendar.date(byAdding: .day, value: day, to: startDate) ?? startDate
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day().locale(locale)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }
}

/// Your companion, drawn as the tab draws it (`CompanionCard`): the card's title, the creature's name
/// large, its species and today's stage, and its ladder - every stage in a disc, those reached in
/// colour with the day under them, today's ringed, and the next faded with the day walking the plan
/// gets it there. The betta's five stages spread across the card, as they do on every phone.
private struct OnboardingConceptCompanionCard: View {

    let companion: OnboardingConceptSample.Companion
    /// The example reader, whose today the next stage's day is counted from.
    let sample: OnboardingConceptSample

    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    private enum Metrics {
        static let discDiameter: CGFloat = 44
        static let discInset: CGFloat = 5
        static let ringWidth: CGFloat = 2.5
        static let lineWidth: CGFloat = 2
        static let fadedOpacity: Double = 0.3
        static let minimumColumnWidth: CGFloat = 48
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Onboarding.Concept.Phone.Companion", bundle: .module)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                nameText
                    .font(.title2.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(
                    "Onboarding.Concept.Phone.Companion.SpeciesStage \(companion.species.displayNameText) \(stageName(companion.currentStage))",
                    bundle: .module
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(companion.stages) { stage in
                    column(stage)
                        .frame(minWidth: Metrics.minimumColumnWidth, maxWidth: .infinity, alignment: .top)
                        .background(alignment: .top) { connector(stage) }
                }
            }
        }
        .onboardingConceptCard()
    }

    /// The name the reader gave the creature, or its species' name for one they never renamed.
    private var nameText: Text {
        companion.name.isEmpty ? companion.species.displayNameText : Text(verbatim: companion.name)
    }

    /// A stage's disc over its caption.
    private func column(_ stage: OnboardingConceptSample.Companion.Stage) -> some View {
        VStack(spacing: 6) {
            disc(stage)
            caption(stage)
                .font(stage.isCurrent ? Font.caption2.weight(.semibold) : Font.caption2)
                .foregroundStyle(stage.isCurrent ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 2)
    }

    /// The stage's sprite in a disc: in colour once reached, faded until then, and ringed in the tint
    /// for today's stage. Opaque, so the line the discs sit on passes behind each one, and a shade
    /// off the card's fill, as the tab's disc is off its material.
    private func disc(_ stage: OnboardingConceptSample.Companion.Stage) -> some View {
        sprite(stage.stage)
            .padding(Metrics.discInset)
            .frame(width: Metrics.discDiameter, height: Metrics.discDiameter)
            .opacity(stage.isReached ? 1 : Metrics.fadedOpacity)
            .background {
                Circle()
                    .fill(Color(.secondarySystemBackground))
                    .overlay { Circle().fill(Color.primary.opacity(0.04)) }
            }
            .overlay {
                if stage.isCurrent {
                    Circle().strokeBorder(Color.accentColor, lineWidth: Metrics.ringWidth)
                }
            }
    }

    private func sprite(_ stage: GrowthStage) -> some View {
        Group {
            if let art = companion.species.image(.stage(stage)) {
                art.resizable().scaledToFit()
            } else {
                Image(systemName: companion.species.symbolPlaceholder)
                    .font(.system(size: 18, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Under a stage: the day it was reached, the day walking the plan reaches the next, or nothing.
    @ViewBuilder
    private func caption(_ stage: OnboardingConceptSample.Companion.Stage) -> some View {
        switch stage.status {
        case let .reached(day?):
            Text(day.start(in: counting) ?? sample.now, format: .dateTime.month(.abbreviated).day())
        case let .next(days?):
            when(days)
        case .reached(nil), .next(nil), .later:
            EmptyView()
        }
    }

    /// "Today", "Tomorrow" or "By Thursday".
    private func when(_ days: Int) -> Text {
        switch days {
        case ...0:
            return Text("Onboarding.Concept.Phone.Companion.Today", bundle: .module)
        case 1:
            return Text("Onboarding.Concept.Phone.Companion.Tomorrow", bundle: .module)
        default:
            let today = sample.today.start(in: counting) ?? sample.now
            let day = counting.date(byAdding: .day, value: days, to: today) ?? today
            return Text("Onboarding.Concept.Phone.Companion.Weekday \(day, format: .dateTime.weekday(.wide))", bundle: .module)
        }
    }

    /// The line the discs sit on, half on either side of each disc, in the tint as far as the
    /// creature has come and faint beyond it.
    private func connector(_ stage: OnboardingConceptSample.Companion.Stage) -> some View {
        let stages = companion.stages
        let isFirst = stage.index == 0
        let isLast = stage.index == stages.count - 1
        let nextIsReached = stages.indices.contains(stage.index + 1) && stages[stage.index + 1].isReached
        return HStack(spacing: 0) {
            Rectangle().fill(isFirst ? Color.clear : lineColor(reached: stage.isReached))
            Rectangle().fill(isLast ? Color.clear : lineColor(reached: nextIsReached))
        }
        .frame(height: Metrics.lineWidth)
        .padding(.top, (Metrics.discDiameter - Metrics.lineWidth) / 2)
    }

    private func lineColor(reached: Bool) -> Color {
        reached ? Color.accentColor : Color(.systemFill)
    }

    /// A growth stage's name, from the catalog every screen that names one reads.
    private func stageName(_ stage: GrowthStage) -> Text {
        Text(LocalizedStringKey(stage.nameKey), bundle: .sharedUI)
    }

    /// The calendar the days are read in, with the environment's time zone.
    private var counting: Calendar {
        var counting = calendar
        counting.timeZone = timeZone
        return counting
    }
}

// MARK: - The collection

/// The Gallery a little way down, every species collected: its title folded into the bar beside the
/// encyclopedia and share buttons, the header's top under the bar, and the grid's first rows under
/// it, ending above the tab bar with nothing drawn under it. On the Gallery's own water.
///
/// **Drawn to the Gallery's measurements** (`GalleryListView`, `GalleryHeaderView`,
/// `GallerySectionView`, `GalleryCell`), which live in the Gallery module this one does not link: the
/// same fonts, spacing and ink, with its glass drawn (`OnboardingConceptPhoneGlass`), and every
/// number the example reader's (`OnboardingConceptSample.gallery`). When the Gallery's views change,
/// this is the copy to change with them.
///
/// **Tightened a little, so three rows of creatures and their names fit above the tab bar.** On a
/// phone this size the Gallery runs its third row under the bar, and English wraps "Amazon river
/// dolphin" onto a second line, which the recording it was measured from, on a phone 10 pt wider,
/// did not. So the header's cards are 4 pt shorter above and below their words, and the header and
/// each biome sit 16 pt apart where the Gallery has 24 (`Metrics`).
///
/// **It never runs under the tab bar, in any language.** The page rests with the header's top under
/// the bar, and where its lines run taller - Japanese and Chinese set them in fonts with more room
/// above and below - it lifts only as far as it must for its last names to stand clear of the tab
/// bar (`OnboardingConceptGalleryPlacement`). `OnboardingConceptCarouselTests` checks no language
/// lifts it far enough to take the header's numbers under the bar.
struct OnboardingConceptGalleryScreen: View {

    let gallery: OnboardingConceptSample.Gallery
    /// The page's Reduce Motion, which thins the bubbles as the Gallery's does.
    let reduceMotion: Bool

    enum Metrics {
        /// The Gallery's margin.
        static let margin: CGFloat = 20
        /// Between a biome's title and its grid, between the grid's cells either way, and between the
        /// header's cards: the Gallery's.
        static let spacing: CGFloat = 12
        /// Between the header and each biome, where the Gallery has 24.
        static let blockSpacing: CGFloat = 16
        /// Above and below the words in the header's cards, where the Gallery has 16.
        static let cardPadding: CGFloat = 12
        /// The grid's columns on a phone this wide: `GallerySectionView`'s adaptive columns, each at
        /// least 100 pt.
        static let columns = 3
        /// How far the header's top runs under the bar's edge, where a recording of the app has it,
        /// scrolled just past its large title.
        static let underBar: CGFloat = 7
        /// The rows of creatures the screen shows, biome by biome: Freshwater's one and the Amazon's
        /// first two, down to the piranha, the electric eel and the silver arowana.
        static let drawnRows = 3
        /// The least room the page leaves above the tab bar, so its last names stand clear of it.
        static let tabBarClearance: CGFloat = 8
        /// The most the page may lift, in a language whose lines run taller, before the header's
        /// numbers would reach the bar: its top slides this much further under the bar at most.
        static let maxLift: CGFloat = 8

        /// A cell's width, and its tile's side: the grid's share of the screen between the margins.
        static var cellWidth: CGFloat {
            let grid = PhoneMockupGeometry.screen.width - 2 * margin
            return (grid - CGFloat(columns - 1) * spacing) / CGFloat(columns)
        }

        /// Where the page's top rests on the screen: the bar's foot, less the header's top under it.
        static var pageTop: CGFloat {
            OnboardingConceptPhoneMetrics.safeAreaTop + OnboardingConceptNavigationBar.height - underBar
        }

        /// The height the page has where it rests: from its top to the tab bar's top edge, less the
        /// clearance. A taller page lifts to fit, by at most `maxLift`.
        static var pageRoom: CGFloat {
            let tabBarTop = OnboardingConceptPhoneMetrics.tabBarCentre.y - OnboardingConceptPhoneMetrics.tabBarHeight / 2
            return tabBarTop - pageTop - tabBarClearance
        }
    }

    var body: some View {
        // The frame keeps the content above the tab bar, so the page's room ends at the bar's top edge.
        OnboardingConceptPhoneFrame(tab: .gallery, margin: 0) {
            OnboardingConceptGalleryWater(reduceMotion: reduceMotion)
        } content: {
            ZStack(alignment: .top) {
                OnboardingConceptGalleryPlacement(
                    restingTop: OnboardingConceptNavigationBar.height - Metrics.underBar,
                    clearance: Metrics.tabBarClearance
                ) {
                    OnboardingConceptGalleryPage(gallery: gallery)
                }
                OnboardingConceptNavigationBar(
                    title: Text("Onboarding.Concept.Phone.Tab.Gallery", bundle: .module),
                    symbols: ["books.vertical", "square.and.arrow.up"]
                )
                .background(alignment: .bottom) { scrollEdge }
            }
            // Dark over the bright water in Light mode and white in Dark, as the Gallery's words are.
            .sceneOverlayBackdrop(brightInLightMode: true)
        }
    }

    /// The bar's ground once the page has scrolled under it: the water again, from the top of the
    /// screen to the bar's edge and a shade lighter, which hides the header's top as the Gallery's
    /// bar does rather than showing it through. Its gradient and light shaft only: the bubbles rise
    /// under the bar and out of sight, as the header's top does.
    private var scrollEdge: some View {
        let screen = PhoneMockupGeometry.screen
        return ZStack {
            TankWaterGradient(palette: OnboardingConceptGalleryWater.palette)
            LightRaysView(style: OnboardingConceptGalleryWater.lightRays)
        }
        .frame(width: screen.width, height: screen.height)
        .frame(
            height: OnboardingConceptPhoneMetrics.safeAreaTop + OnboardingConceptNavigationBar.height,
            alignment: .top
        )
        .clipped()
        .overlay {
            Color.white.opacity(0.04)
                .blendMode(.plusLighter)
        }
    }
}

/// Where the Gallery's page sits in the room above the tab bar, which is this layout's frame: at
/// `restingTop`, with the header's top under the bar, and lifted only as far as it must be for its
/// foot to keep `clearance` above the frame's foot, the tab bar's top edge. Never lowered, so a short
/// page rests where a long one would, and nothing of either is drawn under the tab bar.
private struct OnboardingConceptGalleryPlacement: Layout {

    let restingTop: CGFloat
    let clearance: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let page = subviews.first else { return }
        let height = page.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
        let top = min(restingTop, bounds.height - clearance - height)
        page.place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + top),
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: height)
        )
    }
}

/// The Gallery's page on the phone, in the Gallery's margins: the header, then the grid's first rows
/// biome by biome, each species in the colours its latest raising wore and counted where it was
/// raised more than once. A view of its own so the tests can measure it against the room above the
/// tab bar.
struct OnboardingConceptGalleryPage: View {

    private typealias Metrics = OnboardingConceptGalleryScreen.Metrics

    let gallery: OnboardingConceptSample.Gallery

    /// A biome the screen reaches, and the rows of it the screen shows.
    struct DrawnSection: Identifiable {
        let section: OnboardingConceptSample.Gallery.Section
        let rows: [[OnboardingConceptSample.Gallery.Cell]]

        var id: SpeciesTheme { section.theme }
    }

    /// The grid's first `Metrics.drawnRows` rows, three to a row and biome by biome, as the Gallery
    /// lays them out: the biomes the screen reaches, each cut to the rows of it the screen shows.
    static func drawnSections(of gallery: OnboardingConceptSample.Gallery) -> [DrawnSection] {
        var remaining = Metrics.drawnRows
        var drawn: [DrawnSection] = []
        for section in gallery.sections where remaining > 0 {
            let cells = section.cells
            let rows = stride(from: 0, to: cells.count, by: Metrics.columns).map {
                Array(cells[$0..<min($0 + Metrics.columns, cells.count)])
            }
            let shown = Array(rows.prefix(remaining))
            drawn.append(DrawnSection(section: section, rows: shown))
            remaining -= shown.count
        }
        return drawn
    }

    var body: some View {
        VStack(spacing: Metrics.blockSpacing) {
            header
            ForEach(Self.drawnSections(of: gallery)) { drawn in
                sectionView(drawn)
            }
        }
        .padding(.horizontal, Metrics.margin)
    }

    // MARK: Header

    /// Species collected and habitats complete in a glass card, and creatures raised and days
    /// active in two under it (`GalleryHeaderView`). With every habitat complete none is closest to
    /// done, so the card carries no nudge under its numbers, as the Gallery's does not.
    private var header: some View {
        VStack(spacing: Metrics.spacing) {
            HStack(spacing: Metrics.spacing) {
                fraction(
                    gallery.speciesCollected,
                    of: gallery.speciesTotal,
                    label: Text("Onboarding.Concept.Phone.SpeciesCollected", bundle: .module)
                )
                fraction(
                    gallery.habitatsComplete,
                    of: gallery.habitatTotal,
                    label: Text("Onboarding.Concept.Phone.HabitatsComplete", bundle: .module)
                )
            }
            .padding(.vertical, Metrics.cardPadding)
            .padding(.horizontal, 16)
            .onboardingConceptPhoneGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), .clear)
            HStack(spacing: Metrics.spacing) {
                stat(gallery.creaturesRaised, label: Text("Onboarding.Concept.Phone.Stats.CreaturesRaised", bundle: .module))
                stat(gallery.daysActive, label: Text("Onboarding.Concept.Phone.Stats.DaysActive", bundle: .module))
            }
        }
    }

    /// "32/32" over its caption: the count large, the slash and the total small (`FractionStat`).
    private func fraction(_ value: Int, of total: Int, label: Text) -> some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value, format: .number)
                    .font(.title.bold())
                    .monospacedDigit()
                    .sceneOverlayForegroundStyle()
                Text(verbatim: "/")
                    .font(.subheadline)
                    .sceneOverlayForegroundStyle(secondary: true)
                Text(total, format: .number)
                    .font(.subheadline)
                    .monospacedDigit()
                    .sceneOverlayForegroundStyle(secondary: true)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            caption(label)
        }
        .frame(maxWidth: .infinity)
    }

    /// A lifetime count over its caption, in a glass card of its own (`StatPill`). Both counts are
    /// well past one, so their captions are the plural ones.
    private func stat(_ value: Int, label: Text) -> some View {
        VStack(spacing: 4) {
            Text(value, format: .number)
                .font(.title2.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .sceneOverlayForegroundStyle()
            caption(label)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Metrics.cardPadding)
        .padding(.horizontal, 8)
        .onboardingConceptPhoneGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), .clear)
    }

    private func caption(_ label: Text) -> some View {
        label
            .font(.caption)
            .sceneOverlayForegroundStyle(secondary: true)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Biomes

    /// A biome's name and how much of it is collected, over the rows of its grid the screen shows
    /// (`GallerySectionView`).
    private func sectionView(_ drawn: DrawnSection) -> some View {
        VStack(alignment: .leading, spacing: Metrics.spacing) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                sectionName(drawn.section.theme)
                    .font(.title3.bold())
                    .sceneOverlayForegroundStyle()
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: "\(drawn.section.collected)/\(drawn.section.total)")
                    .font(.subheadline)
                    .monospacedDigit()
                    .sceneOverlayForegroundStyle(secondary: true)
                Spacer(minLength: 0)
            }
            grid(drawn.rows)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A biome's name, as the Gallery's section titles have it.
    private func sectionName(_ theme: SpeciesTheme) -> Text {
        switch theme {
        case .freshwater:   Text("Onboarding.Concept.Phone.Section.Freshwater", bundle: .module)
        case .tropicalReef: Text("Onboarding.Concept.Phone.Section.TropicalReef", bundle: .module)
        case .deepSea:      Text("Onboarding.Concept.Phone.Section.DeepSea", bundle: .module)
        case .satoyama:     Text("Onboarding.Concept.Phone.Section.Satoyama", bundle: .module)
        case .amazon:       Text("Onboarding.Concept.Phone.Section.Amazon", bundle: .module)
        }
    }

    /// The rows, each cell pinned to the top of its row so a caption that wraps hangs below its
    /// tile without pushing its neighbours down, as the Gallery's grid pins them.
    private func grid(_ rows: [[OnboardingConceptSample.Gallery.Cell]]) -> some View {
        VStack(alignment: .leading, spacing: Metrics.spacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: Metrics.spacing) {
                    ForEach(row) { cell in
                        cellView(cell)
                            .frame(width: Metrics.cellWidth)
                    }
                }
            }
        }
    }

    // MARK: Cells

    /// One slot, drawn as `GalleryCell` draws it: the grown creature on its biome's tint in clear
    /// glass, at full strength once raised and dimmed before, a count in the corner once raised more
    /// than once, and its name under it.
    private func cellView(_ cell: OnboardingConceptSample.Gallery.Cell) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            tile(cell)
                .frame(width: Metrics.cellWidth, height: Metrics.cellWidth)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            cell.species.displayNameText
                .font(.caption.weight(cell.isCollected ? .semibold : .regular))
                .sceneOverlayForegroundStyle(secondary: !cell.isCollected)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func tile(_ cell: OnboardingConceptSample.Gallery.Cell) -> some View {
        ZStack {
            LinearGradient(
                colors: cell.species.theme.galleryGradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .opacity(cell.isCollected ? 0.5 : 0.28)
            sprite(cell)
                .opacity(cell.isCollected ? 1 : 0.3)
            if cell.timesRaised > 1 {
                countBadge(cell.timesRaised)
            }
        }
        .onboardingConceptPhoneGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous), .clear)
    }

    /// The grown creature in the colours its latest raising wore: a Shubunkin, a Marble, or its own.
    @ViewBuilder
    private func sprite(_ cell: OnboardingConceptSample.Gallery.Cell) -> some View {
        if let mature = cell.species.growthStages.last,
           let art = cell.species.image(.stage(mature), variant: cell.variantID) {
            art
                .resizable()
                .scaledToFit()
                .padding(14)
        } else {
            Image(systemName: cell.species.symbolPlaceholder)
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.white)
                .symbolRenderingMode(.hierarchical)
        }
    }

    /// "×3" in a dark capsule in the tile's bottom-right corner.
    private func countBadge(_ count: Int) -> some View {
        Text(verbatim: "×\(count)")
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.black.opacity(0.35), in: Capsule())
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .padding(6)
    }
}

/// The Gallery's open water (`GalleryBackground`): its gradient and light shaft, and its bubbles
/// rising through it, the same emitters the Gallery runs at the same standard, thinned under
/// Reduce Motion as the Gallery's are. A snapshot draws the gradient and the shaft alone, as it
/// does for every live particle field.
private struct OnboardingConceptGalleryWater: View {

    static let palette: [Color] = (1...4).map { Color("Scene.OpenWater.Stop\($0)", bundle: .sharedUI) }
    static let lightRays: LightRays = .twilight

    let reduceMotion: Bool

    var body: some View {
        TankBackgroundView(
            palette: Self.palette,
            particle: ParticleConfig(kind: .bubbles),
            lightRays: Self.lightRays,
            reduceMotion: reduceMotion
        )
    }
}

// MARK: - The pieces every screen shares

/// Where things sit on the 430 x 932 pt screen, as a 6.7-inch iPhone lays out a tab of the app:
/// the status bar and Dynamic Island above, and the tab bar floating over the foot of the screen,
/// where a tab's content stops at its top edge or, scrolling, runs on under it.
///
/// **Measured off a recording of the app** on a Pro Max, whose pills came out at the tank's own
/// 52 and 38 pt, so the rest could be read in points too.
private enum OnboardingConceptPhoneMetrics {
    /// The top safe area: the status bar and the Dynamic Island.
    static let safeAreaTop: CGFloat = 62
    /// The tab bar as iOS 26 floats it: 62 pt tall, 22 pt in from the screen's sides and 21 pt up
    /// from its foot.
    static let tabBarMargin: CGFloat = 22
    static let tabBarHeight: CGFloat = 62
    static let tabBarBottomGap: CGFloat = 21
    /// The bottom safe area of a tab: the tab bar and the gap under it.
    static var safeAreaBottom: CGFloat { tabBarHeight + tabBarBottomGap }
    /// The margin every screen's content keeps from the screen's sides, the tank's included.
    static let margin: CGFloat = 20
    /// How much the tab bar's glass blurs the content that scrolls under it.
    static let tabBarBlur: CGFloat = 10

    /// The tab bar's size and where its centre is.
    static var tabBarSize: CGSize {
        CGSize(width: PhoneMockupGeometry.screen.width - 2 * tabBarMargin, height: tabBarHeight)
    }

    static var tabBarCentre: CGPoint {
        let screen = PhoneMockupGeometry.screen
        return CGPoint(x: screen.width / 2, y: screen.height - tabBarBottomGap - tabBarHeight / 2)
    }
}

/// A tab of the app on the phone: its background under everything, its content inside the safe
/// areas, the tab bar floating over the foot of the screen with `tab` selected, and the status bar.
///
/// **A scrolling tab's content runs on under the tab bar** (`runsUnderTabBar`), off the foot of the
/// screen, and the bar's glass shows it blurred: the page is drawn a second time, blurred and cut to
/// the bar's shape, under the bar's fill. Real glass blurs whatever is behind it; the drawn glass is
/// a fill and a rim (`OnboardingConceptPhoneGlass`), which over sharp words would leave them sharp
/// under the tab names.
private struct OnboardingConceptPhoneFrame<Background: View, Content: View>: View {

    private typealias Metrics = OnboardingConceptPhoneMetrics

    let tab: OnboardingConceptTabBar.Tab
    /// How far the content keeps from the screen's sides: the tank's margin, or none for a screen
    /// that sets its own.
    let margin: CGFloat
    /// Whether the content runs on under the tab bar and off the foot of the screen, as a
    /// scrolling tab's does, rather than stopping at the bar's top edge.
    let runsUnderTabBar: Bool
    let background: Background
    let content: Content

    init(
        tab: OnboardingConceptTabBar.Tab,
        margin: CGFloat = OnboardingConceptPhoneMetrics.margin,
        runsUnderTabBar: Bool = false,
        @ViewBuilder background: () -> Background,
        @ViewBuilder content: () -> Content
    ) {
        self.tab = tab
        self.margin = margin
        self.runsUnderTabBar = runsUnderTabBar
        self.background = background()
        self.content = content()
    }

    var body: some View {
        let screen = PhoneMockupGeometry.screen
        ZStack(alignment: .topLeading) {
            page
            if runsUnderTabBar {
                // Flattened before it is blurred. Without the group SwiftUI hands the blur to each
                // word and shape on the page separately, and blurred one at a time as opaque the
                // words under the bar came out as solid boxes of their own colour. As one image
                // the page's own background keeps the sharp page under it from showing through.
                page
                    .compositingGroup()
                    .blur(radius: Metrics.tabBarBlur)
                    .mask {
                        Capsule()
                            .frame(width: Metrics.tabBarSize.width, height: Metrics.tabBarSize.height)
                            .position(Metrics.tabBarCentre)
                    }
            }
            OnboardingConceptTabBar(selected: tab)
                .frame(width: Metrics.tabBarSize.width, height: Metrics.tabBarSize.height)
                .position(Metrics.tabBarCentre)
            // In the colour the system gives it: black in Light mode, white in Dark.
            StatusBarMockup(leading: .time, ink: .primary)
        }
        .frame(width: screen.width, height: screen.height)
    }

    /// The background, and the content over it inside the safe areas.
    private var page: some View {
        let screen = PhoneMockupGeometry.screen
        return ZStack(alignment: .topLeading) {
            background
                .frame(width: screen.width, height: screen.height)
            content
                .padding(.horizontal, margin)
                .padding(.top, Metrics.safeAreaTop)
                .padding(.bottom, runsUnderTabBar ? 0 : Metrics.safeAreaBottom)
                .frame(width: screen.width, height: screen.height, alignment: .top)
        }
        .frame(width: screen.width, height: screen.height)
    }
}

/// The app's tab bar as iOS 26 floats it: a glass capsule over the foot of the screen, the four
/// tabs with their icons filled as a tab bar draws them, and the tab on screen in the accent
/// colour on a pill of its own, the others in the label colour. The tabs are the app's own
/// (`AppView`), with its symbols, in its order.
struct OnboardingConceptTabBar: View {

    enum Tab: CaseIterable, Hashable {
        case tank, progress, gallery, settings

        /// The app's own symbol for the tab, which the bar fills as the system's does.
        var symbol: String {
            switch self {
            case .tank:     "fish"
            case .progress: "chart.bar"
            case .gallery:  "square.grid.2x2"
            case .settings: "gearshape"
            }
        }

        var labelKey: LocalizedStringKey {
            switch self {
            case .tank:     "Onboarding.Concept.Phone.Tab.Tank"
            case .progress: "Onboarding.Concept.Phone.Tab.Progress"
            case .gallery:  "Onboarding.Concept.Phone.Tab.Gallery"
            case .settings: "Onboarding.Concept.Phone.Tab.Settings"
            }
        }
    }

    /// The bar's insides, measured off the same recording as `OnboardingConceptPhoneMetrics`: the
    /// tabs share the bar 8 pt in from its ends, and the selected tab's pill sits 6 pt in from its
    /// top and foot and reaches 3.5 pt past its tab's share on each side, 4 pt from the bar's end.
    private enum Metrics {
        static let horizontalInset: CGFloat = 8
        static let verticalInset: CGFloat = 6
        static let selectionOverhang: CGFloat = 3.5
        /// A 23 pt symbol, which draws the grid 21 pt square and the gear 24, as the bar does.
        static let iconSize: CGFloat = 23
        static let iconHeight: CGFloat = 26
        static let labelSize: CGFloat = 10
    }

    let selected: Tab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { tab in
                item(tab)
            }
        }
        .padding(.horizontal, Metrics.horizontalInset)
        .padding(.vertical, Metrics.verticalInset)
        .onboardingConceptPhoneGlass(in: Capsule(), .regular)
    }

    private func item(_ tab: Tab) -> some View {
        VStack(spacing: 2) {
            Image(systemName: tab.symbol)
                .symbolVariant(.fill)
                .font(.system(size: Metrics.iconSize, weight: .medium))
                .frame(height: Metrics.iconHeight)
            Text(tab.labelKey, bundle: .module)
                .font(.system(size: Metrics.labelSize, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(
            tab == selected
                ? AnyShapeStyle(Color.accentColor)
                : AnyShapeStyle(HierarchicalShapeStyle.primary)
        )
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if tab == selected {
                selection
                    .padding(.horizontal, -Metrics.selectionOverhang)
            }
        }
    }

    /// The selected tab's pill: the bar's glass a shade deeper and bluer, which over the tank's
    /// water is the pill in the recording, and in Dark mode a shade lighter.
    private var selection: some View {
        Capsule()
            .fill(Color.accentColor.opacity(0.14))
            .overlay {
                Capsule()
                    .fill(Color.primary.opacity(0.06))
            }
    }
}

/// Liquid Glass as the drawn phone shows it: a fill and a rim brighter at the top, the way the
/// widget how-to draws the Home Screen's glass (`MockGlass`).
///
/// **Not `glassSurface`.** Real Liquid Glass is drawn upright whatever turns the view it sits in,
/// so on the wheel every glass surface in the phone - the tab bar, the pills, the morph button,
/// the steps panel - swelled into a blob the size of its tilted bounds and shrank back as the
/// phone settled. A fill and a rim turn with the phone.
///
/// **The fills are measured off a recording of the app's own tank** in Light mode. Its glass
/// brightens the water by the same amount in every channel, about a quarter of white under the
/// tab bar and a tenth under the pills and the panel, so the water keeps its blue: a light added
/// (`plusLighter`), not a white wash, which would grey it. The fill is translucent white, so
/// where the blend cannot reach what is under it, it draws a faint white wash instead. The tab
/// bar in Dark mode dims what is under it, as the system's does.
///
/// **It falls back where `glassSurface` does**, to the same opaque panel under Reduce
/// Transparency and in a snapshot, so the text over it, which `sceneOverlayForegroundStyle`
/// colours on the same switch, keeps the contrast it has in the app.
private struct OnboardingConceptPhoneGlass<S: InsettableShape>: ViewModifier {

    /// The tab bar's frosted glass, or the clear glass the tank's controls float in.
    enum Kind { case regular, clear }

    let shape: S
    let kind: Kind

    @Environment(\.pixfinGlassEnabled) private var glassEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.background {
            if glassEnabled && !reduceTransparency {
                surface
                    .overlay { rim }
            } else {
                shape.fill(Color(.secondarySystemBackground))
            }
        }
    }

    @ViewBuilder
    private var surface: some View {
        switch (kind, colorScheme) {
        case (.regular, .dark):
            shape.fill(Color(white: 0.22).opacity(0.65))
        case (.regular, _):
            shape.fill(Color.white.opacity(0.245)).blendMode(.plusLighter)
        case (.clear, _):
            shape.fill(Color.white.opacity(0.1)).blendMode(.plusLighter)
        }
    }

    /// The edge, brighter at the top where the light catches it, and around the tab bar a
    /// hairline: over a plain white screen, the Progress tab's, a light fill has nothing to
    /// brighten, and the hairline is all that keeps the bar apart from it.
    private var rim: some View {
        ZStack {
            shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0.55), .white.opacity(0.14)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1
            )
            if kind == .regular {
                shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
            }
        }
    }
}

private extension View {

    func onboardingConceptPhoneGlass<S: InsettableShape>(
        in shape: S,
        _ kind: OnboardingConceptPhoneGlass<S>.Kind
    ) -> some View {
        modifier(OnboardingConceptPhoneGlass(shape: shape, kind: kind))
    }
}

private extension View {

    /// A card on the Progress tab: the tab's padding and corner, on a plain fill where the tab
    /// uses a material, which renders as a grey panel offscreen.
    func onboardingConceptCard() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
            }
    }
}
