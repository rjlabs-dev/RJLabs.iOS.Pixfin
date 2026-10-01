import ComposableArchitecture
import CreatureCarousel
import CreatureSimulation
import Models
import Progression
import SharedUI
import SwiftUI

// MARK: - The week

/// The reader's last week of steps, as the walk page draws it: each day's steps, and what they add
/// up to - the plan they set, and how soon that plan grows a companion (`StepPace`).
///
/// **Only a week with something honest to say.** A read with too few recorded days makes none, and
/// the walk page starts the plan from the tour's answers instead, as the tour's plan page does.
///
/// **Never reported.** Every number here is a HealthKit-derived measurement of the reader.
public struct PaywallWeek: Hashable, Sendable {

    /// The days read, oldest first: the seven before today.
    public let counts: [Int]
    /// The plan the days set, and what it means for the next companion.
    public let pace: StepPace

    public init(counts: [Int], pace: StepPace) {
        self.counts = counts
        self.pace = pace
    }

    /// The week `dailyCounts` makes, projected onto a tank of `stepsBudget` steps, or `nil` when
    /// there is nothing honest to say.
    public init?(dailyCounts: [DayCount], stepsBudget: Int) {
        guard let pace = StepPace(dailyCounts: dailyCounts, stepsBudget: stepsBudget) else { return nil }
        self.init(counts: dailyCounts.suffix(StepPace.windowDays).map(\.count), pace: pace)
    }
}

// MARK: - The comparison

/// What the walk page's card draws: the reader's walking now in one column, and where their plan
/// takes it in the other.
///
/// **Every number is arithmetic the app already does**, and the tour's plan page says each of them
/// first: the week's average and the goal it sets (`StepPace`), the plan's rise of about 500 a week
/// to 8,000 (`WalkPlanProjection`), and the days a companion takes at that goal. Where Health has no
/// week, the plan starts at the goal the tour's answers set (`DailyWalkGoal.starterSteps`) and the
/// left column says so rather than inventing a week.
struct PaywallWalkComparison: Equatable {

    /// The left column: what the plan starts from.
    enum Start: Equatable {
        /// The reader's last week, from Health: its days, oldest first, and their average.
        case week(counts: [Int], average: Int)
        /// No week to read: the goal the tour's answers set, where the plan starts.
        case planned(goal: Int)
    }

    /// The right column: where the plan goes.
    enum Destination: Equatable {
        /// Rising to the target, which walking the plan reaches in about this many weeks.
        case rising(weeks: Int)
        /// At the target or past it from the first day: the plan's own goal, walked every day.
        case holding(goal: Int)
    }

    let start: Start
    let destination: Destination
    /// How many days the next companion takes to grow up at the plan's goal, or `nil`: no week to
    /// say it from, or past the two weeks `StepPace` will name.
    let daysToGrowUp: Int?

    /// The daily goal the plan rises toward.
    static var target: Int { WalkPlanProjection.targetSteps }

    init(start: Start, destination: Destination, daysToGrowUp: Int?) {
        self.start = start
        self.destination = destination
        self.daysToGrowUp = daysToGrowUp
    }

    /// The comparison `week` makes, or the one the tour's answers make when Health had no week:
    /// `starterGoal` is the goal they set.
    init(week: PaywallWeek?, starterGoal: Int) {
        let goal = week?.pace.dailyGoal ?? starterGoal
        let start: Start = if let week {
            .week(counts: week.counts, average: week.pace.dailyAverage)
        } else {
            .planned(goal: starterGoal)
        }
        let destination: Destination = if let days = WalkPlanProjection.daysToTarget(fromGoal: goal) {
            .rising(weeks: WalkPlanProjection.weeks(forDays: days))
        } else {
            .holding(goal: goal)
        }
        self.init(start: start, destination: destination, daysToGrowUp: week?.pace.daysToGrowUp)
    }

    /// The left column's figure: the week's average, or the goal the plan starts from.
    var startSteps: Int {
        switch start {
        case let .week(_, average): average
        case let .planned(goal): goal
        }
    }

    /// The right column's figure: the target while the plan rises to it, and the plan's own goal
    /// once it starts there.
    var planSteps: Int {
        switch destination {
        case .rising: Self.target
        case let .holding(goal): goal
        }
    }

