import AppDependencies
import Charts
import CreatureSimulation
import Models
import Progression
import SharedUI
import SwiftUI
import TankBackground

// MARK: - The tank

/// The tank tab with page one's betta in it, as the app draws it: the tank's water with its
/// silhouettes drifting and the betta swimming in it, and over them the tank's chrome - the
/// clear sky and forecast above the reminders, sound and share pills, the creature's name and
/// day beside the morph button above the steps panel. The paywall's sky follows its seasonal
/// photograph. Nine days into its tank and a stage short of grown, with the sound on and the
/// tour's reminder set.
///
/// **The water and the creature are the tank's own views.** `TankBackgroundView` draws the
/// journey's water, particles and far-plane blobs, and `CreatureShowcaseView` swims the betta on
/// the tank's own motion, at the tank's own size for a screen that big, so what the reader sees
/// here is what their tank will do.
///
/// **The chrome is drawn to the tank's measurements** (`ActiveTankScreenContent`,
/// `QuickStatPillsView`, `MorphButton`, `DailyWalkView`), which live in the Tank module this one
/// does not link: the same fonts, paddings and ink, its glass drawn to look like the tank's, and
/// nothing in it a control. When the tank's chrome changes, this is the copy to change with it.
///
/// **The same chrome on every device.** The tank lays its chrome out one way inside a tab's safe
/// areas, which are all that differs from a phone to an iPad (`OnboardingConceptChrome`).
struct OnboardingConceptTankScreen: View {

    let reduceMotion: Bool
    let chrome: OnboardingConceptChrome
    /// Page one's sunny example or the paywall photograph's time of day. None on a completed
    /// tank, which the app draws without its sky.
    let weather: CompanionTankWeather?
    /// Where the tank's completed screen is in its celebration, or `nil` for the active tank
    /// (`completedChrome`).
    let completion: CompanionTankCompletion?
    /// A tank reaction for the creature to play, once each time its id changes.
    let cue: CreatureShowcaseView.Cue?
    /// Whether a later stage plays the tank's stage-up (`CreatureShowcaseView.growsInPlace`).
    let growsInPlace: Bool

    private var completed: Bool { completion != nil }

    @Environment(\.colorScheme) private var colorScheme

    private var showsWeather: Bool { weather != nil }
    private var isNight: Bool { weather == .clearNight }

    private let sample: OnboardingConceptSample
    private let snapshot: WatchTankSnapshot

    /// Page one's betta, or `tank` - the sample's tank with another creature in it
    /// (`OnboardingConceptSample.tank(of:journeyID:name:)`), as the paywall's prices page draws it.
    init(
        sample: OnboardingConceptSample,
        tank: WatchTankSnapshot? = nil,
        reduceMotion: Bool,
        chrome: OnboardingConceptChrome,
        weather: CompanionTankWeather? = nil,
        completion: CompanionTankCompletion? = nil,
        cue: CreatureShowcaseView.Cue? = nil,
        growsInPlace: Bool = true
    ) {
        self.growsInPlace = growsInPlace
        self.sample = sample
        self.reduceMotion = reduceMotion
        self.chrome = chrome
        self.weather = completion == nil ? weather : nil
        self.completion = completion
        self.cue = cue
        self.snapshot = tank ?? sample.tank
    }

    var body: some View {
        OnboardingConceptScreenFrame(chrome: chrome, tab: .tank, now: sample.now) {
            if completed {
                // The grown creature in its water, under the celebration's aura, as the
                // completed tank holds it.
                ZStack {
                    water
                    creature
                    TankAuraView(
                        palette: species?.theme.galleryGradientColors ?? [],
                        reduceMotion: reduceMotion
                    )
                }
                .clipped()
            } else {
                activeScene
            }
        } content: {
            if completed {
                completedChrome
            } else {
                tankChrome
            }
        }
        .environment(\.pixfinTankIsNight, isNight)
        .environment(\.colorScheme, isNight ? .dark : colorScheme)
    }

    /// The water with the sky over it where there is weather, and the creature in it.
    private var activeScene: some View {
        ZStack(alignment: .top) {
            if let weather {
                ZStack {
                    water
                    if isNight {
                        OnboardingConceptMoonbeam(skyHeight: OnboardingConceptWeatherSky.skyHeight(in: chrome))
                    } else {
                        OnboardingConceptSunRays()
                    }
                }
                .frame(height: chrome.screen.height - OnboardingConceptWeatherSky.waterTop(in: chrome))
                .clipped()
                .offset(y: OnboardingConceptWeatherSky.waterTop(in: chrome))

                OnboardingConceptWeatherSky(weather: weather, reduceMotion: reduceMotion)
                    .frame(height: OnboardingConceptWeatherSky.height(in: chrome))
            } else {
                water
            }
            creature
        }
        .clipped()
    }

    // MARK: The tank

    private var tank: Tank? { snapshot.tank }

    private var species: Species? { tank?.companionSpecies }

    /// Match the tank's morph availability: a catalog entry with art for every growth stage.
    private var showsMorphButton: Bool {
        guard let species else { return false }
        return BundledVariantRepository()
            .variants(forSpeciesID: species.id)
            .contains { species.resolvesEveryStage(variant: $0.id) }
    }

    private var stage: GrowthStage? { snapshot.creature?.stage }

    private var budget: Int {
        tank.map { ProgressionBudgets.stepsBudget(forTankOrdinal: $0.tankOrdinal) } ?? 0
    }

    private var steps: Int { min(snapshot.tankStepDelta, budget) }

    private var journeyID: Journey.ID { tank?.journeyID ?? BundledJourneyRepository.JourneyID.stillWater }

    /// Whether the water is bright in Light mode, which the steps bar's empty track and the
    /// walk's ring read, as the tank's do.
    private var backdropIsBright: Bool { !isNight && SceneOverlay.isBrightInLightMode(journeyID: journeyID) }

    // MARK: Water and creature

