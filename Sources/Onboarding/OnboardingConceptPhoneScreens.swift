import AppDependencies
import CreatureSimulation
import Models
import Progression
import SharedUI
import SwiftUI
import TankBackground

// MARK: - The screen for a slide

/// The screen inside page one's phone for `slide`, laid out at `PhoneMockupGeometry.screen`:
/// Pixfin's own tank, Progress tab and Gallery, drawn from the example reader in
/// `OnboardingConceptSample`, each under the app's tab bar with its own tab selected.
///
/// **Drawn rather than pictured.** Like the widget how-to's pictures of iOS, the screens are
/// views, so they follow the reader's language and appearance where a screenshot is one of each.
///
/// **The tank is live, the other two still.** The tank is the app's front door and the thing
/// the reader will open every day, so it moves as it will: its water drifts and its betta swims
/// (`OnboardingConceptTankScreen`). The Progress tab and the Gallery are still, as they are
/// between a reader's taps.
///
/// **Its glass is drawn, not real** (`OnboardingConceptPhoneGlass`), since real Liquid Glass does
/// not turn with the wheel. It falls back where the app's glass does, so under Reduce
/// Transparency and in a snapshot the pills, the morph button, the panel and the tab bar are
/// the opaque surfaces the app's own are.
struct OnboardingConceptPhoneScreen: View {

    let slide: OnboardingConceptSlide
    /// The page's Reduce Motion, which the tank's water and creature take as the tank does.
    let reduceMotion: Bool

    var body: some View {
        switch slide {
        case .tank:       OnboardingConceptTankScreen(reduceMotion: reduceMotion)
        case .plan:       OnboardingConceptProgressScreen()
        case .collection: OnboardingConceptGalleryScreen()
        }
    }
}

// MARK: - The tank