    /// Whether the reader already walks the target, which makes the headline "stay above" rather
    /// than "reach". Read off the left column rather than the goal: a reader a few hundred steps
    /// short, whose goal gets there on the first day, is still reaching it.
    var isAlreadyThere: Bool {
        startSteps >= Self.target
    }

    /// The seven bars under the left column: the days walked, or the plan's first goal on each day
    /// of its first week.
    var startBars: [Int] {
        switch start {
        case let .week(counts, _): counts
        case let .planned(goal): Array(repeating: goal, count: StepPace.windowDays)
        }
    }

    /// The seven bars under the right column: a week walked at the plan's goal.
    var planBars: [Int] {
        Array(repeating: planSteps, count: StepPace.windowDays)
    }

    /// What a full bar stands for, shared by both columns so they read against each other: the
    /// tallest thing either draws.
    var barScale: Int {
        max(1, planSteps, startBars.max() ?? 0)
    }
}

// MARK: - The page

/// The walk page: the guided flow's first page, and its second on the new-tank gate, after the
/// carousel.
/// The reader's week beside their plan, their companion's tank between the two, a headline naming
/// where the plan goes, three rows showing what walking with the companion looks like, and the
/// research behind the target - then Continue, which leads on to the prices.
///
/// **Brainrot's first paywall page, with the reader's own numbers.** Its before-and-after is a
/// claim about what the app will do; this one is the reader's real week against the plan the tour
/// already showed them, and its proof is the study the plan's target comes from rather than a
/// review count, which Pixfin has none of to show and would not invent.
///
/// **It names no price.** The price is the next page.
///
/// **Laid out as one block centred in the page** above the pinned Continue, as the tour's commit
/// page is, and scrolled where the text size makes it taller than the page.
struct PaywallWalkPage: View {

    @Bindable var store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let reduceMotion: Bool
    /// The height of the screen the paywall fills, measured outside the pages: what sizes the
    /// companion's tank as the carousel draws it, which the card draws smaller
    /// (`PaywallWalkComparisonCard.waterSide`).
    let screenHeight: CGFloat

    /// What that tank's side is rounded to (`CreatureCarouselGeometry.side`).
    ///
    /// Not `private`: a private stored property can make the memberwise initializer private
    /// too, out of reach of the flow that builds the page.
    @Environment(\.displayScale) var displayScale

    enum Metrics {
        /// Between the page's blocks.
        static let spacing: CGFloat = 16
        static let horizontalMargin: CGFloat = 20
        static let verticalPadding: CGFloat = 20
        /// The block's widest, on an iPad: a card of two short columns stretched across a 13-inch
        /// page would be mostly empty glass.
        static let maxContentWidth: CGFloat = 540
        /// The rows' pictures: small enough that the whole page stands on one screen of the
        /// commoner phones.
        static let rowTileSide: CGFloat = 52
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { viewport in
                // A scroll view for the smaller phones and the larger text sizes; everywhere else
                // the block is shorter than the page and sits in its middle.
                ScrollView {
                    content
                        .frame(maxWidth: Metrics.maxContentWidth)
                        .frame(maxWidth: .infinity, minHeight: viewport.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }

            bar
        }
        // A container of its own, so the page's root id stays on it: an identifier on a plain
        // stack would be handed down to every element inside and replace the button's.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.Paywall.walk)
    }

    private var comparison: PaywallWalkComparison {
        store.walkComparison
    }

    private var content: some View {
        VStack(spacing: Metrics.spacing) {
            PaywallWalkComparisonCard(
                comparison: comparison,
                companion: store.drawnCompanion,
                isReading: !store.hasReadWeek,
                reduceMotion: reduceMotion,
                waterSide: CreatureCarouselGeometry.side(forScreenHeight: screenHeight, displayScale: displayScale)
            )
            headline
            rows
            research
        }
        .padding(.horizontal, Metrics.horizontalMargin)
        .padding(.vertical, Metrics.verticalPadding)
    }

    // MARK: The headline

    /// "Walk with Pip and reach 8,000 steps a day", the target in the accent, as Brainrot colours
    /// its "2+ hours". The page's title, so it takes VoiceOver's focus when the page arrives.
    private var headline: some View {
        headlineText
            .font(.title2.bold())
            .sceneOverlayForegroundStyle()
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused(focusedStep, equals: .walk)
    }