    /// The tank's water at the keyframe its bar has reached, with the particles drifting and the
    /// far-plane blobs behind them, which the tank draws from its creature scene.
    private var water: some View {
        TankBackgroundView(
            keyframe: keyframe,
            progress: budget > 0 ? Double(steps) / Double(budget) : 0,
            reduceMotion: reduceMotion,
            showsDepthLayer: true,
            showsLightRays: !showsWeather,
            particleOpacity: isNight ? 0.45 : 1
        )
        .saturation(isNight ? 0.7 : 1)
        .overlay {
            if isNight {
                LinearGradient(
                    colors: [
                        Color("Onboarding.Concept.Sky.NightTop", bundle: .module).opacity(0.18),
                        Color("Onboarding.Concept.Sky.NightTop", bundle: .module).opacity(0.32),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
            }
        }
    }

    private var keyframe: Keyframe? {
        guard case let .journey(scene, _) = snapshot.glanceWater else { return nil }
        return scene.keyframe
    }

    /// The betta, swimming where the tank rests it. Nothing on the page touches it: the wheel
    /// takes no taps. On the completed screen arriving it is still a stage short of grown, so
    /// handed `grown` after it the same creature plays the tank's stage-up there, once. Handed
    /// a cue, it plays the reaction.
    @ViewBuilder
    private var creature: some View {
        if let species, let stage = drawnStage {
            CreatureShowcaseView(
                creatures: [
                    CreatureShowcaseView.Creature(
                        species: species,
                        stage: stage,
                        frame: Self.creatureFrame(in: chrome, showsWeather: showsWeather, completed: completed)
                    ),
                ],
                reduceMotion: reduceMotion,
                growsInPlace: growsInPlace,
                cue: cue
            )
        }
    }

    /// The stage the creature is drawn at: the tank's, but a stage short of its last while the
    /// completed screen is arriving.
    private var drawnStage: GrowthStage? {
        guard completion == .arriving, let species else { return stage }
        return Self.stageBeforeLast(of: species) ?? stage
    }

    /// The stage before `species`' last: what the completed screen arrives with, to grow from.
    static func stageBeforeLast(of species: Species) -> GrowthStage? {
        let stages = species.growthStages
        return stages.count > 1 ? stages[stages.count - 2] : stages.last
    }

    /// Where the tank rests its creature on `chrome`'s screen, as unit coordinates of it: centred
    /// across it and halfway down the open water, in a square of the longest edge the tank draws
    /// a creature at on a screen that big. Weather bounds that band with the pills above and the
    /// companion labels below; without weather it runs from the top row to the steps panel. A
    /// completed tank holds its creature at the middle of the screen, between its header and its
    /// stats, as the app's completed screen does.
    static func creatureFrame(
        in chrome: OnboardingConceptChrome,
        showsWeather: Bool = false,
        completed: Bool = false
    ) -> CGRect {
        let screen = chrome.screen
        let side = CreatureShowcaseView.tankCreatureLongestEdge(onScreenOfSize: screen)
        let top: CGFloat
        let bottom: CGFloat
        if completed {
            top = screen.height / 2
            bottom = screen.height / 2
        } else if showsWeather {
            top = chrome.safeAreaTop + TankChrome.topPadding + TankChrome.weatherReadoutHeight(in: chrome)
                + 12 + OnboardingConceptTankPills.height + 12
            bottom = TankChrome.panelTop(in: chrome) - TankChrome.topRowHeight - 24 - 12
        } else {
            top = TankChrome.topRowBottom(in: chrome)
            bottom = TankChrome.panelTop(in: chrome)
        }
        let centreY = (top + bottom) / 2
        return CGRect(
            x: (screen.width - side) / 2 / screen.width,
            y: (centreY - side / 2) / screen.height,
            width: side / screen.width,
            height: side / screen.height
        )
    }

    // MARK: Chrome

    /// Where the tank's chrome sits inside a tab's safe areas at the default text size, read off a
    /// recording of the app: the top row 8 pt under the top of the content and 66 pt tall, so on a
    /// phone it ends 136 pt down, and the panel 115 pt tall and 30 pt above the foot of the
    /// content - the tab bar on a phone, the home indicator on an iPad, where screenshots of the
    /// app put it at the same distances.
    enum TankChrome {
        static let topPadding: CGFloat = 8
        static let topRowHeight: CGFloat = 66
        static let bottomPadding: CGFloat = 30
        static let panelHeight: CGFloat = 115

        static func weatherReadoutHeight(in chrome: OnboardingConceptChrome) -> CGFloat {
            max(0, OnboardingConceptWeatherSky.skyHeight(in: chrome) - chrome.safeAreaTop - topPadding)
        }

        /// How far down `chrome`'s screen the top row ends.
        static func topRowBottom(in chrome: OnboardingConceptChrome) -> CGFloat {
            chrome.safeAreaTop + topPadding + topRowHeight
        }

        /// How far down `chrome`'s screen the steps panel starts.
        static func panelTop(in chrome: OnboardingConceptChrome) -> CGFloat {
            chrome.screen.height - chrome.safeAreaBottom - bottomPadding - panelHeight
        }
    }

    /// The forecast and pills above the open water, and the companion labels, morph button and
    /// steps panel below it. Without weather the labels stay in the top row.
    private var tankChrome: some View {
        VStack(spacing: 12) {
            if let weather {
                OnboardingConceptWeatherReadout(weather: weather, now: sample.now, calendar: sample.calendar)
                    .padding(.leading, 100)
                    .padding(.bottom, 12)
                    .frame(height: TankChrome.weatherReadoutHeight(in: chrome), alignment: .bottomTrailing)
                    .offset(y: -14)
                HStack {
                    Spacer(minLength: 0)
                    OnboardingConceptTankPills()
                }
                .sceneOverlayBackdrop(journeyID: journeyID)
            } else {
                topRow
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 24) {
                if showsWeather {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 7) {
                            name
                            dayLine
                        }
                        Spacer(minLength: 0)
                        if showsMorphButton {
                            morphButton
                        }
                    }
                    .sceneOverlayBackdrop(brightInLightMode: false)
                } else if showsMorphButton {
                    morphButton
                }
                panel
            }
        }
        .padding(.top, TankChrome.topPadding)
        .padding(.bottom, TankChrome.bottomPadding)
    }

