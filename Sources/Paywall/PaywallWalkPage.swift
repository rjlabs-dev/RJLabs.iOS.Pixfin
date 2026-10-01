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
/// **Laid out under the status bar, in the middle of the page where it fits**
/// (`PaywallWalkLayout`). Where it does not - an iPhone 12 mini - the rows give way: they take the
/// height the card, the headline and the research leave, and scroll in it (`rowsRegion`), so the
/// tank, the plan and Continue all stay on the screen. Only where even that leaves the rows too
/// little to scroll in, on an SE or at the larger text sizes, does the whole page scroll.
///
/// **Drawn larger on an iPad** (`pageScale`): every size on the page, its type included, up to
/// half as large again. A 13-inch iPad drew the phone's page in a column under half the
/// screen's width, in the middle of a screen of empty water.
struct PaywallWalkPage: View {

    @Bindable var store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let reduceMotion: Bool
    /// The height of the screen the paywall fills, measured outside the pages: what sizes the
    /// companion's tank as the carousel draws it, which the card draws smaller
    /// (`PaywallWalkComparisonCard.waterSide`).
    let screenHeight: CGFloat
    /// Where the status bar ends, measured down from the page's top
    /// (`PaywallGuidedContent.statusBarBottom`): nothing on the page starts above it. The page
    /// runs from the screen's top edge, so without it the tank went under the status bar wherever
    /// the page scrolled or centring lifted it that high: under a 12 mini's notch, and up into
    /// the status bar on a phone the page only just fits.
    let statusBarBottom: CGFloat

    /// What that tank's side is rounded to (`CreatureCarouselGeometry.side`).
    ///
    /// Not `private`: a private stored property can make the memberwise initializer private
    /// too, out of reach of the flow that builds the page.
    @Environment(\.displayScale) var displayScale

    /// The body style's size at the reader's text size, against its 17 pt at the default size:
    /// how much larger their text already is, which the iPad's enlargement allows for
    /// (`pageScale`). Not `private`, for the reason `displayScale` is not.
    @ScaledMetric(relativeTo: .body) var bodySize: CGFloat = 17

    enum Metrics {
        /// Between the page's blocks.
        static let spacing: CGFloat = 16
        /// Between the rows.
        static let rowSpacing: CGFloat = 10
        static let horizontalMargin: CGFloat = 20
        /// The least water left under the status bar, over the tank, and under the research, over
        /// the pinned bar. Small, since the status bar's own inset already keeps the tank a dozen
        /// points or more clear of a notch or a Dynamic Island, and the bar's own padding keeps the
        /// research off Continue: on a 12 mini every point of it comes out of the rows' height.
        /// Where the page has room the block sits in the middle and both are wider.
        static let verticalMargin: CGFloat = 4
        /// How far the rows' scroll view reaches past their place, into the gaps above and below
        /// it, where the rows scroll: room for the glass's edge, which a scroll view cut flush
        /// with the first row would clip. The rows start where they would without it.
        static let rowsBleed: CGFloat = 6
        /// The block's widest at the phone's size: a card of two short columns stretched across a
        /// 13-inch page would be mostly empty glass. Larger on an iPad with the rest of the page
        /// (`pageScale`).
        static let maxContentWidth: CGFloat = 540
        /// The rows' pictures: small enough that the whole page stands on one screen of the
        /// commoner phones.
        static let rowTileSide: CGFloat = 52
        /// The page's width at its phone size, which it grows from: its block at its widest, with
        /// a little water either side. Wider than any phone - the widest is 440 pt - so only an
        /// iPad draws the page larger.
        static let scaleReferenceWidth: CGFloat = 600
        /// The room under the status bar the page wants at its phone size: its block, about 610 pt
        /// at an iPad's width and the default text size, with water above and below.
        static let scaleReferenceHeight: CGFloat = 720
        /// The most the page grows: half as large again, which a 13-inch iPad draws.
        static let maxScale: CGFloat = 1.5
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { viewport in
                let pageScale = Self.pageScale(
                    width: viewport.size.width,
                    room: viewport.size.height - statusBarBottom,
                    textGrowth: bodySize / 17
                )
                let margin = Metrics.horizontalMargin * pageScale
                // The scroll view only scrolls where the layout leaves the rows too little to
                // scroll in themselves: an SE, or the larger text sizes. Everywhere else the
                // layout is exactly the page's height.
                ScrollView {
                    PaywallWalkLayout(
                        height: viewport.size.height,
                        top: statusBarBottom,
                        margin: Metrics.verticalMargin * pageScale,
                        spacing: Metrics.spacing * pageScale
                    ) {
                        PaywallWalkComparisonCard(
                            comparison: comparison,
                            companion: store.drawnCompanion,
                            isReading: !store.hasReadWeek,
                            reduceMotion: reduceMotion,
                            waterSide: CreatureCarouselGeometry.side(forScreenHeight: screenHeight, displayScale: displayScale)
                        )
                        .padding(.horizontal, margin)
                        headline
                            .padding(.horizontal, margin)
                        rowsRegion(pageScale: pageScale)
                        research(pageScale: pageScale)
                            .padding(.horizontal, margin)
                    }
                    .frame(maxWidth: Metrics.maxContentWidth * pageScale)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                .environment(\.paywallWalkScale, pageScale)
            }

            bar
        }
        // A container of its own, so the page's root id stays on it: an identifier on a plain
        // stack would be handed down to every element inside and replace the button's.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.Paywall.walk)
    }