    /// The name is the reader's own text, so it goes in as an argument, never as part of a key -
    /// and it is only ever the tour's name, never a species', which would need an article that
    /// agrees with it. A reader who already walks the target is told to stay above it.
    private var headlineText: Text {
        let target: Text = WalkPlanWords.dailyGoal(Text(PaywallWalkComparison.target, format: .number))
            .foregroundStyle(.tint)
        switch (comparison.isAlreadyThere, store.chosenName) {
        case let (false, name?):
            return Text("Paywall.Walk.Headline.Reach \(name) \(target)", bundle: .module)
        case (false, nil):
            return Text("Paywall.Walk.Headline.Reach.NoName \(target)", bundle: .module)
        case let (true, name?):
            return Text("Paywall.Walk.Headline.Stay \(name) \(target)", bundle: .module)
        case (true, nil):
            return Text("Paywall.Walk.Headline.Stay.NoName \(target)", bundle: .module)
        }
    }

    // MARK: The rows

    /// What walking with the companion looks like, one row each, in the places the app really
    /// draws it: growing up, on the widget and the watch, and in the Gallery. Brainrot draws its
    /// mascot in three poses; these draw the reader's own companion.
    private var rows: some View {
        VStack(spacing: 10) {
            PaywallBenefitRow(
                content: growthTile,
                title: growthTitle,
                detail: growthBody,
                tileSide: Metrics.rowTileSide
            )
            PaywallBenefitRow(
                content: .glance(
                    store.drawnCompanion.map { PaywallSpriteSpec(species: $0) },
                    theme: store.drawnCompanion?.theme ?? .freshwater
                ),
                title: Text("Paywall.Walk.Glance.Title", bundle: .module),
                detail: glanceBody,
                tileSide: Metrics.rowTileSide
            )
            PaywallBenefitRow(
                content: .creatures(
                    PaywallShowcase.collectionSprites(excluding: store.drawnCompanion?.id),
                    columns: 2
                ),
                title: Text("Paywall.Walk.Collection.Title", bundle: .module),
                detail: Text("Paywall.Walk.Collection.Body \(store.speciesCount)", bundle: .module),
                tileSide: Metrics.rowTileSide
            )
        }
    }

    /// The companion's first stage beside its last, or the walking figure for a catalog that has
    /// lost both the chosen creature and the stand-in.
    private var growthTile: PaywallTileContent {
        guard let companion = store.drawnCompanion else { return .walking }
        return .growth(companion)
    }

    private var growthTitle: Text {
        if let name = store.chosenName {
            return Text("Paywall.Walk.Growth.Title \(name)", bundle: .module)
        }
        return Text("Paywall.Walk.Growth.Title.NoName", bundle: .module)
    }

    /// "At your pace, it grows up in about 8 days." - the days `StepPace` names, in the words the
    /// onboarding plan page uses. Without a week to say them from, or past two weeks, it says how
    /// the growing happens instead of a number that would discourage.
    private var growthBody: Text {
        guard let days = comparison.daysToGrowUp else {
            return Text("Paywall.Walk.Growth.Body.Unhurried", bundle: .module)
        }
        let inDays = Text("Paywall.Walk.Growth.Days \(days)", bundle: .module)
        return Text("Paywall.Walk.Growth.Body \(inDays)", bundle: .module)
    }

    private var glanceBody: Text {
        if let name = store.chosenName {
            return Text("Paywall.Walk.Glance.Body \(name)", bundle: .module)
        }
        return Text("Paywall.Walk.Glance.Body.NoName", bundle: .module)
    }

    // MARK: The research

    /// The study the 8,000-step target comes from, where Brainrot puts its stars and its review
    /// count. Pixfin has no reviews to quote yet and would not print a count it could not stand
    /// behind, so the proof is the research the tour's plan page already cites under "How we set
    /// it". A real review quoted word for word may join it once there are some.
    private var research: some View {
        VStack(spacing: 4) {
            Label {
                Text("Paywall.Walk.Research.Title", bundle: .module)
            } icon: {
                Image(systemName: "book.closed.fill")
            }
            .font(.subheadline.weight(.semibold))
            .sceneOverlayForegroundStyle()

            Text("Paywall.Walk.Research.Source", bundle: .module)
                .font(.footnote)
                .sceneOverlayForegroundStyle(secondary: true)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.Paywall.walkResearch)
    }