    // MARK: The completed tank

    /// The completed tank's chrome, drawn to its measurements (`CompletedTankScreenContent` in the
    /// Tank module): the sound and share pills at the top right over "Tank complete!", the
    /// creature's name and "Your goldfish has fully matured.", then the water with the grown
    /// creature, then the days it took and the steps walked over "Start a new tank". The words
    /// are the tank's own, from SharedUI's catalog, which both read.
    private var completedChrome: some View {
        VStack(spacing: 16) {
            VStack(spacing: 16) {
                HStack {
                    Spacer(minLength: 0)
                    OnboardingConceptTankPills(showsReminders: false)
                }
                completedHeader
            }
            .sceneOverlayBackdrop(journeyID: journeyID)
            Spacer(minLength: 8)
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    completedStat(Text(snapshot.dayNumber, format: .number), label: "Tank.Completion.Stat.Days")
                    completedStat(Text(steps, format: .number), label: "Tank.Completion.Stat.Steps")
                }
                Button {} label: {
                    Text("Tank.Completion.CTA.StartNew", bundle: .sharedUI)
                }
                .glassButtonStyle(tint: .accentColor)
            }
            // White over the foot of the water, which is dark on every journey, as the tank's is.
            .sceneOverlayBackdrop(brightInLightMode: false)
        }
        .padding(.top, TankChrome.topPadding)
        .padding(.bottom, TankChrome.bottomPadding)
    }

    private var completedHeader: some View {
        VStack(spacing: 6) {
            Text("Tank.Completion.Hero", bundle: .sharedUI)
                .font(.title.bold())
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            creatureName
                .font(.title2.weight(.semibold))
                .sceneOverlayForegroundStyle()
                .lineLimit(2)
                .minimumScaleFactor(0.6)
            if let species {
                species.maturedLineText
                    .font(.subheadline)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// One cell of the completed tank's stats: the number over what it counts, in clear glass.
    private func completedStat(_ value: Text, label: LocalizedStringKey) -> some View {
        VStack(spacing: 4) {
            value
                .font(.title2.bold())
                .monospacedDigit()
                .sceneOverlayForegroundStyle()
            Text(label, bundle: .sharedUI)
                .font(.caption)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .onboardingConceptGlass(in: RoundedRectangle(cornerRadius: 12, style: .continuous), .clear)
    }

    // MARK: The active tank's chrome

    /// The creature's name with its chevron and the three pills on one line, the day under them:
    /// the tank's single-row arrangement, which every phone and iPad draws at the default text
    /// size. Dark in Light mode over this bright water, as the tank's top row is.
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

    /// The tank's name, or the name the species suggests, which an unnamed creature carries on its
    /// tank (`Species.defaultCompanionName`), and the chevron that says it opens the creature's
    /// sheet. The species' own name only for one with no suggestion.
    private var name: some View {
        HStack(spacing: 4) {
            if species != nil {
                creatureName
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

    /// What the screen calls the creature: the name its tank carries, else its species'
    /// suggestion, else its species' name.
    private var creatureName: Text {
        if let given = tank?.companionName, !given.isEmpty { return Text(verbatim: given) }
        return species.map { $0.suggestedNameText ?? $0.displayNameText } ?? Text(verbatim: "")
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
        .onboardingConceptGlass(in: Circle(), .clear)
    }

    /// The steps bar, and today's walk under it, in the tank's clear glass panel. White over the
    /// bottom of the water, which is dark on every journey, as the tank's panel is.
    private var panel: some View {
        VStack(spacing: 14) {
            // Interpolate one count across the whole bar so newly reached segments wait for
            // the fill to get there, including jumps across several stages in the showcase.
            AnimatedStepsBarView(
                steps: Double(steps),
                stepBudget: budget,
                segmentsPerBar: tank?.growthSegmentsPerBar ?? 1,
                backdropIsBright: backdropIsBright
            )
            walkRow
        }
        .padding(16)
        .onboardingConceptGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), .clear)
        .sceneOverlayBackdrop(brightInLightMode: false)
    }

    /// Today's walk as the tank writes it: the ring, "Today 3,120 / 6,300" and the time left,
    /// and under them what keeping it up buys the betta.
    private var walkRow: some View {
        let walk = snapshot.dailyWalk ?? sample.walk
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

    /// "Keep it up and Ember finishes growing tomorrow.", under the name the tank's top row draws.
    private func projectionText(_ projection: DailyWalkProjection) -> Text {
        let name = creatureName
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

    /// Whether the row leads with Reminders, as the active tank's does. The completed tank's row
    /// is Sound and Share alone: a finished tank has nothing to remind anyone of.
    var showsReminders = true

    static var height: CGFloat { Metrics.height }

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
            if showsReminders {
                pill(icon: "bell.fill", tint: .teal, count: 1)
            }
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
        .onboardingConceptGlass(in: Capsule(), .clear)
    }
}

// MARK: - The plan

/// The Progress tab as a reader sees it five weeks into their plan: on a phone scrolled down to the
/// plan, the title in the navigation bar with the share button beside it, Your plan, Plan progress,
/// Your companion, and the top of Your steps, cut above the tab bar with nothing drawn under it; on
/// an iPad at its top, under its large title, from Goals met down to the top of the card under
/// Your steps, where the screen ends.
///
/// **Drawn to the tab's measurements** (`ProgressContent`, `GoalsMetCard`, `YourPlanCard`,
/// `PlanProgressCard`, `PlanProgressChart`, `CompanionCard`, `YourStepsCard`), which live in the
/// Progress module this one does not link: the same fonts, spacing and ink, on the plain fill the
/// device gives a card where the tab uses a material. The words the tab shares with onboarding's
/// plan page are the shared ones (`WalkPlanWords`, `WalkPlanHowWeSetIt`), and every number is
/// `OnboardingConceptSample`'s: the tab's own arithmetic on the example reader's steps. When the
/// tab's cards change, this is the copy to change with them.
///
/// **Scrolled past Goals met on a phone**, with the title in the bar rather than large, as the tab
/// looks once a reader has looked down it: the plan is what the slide is about, and the count above
/// it would push the chart and the companion off the phone. **An iPad has the room for the tab as
/// it opens**, its cards in the tab's own column, 720 pt at most and centred.
struct OnboardingConceptProgressScreen: View {

    /// The example reader, dated from the moment the device is drawn.
    let sample: OnboardingConceptSample
    let chrome: OnboardingConceptChrome

    enum Metrics {
        /// The tab's margin, and the space between its cards.
        static let margin: CGFloat = 16
        static let cardSpacing: CGFloat = 24
        /// How far under the navigation bar's hairline the first card starts, on a phone.
        static let cardsTop: CGFloat = 12
        /// Your steps' week of bars, at the tab's own height (`StepsCardsView.chartHeight`) and
        /// column width.
        static let stepsChartHeight: CGFloat = 150
        static let stepsChartColumnWidth: CGFloat = 40
        /// The least room the tab leaves above a phone's tab bar, where its content is cut.
        static let tabBarClearance: CGFloat = 8
        /// The widest the card column grows, as the tab caps it on an iPad
        /// (`ProgressScreenContent.maxColumnWidth`).
        static let columnWidth: CGFloat = 720
        /// Goals met's day rings, the tab's own size (`GoalsMetCard.ringDiameter`).
        static let goalsMetRingDiameter: CGFloat = 28
        /// The card under Your steps, whose top the iPad's screen ends across, as the tab's does.
        /// Taller than any of it the screen shows, so its foot is never drawn.
        static let nextCardHeight: CGFloat = 160

        /// The height a phone's tab has for its content: from the top safe area to the tab bar's top
        /// edge, less the clearance.
        static func contentRoom(in chrome: OnboardingConceptChrome) -> CGFloat {
            chrome.screen.height - chrome.safeAreaTop - chrome.safeAreaBottom - tabBarClearance
        }
    }

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        let plan = sample.plan
        switch chrome.layout {
        case .compact:
            compact(plan)
        case .regular:
            regular(plan)
        }
    }

    /// A phone's: scrolled to the plan, its title in the bar.
    private func compact(_ plan: OnboardingConceptSample.Plan) -> some View {
        OnboardingConceptScreenFrame(chrome: chrome, tab: .progress, margin: 0, now: sample.now) {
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
            // At its own height rather than squeezed into the screen, cut a little above the tab
            // bar so nothing of the tab is drawn under it.
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: Metrics.contentRoom(in: chrome), alignment: .top)
            .clipped()
        }
    }

    /// An iPad's: at its top, the large title over the tab's column of cards, the share button at
    /// the end of the tab bar's row.
    private func regular(_ plan: OnboardingConceptSample.Plan) -> some View {
        OnboardingConceptScreenFrame(
            chrome: chrome,
            tab: .progress,
            margin: 0,
            toolbarSymbols: ["square.and.arrow.up"],
            now: sample.now
        ) {
            Color(.systemBackground)
        } content: {
            VStack(spacing: 0) {
                OnboardingConceptLargeTitle(
                    title: Text("Onboarding.Concept.Phone.Tab.Progress", bundle: .module),
                    overWater: false,
                    margin: chrome.margin
                )
                .padding(.top, chrome.largeTitleTop)
                VStack(alignment: .leading, spacing: Metrics.cardSpacing) {
                    goalsMetCard
                    planCard(plan)
                    planProgressCard(plan)
                    if let companion = sample.companion {
                        OnboardingConceptCompanionCard(companion: companion, sample: sample)
                    }
                    stepsCard
                    // The next card's top, which the screen ends across.
                    Color.clear
                        .frame(height: Metrics.nextCardHeight)
                        .onboardingConceptCard()
                }
                .frame(maxWidth: Metrics.columnWidth)
                .padding(Metrics.margin)
                // Centres the capped column, as the tab does.
                .frame(maxWidth: .infinity)
            }
            // At its own height, cut at the foot of the screen, under the home indicator: the tab
            // runs on below it.
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: chrome.screen.height - chrome.safeAreaTop, alignment: .top)
            .clipped()
        }
    }

    // MARK: Goals met

    /// "23 goals met" over the line that says none are ever lost, and this week under the tank's
    /// own rings: a check for a day that met its goal, the way there for a day short of it - today
    /// as far as it has got - and an empty track for a day to come.
    private var goalsMetCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                WalkPlanWords.goalsMet(sample.goalsMet)
                    .font(.title.weight(.bold).monospacedDigit())
                    .fixedSize(horizontal: false, vertical: true)
                Text("Onboarding.Concept.Phone.GoalsMet.Line", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(goalsMetWeek, id: \.day) { entry in
                    VStack(spacing: 8) {
                        Text(verbatim: initial(of: entry.day))
                            .font(entry.isToday ? Font.caption.weight(.bold) : Font.caption.weight(.medium))
                            .foregroundStyle(entry.isToday ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary)
                        DailyWalkRing(
                            fraction: entry.fraction,
                            isMet: entry.isMet,
                            ground: .plain,
                            diameter: Metrics.goalsMetRingDiameter
                        )
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .onboardingConceptCard()
    }

    /// This week's days as Goals met rings them, read off Your steps' week: all of the ring for a
    /// day that met its goal, the way to it for one short of it, and none for a day to come or
    /// before the plan, which has no goal of the plan's to meet.
    private var goalsMetWeek: [(day: DayKey, fraction: Double, isMet: Bool, isToday: Bool)] {
        stepsWeek.map { entry in
            let isToday = entry.day == sample.today
            guard let goal = entry.goal, goal > 0 else {
                return (entry.day, 0, false, isToday)
            }
            let isMet = entry.steps >= goal
            return (entry.day, isMet ? 1 : Double(entry.steps) / Double(goal), isMet, isToday)
        }
    }

    /// A day's weekday as one letter, or one character: "M", "月", "一".
    private func initial(of day: DayKey) -> String {
        var writing = counting
        writing.locale = locale
        guard let date = day.start(in: counting) else { return "" }
        let symbols = writing.veryShortStandaloneWeekdaySymbols
        let index = counting.component(.weekday, from: date) - 1
        return symbols.indices.contains(index) ? symbols[index] : ""
    }

    // MARK: Your plan

    /// "6,300 steps a day" under the title and the time today's walk has left, the plan's bar from
    /// where it started to 8,000, the day it gets there, and how it is set. The sample's plan started
    /// short of 8,000, so this is always the tab's bar from the start and never its scale, which the
    /// tab draws only for a plan that started at the target or past it.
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
            // The card's own disclosure, held closed. Nothing in the device takes a tap.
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
            goal: plan.todayGoal,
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

    /// Your steps: its title and week menu, the week's average and its bars, of which a phone's
    /// screen shows the top before it is cut above the tab bar, and an iPad's the whole card.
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
            let week = stepsWeek
            VStack(alignment: .leading, spacing: 16) {
                if let average = stepsAverage(week) {
                    Text("Onboarding.Concept.Phone.YourSteps.Average \(Self.stepsEmphasized(average))", bundle: .module)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                stepsChart(week)
            }
        }
        .onboardingConceptCard()
    }

    /// This week's days, the calendar's first weekday first, each with its steps and, from the
    /// plan's first day, its goal, as the tab's `ProgressSteps` counts them. Days still to come
    /// draw no bar.
    private var stepsWeek: [(day: DayKey, steps: Int, goal: Int?)] {
        let counting = self.counting
        let today = sample.today
        guard let todayStart = today.start(in: counting) else { return [] }
        let weekday = counting.component(.weekday, from: todayStart)
        let daysIntoWeek = (weekday - counting.firstWeekday + 7) % 7
        return (0..<7).compactMap { offset in
            guard let day = today.adding(days: offset - daysIntoWeek, in: counting) else { return nil }
            let toCome = day > today
            let goal = !toCome && day >= sample.planStart ? sample.history.goal(on: day) : nil
            return (day, toCome ? 0 : sample.history.steps(on: day), goal)
        }
    }

    /// The week's average over its finished days, as the tab's headline reads it.
    private func stepsAverage(_ week: [(day: DayKey, steps: Int, goal: Int?)]) -> Int? {
        let finished = week.filter { $0.day < sample.today }.map { DayCount(day: $0.day, count: $0.steps) }
        return StepPace.averageSteps(dailyCounts: finished, atLeast: 1)
    }

    /// The week's bars against their goals, a met day in green, as `StepsCardsView` draws them.
    private func stepsChart(_ week: [(day: DayKey, steps: Int, goal: Int?)]) -> some View {
        let counting = self.counting
        return BarChartView(
            items: week.enumerated().map { index, entry in
                var format = Date.FormatStyle.dateTime.weekday(.abbreviated).locale(locale)
                format.calendar = counting
                format.timeZone = timeZone
                return BarChartItem(
                    id: index,
                    value: entry.steps,
                    valueLabel: entry.steps > 0 ? entry.steps.formatted(.number.locale(locale)) : "",
                    axisLabel: (entry.day.start(in: counting) ?? sample.now).formatted(format),
                    goal: entry.goal
                )
            },
            minColumnWidth: Metrics.stepsChartColumnWidth,
            scrollAnchor: .leading,
            height: Metrics.stepsChartHeight,
            animates: false,
            coloring: .goals
        )
    }

    /// The average drawn large inside its phrase, the tab's "5,300 steps a day on average".
    private static func stepsEmphasized(_ value: Int) -> Text {
        Text(value, format: .number)
            .font(.largeTitle.weight(.bold).monospacedDigit())
            .foregroundStyle(.primary)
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
/// dashed; the target as a dashed rule; the start and the rule labelled with their names and numbers,
/// "Start: 4,900" and "Target: 8,000"; and dates only at the start, today and the day the plan
/// arrives.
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
                    x: .value(WalkPlanWords.chartDay, point.day),
                    yStart: .value(WalkPlanWords.chartFloor, bottom),
                    yEnd: .value(WalkPlanWords.chartSteps, point.steps)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.accentColor.opacity(0.3), Color.accentColor.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value(WalkPlanWords.chartDay, point.day),
                    y: .value(WalkPlanWords.chartSteps, point.steps),
                    series: .value(WalkPlanWords.chartPlan, "walked")
                )
                .foregroundStyle(Color.accentColor)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }

            ForEach(rise, id: \.day) { point in
                LineMark(
                    x: .value(WalkPlanWords.chartDay, point.day),
                    y: .value(WalkPlanWords.chartSteps, point.steps),
                    series: .value(WalkPlanWords.chartPlan, "rise")
                )
                .foregroundStyle(Color.accentColor.opacity(0.6))
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round, dash: [5, 6]))
            }

            RuleMark(y: .value(WalkPlanWords.chartTarget, target))
                .foregroundStyle(.secondary)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .annotation(position: endsOnTheRule ? .bottom : .top, alignment: .trailing, spacing: 4) {
                    WalkPlanBarLabel(.target, value: target, ink: .plain)
                        .font(.caption)
                }

            if let start {
                PointMark(
                    x: .value(WalkPlanWords.chartDay, start.day),
                    y: .value(WalkPlanWords.chartSteps, start.steps)
                )
                .foregroundStyle(Color.accentColor)
                .symbolSize(Self.pointSize)
                .annotation(position: startIsPastTarget ? .top : .bottom, alignment: .leading, spacing: 4) {
                    WalkPlanBarLabel(.start, value: start.steps, ink: .plain)
                        .font(.caption)
                }
            }

            if let today, today.day != start?.day {
                PointMark(
                    x: .value(WalkPlanWords.chartDay, today.day),
                    y: .value(WalkPlanWords.chartSteps, today.steps)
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
/// gets it there. The betta's five stages spread across the card, as they do on every device.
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

    /// The name the reader gave the creature, or for one nobody named the name its species
    /// suggests, as on the tank: the species' own name only for one with no suggestion.
    private var nameText: Text {
        guard companion.name.isEmpty else { return Text(verbatim: companion.name) }
        return companion.species.suggestedNameText ?? companion.species.displayNameText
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

    /// Under a stage: today under the stage the creature is at, the day it was reached under an
    /// earlier one, the day walking the plan reaches the next, or nothing. The ringed stage reads
    /// today's date, whatever day the device is drawn on, so the slide always reads as the reader's
    /// own today rather than as the day the sample's line was crossed.
    @ViewBuilder
    private func caption(_ stage: OnboardingConceptSample.Companion.Stage) -> some View {
        switch stage.status {
        case .reached where stage.isCurrent:
            Text(sample.today.start(in: counting) ?? sample.now, format: .dateTime.month(.abbreviated).day())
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

/// The Gallery with every species collected, on its own water, its bubbles rising: on a phone
/// scrolled past its header, its title folded into the bar beside the encyclopedia and share
/// buttons, then Freshwater and the whole of the Amazon, between the two bars with nothing drawn
/// under either; on an iPad at its top, under its large title, the header and every biome, a row
/// of creatures each, down to where the screen ends.
///
/// **On an iPhone Duo it is scrolled past its header too, in the regular layout's grid**, as
/// screenshots of the app on the Simulator's iPhone Duo have it (`galleryScrolledTop`). Open, its
/// title is in the bar across the top, beside the buttons, and the page shows Freshwater, the
/// Amazon and the reef's first row, five to a row, ending above the floating tab bar with nothing
/// drawn under it. Folded, there is no bar to fold a title into - the buttons are in the column down
/// the right - so the page starts at the top of the screen with Freshwater and runs on through the
/// Amazon to the foot of the screen, three to a row.
///
/// **Drawn to the Gallery's measurements** (`GalleryHeaderView`, `GallerySectionView`,
/// `GalleryCell`), which live in the Gallery module this one does not link: the same fonts, spacing
/// and ink, with its glass drawn (`OnboardingConceptGlass`), and every number the example reader's
/// (`OnboardingConceptSample.gallery`). When the Gallery's views change, this is the copy to change
/// with them.
///
/// **The grid is the Gallery's own adaptive one** (`Metrics.grid(in:)`): as many columns of at least
/// 100 pt as the screen has room for, three on a phone and eight on an iPad.
///
/// **Tightened a little on a phone, so four rows of creatures and their names fit between the
/// bars.** On a phone this size English wraps "Amazon river dolphin" onto a second line, which the
/// recording it was measured from, on a phone 10 pt wider, did not. So the two biomes sit 16 pt
/// apart where the Gallery has 24 (`Metrics`).
///
/// **Nothing is drawn under a phone's bars, in any language.** The page is cut at the navigation
/// bar's edge and ends above the tab bar. It rests a little under the navigation bar, and where its
/// lines run taller - Japanese and Chinese set them in fonts with more room above and below - it
/// lifts only as far as it must for its last names to stand clear of the tab bar
/// (`OnboardingConceptGalleryPlacement`). `OnboardingConceptCarouselTests` checks no language lifts
/// it far enough to cut its first title at the navigation bar. An iPad's page runs on to the foot
/// of the screen, as the app's does.
struct OnboardingConceptGalleryScreen: View {

    let gallery: OnboardingConceptSample.Gallery
    /// The day an iPad's status bar shows.
    let now: Date
    /// The page's Reduce Motion, which thins the bubbles as the Gallery's does.
    let reduceMotion: Bool
    let chrome: OnboardingConceptChrome

    enum Metrics {
        /// The Gallery's margin.
        static let margin: CGFloat = 20
        /// Between a biome's title and its grid, and between the grid's cells either way: the
        /// Gallery's.
        static let spacing: CGFloat = 12
        /// The narrowest a cell of the Gallery's adaptive grid is (`GallerySectionView`).
        static let minimumCellWidth: CGFloat = 100
        /// Between the header and the first biome, and between one biome and the next: the
        /// Gallery's 24, on an iPad.
        static let blockSpacing: CGFloat = 24
        /// Between one biome and the next on a phone, where the Gallery has 24.
        static let compactBlockSpacing: CGFloat = 16
        /// How far under an iPad's large title the header starts, as the Gallery's content does.
        static let regularTopPadding: CGFloat = 24
        /// How far under a phone's navigation bar's edge the first biome's title rests, the page
        /// scrolled past the header as a recording of the app has it.
        static let pageInset: CGFloat = 10
        /// The rows of creatures a phone shows, biome by biome: Freshwater's one and all three of
        /// the Amazon's, down to the arapaima and the mimic poison frog.
        static let drawnRows = 4
        /// The least room the page leaves above a phone's tab bar, so its last names stand clear of
        /// it.
        static let tabBarClearance: CGFloat = 8
        /// The most the page may lift, in a language whose lines run taller, before its first
        /// title would reach a phone's navigation bar's edge and be cut by it.
        static var maxLift: CGFloat { pageInset }
        /// The tab's buttons: the encyclopedia and share.
        static let toolbarSymbols = ["books.vertical", "square.and.arrow.up"]

        /// The grid's columns on `chrome`'s screen: `GallerySectionView`'s adaptive columns, as
        /// many of at least `minimumCellWidth` as fit between the margins, `spacing` apart.
        static func columns(in chrome: OnboardingConceptChrome) -> Int {
            let grid = chrome.contentWidth - 2 * margin
            return max(1, Int((grid + spacing) / (minimumCellWidth + spacing)))
        }

        /// A cell's width, and its tile's side: the grid's share of the screen between the margins.
        static func cellWidth(in chrome: OnboardingConceptChrome) -> CGFloat {
            let count = Self.columns(in: chrome)
            let grid = chrome.contentWidth - 2 * margin
            return (grid - CGFloat(count - 1) * spacing) / CGFloat(count)
        }

        /// The grid the screen draws: a phone's first `drawnRows` rows, tightened, or every row of
        /// every biome on an iPad.
        static func grid(in chrome: OnboardingConceptChrome) -> OnboardingConceptGalleryPage.Grid {
            switch chrome.layout {
            case .compact:
                OnboardingConceptGalleryPage.Grid(
                    columns: columns(in: chrome),
                    cellWidth: cellWidth(in: chrome),
                    rows: drawnRows,
                    blockSpacing: compactBlockSpacing
                )
            case .regular:
                OnboardingConceptGalleryPage.Grid(
                    columns: columns(in: chrome),
                    cellWidth: cellWidth(in: chrome),
                    rows: chrome.galleryScrolledTop == nil ? nil : drawnRows,
                    blockSpacing: blockSpacing
                )
            }
        }

        /// Where a phone's page's room starts on the screen: the navigation bar's edge.
        static func roomTop(in chrome: OnboardingConceptChrome) -> CGFloat {
            chrome.safeAreaTop + OnboardingConceptNavigationBar.height
        }

        /// The height a phone's page has where it rests: from `pageInset` under the navigation bar
        /// to the tab bar's top edge, less the clearance. A taller page lifts to fit, by at most
        /// `maxLift`.
        static func pageRoom(in chrome: OnboardingConceptChrome) -> CGFloat {
            let tabBarTop = chrome.bottomTabBarCentre.y - OnboardingConceptChrome.BottomTabBar.height / 2
            return tabBarTop - roomTop(in: chrome) - pageInset - tabBarClearance
        }
    }

    var body: some View {
        switch chrome.layout {
        case .compact:
            compact
        case .regular:
            if let top = chrome.galleryScrolledTop {
                scrolled(top: top)
            } else {
                regular
            }
        }
    }

    /// A phone's: scrolled past the header, its title in the bar.
    private var compact: some View {
        // The frame keeps the content above the tab bar, and the page is cut at the navigation
        // bar's edge, so nothing of it is drawn under either bar.
        OnboardingConceptScreenFrame(chrome: chrome, tab: .gallery, margin: 0, now: now) {
            OnboardingConceptGalleryWater(reduceMotion: reduceMotion)
        } content: {
            VStack(spacing: 0) {
                OnboardingConceptNavigationBar(
                    title: Text("Onboarding.Concept.Phone.Tab.Gallery", bundle: .module),
                    symbols: Metrics.toolbarSymbols
                )
                .background(alignment: .bottom) {
                    scrollEdge(height: chrome.safeAreaTop + OnboardingConceptNavigationBar.height)
                }
                OnboardingConceptGalleryPlacement(
                    restingTop: Metrics.pageInset,
                    clearance: Metrics.tabBarClearance
                ) {
                    OnboardingConceptGalleryPage(gallery: gallery, grid: Metrics.grid(in: chrome))
                }
                .clipped()
            }
            // Dark over the bright water in Light mode and white in Dark, as the Gallery's words are.
            .sceneOverlayBackdrop(brightInLightMode: true)
        }
    }

    /// An iPad's: at its top, the large title over the header and every biome, the encyclopedia and
    /// share buttons at the end of the tab bar's row.
    private var regular: some View {
        OnboardingConceptScreenFrame(
            chrome: chrome,
            tab: .gallery,
            margin: 0,
            toolbarSymbols: Metrics.toolbarSymbols,
            now: now
        ) {
            OnboardingConceptGalleryWater(reduceMotion: reduceMotion)
        } content: {
            VStack(spacing: 0) {
                OnboardingConceptLargeTitle(
                    title: Text("Onboarding.Concept.Phone.Tab.Gallery", bundle: .module),
                    overWater: true,
                    margin: chrome.margin
                )
                .padding(.top, chrome.largeTitleTop)
                VStack(spacing: Metrics.blockSpacing) {
                    OnboardingConceptGalleryHeader(gallery: gallery)
                        .padding(.horizontal, Metrics.margin)
                    OnboardingConceptGalleryPage(gallery: gallery, grid: Metrics.grid(in: chrome))
                }
                .padding(.top, Metrics.regularTopPadding)
            }
            // At its own height, cut at the foot of the screen, under the home indicator: the
            // Gallery runs on below it.
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: chrome.screen.height - chrome.safeAreaTop, alignment: .top)
            .clipped()
            // Dark over the bright water in Light mode and white in Dark, as the Gallery's words are.
            .sceneOverlayBackdrop(brightInLightMode: true)
        }
    }

    /// An iPhone Duo's: scrolled past the header in the regular layout's grid, its first biome `top`
    /// under the top of the tab's content. Under a bar across the top, open, the title is in that bar;
    /// with none, folded, there is no title. Where the tab bar floats over the foot of the screen the
    /// page ends above it, as a phone's does; where it stands in the column the page runs on to the
    /// foot of the screen.
    private func scrolled(top: CGFloat) -> some View {
        let page = OnboardingConceptGalleryPage(gallery: gallery, grid: Metrics.grid(in: chrome))
        return OnboardingConceptScreenFrame(
            chrome: chrome,
            tab: .gallery,
            margin: 0,
            toolbarSymbols: Metrics.toolbarSymbols,
            now: now
        ) {
            ZStack(alignment: .top) {
                OnboardingConceptGalleryWater(reduceMotion: reduceMotion)
                if chrome.safeAreaTop > 0 {
                    inlineBar
                }
            }
        } content: {
            Group {
                switch chrome.tabBar {
                case .bottom:
                    OnboardingConceptGalleryPlacement(restingTop: top, clearance: Metrics.tabBarClearance) {
                        page
                    }
                    .clipped()
                case .top, .trailing:
                    page
                        .padding(.top, top)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(height: chrome.screen.height - chrome.safeAreaTop, alignment: .top)
                        .clipped()
                }
            }
            // Dark over the bright water in Light mode and white in Dark, as the Gallery's words are.
            .sceneOverlayBackdrop(brightInLightMode: true)
        }
    }

    /// The open Duo's bar over a Gallery scrolled under it: the scroll edge's ground from the top of
    /// the screen to the content's, a hairline at its foot, and the title in the middle, level with
    /// the tab's buttons beside it, as the app's bar has it.
    private var inlineBar: some View {
        ZStack {
            scrollEdge(height: chrome.safeAreaTop)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Color(.separator))
                        .frame(height: 0.5)
                }
            Text("Onboarding.Concept.Phone.Tab.Gallery", bundle: .module)
                .font(.headline)
                .lineLimit(1)
                .position(x: chrome.screen.width / 2, y: chrome.toolbar.centreY)
        }
        .frame(width: chrome.screen.width, height: chrome.safeAreaTop)
    }

    /// A bar's ground once the page has scrolled under it: the water again, from the top of the
    /// screen `height` down to the bar's edge and a shade lighter, as the Gallery's bar is. Its
    /// gradient and light shaft only: the bubbles rise under the bar and out of sight.
    private func scrollEdge(height: CGFloat) -> some View {
        let screen = chrome.screen
        return ZStack {
            TankWaterGradient(palette: OnboardingConceptGalleryWater.palette)
            LightRaysView(style: OnboardingConceptGalleryWater.lightRays)
        }
        .frame(width: screen.width, height: screen.height)
        .frame(height: height, alignment: .top)
        .clipped()
        .overlay {
            Color.white.opacity(0.04)
                .blendMode(.plusLighter)
        }
    }
}

/// Where the Gallery's page sits in the room between the bars, which is this layout's frame: at
/// `restingTop` under the navigation bar, and lifted only as far as it must be for its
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

/// The Gallery's page in the device, in the Gallery's margins: its grid biome by biome, each species
/// in the colours its latest raising wore and counted where it was raised more than once - on a
/// phone its first rows, on an iPad every one. A view of its own so the tests can measure it
/// against the room above a phone's tab bar.
struct OnboardingConceptGalleryPage: View {

    private typealias Metrics = OnboardingConceptGalleryScreen.Metrics

    /// How the page lays out the Gallery's grid on the device's screen
    /// (`OnboardingConceptGalleryScreen.Metrics.grid(in:)`).
    struct Grid: Equatable {
        /// The cells to a row.
        let columns: Int
        /// A cell's width, and its tile's side.
        let cellWidth: CGFloat
        /// How many rows of creatures the page draws, biome by biome, or `nil` for every row.
        let rows: Int?
        /// Between one biome and the next.
        let blockSpacing: CGFloat
    }

    let gallery: OnboardingConceptSample.Gallery
    let grid: Grid

    /// A biome the screen reaches, and the rows of it the screen shows.
    struct DrawnSection: Identifiable {
        let section: OnboardingConceptSample.Gallery.Section
        let rows: [[OnboardingConceptSample.Gallery.Cell]]

        var id: SpeciesTheme { section.theme }
    }

    /// The grid's first `grid.rows` rows, `grid.columns` to a row and biome by biome, as the Gallery
    /// lays them out: the biomes the screen reaches, each cut to the rows of it the screen shows.
    static func drawnSections(of gallery: OnboardingConceptSample.Gallery, grid: Grid) -> [DrawnSection] {
        var remaining = grid.rows ?? Int.max
        var drawn: [DrawnSection] = []
        for section in gallery.sections where remaining > 0 {
            let cells = section.cells
            let rows = stride(from: 0, to: cells.count, by: grid.columns).map {
                Array(cells[$0..<min($0 + grid.columns, cells.count)])
            }
            let shown = Array(rows.prefix(remaining))
            drawn.append(DrawnSection(section: section, rows: shown))
            remaining -= shown.count
        }
        return drawn
    }

    var body: some View {
        VStack(spacing: grid.blockSpacing) {
            ForEach(Self.drawnSections(of: gallery, grid: grid)) { drawn in
                sectionView(drawn)
            }
        }
        .padding(.horizontal, Metrics.margin)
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
            gridRows(drawn.rows)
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
    private func gridRows(_ rows: [[OnboardingConceptSample.Gallery.Cell]]) -> some View {
        VStack(alignment: .leading, spacing: Metrics.spacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: Metrics.spacing) {
                    ForEach(row) { cell in
                        cellView(cell)
                            .frame(width: grid.cellWidth)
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
                .frame(width: grid.cellWidth, height: grid.cellWidth)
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
        .onboardingConceptGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous), .clear)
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

/// The Gallery's header, as the tab draws it at its top (`GalleryHeaderView`): species collected and
/// habitats complete, each a large count over its total, in one glass card, and the creatures
/// raised and the days active in a glass pill each under it. Every habitat is complete, so there is
/// no biome closest to done for the card to name under its counts, as there is none in the app.
///
/// **Only on an iPad**, whose Gallery opens at its top; a phone's is scrolled past it.
struct OnboardingConceptGalleryHeader: View {

    let gallery: OnboardingConceptSample.Gallery

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                fraction(
                    gallery.speciesCollected,
                    of: gallery.speciesTotal,
                    label: Text("Onboarding.Concept.Phone.Gallery.SpeciesCollected", bundle: .module)
                )
                fraction(
                    gallery.habitatsComplete,
                    of: gallery.habitatTotal,
                    label: Text("Onboarding.Concept.Phone.Gallery.HabitatsComplete", bundle: .module)
                )
            }
            .padding(16)
            .onboardingConceptGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), .clear)

            HStack(spacing: 12) {
                pill(gallery.creaturesRaised, label: Text("Onboarding.Concept.Phone.Gallery.CreaturesRaised", bundle: .module))
                pill(gallery.daysActive, label: Text("Onboarding.Concept.Phone.Gallery.DaysActive", bundle: .module))
            }
        }
    }

    /// A large count over its total, and its caption under them (`FractionStat`).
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

            label
                .font(.caption)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    /// A lifetime count over its caption, in a glass pill of its own (`StatPill`). The sample's
    /// counts are well past one, so the caption is always the plural.
    private func pill(_ value: Int, label: Text) -> some View {
        VStack(spacing: 4) {
            Text(value, format: .number)
                .font(.title2.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .sceneOverlayForegroundStyle()
            label
                .font(.caption)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .padding(.horizontal, 8)
        .onboardingConceptGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), .clear)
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