    /// How much larger than its phone size the page is drawn, in a page `width` wide with `room`
    /// under the status bar, for a reader whose text is `textGrowth` times its default size.
    ///
    /// **1 on every phone**: the page grows from `Metrics.scaleReferenceWidth`, which no phone is
    /// as wide as, so a phone draws the page as it always has. **On an iPad, as large as both its
    /// width and its height allow**, up to `Metrics.maxScale`: half as large again on a 13-inch
    /// iPad, about 1.4 times on an 11-inch one, less with the iPad on its side, where the height
    /// runs out first. Growing it draws every size on it larger - the type, the tank, the bars,
    /// the rows and the gaps between them - rather than spreading the phone's page out, so it is
    /// the same page, nearer the reader.
    ///
    /// **Less for a reader whose text is already larger**, by as much as it is: the page is sized
    /// around the default text, which their setting has grown already. At the larger
    /// accessibility sizes there is nothing left to grow it by.
    static func pageScale(width: CGFloat, room: CGFloat, textGrowth: CGFloat) -> CGFloat {
        guard width > 0, room > 0 else { return 1 }
        let fits = min(width / Metrics.scaleReferenceWidth, room / Metrics.scaleReferenceHeight)
        return min(Metrics.maxScale, max(1, fits / max(1, textGrowth)))
    }

    private var comparison: PaywallWalkComparison {
        store.walkComparison
    }

    // MARK: The headline