    // MARK: The pinned bar

    /// Continue, which leads on and buys nothing, over the paywall's small print: Terms, Privacy
    /// and a code. No chosen creature's disc on the button: the tank above is that creature
    /// already.
    private var bar: some View {
        VStack(spacing: 16) {
            // Accent-tinted, like every primary control in the paywall presentation.
            Button {
                store.send(.nextTapped)
            } label: {
                Text("Paywall.Guided.Continue", bundle: .module)
            }
            .glassButtonStyle(tint: .accentColor)
            .accessibilityIdentifier(AccessibilityID.Paywall.walkContinue)

            // Here rather than under the prices, so the prices page ends on its button as
            // Brainrot's does: every gate passes this page on its way to the price, which is
            // where Apple asks for the links to the Terms and the Privacy Policy. The code link
            // was here already: the first page is where most people leave, and anyone holding a
            // code is shown this flow.
            PaywallSmallPrint(
                store: store,
                redeemAccessibilityIdentifier: AccessibilityID.Paywall.walkRedeemCode
            )
        }
        .padding(.horizontal, CreatureCarouselTankLayout.Metrics.horizontalMargin)
        .padding(.top, 12)
        .padding(.bottom, 16)
    }
}

// MARK: - The card

/// The walk page's picture: the reader's walking now in one column and where their plan takes it
/// in the other, their companion's tank riding on the card's top edge between the two, where
/// Brainrot sits its mascot between "Before" and "After".
///
/// **The companion floats in its tank, as it does in the real one**: grown up, as the carousel
/// drew it, on the tank's own swim (`CreatureShowcaseView`), where it used to rest still. The
/// swim moves a creature the same few points whatever its size, so the creature rests that far
/// in from the glass (`CreatureShowcaseView.floatReach`), with the carousel's water kept around
/// it inside that: at the far end of its float it comes about as near the glass as the
/// carousel's still creature rests.
///
/// **It does not answer a tap**, where the tank's own creature does: the tank's reactions are
/// sized for a tank several times this one - a dart travels 80 pt, most of this one's width -
/// and would carry the creature out of the glass.
///
/// **Its water is the companion's tank as the carousel draws it, seen smaller** (`waterSide`) -
/// the tank the tour's commit page fills just before the paywall - with a few particles always
/// lit. At their own size the standard priced a tank this small at less than one particle, so
/// the water stood empty around the creature.
///
/// **One element to VoiceOver, read a column at a time**: "Your week, last 7 days, 4,300, steps a
/// day", then the plan's. The tank and the bars are decorative; the figures say the numbers.
///
/// **Drawn as a placeholder until Health has answered** (`isReading`), so the first frame is never
/// a plan the reader's week is a moment from replacing.
struct PaywallWalkComparisonCard: View {

    let comparison: PaywallWalkComparison
    /// The creature in the tank, or `nil` to draw none.
    let companion: Species?
    let isReading: Bool
    let reduceMotion: Bool
    /// The side of the companion's tank as the carousel draws it, the one this card pictures: its
    /// water is drawn at that size and seen at the card's (`CreatureCarouselTank`'s `waterSide`).
    let waterSide: CGFloat

    enum Metrics {
        /// The companion's tank. A whole number of points, so its water keeps a whole-pixel size
        /// while the page moves (`CreatureCarouselGeometry.side`'s rule).
        ///
        /// 112 pt, up from 88 when the companion started floating: room for the float with the
        /// creature still larger than it was. On a 375 pt phone it leaves each column 87.5 pt
        /// inside its margins, a little under a week of bars at their full width, so the bars
        /// give the difference (`PaywallWalkBars.Metrics.minimumWidth`).
        static let tankSide: CGFloat = 112
        static let padding: CGFloat = 16
        static let cornerRadius: CGFloat = 20
        /// Between a column's header and its figure.
        static let headerGap: CGFloat = 10
        /// The water left under the tank before the line between the columns starts.
        static let dividerGap: CGFloat = 8
        /// A column's own margin either side, so its words keep off the tank beside them.
        static let columnPadding: CGFloat = 4
    }