/// The tank tab with page one's betta in it, as the app draws it: the tank's water with its
/// duckweed drifting and the betta swimming in it, and over them the tank's chrome - the
/// creature's name and day beside the reminders, sound and share pills, the morph button, and
/// the steps bar with today's walk in a glass panel above the tab bar. Four days into a first
/// tank and a stage short of grown, with the sound on and the tour's reminder set.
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

    private let snapshot = OnboardingConceptSample.tank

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

    /// "Day 4 · Sub-adult", the tank's own line.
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

    /// Today's walk as the tank writes it: the ring, "Today 4,800 / 6,400" and the time left,
    /// and under them what keeping it up buys the betta.
    private var walkRow: some View {
        let walk = OnboardingConceptSample.walk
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
                if let projection = OnboardingConceptSample.projection {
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
            let today = PhoneMockupClock.date
            let date = Calendar.current.date(byAdding: .day, value: days, to: today) ?? today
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

/// The Progress tab: the goals met this far over this week's rings, the plan from where it started
/// to 8,000 steps a day, and the week's steps - the plan the tour promises, a few weeks in.
struct OnboardingConceptProgressScreen: View {

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar

    var body: some View {
        OnboardingConceptPhoneFrame(tab: .progress) {
            Color(.systemBackground)
        } content: {
            VStack(alignment: .leading, spacing: 16) {
                Text("Onboarding.Concept.Phone.Tab.Progress", bundle: .module)
                    .font(.largeTitle.bold())
                    .padding(.horizontal, 4)
                goalsMetCard
                planCard
                stepsCard
                Spacer(minLength: 0)
            }
        }
    }

    /// "12 goals met" over the week, a weekday's initial over its ring: the Progress tab's first
    /// card.
    private var goalsMetCard: some View {
        let initials = weekInitials
        let week = OnboardingConceptSample.week
        return VStack(alignment: .leading, spacing: 16) {
            WalkPlanWords.goalsMet(OnboardingConceptSample.goalsMet)
                .font(.title.weight(.bold).monospacedDigit())
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(week.enumerated()), id: \.offset) { index, day in
                    VStack(spacing: 8) {
                        Text(verbatim: initials.indices.contains(index) ? initials[index] : "")
                            .font(day.isToday ? Font.caption.weight(.bold) : Font.caption.weight(.medium))
                            .foregroundStyle(day.isToday ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary)
                        DailyWalkRing(fraction: day.fraction, isMet: day.isMet, ground: .plain, diameter: 30)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .onboardingConceptCard()
    }

    /// "6,400 steps a day" over the plan's bar, from where it started to 8,000.
    private var planCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Onboarding.Concept.Phone.YourPlan", bundle: .module)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            WalkPlanWords.dailyGoal(
                Text(OnboardingConceptSample.planTodayGoal, format: .number)
                    .font(.largeTitle.weight(.bold).monospacedDigit())
            )
            .font(.title3.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Capsule()
                .fill(Color(.tertiarySystemFill))
                .frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(Color.accentColor)
                            .frame(width: max(8, proxy.size.width * OnboardingConceptSample.planFraction))
                    }
                }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                WalkPlanWords.barStart(Self.emphasized(OnboardingConceptSample.planStartGoal))
                Spacer(minLength: 0)
                WalkPlanWords.barTarget(Self.emphasized(WalkPlanProjection.targetSteps))
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .onboardingConceptCard()
    }

    /// The week's steps as bars against the day's goal, a met day in the rings' green, and a day
    /// still to come with no bar at all.
    private var stepsCard: some View {
        let initials = weekInitials
        let week = OnboardingConceptSample.week
        let goal = Double(OnboardingConceptSample.planTodayGoal)
        let tallest = 1.25
        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(week.enumerated()), id: \.offset) { index, day in
                VStack(spacing: 8) {
                    Capsule()
                        .fill(day.isMet ? Color.green : Color.accentColor.opacity(0.55))
                        .frame(width: 22, height: max(0, 110 * min(tallest, stepsFraction(of: day, goal: goal)) / tallest))
                        .frame(height: 110, alignment: .bottom)
                    Text(verbatim: initials.indices.contains(index) ? initials[index] : "")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .onboardingConceptCard()
    }

    /// How tall a day's bar is against its goal: a met day a little over it, and anything short
    /// as far as it got.
    private func stepsFraction(of day: OnboardingConceptSample.Day, goal: Double) -> Double {
        guard goal > 0 else { return 0 }
        return day.isMet ? 1.1 : day.fraction
    }

    /// The locale's single-letter weekday names, its first weekday first: "M", "月", "一".
    private var weekInitials: [String] {
        var writing = calendar
        writing.locale = locale
        let symbols = writing.veryShortStandaloneWeekdaySymbols
        guard !symbols.isEmpty else { return [] }
        let first = max(0, writing.firstWeekday - 1)
        return (0..<symbols.count).map { symbols[(first + $0) % symbols.count] }
    }

    /// A number the label around it is read with, the Progress tab's "Start: **4,800**".
    private static func emphasized(_ value: Int) -> Text {
        Text(value, format: .number)
            .fontWeight(.semibold)
            .foregroundStyle(.primary)
    }
}

// MARK: - The collection

/// The Gallery: the species collected of every one there is, over the grid of them, raised or
/// still to raise, on the Gallery's open water.
struct OnboardingConceptGalleryScreen: View {

    var body: some View {
        OnboardingConceptPhoneFrame(tab: .gallery) {
            ZStack {
                TankWaterGradient(palette: (1...4).map { Color("Scene.OpenWater.Stop\($0)", bundle: .sharedUI) })
                LightRaysView(style: .twilight)
            }
        } content: {
            VStack(alignment: .leading, spacing: 16) {
                Text("Onboarding.Concept.Phone.Tab.Gallery", bundle: .module)
                    .font(.largeTitle.bold())
                    .padding(.horizontal, 4)
                header
                grid
                Spacer(minLength: 0)
            }
        }
    }

    /// "11 / 32" over "Species collected", the Gallery's header.
    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(OnboardingConceptSample.speciesCollected, format: .number)
                    .font(.largeTitle.bold().monospacedDigit())
                Text(verbatim: "/")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                Text(OnboardingConceptSample.speciesTotal, format: .number)
                    .font(.title2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Text("Onboarding.Concept.Phone.SpeciesCollected", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.systemBackground).opacity(0.55))
        }
    }

    /// Three columns of the Gallery's first slots, each drawn the way the Gallery draws it.
    private var grid: some View {
        let tiles = OnboardingConceptSample.galleryTiles
        let rows = stride(from: 0, to: tiles.count, by: 3).map { Array(tiles[$0..<min($0 + 3, tiles.count)]) }
        return VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: 12) {
                    ForEach(row, id: \.species.id) { tile in
                        cell(species: tile.species, isCollected: tile.isCollected)
                    }
                }
            }
        }
    }

    /// One slot: the grown creature on its biome's tint, at full strength once raised and dimmed
    /// before, over its name.
    private func cell(species: Species, isCollected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            ZStack {
                shape.fill(Color.white.opacity(0.14))
                LinearGradient(
                    colors: species.theme.galleryGradientColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .opacity(isCollected ? 0.5 : 0.28)
                if let mature = species.growthStages.last, let art = species.image(.stage(mature)) {
                    art
                        .resizable()
                        .scaledToFit()
                        .padding(14)
                        .opacity(isCollected ? 1 : 0.3)
                } else {
                    Image(systemName: species.symbolPlaceholder)
                        .font(.system(size: 40, weight: .light))
                        .foregroundStyle(.white)
                        .opacity(isCollected ? 1 : 0.3)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(shape)
            species.displayNameText
                .font(.caption.weight(isCollected ? .semibold : .regular))
                .foregroundStyle(isCollected ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - The pieces every screen shares

/// Where things sit on the 430 x 932 pt screen, as a 6.7-inch iPhone lays out a tab of the app:
/// the status bar and Dynamic Island above, and the tab bar floating over the foot of the screen,
/// where a tab's content stops at its top edge.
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
}

/// A tab of the app on the phone: its background under everything, its content inside the safe
/// areas, the tab bar floating over the foot of the screen with `tab` selected, and the status bar.
private struct OnboardingConceptPhoneFrame<Background: View, Content: View>: View {

    private typealias Metrics = OnboardingConceptPhoneMetrics

    let tab: OnboardingConceptTabBar.Tab
    let background: Background
    let content: Content

    init(
        tab: OnboardingConceptTabBar.Tab,
        @ViewBuilder background: () -> Background,
        @ViewBuilder content: () -> Content
    ) {
        self.tab = tab
        self.background = background()
        self.content = content()
    }

    var body: some View {
        let screen = PhoneMockupGeometry.screen
        ZStack(alignment: .topLeading) {
            background
                .frame(width: screen.width, height: screen.height)
            content
                .padding(.horizontal, Metrics.margin)
                .padding(.top, Metrics.safeAreaTop)
                .padding(.bottom, Metrics.safeAreaBottom)
                .frame(width: screen.width, height: screen.height, alignment: .top)
            OnboardingConceptTabBar(selected: tab)
                .frame(width: screen.width - 2 * Metrics.tabBarMargin, height: Metrics.tabBarHeight)
                .position(
                    x: screen.width / 2,
                    y: screen.height - Metrics.tabBarBottomGap - Metrics.tabBarHeight / 2
                )
            // In the colour the system gives it: black in Light mode, white in Dark.
            StatusBarMockup(leading: .time, ink: .primary)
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