    /// "Walk with Pip and reach 8,000 steps a day", the target in the accent, as Brainrot colours
    /// its "2+ hours". The page's title, so it takes VoiceOver's focus when the page arrives.
    private var headline: some View {
        headlineText
            .paywallWalkFont(.title2, weight: .bold)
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
    ///
    /// **Whole where the page has room for them, and scrolling where it does not.** The page's
    /// layout gives the rows the height the other blocks leave (`PaywallWalkLayout`): their own,
    /// on most phones and every iPad, and less on an iPhone 12 mini, where they scroll in it and
    /// the third shows only in part, so it is plain there is more. The rows are what gives way
    /// because a reader can scroll to them without losing the tank, the plan, the research or
    /// Continue. The layout measures them unscrolled, which is the first view here.
    ///
    /// **The scroll view reaches a little past their place** (`Metrics.rowsBleed`), above and
    /// below, so the glass's edge is not clipped at rest, and spans the page's margins, which
    /// the rows keep inside it, so it is not clipped at the sides either.
    private func rowsRegion(pageScale: CGFloat) -> some View {
        let bleed = Metrics.rowsBleed * pageScale
        return ViewThatFits(in: .vertical) {
            rows(pageScale: pageScale)

            ScrollView {
                rows(pageScale: pageScale)
                    .padding(.vertical, bleed)
            }
            .padding(.vertical, -bleed)
            .scrollBounceBehavior(.basedOnSize)
            // The partly drawn third row says there is more; the indicator says it once more as
            // the page arrives.
            .scrollIndicatorsFlash(onAppear: true)
        }
    }

    private func rows(pageScale: CGFloat) -> some View {
        VStack(spacing: Metrics.rowSpacing * pageScale) {
            PaywallBenefitRow(
                content: growthTile,
                title: growthTitle,
                detail: growthBody,
                tileSide: Metrics.rowTileSide * pageScale
            )
            PaywallBenefitRow(
                content: .glance(
                    store.drawnCompanion.map { PaywallSpriteSpec(species: $0) },
                    theme: store.drawnCompanion?.theme ?? .freshwater
                ),
                title: Text("Paywall.Walk.Glance.Title", bundle: .module),
                detail: glanceBody,
                tileSide: Metrics.rowTileSide * pageScale
            )
            PaywallBenefitRow(
                content: .creatures(
                    PaywallShowcase.collectionSprites(excluding: store.drawnCompanion?.id),
                    columns: 2
                ),
                title: Text("Paywall.Walk.Collection.Title", bundle: .module),
                detail: Text("Paywall.Walk.Collection.Body \(store.speciesCount)", bundle: .module),
                tileSide: Metrics.rowTileSide * pageScale
            )
        }
        .padding(.horizontal, Metrics.horizontalMargin * pageScale)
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
    private func research(pageScale: CGFloat) -> some View {
        VStack(spacing: 4 * pageScale) {
            Label {
                Text("Paywall.Walk.Research.Title", bundle: .module)
            } icon: {
                Image(systemName: "book.closed.fill")
            }
            .paywallWalkFont(.subheadline, weight: .semibold)
            .sceneOverlayForegroundStyle()

            Text("Paywall.Walk.Research.Source", bundle: .module)
                .paywallWalkFont(.footnote)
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
///
/// **Every size on it is the page's scale times its own** (`paywallWalkScale`): 1 on a phone, and
/// up to half as large again on an iPad, the tank and the bars with the type.
struct PaywallWalkComparisonCard: View {

    let comparison: PaywallWalkComparison
    /// The creature in the tank, or `nil` to draw none.
    let companion: Species?
    let isReading: Bool
    let reduceMotion: Bool
    /// The side of the companion's tank as the carousel draws it, the one this card pictures: its
    /// water is drawn at that size and seen at the card's (`CreatureCarouselTank`'s `waterSide`).
    let waterSide: CGFloat

    @Environment(\.paywallWalkScale) private var pageScale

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

    /// The companion's tank's side on a page drawn `pageScale` times its phone size, rounded to
    /// whole points for the reason `Metrics.tankSide` is one.
    static func tankSide(pageScale: CGFloat) -> CGFloat {
        (Metrics.tankSide * pageScale).rounded()
    }

    private var tankSide: CGFloat {
        Self.tankSide(pageScale: pageScale)
    }

    private var padding: CGFloat {
        Metrics.padding * pageScale
    }

    var body: some View {
        ZStack(alignment: .top) {
            card
                .padding(.top, tankSide / 2)
            tank
                .frame(width: tankSide, height: tankSide)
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
                .frame(width: tankSide)
            column(.plan)
                .frame(maxWidth: .infinity)
        }
        // The columns' natural height, which the line between them runs the whole of.
        .fixedSize(horizontal: false, vertical: true)
        .padding(padding)
        .redacted(reason: isReading ? .placeholder : [])
        .frame(maxWidth: .infinity)
        .glassSurface(in: RoundedRectangle(cornerRadius: Metrics.cornerRadius * pageScale, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.Paywall.walkComparison)
    }

    /// The line between the columns, in the room the tank takes between the headers: from under the
    /// tank's lower half to the foot of the bars. A hairline at any scale.
    private var divider: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: tankSide / 2 - padding + Metrics.dividerGap * pageScale)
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
                .padding(.top, Metrics.headerGap * pageScale)
        }
        .padding(.horizontal, Metrics.columnPadding * pageScale)
    }

    private func header(_ side: Side) -> some View {
        VStack(spacing: 2 * pageScale) {
            title(side)
                .foregroundStyle(.primary)
                .paywallWalkFont(.headline)
            caption(side)
                .foregroundStyle(.secondary)
                .paywallWalkFont(.footnote)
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
            // Fixed-width digits on the text itself, so they hold whatever size the page's font
            // gives it.
            Text(side == .start ? comparison.startSteps : comparison.planSteps, format: .number)
                .monospacedDigit()
                .foregroundStyle(.primary)
                .paywallWalkFont(.title, weight: .bold)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("Paywall.Walk.StepsADay", bundle: .module)
                .foregroundStyle(.secondary)
                .paywallWalkFont(.caption)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            PaywallWalkBars(
                values: side == .start ? comparison.startBars : comparison.planBars,
                scale: comparison.barScale,
                style: barStyle(side)
            )
            .padding(.top, 10 * pageScale)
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
/// or a week at the plan's goal. Decorative - the figure over them says the number. Every size is
/// the page's scale times its own (`paywallWalkScale`).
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

    @Environment(\.paywallWalkScale) private var pageScale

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
        HStack(alignment: .bottom, spacing: Metrics.spacing * pageScale) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                bar(height: Self.height(for: value, scale: scale, pageScale: pageScale))
            }
        }
        .frame(height: Metrics.height * pageScale, alignment: .bottom)
        .accessibilityHidden(true)
    }

    /// A bar's height for `value` against `scale`, never below the stub, on a page drawn
    /// `pageScale` times its phone size.
    static func height(for value: Int, scale: Int, pageScale: CGFloat = 1) -> CGFloat {
        let fraction = min(1, CGFloat(max(0, value)) / CGFloat(max(1, scale)))
        return max(Metrics.minimumHeight, fraction * Metrics.height) * pageScale
    }

    /// A bar `height` tall: `Metrics.width` wide where its column has room for the week, and
    /// narrowing evenly with the other six where it has less, to no less than
    /// `Metrics.minimumWidth`.
    private func bar(height: CGFloat) -> some View {
        barShape
            .frame(
                minWidth: Metrics.minimumWidth * pageScale,
                maxWidth: Metrics.width * pageScale,
                minHeight: height,
                maxHeight: height
            )
    }

    @ViewBuilder
    private var barShape: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.cornerRadius * pageScale, style: .continuous)
        switch style {
        case .walked:
            shape.fill(Color.secondary.opacity(0.5))
        case .planned:
            shape.strokeBorder(
                Color.secondary.opacity(0.8),
                style: StrokeStyle(lineWidth: 1.5 * pageScale, dash: [3 * pageScale, 2 * pageScale])
            )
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

// MARK: - The layout

/// The walk page's four blocks, top to bottom: the card, the headline, the rows and the research,
/// each centred across the page.
///
/// **In the middle of the page wherever they fit, and never above the status bar.** Centred on the
/// whole page, as the page always was, and pushed down to start `margin` under the status bar
/// where centring would put the tank higher. The page runs from the screen's top edge
/// (`PaywallGuidedContent`), and on a phone it only just fits, centring alone lifted the tank
/// into the status bar.
///
/// **Where they do not fit, the rows give way**, the third block: they get the height the other
/// three leave, and scroll in it (`PaywallWalkPage.rowsRegion`). They are the part a reader can
/// scroll to without losing the tank, the plan, the research or Continue. An iPhone 12 mini's
/// page lands here, with two rows and part of the third on the screen.
///
/// **Only where that would leave them less than about a row and a bit** (`leastRowsShare`) - an
/// SE, the larger text sizes - does the whole page scroll instead, the rows at their own height,
/// so one scroll view never sits inside another that scrolls the same way.
struct PaywallWalkLayout: Layout {

    /// The page's height, from its top edge to the pinned bar. Handed in rather than proposed:
    /// the layout sits in the scroll view that scrolls the whole page where it must, which
    /// proposes no height.
    let height: CGFloat
    /// Where the status bar ends, measured down from the page's top.
    let top: CGFloat
    /// The least room under the status bar, over the card, and under the research, over the
    /// pinned bar.
    let margin: CGFloat
    /// Between the blocks.
    let spacing: CGFloat

    /// The rows' place among the four blocks.
    static let rowsIndex = 2

    /// The least share of their own height the rows may be given to scroll in before the whole
    /// page scrolls instead: two fifths of three rows is a row, the gap under it and a little of
    /// the next, enough to show there is more.
    static let leastRowsShare: CGFloat = 0.4

    /// Where the blocks go, measured down from the page's top.
    struct Arrangement: Equatable {
        /// The layout's height: the page's own where the blocks fit on it, the rows scrolling or
        /// not, and the blocks' where the whole page scrolls.
        let height: CGFloat
        /// Where the card starts.
        let blockTop: CGFloat
        /// The rows' height: their own, or less where they scroll in it.
        let rowsHeight: CGFloat
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 4 else { return .zero }
        let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) }
        let width = proposal.width ?? sizes.map(\.width).max() ?? 0
        return CGSize(width: width, height: arrangement(sizes.map(\.height)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 4 else { return }
        let ownHeights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height }
        let parts = arrangement(ownHeights)
        var y = bounds.minY + parts.blockTop
        for (index, subview) in subviews.enumerated() {
            // The rows are proposed the height they are given, and draw themselves whole in their
            // own height and scrolling in less; every other block is proposed its own.
            let blockHeight = index == Self.rowsIndex ? parts.rowsHeight : ownHeights[index]
            // Centred across the page, as the stack the page used to be centred its blocks: the
            // headline and the research are only as wide as their words, which on an iPad is well
            // short of the page, and placed from the leading edge they stood at the left of it.
            subview.place(
                at: CGPoint(x: bounds.midX, y: y),
                anchor: .top,
                proposal: ProposedViewSize(width: bounds.width, height: blockHeight)
            )
            y += blockHeight + spacing
        }
    }

    /// The arrangement around blocks of the given heights, in the layout's order.
    private func arrangement(_ heights: [CGFloat]) -> Arrangement {
        arrangement(card: heights[0], headline: heights[1], rows: heights[Self.rowsIndex], research: heights[3])
    }

    /// The arrangement around blocks of these heights.
    func arrangement(card: CGFloat, headline: CGFloat, rows: CGFloat, research: CGFloat) -> Arrangement {
        // Everything but the rows, and the three gaps between the four blocks.
        let others = card + headline + research + 3 * spacing
        let room = height - top - 2 * margin
        // The whole block fits: in the middle of the page, but never above the status bar.
        if others + rows <= room {
            let centred = (height - others - rows) / 2
            return Arrangement(height: height, blockTop: max(top + margin, centred), rowsHeight: rows)
        }
        // The rows scroll in what the rest leaves them, where that is enough to scroll in.
        let left = room - others
        if left >= Self.leastRowsShare * rows {
            return Arrangement(height: height, blockTop: top + margin, rowsHeight: left)
        }
        // Too little: the whole page scrolls, the rows at their own height.
        return Arrangement(height: top + 2 * margin + others + rows, blockTop: top + margin, rowsHeight: rows)
    }
}

// MARK: - Drawn larger on an iPad

private struct PaywallWalkScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    /// How much larger than its phone size the walk page is drawn (`PaywallWalkPage.pageScale`):
    /// 1 on every phone. Every view on the page multiplies its own sizes by it and draws its type
    /// with `paywallWalkFont`, so the page grows as one.
    var paywallWalkScale: CGFloat {
        get { self[PaywallWalkScaleKey.self] }
        set { self[PaywallWalkScaleKey.self] = newValue }
    }
}

extension View {
    /// `style` at the walk page's scale (`paywallWalkScale`), with `weight` in place of the style's
    /// own where one is given.
    func paywallWalkFont(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> some View {
        modifier(PaywallWalkFont(style: style, weight: weight))
    }
}

/// A text style at the walk page's scale.
///
/// **The style itself wherever the page is at its phone size**, so a phone draws exactly the fonts
/// it always has. Larger, it is the system face at the style's own size times the scale, the
/// style's size read through `ScaledMetric`, so it still grows and shrinks with the reader's text
/// size as the style itself would.
///
/// A size rather than a `scaleEffect`, which would draw the text at its own size and magnify the
/// drawing, and leave it soft.
private struct PaywallWalkFont: ViewModifier {

    let style: Font.TextStyle
    let weight: Font.Weight?
    @Environment(\.paywallWalkScale) private var pageScale
    /// The style's size at the reader's text size.
    @ScaledMetric private var size: CGFloat

    init(style: Font.TextStyle, weight: Font.Weight?) {
        self.style = style
        self.weight = weight
        _size = ScaledMetric(wrappedValue: Self.defaultSize(of: style), relativeTo: style)
    }

    func body(content: Content) -> some View {
        content.font(font)
    }

    private var font: Font {
        guard pageScale > 1 else { return .system(style, weight: weight) }
        return .system(size: size * pageScale, weight: weight ?? Self.defaultWeight(of: style))
    }

    /// The style's size at the default text size, as iOS sets it.
    static func defaultSize(of style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline: 17
        case .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
    }

    /// The style's own weight: semibold for the headline, regular for every other style.
    static func defaultWeight(of style: Font.TextStyle) -> Font.Weight {
        style == .headline ? .semibold : .regular
    }
}