    /// The card's two columns.
    enum Side {
        case start
        case plan
    }

    var body: some View {
        ZStack(alignment: .top) {
            card
                .padding(.top, Metrics.tankSide / 2)
            tank
                .frame(width: Metrics.tankSide, height: Metrics.tankSide)
        }
    }

    /// The companion's tank, the creature grown up and floating in it. Always a view, so the card
    /// keeps its place.
    @ViewBuilder
    private var tank: some View {
        if let companion, let adult = companion.growthStages.last {
            let reach = CreatureShowcaseView.floatReach(of: companion, reduceMotion: reduceMotion)
            CreatureCarouselTank(species: companion, reduceMotion: reduceMotion, waterSide: waterSide) {
                CreatureShowcaseView(
                    creatures: [
                        CreatureShowcaseView.Creature(
                            species: companion,
                            stage: adult,
                            frame: CreatureCarouselRoster.creatureFrame
                        ),
                    ],
                    contentInsets: EdgeInsets(
                        top: reach.height,
                        leading: reach.width,
                        bottom: reach.height,
                        trailing: reach.width
                    ),
                    reduceMotion: reduceMotion
                )
                // Decorative: the tank's reactions would carry it out of a tank this size.
                .allowsHitTesting(false)
            }
        } else {
            Color.clear
        }
    }

    private var card: some View {
        HStack(alignment: .top, spacing: 0) {
            column(.start)
                .frame(maxWidth: .infinity)
            divider
                .frame(width: Metrics.tankSide)
            column(.plan)
                .frame(maxWidth: .infinity)
        }
        // The columns' natural height, which the line between them runs the whole of.
        .fixedSize(horizontal: false, vertical: true)
        .padding(Metrics.padding)
        .redacted(reason: isReading ? .placeholder : [])
        .frame(maxWidth: .infinity)
        .glassSurface(in: RoundedRectangle(cornerRadius: Metrics.cornerRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.Paywall.walkComparison)
    }

    /// The line between the columns, in the room the tank takes between the headers: from under the
    /// tank's lower half to the foot of the bars.
    private var divider: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: Metrics.tankSide / 2 - Metrics.padding + Metrics.dividerGap)
            Rectangle()
                .fill(Color.secondary.opacity(0.3))
                .frame(width: 1)
        }
        .accessibilityHidden(true)
    }

    private func column(_ side: Side) -> some View {
        VStack(spacing: 0) {
            // Both columns' headers in both columns, only this one's shown, so the two headers take
            // the taller's height and the figures under them start level: a header that wraps in a
            // long language would otherwise push one column's figure below the other's.
            ZStack(alignment: .top) {
                header(.start)
                    .opacity(side == .start ? 1 : 0)
                    .accessibilityHidden(side != .start)
                header(.plan)
                    .opacity(side == .plan ? 1 : 0)
                    .accessibilityHidden(side != .plan)
            }
            figure(side)
                .padding(.top, Metrics.headerGap)
        }
        .padding(.horizontal, Metrics.columnPadding)
    }

    private func header(_ side: Side) -> some View {
        VStack(spacing: 2) {
            title(side)
                .font(.headline)
                .foregroundStyle(.primary)
            caption(side)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    /// "Your week", or "Your start" when Health had no week; "Your plan" over the other column.
    private func title(_ side: Side) -> Text {
        switch side {
        case .start:
            if case .week = comparison.start {
                return Text("Paywall.Walk.Week.Title", bundle: .module)
            }
            return Text("Paywall.Walk.Start.Title", bundle: .module)
        case .plan:
            return Text("Paywall.Walk.Plan.Title", bundle: .module)
        }
    }

    /// "Last 7 days" or "Day one" under the start; under the plan, "In about 6 weeks" while it rises
    /// to the target, and "Every day" once it starts there.
    private func caption(_ side: Side) -> Text {
        switch side {
        case .start:
            if case .week = comparison.start {
                return Text("Paywall.Walk.Week.Caption \(StepPace.windowDays)", bundle: .module)
            }
            return Text("Paywall.Walk.Start.Caption", bundle: .module)
        case .plan:
            if case let .rising(weeks) = comparison.destination {
                return Text("Paywall.Walk.Plan.Weeks \(weeks)", bundle: .module)
            }
            return Text("Paywall.Walk.Plan.EveryDay", bundle: .module)
        }
    }

    /// The column's number, its unit, and its week of bars.
    private func figure(_ side: Side) -> some View {
        VStack(spacing: 0) {
            Text(side == .start ? comparison.startSteps : comparison.planSteps, format: .number)
                .font(.title.bold())
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("Paywall.Walk.StepsADay", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            PaywallWalkBars(
                values: side == .start ? comparison.startBars : comparison.planBars,
                scale: comparison.barScale,
                style: barStyle(side)
            )
            .padding(.top, 10)
        }
    }

    private func barStyle(_ side: Side) -> PaywallWalkBars.Style {
        switch side {
        case .plan:
            return .goal
        case .start:
            if case .week = comparison.start { return .walked }
            return .planned
        }
    }
}

// MARK: - The bars

/// Seven bars, one a day: the days the reader walked, the plan's first days before any is walked,
/// or a week at the plan's goal. Decorative - the figure over them says the number.
struct PaywallWalkBars: View {

    enum Style: Equatable {
        /// Days the reader walked, in the card's secondary ink.
        case walked
        /// Days the plan sets out before any is walked: outlines, since nothing was measured.
        case planned
        /// Days at the plan's goal, in the green a met day takes on the tank and the Progress tab.
        case goal
    }

    let values: [Int]
    /// What a full bar stands for, shared by both columns so they read against each other.
    let scale: Int
    let style: Style

    enum Metrics {
        static let height: CGFloat = 56
        /// A bar's width wherever its column has room, which makes the week 93 pt wide.
        static let width: CGFloat = 9
        /// The narrowest a bar gives way to where its column has less: a 375 pt phone, whose
        /// columns the companion's tank leaves 87.5 pt (`PaywallWalkComparisonCard.Metrics`),
        /// draws them a little over 8 pt wide. Every wider phone draws them at `width`.
        static let minimumWidth: CGFloat = 6
        static let spacing: CGFloat = 5
        /// A day with nothing on it still draws a stub, so the week keeps its seven places.
        static let minimumHeight: CGFloat = 3
        static let cornerRadius: CGFloat = 3
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: Metrics.spacing) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                bar(height: Self.height(for: value, scale: scale))
            }
        }
        .frame(height: Metrics.height, alignment: .bottom)
        .accessibilityHidden(true)
    }

    /// A bar's height for `value` against `scale`, never below the stub.
    static func height(for value: Int, scale: Int) -> CGFloat {
        let fraction = min(1, CGFloat(max(0, value)) / CGFloat(max(1, scale)))
        return max(Metrics.minimumHeight, fraction * Metrics.height)
    }

    /// A bar `height` tall: `Metrics.width` wide where its column has room for the week, and
    /// narrowing evenly with the other six where it has less, to no less than
    /// `Metrics.minimumWidth`.
    private func bar(height: CGFloat) -> some View {
        barShape
            .frame(minWidth: Metrics.minimumWidth, maxWidth: Metrics.width, minHeight: height, maxHeight: height)
    }

    @ViewBuilder
    private var barShape: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.cornerRadius, style: .continuous)
        switch style {
        case .walked:
            shape.fill(Color.secondary.opacity(0.5))
        case .planned:
            shape.strokeBorder(Color.secondary.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
        case .goal:
            shape.fill(Color.green)
        }
    }
}

// MARK: - The growing row's tile

/// The walk page's growing row's picture: the companion's first stage, small, in one corner, and
/// its last, larger, in the other - the growing up the row promises, in one tile.
struct PaywallGrowthTile: View {

    let species: Species

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack(alignment: .topLeading) {
                sprite(species.growthStages.first)
                    .frame(width: side * 0.45, height: side * 0.45)
                sprite(species.growthStages.last)
                    .frame(width: side * 0.72, height: side * 0.72)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
    }

    @ViewBuilder
    private func sprite(_ stage: GrowthStage?) -> some View {
        if let stage, let art = species.image(.stage(stage)) {
            art
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: species.symbolPlaceholder)
                .resizable()
                .scaledToFit()
                .foregroundStyle(.secondary)
        }
    }
}
