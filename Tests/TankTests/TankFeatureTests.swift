import Analytics
import AppDependencies
import AppTesting
import AudioServices
// For counting writes to today's walk: its publisher is the one place a write shows, since a
// write of the same value leaves nothing different behind.
import Combine
import ComposableArchitecture
import CreatureSimulation
// The diving buddy's lines and picker, for the visits the tank's moments bring.
import Diver
import Foundation
import Models
import Morph
import Paywall
import Progression
import SharedUI
import Sharing
import Testing
// For the walk-reminders sheet the Reminders pill opens, and the goal-bearing copy the
// tank re-queues it with.
import WalkReminders

@testable import Tank

@MainActor
struct TankFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // The empty state's "Create your first tank" was covered here. It and its
    // event (`tank_create_first_tapped`) are both retired: with no tank the tab
    // opens on the theme step itself, so there is no tap between the tab and the
    // flow. The one remaining door into it, the completed tank's "Start a new
    // tank", is handled by the navigation stack; the child ownership check is below.

    // MARK: - New-tank confirm

    @Test("only the first premium tank owes a greeting", arguments: [false, true], [0, 1])
    func newTankOwesGreeting(isPremium: Bool, previouslyStarted: Int) async throws {
        let store = Self.makeStore(
            currentTank: nil,
            lifetimeTanksStarted: previouslyStarted,
            entitlement: isPremium ? .lifetime : .notSubscribed
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.newTankConfirmed(
            theme: .freshwater,
            journey: BundledJourneyRepository().defaultJourney(for: .freshwater),
            species: Self.goldfish,
            name: "Goldie",
            variantID: nil
        ))
        await store.finish()

        let tank = try #require(store.state.currentTank)
        let owesGreeting = isPremium && previouslyStarted == 0
        let greeting = owesGreeting ? TankFeature.FirstTankGreeting(tankID: tank.id) : nil
        #expect(store.state.firstTankGreeting == greeting)
        #expect(store.state.visibleFirstTankGreeting == nil)
    }

    // MARK: - Colour morphs

    /// `morph_applied` rides tank creation when the naming step's sheet picked a
    /// morph. `is_premium` on it is the **cohort** rather than a statement about
    /// payment - nothing is charged for either tier - which is the one thing
    /// worth splitting these by while the grace population drains.
    @Test("a tank confirmed with a morph carries it, and reports the apply")
    func newTankWithMorphCarriesIt() async throws {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: nil,
            lifetimeTanksStarted: 0,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.newTankConfirmed(
            theme: .freshwater,
            journey: BundledJourneyRepository().defaultJourney(for: .freshwater),
            species: Self.goldfish,
            name: "Goldie",
            variantID: "shubunkin"
        ))
        await store.finish()

        #expect(store.state.currentTank?.variantID == "shubunkin")

        let tank = try #require(store.state.currentTank)
        #expect(await recorder.commands.contains(.track(.init(
            id: .morphApplied,
            properties: [
                .tankId:          .string(tank.id.uuidString),
                .speciesId:       .string("goldfish"),
                .tankOrdinal:     .int(1),
                .morphEntryPoint: .string("creature_naming"),
                .isPremium:       .bool(false),
                .variantId:       .string("shubunkin"),
            ]
        ))))
    }

    /// The same creation from the other cohort, which differs only in what the
    /// event reports.
    @Test("a subscriber's tank reports the apply as premium")
    func premiumTankReportsPremiumApply() async throws {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: nil,
            lifetimeTanksStarted: 0,
            recorder: recorder
        ) {
            $0.$entitlement.withLock { $0 = .lifetime }
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.newTankConfirmed(
            theme: .freshwater,
            journey: BundledJourneyRepository().defaultJourney(for: .freshwater),
            species: Self.goldfish,
            name: "Goldie",
            variantID: "shubunkin"
        ))
        await store.finish()

        #expect(store.state.currentTank?.variantID == "shubunkin")

        let tank = try #require(store.state.currentTank)
        #expect(await recorder.commands.contains(.track(.init(
            id: .morphApplied,
            properties: [
                .tankId:          .string(tank.id.uuidString),
                .speciesId:       .string("goldfish"),
                .tankOrdinal:     .int(1),
                .morphEntryPoint: .string("creature_naming"),
                .isPremium:       .bool(true),
                .variantId:       .string("shubunkin"),
            ]
        ))))
    }

    // MARK: Mid-tank apply (the morph button)

    /// The whole reason the button exists. The naming step opens once per tank
    /// against a tank that runs about a fortnight, so before this a mis-tapped
    /// Continue cost two weeks with no way back.
    @Test("the button opens the sheet on a running tank, for that tank's species")
    func morphButtonOpensTheSheet() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            variantRepository: StubVariantRepository(variants: Self.goldfishMorphs),
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        #expect(store.state.availableMorphs.count == 2)
        #expect(store.state.showsMorphButton)

        await store.send(.morphButtonTapped)
        #expect(store.state.morphSheet?.species.id == "goldfish")
        #expect(store.state.morphSheet?.variants == Self.goldfishMorphs)
        // The funnel's whole question is whether this surface converts better
        // than the one that opens once a fortnight, which one merged count
        // cannot answer.
        #expect(store.state.morphSheet?.entryPoint == .tank)

        await store.finish()
        let recorded = await recorder.commands
        // The whole payload, not just the id. This event is the denominator the tank
        // surface's downstream `morph_opened` is read against, so it names its own
        // surface - constant here, because nothing else emits it, and carried anyway
        // because a rate whose numerator names its surface while its denominator does
        // not can only be computed by someone who knows which file emits which event.
        //
        // **No `variant_id`**: this tank is canonical, and the button draws the
        // plain goldfish. It used to report `shubunkin` here, back when the
        // button drew the first variety on offer as the alternative to the fish
        // already on screen - and that made one property name mean two things
        // on one event, with every canonical tap in the app landing on
        // whichever variety leads its species. The worn case is pinned by the
        // test below.
        #expect(recorded.contains(.track(.init(
            id: .morphButtonTapped,
            properties: [
                .morphEntryPoint:  .string("tank"),
                .tankId:           .string(Self.tankID.uuidString),
                .tankOrdinal:      .int(1),
                .speciesId:        .string("goldfish"),
                .morphChoiceCount: .int(2),
                .isPremium:        .bool(false),
            ]
        ))))
    }

    /// The other half of the rule above, and the one that makes the pair
    /// readable: on a tank that IS wearing a morph the head reports it, and
    /// reports the same one the sheet is seated on. Those two events describe a
    /// single tap a beat apart, so a disagreement between them is unreadable
    /// rather than merely noisy.
    @Test("a worn morph rides the button tap, and matches what the sheet opens on")
    func morphButtonTapNamesTheWornMorph() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            // A third tank rather than a first, so the ordinal is proven to
            // come off the tank rather than from a default that happens to
            // match. It is the axis the two morph surfaces are compared on.
            currentTank: Self.activeTank(ordinal: 3, variantID: "sarasa"),
            variantRepository: StubVariantRepository(variants: Self.goldfishMorphs),
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.send(.morphButtonTapped)

        // The sheet opens on the creature actually in the tank, and the event
        // reports that same value - which is also the morph the button draws.
        #expect(store.state.morphSheet?.variant?.id == "sarasa")

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.track(.init(
            id: .morphButtonTapped,
            properties: [
                .morphEntryPoint:  .string("tank"),
                .tankId:           .string(Self.tankID.uuidString),
                .tankOrdinal:      .int(3),
                .speciesId:        .string("goldfish"),
                .variantId:        .string("sarasa"),
                .morphChoiceCount: .int(2),
                .isPremium:        .bool(false),
            ]
        ))))
    }

    /// A morph is pigment, so applying one to a creature that is already
    /// swimming costs a sprite swap. Mid-tank abandonment is what the rules
    /// forbid; mutating a live tank is what the rename has always done.
    @Test("applying a morph mid-tank writes it to the live tank")
    func midTankApplyWritesToTheLiveTank() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            variantRepository: StubVariantRepository(variants: Self.goldfishMorphs),
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.send(.morphButtonTapped)
        await store.send(.morphSheet(.presented(.delegate(.applied(variantID: "sarasa")))))
        await store.finish()

        // The morph button draws from this same field - the creature actually in
        // the tank - so the apply changes its art and its VoiceOver label with no
        // state of its own to keep in step.
        #expect(store.state.currentTank?.variantID == "sarasa")
        #expect(store.state.morphSheet == nil)

        // `is_premium` is the cohort: the subscriber's switch below is the same
        // payload with it set, and nothing about either was charged for.
        #expect(await recorder.commands.contains(.track(.init(
            id: .morphApplied,
            properties: [
                .tankId:          .string(Self.tankID.uuidString),
                .speciesId:       .string("goldfish"),
                .tankOrdinal:     .int(1),
                .morphEntryPoint: .string("tank"),
                .isPremium:       .bool(false),
                .variantId:       .string("sarasa"),
            ]
        ))))
    }

    /// The way back off a morph, which the sheet offers over any tank.
    @Test("taking a morph off leaves the creature canonical and reports its own event")
    func revertingToCanonical() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(variantID: "sarasa"),
            variantRepository: StubVariantRepository(variants: Self.goldfishMorphs),
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.send(.morphButtonTapped)
        // Over a tank the way back is always on the strip, so the sheet can
        // always open on what the creature is actually wearing.
        #expect(store.state.morphSheet?.includesCanonical == true)

        await store.send(.morphSheet(.presented(.delegate(.applied(variantID: nil)))))
        await store.finish()

        #expect(store.state.currentTank?.variantID == nil)

        let recorded = await recorder.commands
        // Its own id, and it names the morph that came OFF - the funnel's
        // terminal step is not something a change of mind completes. The whole
        // payload, because it is `morph_applied`'s shape on purpose so the two
        // read against each other.
        #expect(recorded.contains(.track(.init(
            id: .morphReverted,
            properties: [
                .tankId:          .string(Self.tankID.uuidString),
                .speciesId:       .string("goldfish"),
                .tankOrdinal:     .int(1),
                .morphEntryPoint: .string("tank"),
                .isPremium:       .bool(false),
                .variantId:       .string("sarasa"),
            ]
        ))))
        #expect(!recorded.contains { command in
            if case let .track(event) = command { return event.id == .morphApplied }
            return false
        })
    }

    /// The mid-tank apply from the other cohort, which differs only in what the
    /// event reports - nothing about the write is tier-dependent.
    @Test("a subscriber applying a morph mid-tank reports it as premium")
    func midTankApplyForSubscriberReportsPremium() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            variantRepository: StubVariantRepository(variants: Self.goldfishMorphs),
            recorder: recorder
        ) {
            $0.$entitlement.withLock { $0 = .lifetime }
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.send(.morphButtonTapped)
        await store.send(.morphSheet(.presented(.delegate(.applied(variantID: "shubunkin")))))
        await store.finish()

        #expect(store.state.currentTank?.variantID == "shubunkin")

        #expect(await recorder.commands.contains(.track(.init(
            id: .morphApplied,
            properties: [
                .tankId:          .string(Self.tankID.uuidString),
                .speciesId:       .string("goldfish"),
                .tankOrdinal:     .int(1),
                .morphEntryPoint: .string("tank"),
                .isPremium:       .bool(true),
                .variantId:       .string("shubunkin"),
            ]
        ))))
    }

    /// The one bound the user asked for: changeable at any time *until the tank
    /// completes*. After that the record is frozen and re-colouring it would be
    /// revisionism - the creature's earlier stages, its share cards and its
    /// gallery entry all happened to a different fish.
    @Test("a completed tank shows no morph button")
    func completedTankShowsNoMorphButton() async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(completedAt: Self.fixedNow),
            variantRepository: StubVariantRepository(variants: Self.goldfishMorphs)
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        #expect(!store.state.showsMorphButton, "the offers resolve; the button does not show")

        await store.send(.morphButtonTapped)
        #expect(store.state.morphSheet == nil)
    }

    /// The other half of that bound. Reached some other way - a sheet left
    /// standing as the tank completes underneath it - the write is refused
    /// too, so the button's absence is a convenience rather than the only
    /// thing holding the line.
    ///
    /// Split from the button test rather than tacked onto it: `.presented`
    /// cannot be delivered to an absent destination, and that test's whole
    /// point is that the sheet is absent. So this one seeds the sheet through
    /// `configureState`, which is the same shape `applyIgnoresAMismatchedSpecies`
    /// uses below.
    ///
    /// Seeded on the tank's OWN species deliberately. The reducer guards on
    /// completion *and* on a species match, so a betta sheet over a goldfish
    /// tank would be refused by the second - which is that neighbouring test's
    /// subject, and would let this one pass without the completion guard
    /// existing at all.
    @Test("a completed tank refuses a morph")
    func completedTankRefusesAMorph() async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(completedAt: Self.fixedNow),
            variantRepository: StubVariantRepository(variants: Self.goldfishMorphs)
        ) {
            $0.morphSheet = MorphFeature.State(
                species: Self.goldfish,
                variants: Self.goldfishMorphs,
                entryPoint: .tank
            )
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.morphSheet(.presented(.delegate(.applied(variantID: "sarasa")))))
        await store.finish()

        #expect(store.state.currentTank?.variantID == nil)
        #expect(store.state.morphSheet == nil, "the sheet closes either way")
    }

    /// The creation flow reaches the same delegate, and must fall straight
    /// through: there the pick belongs to the naming step, and the completed
    /// tank still on screen behind it is not the one being coloured.
    @Test("an applied morph never lands on a tank of another species")
    func applyIgnoresAMismatchedSpecies() async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            variantRepository: StubVariantRepository(variants: Self.goldfishMorphs)
        ) {
            $0.morphSheet = MorphFeature.State(
                species: Self.betta,
                variants: [CreatureVariant(id: "marble", speciesID: "betta")],
                entryPoint: .creatureNaming
            )
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.morphSheet(.presented(.delegate(.applied(variantID: "marble")))))
        await store.finish()

        #expect(store.state.currentTank?.variantID == nil)
        #expect(store.state.morphSheet == nil)
    }

    /// A declined offer leaves the creature canonical. Being free is not the
    /// same as being chosen: somebody who never opens the sheet gets the
    /// species' own colouring.
    @Test("a tank confirmed without a morph carries none")
    func newTankWithoutMorphCarriesNone() async {
        let store = Self.makeStore(currentTank: nil, lifetimeTanksStarted: 0)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.newTankConfirmed(
            theme: .freshwater,
            journey: BundledJourneyRepository().defaultJourney(for: .freshwater),
            species: Self.goldfish,
            name: "Goldie",
            variantID: nil
        ))
        await store.finish()

        #expect(store.state.currentTank?.variantID == nil)
    }

    /// The morph has to survive archival, because the gallery record is what
    /// every later surface draws from - the grid cell, the roster row, the entry
    /// screen and both share cards.
    @Test("archival freezes the morph onto the gallery record")
    func archivalCarriesTheMorphForward() async {
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(
                variantID: "shubunkin"
            ),
            lifetimeTanksStarted: 2,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.delegate(.tankCompleted)))

        #expect(store.state.galleryRecords.first?.variantID == "shubunkin")

        await store.send(.reduceMotionChanged(true))
        await clock.advance(by: StageTransition.duration)
        await clock.advance(
            by: .seconds(CreatureSimulationFeature.celebrationBeatInterval)
        )
        await store.finish()
    }

    @Test("newTankConfirmed builds a fresh tank, increments ordinal, dispatches progression.tankStarted")
    func newTankConfirmedBuildsTank() async {
        let creationDate = Self.fixedNow
        let newTankID = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001")!

        let store = Self.makeStore(
            currentTank: nil,
            lifetimeTanksStarted: 0,
            now: creationDate,
            uuid: UUIDGenerator { newTankID }
        )
        // pushSimulationInputs runs after every action and mutates
        // `state.simulation` from defaults to populated once a tank exists.
        // That diff is exhaustively tested in CreatureSimulationFeatureTests;
        // here we focus on the tank-construction contract and skip the
        // composed-child diff. Same concession as `quickAddDispatchesEverywhere`.
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Journey is now explicit (post Journey-Picker step). The picker
        // seeds its selection with `JourneyRepository.defaultJourney(for:)`,
        // so the test passes the same default in here to lock the
        // tank → journey wiring contract for the canonical flow.
        let freshwaterDrift = BundledJourneyRepository().defaultJourney(for: .freshwater)

        await store.send(.newTankConfirmed(
            theme: .freshwater,
            journey: freshwaterDrift,
            species: Self.goldfish,
            name: "Goldie",
            variantID: nil
        )) {
            $0.$lifetimeTanksStarted.withLock { $0 = 1 }
            $0.$currentTank.withLock { $0 = Tank(
                id: newTankID,
                startedAt: creationDate,
                tankStartStepsSnapshot: 0,
                tankOrdinal: 1,
                companionSpecies: Self.goldfish,
                journeyID: BundledJourneyRepository.JourneyID.freshwaterDrift,
                // Snapshotted from the species's stage count − 1 (5 goldfish
                // stages → 4 growth segments, one per stage transition) and
                // the journey's segment count (5 for the v1 default
                // freshwater drift). Locks the per-tank bar density even if
                // the bundled catalog rebalances either count later.
                growthSegmentsPerBar: 4,
                stepsSegmentsPerBar: 5,
                companionName: "Goldie",
                decorPlacements: [],
                completedAt: nil
            ) }
            $0.$daysActive.withLock { _ = $0.insert(DayKey(creationDate)) }
        }

        await store.receive(\.progression.tankStarted)
    }

    // MARK: - Quick-stat pill row

    /// The rule the two-row grid breaks on: the top row must be at least as wide as
    /// the bottom one. A short row floating above a long one reads as a mistake
    /// rather than as a block, and trailing alignment makes it worse - the ragged
    /// edge lands on the inside, so the top row looks indented from nothing.
    ///
    /// Widths are the shipped capsules: 52 pt for a count-bearing pill and 38 for a
    /// circle, at a 10 pt gap. The active tank's row is Reminders, Sound and Share - the
    /// Reminders pill a circle too while no reminder is on - and the completed screen's is
    /// Sound and Share.
    @Test(
        "the pill grid's top row is never narrower than its bottom row",
        arguments: [
            [52.0, 38, 38],                  // active: R * ^, a reminder on
            [38.0, 38, 38],                  // active: no reminder on
            [38.0, 38],                      // the completed screen's circles
            [52.0, 52],                      // degenerate: two counts
        ] as [[CGFloat]]
    )
    func pillSplitTopRowCoversBottom(widths: [CGFloat]) {
        let spacing: CGFloat = 10
        let split = QuickStatPillsView.splitIndex(widths: widths, spacing: spacing)
        func rowWidth(_ run: ArraySlice<CGFloat>) -> CGFloat {
            run.isEmpty ? 0 : run.reduce(0, +) + CGFloat(run.count - 1) * spacing
        }
        #expect(split > 0 && split < widths.count, "both rows must hold something")
        #expect(rowWidth(widths.prefix(split)) >= rowWidth(widths.dropFirst(split)))
    }

    /// The active row breaks after two - Reminders and Sound over Share - with a reminder on
    /// or not, so the grid large type steps down to is 100 pt wide, or 86. It also pins the
    /// narrowness half of the rule: taking the *first* satisfying split rather than any later
    /// one, since moving the break later only grows the top row.
    @Test(
        "the active row breaks after two, whether or not a reminder is on",
        arguments: [
            ([52.0, 38, 38], 2),
            ([38.0, 38, 38], 2),
        ] as [([CGFloat], Int)]
    )
    func pillSplitLandsAtTwo(widths: [CGFloat], expected: Int) {
        #expect(QuickStatPillsView.splitIndex(widths: widths, spacing: 10) == expected)
    }

    /// The cohort split. Under the hard paywall a `tank_viewed` with
    /// `is_premium: false` is somebody inside their grace, seeing out the tank
    /// they were already running - nobody else reaches this screen without
    /// paying - which makes it the only read on how big that grandfathered
    /// population is and how fast it drains.
    @Test(
        "tank_viewed reports the standing tier, which is what splits grace from paid",
        arguments: [(Entitlement.notSubscribed, false), (.lifetime, true)] as [(Entitlement, Bool)]
    )
    func tankViewedReportsTier(entitlement: Entitlement, expected: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            entitlement: entitlement,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.finish()

        guard let event = await Self.tankViewedEvent(recorder) else {
            Issue.record("expected a tracked view event")
            return
        }
        #expect(event.properties[.isPremium] == .bool(expected))
    }

    // MARK: - Completion

    /// **No paywall at archival, and the absence is the requirement.** A tank
    /// that matures while the user is watching keeps its celebration; the gate
    /// arrives at their next launch, or the moment they ask for another tank
    /// (`PremiumGate`). This replaces the old 1/3/6/9 guided-offer cadence.
    @Test("archival presents no paywall, live or reconciled at launch",
          arguments: Array(1...10), [false, true])
    func completionPresentsNoPaywall(ordinal: Int, reconciledAtLaunch: Bool) async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(ordinal: ordinal),
            lifetimeTanksStarted: ordinal,
            daysActive: Set((0..<3).map { DayKey(Self.fixedNow.addingTimeInterval(Double(-86400 * $0))) }),
            reviewPromptService: InertReviewPromptService(),
            hapticsService: SpyHapticsService(),
            continuousClock: clock,
            recorder: recorder
        ) { $0.reduceMotion = true }
        store.exhaustivity = .off(showSkippedAssertions: false)
        #expect(store.state.paywall == nil)

        await store.send(.progression(.delegate(reconciledAtLaunch ? .tankCompletedOnLaunch : .tankCompleted)))
        #expect(store.state.currentTank?.completedAt == Self.fixedNow)
        #expect(store.state.galleryRecords.map(\.tankOrdinal) == [ordinal])
        #expect(store.state.paywall == nil)

        await store.receive(\.simulation.completionBloom)
        await store.receive(\.delegate.tankCompleted)
        await clock.advance(by: StageTransition.duration)
        await store.finish()
        #expect(await recorder.commands.contains(.track(.init(id: .tankArchivedToGallery, properties: [
            .tankId: .string(Self.tankID.uuidString),
            .tankOrdinal: .int(ordinal),
            .theme: .string(SpeciesTheme.freshwater.analyticsName),
            .speciesId: .string("goldfish"),
            .journeyId: .string(""),
            .daysToComplete: .int(2),
        ]))))
    }

    /// The tank's own ask for a rating, the second of Pixfin's two after onboarding's rating
    /// page: a first tank completed after at least three active days, and nothing else. Counted
    /// once `requestReview()` returns, which says nothing about whether the dialog showed, with
    /// the tank that asked. It was declared and never sent, so the one prompt there was went
    /// unmeasured.
    @Test("a first tank completed after three active days asks for a rating and reports it with the tank; other completions ask nothing and report nothing",
          arguments: [(1, 3, true), (1, 2, false), (2, 3, false), (3, 5, false)] as [(Int, Int, Bool)])
    func completionAsksForARatingOnlyOnAFirstTank(ordinal: Int, activeDays: Int, asks: Bool) async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        let reviewPrompt = RecordingReviewPromptService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(ordinal: ordinal),
            lifetimeTanksStarted: ordinal,
            daysActive: Set((0..<activeDays).map { DayKey(Self.fixedNow.addingTimeInterval(Double(-86400 * $0))) }),
            reviewPromptService: reviewPrompt,
            hapticsService: SpyHapticsService(),
            continuousClock: clock,
            recorder: recorder
        ) { $0.reduceMotion = true }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.delegate(.tankCompleted)))
        await store.receive(\.simulation.completionBloom)
        await store.receive(\.delegate.tankCompleted)
        await clock.advance(by: StageTransition.duration)
        await store.finish()

        #expect(await reviewPrompt.requests == (asks ? 1 : 0))
        let requested = await recorder.commands.filter {
            guard case let .track(event) = $0 else { return false }
            return event.id == .tankReviewPromptRequested
        }
        #expect(requested == (asks ? [
            .track(.init(id: .tankReviewPromptRequested, properties: [
                .tankId: .string(Self.tankID.uuidString),
                .tankOrdinal: .int(ordinal),
            ])),
        ] : []))
    }

    // MARK: - Tank viewed

    @Test("onLoad names the creature, its stage and its scene, so tank-tab engagement splits by all three")
    func onLoadTracksViewWithCreatureContext() async {
        // 24,000 steps against tank #1's 40,000 budget lights 2 of the growth
        // bar's 4 segments, so both `creature_stage_index` and `steps_segment`
        // report 2 - they read the same bar now that the drawn stage has no
        // floor under it, and the pair is carried because neither half reads
        // alone across species.
        //
        // The fixture keeps them honest about WHICH bar, though. The journey
        // paces its scenery over 5 segments rather than 4, so the same walk is
        // segment 3 there - a `steps_segment` of 3 would mean this event had
        // read the journey's bar instead of the growth bar it names.
        let active = Self.activeTank(
            journeyID: BundledJourneyRepository.JourneyID.freshwaterDrift
        )
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: active,
            lifetimeSteps: 24_000,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.finish()

        // Stage index 2 of the goldfish's 5-stage ladder is `juvenile`. Both
        // halves are carried because neither reads alone across species: the
        // same index names a different stage on a 3-stage octopus, and the same
        // stage id sits at a different index.
        #expect(await recorder.commands == [
            .screen(.tank),
            .track(.init(
                id: .tankViewed,
                properties: [
                    .tankId:             .string(Self.tankID.uuidString),
                    .speciesId:          .string("goldfish"),
                    .journeyId:          .string(BundledJourneyRepository.JourneyID.freshwaterDrift),
                    .creatureStage:      .string("juvenile"),
                    .creatureStageIndex: .int(2),
                    .hasSky:             .bool(false),
                    .weatherUnavailable: .bool(false),
                    .soundEnabled:       .bool(false),
                    .isPremium:          .bool(false),
                    .stepsSegment:       .int(2),
                ]
            )),
        ])
    }

    /// Nothing anywhere else reports steps progress: `tank_archived_to_gallery`
    /// fires only on completion, so a tank whose owner has access but isn't
    /// walking - and so can never finish - emitted no signal at all.
    ///
    /// The segments counted are the ones the bar draws - the goldfish's 4 growth
    /// segments, not the journey's 5 scenery beats. The two full-bar rows are
    /// what separate them: off the journey both would report 5.
    @Test(
        "onLoad reports how far the steps bar has filled, as a segment index",
        arguments: [(0, 0), (10_000, 1), (20_000, 2), (40_000, 4), (61_000, 4)]
    )
    func onLoadTracksStepsSegment(lifetimeSteps: Int, expected: Int) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeSteps: lifetimeSteps,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.finish()

        guard let event = await Self.tankViewedEvent(recorder) else {
            Issue.record("expected a tracked view event")
            return
        }
        // A segment index, never the delta: 61,000 steps against a 40,000 budget
        // reports 4, the same as 40,000 does. The overshoot is exactly the part
        // that would be a HealthKit-derived measurement of the user rather than
        // a fact about which segments the bar is drawing.
        #expect(event.properties[.stepsSegment] == .int(expected))
    }

    @Test("onLoad on a completed tank omits the steps segment - a terminal bar is not a stuck one")
    func onLoadOnCompletedTankOmitsStepsSegment() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(completedAt: Self.fixedNow),
            lifetimeSteps: 40_000,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.finish()

        guard let event = await Self.tankViewedEvent(recorder) else {
            Issue.record("expected a tracked view event")
            return
        }
        // A completed tank's steps bar is full by construction. Emitting the 4
        // would put it in the same column as a tank still walking toward one,
        // which is the opposite state.
        #expect(event.properties[.stepsSegment] == nil)
        #expect(event.properties[.creatureStageIndex] != nil)
    }

    @Test("onLoad reports the standing sound preference, which the toggle events can't - they count flips")
    func onLoadTracksSoundEnabled() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            soundEnabled: true,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.finish()

        // Read off the preference rather than defaulted: the soundscape is
        // opt-in and off by default, so a payload hardcoding `false` would look
        // right on every other test in this file.
        let recorded = await recorder.commands
        guard case let .track(event) = recorded.last else {
            Issue.record("expected a tracked view event")
            return
        }
        #expect(event.id == .tankViewed)
        #expect(event.properties[.soundEnabled] == .bool(true))
    }

    @Test("onLoad with no tank still reports the view, with the sound preference but no creature to name")
    func onLoadWithoutTankTracksBareView() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: nil, recorder: recorder)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.finish()

        // The creature properties are absent rather than `species_id: ""` and a
        // stage of 0 - the empty state genuinely has no creature, no stage and
        // no scene, and blank strings would show up as their own species /
        // journey in a breakdown while a zero index would read as a tank full of
        // hatchlings. (The progression events use `""` instead, because there
        // the property has to stay present for the stage columns beside it to be
        // readable at all.)
        //
        // Weather, sound and entitlement are reported even on the empty screen.
        #expect(await recorder.commands == [
            .screen(.tank),
            .track(.init(
                id: .tankViewed,
                properties: [
                    .hasSky:             .bool(false),
                    .weatherUnavailable: .bool(false),
                    .soundEnabled:       .bool(false),
                    // Carried with no tank at all, exactly like sound and unlike
                    // the bar segments: an entitlement always has a value, and it
                    // is what splits every tank-tab number by tier.
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    /// Finishing onboarding seats the guided paywall before the tab mounts, so a fresh install's
    /// first tank load happens under a sheet. It reported itself anyway, and the navigation
    /// stack's reveal reported it again when the sheet closed: a device log counted the empty
    /// state twice, and with it the Premium crown impression that `tank_viewed` stands for. The
    /// reveal is what reports a covered tab, so the load owes nothing - not even the screen,
    /// which would stamp `tank` onto a paywall nobody had closed.
    @Test("onLoad under a paywall reports nothing, not even the screen")
    func onLoadUnderPaywallReportsNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: nil,
            recorder: recorder,
            configureState: { state in
                state.presentPaywall(entryPoint: .onboardingCompleted, presentation: .guided)
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.finish()

        #expect(await recorder.commands == [])
    }

    /// The restore's re-report follows the same rule, and a reinstall is where the two meet:
    /// onboarding runs again, its paywall is seated before the tab mounts, and the CloudKit
    /// restore that launch kicks off races the sheet. Reporting under it would put the restored
    /// creature on record twice, once here and once from the reveal.
    ///
    /// Both directions, because the rule is conditional: a restore that lands on a visible tab
    /// still owes its correction, which is the whole reason the branch exists.
    @Test(
        "a restore's re-report waits for a covering paywall, and still fires on a visible tab",
        arguments: [false, true]
    )
    func restoreReReportWaitsForACoveringPaywall(covered: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            recorder: recorder,
            configureState: { state in
                guard covered else { return }
                state.presentPaywall(entryPoint: .onboardingCompleted, presentation: .guided)
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.cloudRestoreCompleted)
        await store.finish()

        let recorded = await recorder.commands
        let views = recorded.filter { command in
            if case let .track(event) = command { return event.id == .tankViewed }
            return false
        }
        #expect(
            views.count == (covered ? 0 : 1),
            "a restore should \(covered ? "wait for the reveal" : "re-report the tab it landed on")"
        )
        // The track without the screen either way: the tab never changed, only what is on it.
        #expect(!recorded.contains(.screen(.tank)))
    }

    /// A HealthKit step delivery or a message from the watch relaunches a terminated app in the
    /// background, and the scene connects and loads this tab with nobody looking. The load
    /// reported itself anyway: PostHog put 423 of a fortnight's 622 `tank_viewed` in sessions
    /// that never reached the foreground, each one an app open that did not happen.
    ///
    /// The whole contract in one sequence, because each half only means something beside the
    /// other: nothing while the app is out of sight, exactly one report when the user opens it,
    /// and nothing more on any later return. The phase is sent first, as it arrives on device,
    /// where the view's `onChange(of: scenePhase, initial: true)` runs before the `.task`-backed
    /// `.onLoad`.
    @Test("a tab that loads in the background reports nothing until the first activation, then once")
    func backgroundLoadReportsOnFirstActivationOnly() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: Self.activeTank(), recorder: recorder)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.foregroundChanged(false)) {
            $0.isForeground = false
        }
        await store.send(.onLoad) {
            $0.launchReportOwed = true
        }
        await store.finish()
        #expect(
            await recorder.commands == [],
            "nobody opened the app, so the load owes its report rather than making it - not even the screen"
        )

        // The open. `.inactive` arrives first on the way back and must deliver nothing.
        await store.send(.foregroundChanged(false))
        await store.send(.foregroundChanged(true)) {
            $0.isForeground = true
            $0.launchReportOwed = false
        }
        await store.finish()
        // The same pair and payload the load would have reported, now that someone can see it.
        #expect(await recorder.commands == [
            .screen(.tank),
            .track(.init(
                id: .tankViewed,
                properties: [
                    .tankId:             .string(Self.tankID.uuidString),
                    .speciesId:          .string("goldfish"),
                    .journeyId:          .string(""),
                    .creatureStage:      .string("hatchling"),
                    .creatureStageIndex: .int(0),
                    .hasSky:             .bool(false),
                    .weatherUnavailable: .bool(false),
                    .soundEnabled:       .bool(false),
                    .isPremium:          .bool(false),
                    .stepsSegment:       .int(0),
                ]
            )),
        ])

        // Every later return is an ordinary one: the tab was already reported, and coming back
        // to it is not a new view of it.
        await store.send(.foregroundChanged(false))
        await store.send(.foregroundChanged(true))
        await store.finish()
        let reports = await Self.launchReports(recorder)
        #expect(reports.screens == 1, "a later activation must not announce the tab again")
        #expect(reports.views.count == 1, "a later activation must not report the tab again")
    }

    /// The ordinary launch, and the half of the contract that must not move: a tab that loads
    /// with the app already active reports at once, owes nothing, and no later activation
    /// reports it a second time.
    @Test("a tab that loads in the foreground reports at once, and no activation repeats it")
    func foregroundLoadReportsAtOnce() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: Self.activeTank(), recorder: recorder)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.foregroundChanged(true))
        await store.send(.onLoad)
        #expect(store.state.launchReportOwed == false)
        await store.finish()
        var reports = await Self.launchReports(recorder)
        #expect(reports.screens == 1)
        #expect(reports.views.count == 1)

        await store.send(.foregroundChanged(false))
        await store.send(.foregroundChanged(true))
        await store.finish()
        reports = await Self.launchReports(recorder)
        #expect(reports.screens == 1, "the load already reported the tab")
        #expect(reports.views.count == 1, "the load already reported the tab")
    }

    /// The owed report is read at the activation, not at the load, so it describes the tank the
    /// user actually opens onto. A step delivery is the usual thing a background relaunch was
    /// for, and the bar it moved is the bar the user sees.
    @Test("an owed report describes the tank as the user opens onto it")
    func owedReportReadsTheTankAtTheActivation() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: Self.activeTank(), recorder: recorder)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.foregroundChanged(false))
        await store.send(.onLoad)
        // The delivery that relaunched the app lands while nobody is looking: 20,000 of tank #1's
        // 40,000-step budget is segment 2.
        store.state.$lifetimeSteps.withLock { $0 = 20_000 }
        await store.send(.foregroundChanged(true))
        await store.finish()

        let reports = await Self.launchReports(recorder)
        #expect(reports.views.count == 1)
        #expect(reports.views.first?.properties[.stepsSegment] == .int(2))
    }

    /// A restore can land on a relaunch nobody has opened yet. Its correction exists because the
    /// launch report went out with no creature - but here no report went out at all, and the one
    /// the open delivers reads the tank as it is by then. Correcting as well would put the
    /// restored creature on record twice.
    @Test("a restore before the first activation adds no report; the activation reports the restored tank")
    func restoreBeforeFirstActivationRidesTheOwedReport() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: nil, recorder: recorder)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.foregroundChanged(false))
        await store.send(.onLoad)
        // CloudSync seats the slice itself and only then tells the tab.
        store.state.$currentTank.withLock { $0 = Self.activeTank() }
        await store.send(.cloudRestoreCompleted)
        await store.finish()
        #expect(await recorder.commands == [], "no report was made, so there is nothing to correct")

        await store.send(.foregroundChanged(true))
        await store.finish()
        let reports = await Self.launchReports(recorder)
        #expect(reports.screens == 1)
        #expect(reports.views.count == 1, "one report for one open, however the tank changed while nobody looked")
        #expect(reports.views.first?.properties[.speciesId] == .string("goldfish"))
    }

    /// A gate held at launch and settled before the first activation seats the paywall between
    /// a load out of sight and the moment anyone looks - the reinstall shape, where StoreKit
    /// answers late. The sheet was up before the tab was in front of anyone, so the activation
    /// leaves the report to the navigation stack's reveal; reporting here as well would count
    /// the tank twice, once under the sheet and once when it closes. The flag clears regardless,
    /// so no later return reports it either.
    ///
    /// Both halves are seeded rather than driven, because only the navigation stack owns the
    /// gate: what this pins is Tank's half of the rule, which is the `paywall == nil` conjunct
    /// on the owed report.
    @Test("a paywall seated before the first activation leaves the report to the reveal")
    func paywallBeforeFirstActivationLeavesTheReportToTheReveal() async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(ordinal: 1),
            lifetimeTanksStarted: 1,
            continuousClock: clock,
            recorder: recorder
        ) {
            $0.reduceMotion = true
            // The state a background launch leaves behind: the tab loaded out of
            // sight and owes its report...
            $0.launchReportOwed = true
            // ...and the gate settled before anyone looked.
            $0.paywall = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.foregroundChanged(true)) {
            $0.launchReportOwed = false
        }
        await store.send(.foregroundChanged(false))
        await store.send(.foregroundChanged(true))
        await store.finish()

        let reports = await Self.launchReports(recorder)
        #expect(reports.screens == 0, "the user opens onto the paywall, not the tank")
        #expect(reports.views.isEmpty, "the reveal reports the tank when the sheet closes, so no activation may")
    }

    /// The `tank_viewed` beat, found by id rather than by position: `onLoad`
    /// dispatches effects that can emit further events behind it.
    private static func tankViewedEvent(
        _ recorder: RecordingAnalyticsProvider
    ) async -> AnalyticsEvent? {
        let commands = await recorder.commands
        return commands.compactMap { command -> AnalyticsEvent? in
            guard case let .track(event) = command, event.id == .tankViewed else { return nil }
            return event
        }.first
    }

    /// The launch report's two halves as recorded so far: how many `$screen: tank`, and every
    /// `tank_viewed` in order. Counted rather than matched as a list, because the question the
    /// background-relaunch tests ask is how many times the tab was reported, not what else the
    /// launch recorded beside it.
    private static func launchReports(
        _ recorder: RecordingAnalyticsProvider
    ) async -> (screens: Int, views: [AnalyticsEvent]) {
        let commands = await recorder.commands
        let views = commands.compactMap { command -> AnalyticsEvent? in
            guard case let .track(event) = command, event.id == .tankViewed else { return nil }
            return event
        }
        return (commands.filter { $0 == .screen(.tank) }.count, views)
    }

    // MARK: - The chrome's day clock

    /// The day counter is the one thing on the tank that is day-scoped, so it is the one
    /// thing a screen held open across midnight can get wrong. Nothing told the tank the
    /// day had rolled over, so it kept rendering yesterday's answer.
    ///
    /// **The device recording this was written from**, at 01:05 and 01:06 on the 18th:
    /// the day counter still said "Day 14" while, between the two frames, a step delivery
    /// moved the bar. The bar was right and the day-scoped reading was a day stale, which
    /// is exactly the split to expect: the reducer reads `@Dependency(\.date.now)` fresh
    /// on every action, while `ActiveTankContent` had read the clock once and SwiftUI
    /// never asked it again. (It also explains why the staleness cleared itself on a
    /// stage advance - that writes `currentTank`, which `TankView` does observe, so the
    /// whole subtree was rebuilt and the clock re-read.)
    ///
    /// So the assertion that matters is the **arrival**: a refresh has to reach this
    /// reducer when the local day rolls over, the way reduce-motion, foreground and scene
    /// visibility already do.
    ///
    /// Two things it pins beyond "something eventually happens". The advance is the
    /// **exact** distance to local midnight, so a refresh that waits a flat 24 hours from
    /// launch fails it; and the store is exhaustive about what it receives, so a short
    /// poll fails it too, on the unasserted actions a per-minute tick would deliver
    /// across this window. The refresh belongs at the boundary, once.
    @Test("the day rolling over under a tank on screen refreshes the chrome's clock")
    func dayRollingOverRefreshesTheChromeClock() async {
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: Self.fixedNow)
        // 23:30 on the tank's second day, with half an hour of it left to run.
        let lateEvening = dayStart.addingTimeInterval(23.5 * 3600)
        // `startOfDay` over the added day rather than +86,400, matching how the reducer
        // finds the boundary: a DST day is 23 or 25 hours as its zone says, and a zone
        // whose clocks skip midnight still resolves to a real instant.
        let nextMidnight = calendar.startOfDay(
            for: calendar.date(byAdding: .day, value: 1, to: dayStart)!
        )
        let afterMidnight = nextMidnight.addingTimeInterval(6 * 60)

        // The clock the app reads, moved by hand alongside the `TestClock`. The refresh
        // reports a boundary only when the day it wakes on differs from the day it armed
        // against, so a frozen date would (correctly) report nothing at all.
        let wallClock = LockIsolated(lateEvening)
        let clock = TestClock()
        let tank = Self.activeTank(startedAt: dayStart)
        let store = Self.makeStore(
            currentTank: tank,
            date: DateGenerator { wallClock.value },
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        // Arming the refresh is what putting the tank in front of someone means.
        await store.send(.sceneVisibilityChanged(true))

        // Day 1 of the tank, half an hour before it becomes day 2. This half is the
        // derivation, and it was always correct - it is the premise, not the assertion.
        #expect(
            TankDayCounter.dayNumber(
                startedAt: tank.startedAt,
                now: store.state.chromeNow ?? lateEvening
            ) == 1
        )

        // Cross into the next day. Nothing about the tank changes - the user is asleep -
        // which is the whole point: the only thing that moves is the clock.
        wallClock.setValue(afterMidnight)
        await clock.advance(by: .seconds(nextMidnight.timeIntervalSince(lateEvening) + 1))

        // THE ASSERTION. Without this reaching the reducer the chrome has no way to learn
        // the day changed, and keeps drawing yesterday's notice over today's bar.
        await store.receive(\.dayChanged)

        // And what the chrome now renders from says the tank is a day older.
        let chromeNow = store.state.chromeNow
        #expect(chromeNow == afterMidnight)
        #expect(TankDayCounter.dayNumber(startedAt: tank.startedAt, now: chromeNow!) == 2)

        // A second night in the same session - which is what the re-arm buys, and the
        // thing that would break silently if anyone made this a one-shot: the effect
        // reports one boundary and the handler arms the next, so a screen left open keeps
        // up for as long as it is left open.
        let secondMidnight = calendar.startOfDay(
            for: calendar.date(byAdding: .day, value: 1, to: nextMidnight)!
        )
        let secondMorning = secondMidnight.addingTimeInterval(6 * 60)
        wallClock.setValue(secondMorning)
        await clock.advance(by: .seconds(secondMidnight.timeIntervalSince(afterMidnight) + 1))
        await store.receive(\.dayChanged)
        #expect(store.state.chromeNow == secondMorning)

        // Still armed for a third. Take the screen away so it cancels and `finish()` has
        // nothing left to drain.
        await store.send(.sceneVisibilityChanged(false))
        await store.finish()
    }

    /// The other half: what the view actually renders from.
    ///
    /// `chromeNow` starts `nil` on purpose - before the first refresh the view's own read
    /// is the fresher of the two, because SwiftUI built it moments ago - so the render
    /// site is `store.chromeNow ?? now`, and this is the property that has to move for
    /// the screen to change. Asserting it apart from the arrival above is what keeps the
    /// two halves honest: an effect that fires into a state nobody reads fixes nothing,
    /// and a state nobody writes is a render site that never moves.
    ///
    /// Both stores seed a value the refresh has to *overwrite*, which is the only way to
    /// tell a refresh from a no-op - the reducer's clock is fixed in tests, so writing
    /// the same instant back proves nothing.
    @Test("chromeNow starts nil, and both refresh paths overwrite a stale one")
    func chromeNowCarriesTheReducersClockRead() async {
        let stale = Self.fixedNow.addingTimeInterval(-86_400)

        // Path one: the boundary itself.
        let rollover = Self.makeStore(
            currentTank: Self.activeTank(),
            now: Self.fixedNow
        ) { $0.chromeNow = stale }
        rollover.exhaustivity = .off(showSkippedAssertions: false)

        #expect(rollover.state.chromeNow == stale)
        await rollover.send(.dayChanged)
        #expect(rollover.state.chromeNow == Self.fixedNow)
        await rollover.finish()

        // Path two: the tank coming back in front of someone. A scene-phase change
        // re-runs `TankView.body` and so re-reads the clock by itself, but a tab return
        // does not necessarily, and this screen must not depend on which one happened.
        let returning = Self.makeStore(
            currentTank: Self.activeTank(),
            now: Self.fixedNow
        ) { $0.chromeNow = stale }
        returning.exhaustivity = .off(showSkippedAssertions: false)

        #expect(returning.state.chromeNow == stale)
        await returning.send(.sceneVisibilityChanged(true))
        #expect(returning.state.chromeNow == Self.fixedNow)

        await returning.send(.sceneVisibilityChanged(false))
        await returning.finish()
    }

    /// A default `nil` rather than an instant read at `State.init`, which is the one thing
    /// that would have made this property expensive: `init` runs outside `withDependencies`,
    /// so it would read the wall clock and every store in the suite would then see it move
    /// to the injected `now` on the first refresh - a state mutation in tests that say
    /// nothing about clocks.
    @Test("chromeNow defaults to nil so the render site falls back to the view's own read")
    func chromeNowDefaultsToNil() {
        #expect(Self.state(tank: Self.activeTank()).chromeNow == nil)
    }

    /// Nothing sleeps for a screen nobody is looking at. iOS suspends a backgrounded
    /// process anyway, and the return to the foreground re-reads the clock, so a tick
    /// that outlived its screen would be a timer with nothing to report to.
    @Test(
        "the refresh is cancelled when the tank leaves the screen",
        arguments: DayClockExit.allCases
    )
    func refreshCancelledWhenTheTankLeavesTheScreen(exit: DayClockExit) async {
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeTanksStarted: 2,   // not the first tank, so no review-prompt effect
            // No `date:` - the default `now: fixedNow` already installs a constant
            // generator, which is all this test wants. (It is also the only form available
            // here: `fixedNow` is main-actor-isolated by the suite's `@MainActor`, so a
            // `DateGenerator` closure cannot reference it. The rollover test above needs
            // the closure form and reads a local `LockIsolated` box instead.)
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.isDayClockRunning)

        switch exit {
        case .background:
            await store.send(.foregroundChanged(false))
        case .tabAway:
            await store.send(.sceneVisibilityChanged(false))
        case .completion:
            // The one exit a child causes rather than the view, which is why the gate is
            // attached after the `ifLet`s: a step delivery finishing the tank has to close
            // it as surely as backgrounding does.
            await store.send(.progression(.delegate(.tankCompleted)))
            await store.send(.reduceMotionChanged(true))   // stops the celebration beat
            await clock.advance(by: .seconds(CreatureSimulationFeature.celebrationBeatInterval))
        }

        #expect(!store.state.isDayClockRunning)
        // `finish()` is the assertion: a tick still sleeping on this clock would be an
        // effect in flight, and TestStore fails on those.
        await store.finish()
    }

    /// Named rather than a Bool pair so a failing case says which exit broke.
    ///
    /// Internal, not `fileprivate`: it is a `@Test` parameter type, and a test function is
    /// internal, so Swift refuses the narrower access ("method must be declared fileprivate
    /// because its parameter uses a fileprivate type"). `ProgressFeatureSnapshotTests.Variant`
    /// is the same shape and the same access for the same reason - the `fileprivate static`
    /// fixtures further down this file are properties and methods, which have no such rule.
    enum DayClockExit: CaseIterable, Sendable {
        case background, tabAway, completion
    }

    // MARK: - Sheet presentations

    @Test("a stage-up plays when the bar reaches its line; the flag survives pushSimulationInputs and clears after the timer")
    func stageUpPlaysWhenTheBarReachesItsLine() async throws {
        // The goldfish's 5 stages give a 4-segment growth bar, so on tank #1's
        // 40,000-step budget the first line is at 10,000 steps. Seeded just
        // under it, the delivery below crosses one line and ProgressionFeature
        // emits `creatureAdvanced` - owed until the bar gets there.
        let steps = Shared<Int>(value: 9_000)
        let clock = TestClock()
        let spy = SpyHapticsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeStepsShared: steps,
            now: Self.fixedNow,
            hapticsService: spy,
            continuousClock: clock,
            configureState: { $0.isSceneVisible = true }
        )
        // Composed Tank → Progression → Simulation scopes mutate many
        // nested fields; assert the travel's contract + the flag, not the
        // exhaustive diff.
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.progression(.start))

        steps.withLock { $0 = 10_000 }
        await store.send(.progression(.stepsChanged))
        await store.receive(\.progression.delegate.creatureAdvanced)

        // Owed, and nothing on the scene yet: the bar is still short of its line.
        #expect(store.state.simulation.activeStageTransition == nil)
        #expect(store.state.simulation.stageIndex == 0)

        await store.receive(\.stepsBarLegStarted)
        try await Self.advanceLeg(of: store, clock: clock, from: 9_000, to: 10_000)
        await store.receive(\.stepsBarLegFinished)
        await store.receive(\.simulation.stageAdvanced)

        // The travel set the transition flag, and the pushSimulationInputs that
        // runs after every action only recomputes render targets - it did NOT
        // clobber it. The creature is drawn at the stage it is turning into, in
        // the same turn, and the day line names it.
        #expect(store.state.simulation.activeStageTransition != nil)
        #expect(store.state.simulation.stageIndex == 1)
        #expect(store.state.displayedStageIndex == 1)

        // Lifecycle is reducer-canonical through the composed Scope too:
        // advancing the injected clock clears the flag, and with the bar at the
        // live count that is the end of the travel.
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)
        #expect(store.state.simulation.activeStageTransition == nil)
        #expect(store.state.stepsBarTravel == nil)

        await store.finish()
        // The growth the walk bought is felt once, with the flourish. This tank
        // is nowhere near a full bar, so the payoff buzz stays out of it - that
        // second one is what makes completion distinct.
        #expect(await spy.stageAdvancedCount == 1)
        #expect(await spy.celebrateCount == 0)
    }

    /// Days active counts days a tank grew on, and a completed tank grows on none.
    ///
    /// The step delivery is what marks the day, and a completed tank is exactly where
    /// that can go wrong: it stays seated until the user starts the next one, and the step
    /// observer keeps delivering against its old anchor the whole time - so a guard of
    /// merely "a tank exists" hands someone who left a finished tank for three weeks
    /// three weeks of active days in which nothing happened. The day the tank *finished* on still counts, which is why the
    /// guard is a same-day test rather than a plain `!isCompleted`: progression's `Scope`
    /// runs first, so the completing delivery finds `completedAt` already set.
    ///
    /// The case is a number of days *ago* rather than the completion date itself: a
    /// `@Test`'s argument list is evaluated outside the suite's isolation, so it cannot
    /// read `fixedNow`, which the suite's `@MainActor` isolates (the same constraint the
    /// day-clock tests above hit from the other direction). The body is isolated, so it
    /// builds the date there - which is also what `arguments: [false, true]` plus a
    /// `completed ? Self.fixedNow : nil` in the body does elsewhere in this suite.
    @Test(
        "a step delivery marks the day active only while the tank can still grow",
        arguments: [
            (completedDaysAgo: Int?.none, expected: true),      // still growing
            (completedDaysAgo: Int?.some(0), expected: true),   // finished today
            (completedDaysAgo: Int?.some(21), expected: false), // finished three weeks ago
        ]
    )
    func stepDeliveryMarksTheDayActiveOnlyWhileTheTankCanGrow(
        completedDaysAgo: Int?,
        expected: Bool
    ) async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(
                startedAt: Self.fixedNow.addingTimeInterval(-86_400 * 22),
                completedAt: completedDaysAgo.map {
                    Self.fixedNow.addingTimeInterval(-86_400 * Double($0))
                }
            ),
            lifetimeSteps: 9_000,
            now: Self.fixedNow
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.stepsChanged))
        await store.finish()

        #expect(store.state.daysActive.contains(DayKey(Self.fixedNow)) == expected)
    }

    /// The buzz is a claim that something just happened on screen, so it rides the flourish
    /// it announces rather than the advance that bought it. An advance reported with the bar
    /// nowhere near its line - here, with no steps behind it at all - is owed, and neither
    /// plays nor buzzes until the bar gets there.
    @Test("an advance the bar has not reached neither plays nor buzzes")
    func advanceAheadOfTheBarIsOwedNotPlayed() async {
        let spy = SpyHapticsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            now: Self.fixedNow,
            hapticsService: spy,
            configureState: { $0.isSceneVisible = true }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        let fry = ProgressionFeature.CreatureStageAdvance(
            stage: GrowthStage(id: "fry", nameKey: "GrowthStage.Fry"),
            index: 1
        )
        await store.send(.progression(.delegate(.creatureAdvanced(fry))))
        await store.finish()

        #expect(store.state.pendingStageAdvances == [fry])
        #expect(store.state.simulation.activeStageTransition == nil)
        #expect(store.state.displayedStageIndex == 0)
        #expect(await spy.stageAdvancedCount == 0)
    }

    // MARK: - The steps bar's travel

    /// The defect this whole mechanism is for: a step delivery is a lump - HealthKit writes
    /// samples in batches, and a return to the foreground re-reads a whole walk at once -
    /// and the bar used to cut straight to it.
    @Test("a delivery to a tank someone is watching travels rather than cutting")
    func visibleDeliveryTravels() async {
        let steps = Shared<Int>(value: 12_000)
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeStepsShared: steps,
            configureState: { $0.isSceneVisible = true }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        // Arms crossing memory at the stage 12,000 steps already bought, so the delivery
        // below is a plain move rather than a replay of the stages behind it.
        await store.send(.progression(.start))

        // The bar opens where the tank already is: a relaunch mid-tank draws its real
        // progress on the first frame rather than an empty bar that corrects itself.
        #expect(store.state.displayedStepDelta == 12_000.0)

        steps.withLock { $0 = 14_400 }
        await store.send(.progression(.stepsChanged))

        // 2,400 steps with no line between them - one leg, still a travel rather than a cut.
        await store.receive(\.stepsBarLegStarted)
        #expect(store.state.displayedStepDelta == 14_400.0)
        #expect(store.state.stepsBarTravel?.phase == .moving)
        await store.receive(\.stepsBarLegFinished)
        #expect(store.state.stepsBarTravel == nil)
        await store.finish()
    }

    /// The mechanism, and the half that is easy to mistake for a bug: a delivery nobody is
    /// watching leaves the DRAWN tank alone. Everything that is not drawn on this screen
    /// still happens - progression advances, the widget and watch resync, a completion
    /// archives - so what is held back is the sight of it, not the progress.
    @Test("a delivery nobody is watching holds the drawn count where it was last seen")
    func offScreenDeliveryHolds() async {
        let steps = Shared<Int>(value: 12_000)
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeStepsShared: steps
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.progression(.start))

        steps.withLock { $0 = 14_400 }
        await store.send(.progression(.stepsChanged))

        // The live count moved; the drawn one did not, and no travel set off for a bar
        // nobody can see.
        #expect(store.state.progression.creditedStepDelta == 14_400)
        #expect(store.state.displayedStepDelta == 12_000.0)
        #expect(store.state.stepsBarTravel == nil)
        await store.finish()
    }

    /// The payoff for that hold, and the whole reason it exists: the walk taken away from
    /// the app is still ahead of the bar when the user comes back, so they watch all of it
    /// fill in rather than finding the number already moved. The water moves with it: the
    /// bar stops at the journey's line on the way, and the scenery shifts there.
    @Test("returning to the foreground fills the held walk in")
    func returnFillsTheHeldWalkIn() async {
        let steps = Shared<Int>(value: 12_000)
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeStepsShared: steps,
            configureState: { $0.isSceneVisible = true }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.progression(.start))

        // Away, and walking. Half a segment lands with nobody looking.
        await store.send(.foregroundChanged(false))
        steps.withLock { $0 = 17_000 }
        await store.send(.progression(.stepsChanged))
        #expect(store.state.displayedStepDelta == 12_000.0)
        #expect(store.state.displayedStepsSegment == 1)

        // Back. The bar sets off from where they left it, stopping at the journey's
        // 16,000 line on the way.
        await store.send(.foregroundChanged(true))
        await store.receive(\.stepsBarLegStarted)
        #expect(store.state.displayedStepDelta == 16_000.0)
        #expect(store.state.displayedStepsSegment == 1)
        await store.receive(\.stepsBarLegFinished)
        #expect(store.state.displayedStepsSegment == 2)
        await store.receive(\.stepsBarLegStarted)
        #expect(store.state.displayedStepDelta == 17_000.0)
        await store.receive(\.stepsBarLegFinished)
        #expect(store.state.stepsBarTravel == nil)
        await store.finish()
    }

    /// The same hold across a tab switch, which is a return too: a walk taken while the
    /// user was reading the Gallery fills in when they come back to the tank.
    @Test("returning to the tab fills the held walk in")
    func returnToTabFillsTheHeldWalkIn() async {
        let steps = Shared<Int>(value: 12_000)
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeStepsShared: steps,
            configureState: { $0.isSceneVisible = true }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.progression(.start))

        await store.send(.sceneVisibilityChanged(false))
        steps.withLock { $0 = 17_000 }
        await store.send(.progression(.stepsChanged))
        #expect(store.state.displayedStepDelta == 12_000.0)

        await store.send(.sceneVisibilityChanged(true))
        await store.receive(\.stepsBarLegStarted)
        #expect(store.state.displayedStepDelta == 16_000.0)
        await store.receive(\.stepsBarLegStarted)
        #expect(store.state.displayedStepDelta == 17_000.0)
        await store.receive(\.stepsBarLegFinished)
        #expect(store.state.stepsBarTravel == nil)
        await store.finish()
    }

    /// A return with nothing walked has nothing to fill in, so it sets no travel off at all
    /// - the bar is simply where it was. Without this every activation would start a travel
    /// with no distance to cover, and a completion would be held waiting on it.
    @Test("a return with nothing walked plans no travel")
    func returnWithNothingWalkedPlansNoTravel() async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeSteps: 12_000,
            configureState: { $0.isSceneVisible = true }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.foregroundChanged(false))
        await store.send(.foregroundChanged(true))

        #expect(store.state.stepsBarTravel == nil)
        #expect(store.state.displayedStepDelta == 12_000.0)
        await store.finish()
    }

    /// The crawl a marketing take caught on the `steps-completion` shot, whose climb opens on
    /// a step or two. The travel those steps set off was paced to spend the whole half-second
    /// floor on them - half a second a step - and the pace was fixed for the rest of the
    /// travel, so the walk landing behind them went at it too: the bar crawled at a few steps
    /// a second while the live count reached the top, and the stage-up and the completion
    /// waiting there never played.
    ///
    /// Each leg is now paced from the distance still to go and charged only what is left of
    /// the floor. The floor is spent on the first step, and the walk behind it goes at a
    /// segment's own pace: half a segment in a second, where the first step's pace would have
    /// taken over forty minutes.
    @Test("a walk landing behind a single step arrives at its own pace, not the step's crawl")
    func walkLandingMidTravelArrivesAtItsOwnPace() async {
        let steps = Shared<Int>(value: 1_000)
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeStepsShared: steps,
            continuousClock: clock,
            configureState: { state in
                state.isSceneVisible = true
                // The rendering inputs every action pushes down, pushed once up front so the
                // diffs below are the travel's own. Nothing here moves them: the walk crosses
                // no line, so the creature and the water stay as they are.
                let tank = state.currentTank
                state.simulation.reduce(
                    tank: tank,
                    growthSegment: 0,
                    stepsSegment: 0,
                    journey: BundledJourneyRepository().defaultJourney(for: .freshwater),
                    reduceMotion: false
                )
            }
        )
        // A segment's own pace: tank #1's 40,000 steps over the goldfish's four segments.
        let pace = StepsBarTravel.segmentSeconds / 10_000

        // One step. The travel sets off to spend the whole floor on it.
        steps.withLock { $0 = 1_001 }
        await store.send(.progression(.stepsChanged)) {
            $0.stepsBarTravel = StepsBarTravel(
                phase: .moving,
                secondsPerStep: StepsBarTravel.minimumSeconds,
                movingSeconds: StepsBarTravel.minimumSeconds
            )
            $0.$daysActive.withLock { _ = $0.insert(DayKey(Self.fixedNow)) }
        }
        await store.receive(\.stepsBarLegStarted) {
            $0.displayedStepDelta = 1_001
        }

        // The walk behind it lands while that step is still travelling. The leg in flight
        // carries on, and the walk is picked up at its stop.
        steps.withLock { $0 = 6_001 }
        await store.send(.progression(.stepsChanged))

        // At the stop the floor is spent, so the walk goes at a segment's pace.
        await clock.advance(by: .seconds(StepsBarTravel.minimumSeconds))
        await store.receive(\.stepsBarLegFinished) {
            $0.stepsBarTravel = StepsBarTravel(
                phase: .moving,
                secondsPerStep: pace,
                movingSeconds: StepsBarTravel.minimumSeconds + 5_000 * pace
            )
        }
        await store.receive(\.stepsBarLegStarted) {
            $0.displayedStepDelta = 6_001
        }

        // Half a segment, in a second, and the bar is there.
        await clock.advance(by: .seconds(5_000 * pace))
        await store.receive(\.stepsBarLegFinished) {
            $0.stepsBarTravel = nil
        }
        await store.finish()
    }

    /// The report this travel was rebuilt for, reduced to one line: the bar used to run
    /// straight through a stage's line with the stage-up racing along behind it. It now
    /// fills to the line, stops, and waits there while the creature changes, and only sets
    /// off again once the change has finished.
    @Test("the bar stops at a stage's line and waits out the stage-up before moving on")
    func barStopsAtTheLineForTheStageUp() async throws {
        let steps = Shared<Int>(value: 5_000)
        let clock = TestClock()
        let spy = SpyHapticsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeStepsShared: steps,
            hapticsService: spy,
            continuousClock: clock,
            configureState: { $0.isSceneVisible = true }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.progression(.start))

        // The goldfish's first growth line is at 10,000 of tank #1's 40,000 and the
        // journey's first scenery line at 8,000, so a delivery from 5,000 to 15,000
        // stops at both on its way.
        steps.withLock { $0 = 15_000 }
        await store.send(.progression(.stepsChanged))
        await store.receive(\.progression.delegate.creatureAdvanced)

        // To the scenery's line. The water moves on there; the creature has no business
        // changing, and nothing buzzes.
        await store.receive(\.stepsBarLegStarted)
        #expect(store.state.displayedStepDelta == 8_000.0)
        try await Self.advanceLeg(of: store, clock: clock, from: 5_000, to: 8_000)
        await store.receive(\.stepsBarLegFinished)
        #expect(store.state.displayedStepsSegment == 1)
        #expect(store.state.displayedStageIndex == 0)
        #expect(store.state.simulation.activeStageTransition == nil)
        #expect(await spy.stageAdvancedCount == 0)

        // To the growth line, where the stage-up plays.
        await store.receive(\.stepsBarLegStarted)
        #expect(store.state.displayedStepDelta == 10_000.0)
        try await Self.advanceLeg(of: store, clock: clock, from: 8_000, to: 10_000)
        await store.receive(\.stepsBarLegFinished)
        await store.receive(\.simulation.stageAdvanced)
        #expect(store.state.simulation.activeStageTransition != nil)
        #expect(store.state.displayedStageIndex == 1)

        // The hold. Most of the way through the transformation, the bar has not moved off
        // its line - whatever the effects have done by now is caught up before looking.
        let shortOfTheWindow: Duration = .milliseconds(100)
        await clock.advance(by: StageTransition.duration - shortOfTheWindow)
        await store.skipReceivedActions(strict: false)
        #expect(store.state.displayedStepDelta == 10_000.0)
        #expect(store.state.stepsBarTravel?.isHolding == true)

        // The transformation's window closes, and only then does the bar set off again.
        await clock.advance(by: shortOfTheWindow)
        await store.receive(\.simulation.stageTransitionFinished)
        await store.receive(\.stepsBarLegStarted)
        #expect(store.state.displayedStepDelta == 15_000.0)
        try await Self.advanceLeg(of: store, clock: clock, from: 10_000, to: 15_000)
        await store.receive(\.stepsBarLegFinished)
        #expect(store.state.stepsBarTravel == nil)
        await store.finish()
        // Read after `finish()`: the buzz rides its own effect beside the flourish, so the
        // count is only settled once that effect has run out.
        #expect(await spy.stageAdvancedCount == 1)
    }

    /// The case the report was filmed on: the app opened after days away, and the whole
    /// budget lands in one delivery. Every stage it bought plays in turn, the bar stopping
    /// at each line, and the creature is never drawn ahead of the bar - it used to turn
    /// into its final stage in the first frame, and the stage-ups then raced along a bar
    /// squeezed into three and a half seconds behind it.
    @Test("a whole walk arriving at once plays every stage-up in turn, then celebrates")
    func wholeWalkPlaysEveryStageUpInTurn() async {
        let steps = Shared<Int>(value: 0)
        let spy = SpyHapticsService()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeStepsShared: steps,
            lifetimeTanksStarted: 2,  // not the first tank → no review-prompt effect
            hapticsService: spy,
            continuousClock: clock,
            // Reduce Motion keeps the completed tank's celebration-beat loop from starting,
            // which the immediate clock would otherwise spin forever. It changes nothing
            // about the travel: the bar still travels and every stage-up still plays.
            configureState: {
                $0.isSceneVisible = true
                $0.reduceMotion = true
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.progression(.start))

        steps.withLock { $0 = 40_000 }
        await store.send(.progression(.stepsChanged))
        // The delivery sets the bar off and has progression report each stage it bought, and
        // the two run side by side. On a clock that never waits the bar could pass a line
        // before its stage-up was owed, and a line passed with nothing owed plays nothing -
        // which on a device, where every leg takes real time, never happens. So the first leg
        // sleeps on a test clock until every advance is in (the completion is reported
        // last), and the rest of the walk runs on a clock that never waits.
        await store.receive(\.progression.delegate.tankCompleted)
        store.dependencies.continuousClock = ImmediateClock()

        // The whole walk has landed and the creature has earned its last stage - and
        // nothing on the scene has changed yet, because the bar has not reached a line.
        #expect(store.state.progression.computedStageIndex == 4)
        #expect(store.state.pendingStageAdvances.map(\.index) == [1, 2, 3, 4])
        #expect(store.state.displayedStageIndex == 0)
        #expect(store.state.simulation.stageIndex == 0)
        await clock.advance(by: .seconds(5))

        // Each line in turn: the bar reaches it, the creature transforms there, and the
        // tank stays on the active screen - bar and all - through the last one too.
        for (stage, line) in [(1, 10_000.0), (2, 20_000.0), (3, 30_000.0), (4, 40_000.0)] {
            await store.receive(\.simulation.stageAdvanced)
            #expect(store.state.displayedStepDelta == line)
            #expect(store.state.displayedStageIndex == stage)
            #expect(store.state.simulation.stageIndex == stage)
            // Still held for the travel. Not `currentTank?.isCompleted`: the tank is
            // `@Shared`, so it reads live rather than at this action, and on the immediate
            // clock the last stage-up has already played out and archived it by now. The
            // test-clock case below is the one that reads it directly.
            #expect(store.state.completionAwaitsTravel)
            await store.receive(\.simulation.stageTransitionFinished)
        }

        // Full, and matured on screen - only now does the celebration take over.
        #expect(store.state.currentTank?.isCompleted == true)
        #expect(store.state.galleryRecords.count == 1)
        await store.receive(\.simulation.completionBloom)
        await store.finish()
        #expect(await spy.stageAdvancedCount == 4)
        #expect(await spy.celebrateCount == 1)
    }

    /// The completed screen does not draw the bar, so archiving on contact takes it off
    /// screen mid-travel. On the delivery that matters - a long walk read as the app opens,
    /// closing the last stretch at once - that throws away the whole climb and every
    /// stage-up along it. So the archive waits for the bar to arrive at full AND for the
    /// creature's last stage-up to play, on the active screen, before the celebration.
    @Test("a completion waits for the bar to fill and the last stage-up to play")
    func completionWaitsForTheBarAndTheLastStageUp() async throws {
        let steps = Shared<Int>(value: 30_000)
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeStepsShared: steps,
            lifetimeTanksStarted: 2,  // not the first tank → no review-prompt effect
            continuousClock: clock,
            configureState: { $0.isSceneVisible = true }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.progression(.start))

        // The last segment: 30,000 → 40,000 matures the creature and fills the bar in the
        // same step.
        steps.withLock { $0 = 40_000 }
        await store.send(.progression(.stepsChanged))
        await store.receive(\.progression.delegate.tankCompleted)

        // Held. Nothing is archived and the tank still reads as active, so the screen the
        // user is looking at is the one with the bar on it.
        #expect(store.state.currentTank?.isCompleted == false)
        #expect(store.state.galleryRecords.isEmpty)

        await store.receive(\.stepsBarLegStarted)
        try await Self.advanceLeg(of: store, clock: clock, from: 30_000, to: 32_000)
        await store.receive(\.stepsBarLegFinished)
        await store.receive(\.stepsBarLegStarted)
        try await Self.advanceLeg(of: store, clock: clock, from: 32_000, to: 40_000)
        await store.receive(\.stepsBarLegFinished)

        // Full, and maturing - still on the active screen.
        await store.receive(\.simulation.stageAdvanced)
        #expect(store.state.displayedStageIndex == 4)
        #expect(store.state.currentTank?.isCompleted == false)

        // The last stage-up's window closes, and the celebration takes the screen.
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)
        #expect(store.state.currentTank?.isCompleted == true)
        #expect(store.state.galleryRecords.count == 1)

        // Teardown, as the other completion cases do it: the bloom - which plays after the
        // stage-up rather than over it - the parent broadcast, the bloom's timer, then the
        // celebration beat self-cancelling under Reduce Motion, so the store finishes with
        // nothing in flight.
        await store.receive(\.simulation.completionBloom)
        #expect(store.state.simulation.activeStageTransition != nil)
        await store.receive(\.delegate.tankCompleted)
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)
        await store.send(.reduceMotionChanged(true))
        await clock.advance(by: .seconds(CreatureSimulationFeature.celebrationBeatInterval))
        await store.receive(\.simulation.celebrationBeat)
        await store.finish()
    }

    /// The celebration is only ever held for somebody watching the bar. A user who leaves
    /// mid-climb has a complete tank whether or not they come back to see the bar arrive,
    /// so the archive goes ahead the moment the travel halts - and its bloom waits for the
    /// return instead.
    @Test("a completion held for the bar goes ahead the moment nobody is watching")
    func heldCompletionArchivesWhenTheTravelHalts() async {
        let steps = Shared<Int>(value: 30_000)
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeStepsShared: steps,
            lifetimeTanksStarted: 2,  // not the first tank → no review-prompt effect
            continuousClock: clock,
            // No celebration-beat loop on the completed tank, so nothing is left sleeping.
            configureState: {
                $0.isSceneVisible = true
                $0.reduceMotion = true
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.progression(.start))

        steps.withLock { $0 = 40_000 }
        await store.send(.progression(.stepsChanged))
        await store.receive(\.progression.delegate.tankCompleted)
        #expect(store.state.currentTank?.isCompleted == false)

        await store.send(.foregroundChanged(false))
        #expect(store.state.currentTank?.isCompleted == true)
        #expect(store.state.galleryRecords.count == 1)
        #expect(store.state.stepsBarTravel == nil)

        // Nobody is watching, so the bloom is parked for the return rather than spent.
        await store.receive(\.simulation.completionBloom)
        #expect(store.state.simulation.hasParkedStageTransition)
        await store.finish()
    }

    /// Leaving mid-leg halts the travel with the bar drawn at the leg's stop - the reducer
    /// holds a leg's end from the moment it sets off - and the creature not yet shown the
    /// line the bar was heading for. The return owes that line its stage-up first, before
    /// the bar moves anywhere.
    @Test("leaving mid-travel holds the tank, and the return plays the stage-up it was heading for")
    func leavingMidTravelHoldsTheTank() async throws {
        let steps = Shared<Int>(value: 9_000)
        let clock = TestClock()
        let spy = SpyHapticsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeStepsShared: steps,
            hapticsService: spy,
            continuousClock: clock,
            configureState: { $0.isSceneVisible = true }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.progression(.start))

        steps.withLock { $0 = 12_000 }
        await store.send(.progression(.stepsChanged))
        await store.receive(\.progression.delegate.creatureAdvanced)
        await store.receive(\.stepsBarLegStarted)
        #expect(store.state.displayedStepDelta == 10_000.0)

        // Gone before the leg lands - another tab. The leg is cancelled and reports nothing,
        // however long the user is away.
        await store.send(.sceneVisibilityChanged(false))
        #expect(store.state.stepsBarTravel == nil)
        await clock.advance(by: .seconds(5))
        await store.skipReceivedActions(strict: false)
        #expect(store.state.displayedStepDelta == 10_000.0)
        #expect(store.state.displayedStageIndex == 0)
        #expect(store.state.pendingStageAdvances.map(\.index) == [1])
        #expect(store.state.simulation.activeStageTransition == nil)

        // Back. The bar is already at the line, so the stage-up it was heading for plays
        // before anything moves.
        await store.send(.sceneVisibilityChanged(true))
        await store.receive(\.simulation.stageAdvanced)
        #expect(store.state.displayedStepDelta == 10_000.0)
        #expect(store.state.displayedStageIndex == 1)

        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)
        await store.receive(\.stepsBarLegStarted)
        #expect(store.state.displayedStepDelta == 12_000.0)
        try await Self.advanceLeg(of: store, clock: clock, from: 10_000, to: 12_000)
        await store.receive(\.stepsBarLegFinished)
        #expect(store.state.stepsBarTravel == nil)
        await store.finish()
        #expect(await spy.stageAdvancedCount == 1)
    }

    /// A stage crossed while nobody was looking is owed rather than played or parked: the
    /// bar is still holding the steps that bought it, so the stage-up plays when the
    /// return's catch-up reaches its line - not the instant the app opens, over a bar still
    /// climbing to it.
    @Test("a stage crossed off screen plays when the return's catch-up reaches its line")
    func offScreenStageUpPlaysOnTheCatchUp() async throws {
        let steps = Shared<Int>(value: 5_000)
        let clock = TestClock()
        let spy = SpyHapticsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeStepsShared: steps,
            hapticsService: spy,
            continuousClock: clock,
            configureState: { $0.isSceneVisible = true }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.progression(.start))

        // Away. The delivery crosses the 10,000 line, so the advance is real - and owed:
        // nothing is raised on the scene, nothing buzzes, and the creature is still drawn
        // at the stage the user left it at.
        await store.send(.foregroundChanged(false))
        steps.withLock { $0 = 15_000 }
        await store.send(.progression(.stepsChanged))
        await store.receive(\.progression.delegate.creatureAdvanced)
        #expect(store.state.pendingStageAdvances.map(\.index) == [1])
        #expect(store.state.simulation.activeStageTransition == nil)
        #expect(store.state.simulation.stageIndex == 0)
        #expect(await spy.stageAdvancedCount == 0)

        // Back: the bar sets off from where it was left, and the stage-up waits for its line.
        await store.send(.foregroundChanged(true))
        await store.receive(\.stepsBarLegStarted)
        try await Self.advanceLeg(of: store, clock: clock, from: 5_000, to: 8_000)
        await store.receive(\.stepsBarLegFinished)
        #expect(store.state.simulation.activeStageTransition == nil)
        await store.receive(\.stepsBarLegStarted)
        try await Self.advanceLeg(of: store, clock: clock, from: 8_000, to: 10_000)
        await store.receive(\.stepsBarLegFinished)
        await store.receive(\.simulation.stageAdvanced)
        #expect(store.state.pendingStageAdvances.isEmpty)
        #expect(store.state.simulation.stageIndex == 1)

        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)
        await store.receive(\.stepsBarLegStarted)
        try await Self.advanceLeg(of: store, clock: clock, from: 10_000, to: 15_000)
        await store.receive(\.stepsBarLegFinished)
        await store.finish()
        #expect(await spy.stageAdvancedCount == 1)
    }

    /// Health samples can be deleted, and the creature follows its bar down - and back up.
    /// But crossing memory only ever rises, so walking back up past a line the user has
    /// already watched owes nothing: the creature is drawn at the stage again as the bar
    /// passes the line, with no second stage-up and no second buzz.
    @Test("walking back up past a line already watched replays no stage-up")
    func roundTripReplaysNoStageUp() async {
        let steps = Shared<Int>(value: 12_000)
        let spy = SpyHapticsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeStepsShared: steps,
            hapticsService: spy,
            configureState: { $0.isSceneVisible = true }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.progression(.start))
        #expect(store.state.displayedStageIndex == 1)

        // Down below the first line: the bar travels straight down and the creature drops
        // with it when it arrives.
        steps.withLock { $0 = 8_000 }
        await store.send(.progression(.stepsChanged))
        await store.receive(\.stepsBarLegFinished)
        #expect(store.state.displayedStepDelta == 8_000.0)
        #expect(store.state.displayedStageIndex == 0)

        // And back up past it.
        steps.withLock { $0 = 12_000 }
        await store.send(.progression(.stepsChanged))
        await store.finish()
        await store.skipReceivedActions(strict: false)
        #expect(store.state.displayedStepDelta == 12_000.0)
        #expect(store.state.displayedStageIndex == 1)
        #expect(store.state.simulation.activeStageTransition == nil)
        #expect(await spy.stageAdvancedCount == 0)
    }

    /// The hold has to stop at the tank boundary, and this is the case `displayedTankID`
    /// exists for. A tank started - or restored - while nobody was looking is not a walk
    /// anybody is owed the sight of, so the drawn tank snaps to it rather than holding a
    /// number, a stage and a stage-up that belonged to a creature now in the gallery.
    @Test("a tank replaced while the bar was holding snaps rather than holding on")
    func replacedTankSnapsRatherThanHolding() async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeSteps: 12_000,
            configureState: { state in
                // What a hold looks like after the tank underneath it changed: a drawn tank
                // describing one that is no longer seated, and nobody watching.
                state.displayedStepDelta = 30_000
                state.displayedGrowthSegment = 3
                state.displayedStepsSegment = 3
                state.pendingStageAdvances = [ProgressionFeature.CreatureStageAdvance(
                    stage: GrowthStage(id: "mature", nameKey: "GrowthStage.Mature"),
                    index: 4
                )]
                state.displayedTankID = UUID(uuidString: "EEEE0000-0000-0000-0000-000000000009")!
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.reduceMotionChanged(true))

        #expect(store.state.displayedStepDelta == 12_000.0)
        #expect(store.state.displayedStageIndex == 1)
        #expect(store.state.displayedStepsSegment == 1)
        #expect(store.state.pendingStageAdvances.isEmpty)
        #expect(store.state.displayedTankID == Self.tankID)
        #expect(store.state.stepsBarTravel == nil)
        #expect(store.state.simulation.stageIndex == 1)
        await store.finish()
    }

    // MARK: - Pill taps

    /// The pill is the reminders screen's only door, so the two things asserted here are
    /// the two that matter - the tank presents the screen directly, and the tap is counted
    /// under an id of its own.
    @Test("remindersPillTapped presents the walk-reminders sheet; tracks tankPillRemindersTapped")
    func remindersPillPresentsReminders() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        #expect(store.state.walkReminders == nil)
        await store.send(.remindersPillTapped)
        // Seated with this feature's own schedule, not one the child built for itself:
        // the pill's count and the sheet's list are the same store, so they cannot
        // disagree about what the user has set.
        #expect(store.state.walkReminders?.reminders == store.state.reminderSchedule)

        await store.finish()
        let recorded = await recorder.commands
        // Two enabled of the three seeded, so the property can't be passing by
        // coincidence against either the total or an empty schedule.
        #expect(recorded == [.track(.init(
            id: .tankPillRemindersTapped,
            properties: [.enabledCount: .int(2)]
        ))])
    }

    /// The pill counts what will actually fire, not what is on the list. A schedule of
    /// three with all three switched off is a user who gets no reminders, and a pill
    /// reporting "3" to them would be worse than no pill at all.
    @Test("the reminders pill counts enabled reminders, not the whole schedule")
    func reminderPillCountsOnlyEnabled() {
        func count(_ schedule: [WalkReminder]) -> Int {
            TankFeature.State(
                currentTank: Shared(value: Self.activeTank()),
                lifetimeSteps: Shared(value: 0),
                lifetimeTanksStarted: Shared(value: 1),
                galleryRecords: Shared(value: []),
                daysActive: Shared(value: []),
                reminderSchedule: Shared(value: schedule)
            ).enabledReminderCount
        }

        let three = [
            WalkReminder(hour: 8, minute: 0, isEnabled: true),
            WalkReminder(hour: 12, minute: 30, isEnabled: true),
            WalkReminder(hour: 18, minute: 0, isEnabled: false),
        ]
        #expect(count(three) == 2)
        // Three on the list, none of them firing: the user gets no reminders, so the
        // pill must not report three at them.
        #expect(count(three.map { var r = $0; r.isEnabled = false; return r }) == 0)
        #expect(count([]) == 0)
    }

    /// The reminders sheet's denied card sends the user to iOS Settings, and they come
    /// back to a sheet that loaded once. The tank carries the foreground signal and owns
    /// the presentation, so the return is forwarded from here. (The Stats sheet had the
    /// same edge for steps until it became the Progress tab, which the app root re-probes
    /// instead.)
    @Test("returning to the foreground with the reminders sheet up asks it to re-read notification permission")
    func foregroundReturnRefreshesPresentedReminders() async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            configureState: {
                $0.walkReminders = WalkRemindersFeature.State(reminders: Shared(value: []))
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.foregroundChanged(true))
        await store.receive(\.walkReminders.presented.refreshAuthStatus)
        await store.finish()
    }

    /// Guarded on presence, because a presented action sent to a nil child is a
    /// runtime warning - which the test store reports as a failure. The sheet the return
    /// refreshes is not up here, so it may not be sent anything.
    @Test("returning to the foreground with no reminders sheet sends it nothing")
    func foregroundReturnWithoutRemindersIsQuiet() async {
        let store = Self.makeStore(currentTank: Self.activeTank())
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.foregroundChanged(true))
        await store.finish()
    }

    // MARK: - Steps-access connect prompt

    // `reduce(canReadSteps:)` is the parent's entry point, not an action - the
    // steps probe belongs to HealthSync and AppFeature pushes the answer down -
    // so these drive `State` directly. `store.state` is used only to build one
    // safely (the Shared slices are already bound by `makeStore`). The effect it
    // returns is the prompt's impression, which these discard; `AppFeatureTests`
    // runs it end to end.

    @Test("the steps connect prompt shows only on a running tank with no step access")
    func stepsConnectPromptVisibility() {
        var state = Self.makeStore(currentTank: Self.activeTank()).state

        // Optimistic default: nothing is shown before HealthSync's probe lands,
        // so the prompt can't flash on every launch.
        #expect(state.canReadSteps == true)
        #expect(state.showsStepsConnectPrompt == false)

        _ = state.reduce(canReadSteps: false)
        #expect(state.showsStepsConnectPrompt == true)

        // Back again, so the prompt can't be satisfied by a one-way latch: the
        // user grants access in Health and returns.
        _ = state.reduce(canReadSteps: true)
        #expect(state.showsStepsConnectPrompt == false)
    }

    @Test("a completed tank hides the prompt even with no step access - there is nothing left to gate")
    func stepsConnectPromptHiddenWhenCompleted() {
        var state = Self.makeStore(currentTank: Self.activeTank(completedAt: Self.fixedNow)).state

        _ = state.reduce(canReadSteps: false)
        // The AND-gate already closed, so no steps are owed and a warning here
        // would only contradict the celebration on screen.
        #expect(state.showsStepsConnectPrompt == false)
    }

    @Test("no tank hides the prompt - the empty state has no bar to explain")
    func stepsConnectPromptHiddenWhenEmpty() {
        var state = Self.makeStore(currentTank: nil).state

        _ = state.reduce(canReadSteps: false)
        #expect(state.showsStepsConnectPrompt == false)
    }

    @Test("connectAppleHealthTapped puts up the Health access guide and tracks tankConnectHealthTapped with the prompt's payload")
    func connectAppleHealthTapTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: Self.activeTank(), recorder: recorder)
        store.exhaustivity = .off(showSkippedAssertions: false)

        // iOS offers no in-app route to grant access once it is decided, so the tap
        // explains the switch in Settings rather than asking again.
        await store.send(.connectAppleHealthTapped)
        #expect(store.state.showsHealthAccessGuide == true)
        // A sheet over the tank, so nothing waiting for an uncovered tank plays behind it.
        #expect(store.state.isTankUncovered == false)

        await store.finish()
        let recorded = await recorder.commands
        // The same payload the impression carries, so the tap rate splits the way its
        // denominator does.
        #expect(recorded == [
            .track(.init(id: .tankConnectHealthTapped, properties: Self.stepsConnectPromptPayload)),
        ])
    }

    @Test("the Health access guide's Go to Settings takes it down and tracks tankHealthGuideSettingsTapped with the prompt's payload")
    func healthAccessGuideGoToSettingsTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: Self.activeTank(), recorder: recorder)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.connectAppleHealthTapped)
        await store.send(.healthAccessGuideGoToSettingsTapped)
        #expect(store.state.showsHealthAccessGuide == false)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(
            .track(.init(id: .tankHealthGuideSettingsTapped, properties: Self.stepsConnectPromptPayload))
        ))
    }

    /// The payload the connect prompt's impression and tap share, for `activeTank()` -
    /// started a day before `fixedNow`, so Day 2.
    private static var stepsConnectPromptPayload: [AnalyticsParameterId: AnalyticsValue] {
        [
            .tankId:      .string(tankID.uuidString),
            .tankOrdinal: .int(1),
            .dayNumber:   .int(2),
        ]
    }

    /// The ids of every tracked event, in order, for assertions about which events a report
    /// carried and in what sequence without restating `tank_viewed`'s whole payload.
    private static func trackedIDs(_ recorder: RecordingAnalyticsProvider) async -> [AnalyticsEventId] {
        let commands = await recorder.commands
        return commands.compactMap { command -> AnalyticsEventId? in
            guard case let .track(event) = command else { return nil }
            return event.id
        }
    }

    /// The answer's own arrival counts the prompt only when someone can see it. Every clause of
    /// the gate is load-bearing on its own, and each exclusion has a report that picks the
    /// prompt up later: the first activation for an owed report, a tab switch for another
    /// tab, and a sheet's close for the five sheets this feature presents over the tank.
    @Test("the connect prompt is in front only on a foregrounded, visible, uncovered tank with no report owed")
    func stepsConnectPromptInFrontGate() {
        var state = Self.makeStore(currentTank: Self.activeTank()).state
        _ = state.reduce(canReadSteps: false)
        state.isSceneVisible = true
        #expect(state.isStepsConnectPromptInFront)

        var backgrounded = state
        backgrounded.isForeground = false
        #expect(!backgrounded.isStepsConnectPromptInFront, "a pocketed phone sees nothing")

        var otherTab = state
        otherTab.isSceneVisible = false
        #expect(!otherTab.isStepsConnectPromptInFront, "another tab is on screen")

        var reportOwed = state
        reportOwed.launchReportOwed = true
        #expect(!reportOwed.isStepsConnectPromptInFront, "the owed report carries the prompt when it is delivered")

        var covered = state
        covered.paywall = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        #expect(!covered.isStepsConnectPromptInFront, "the sheet's close re-reports the tank, prompt included")

        var readable = state
        _ = readable.reduce(canReadSteps: true)
        #expect(!readable.isStepsConnectPromptInFront, "no prompt at all once steps are readable")
    }

    /// The case the old denominator could not see. Every report of the tank screen carries the
    /// prompt's impression while the prompt is drawn, and a tab switch stands in for all of
    /// them: they share one builder.
    @Test("a report of the tank carries the connect prompt's impression right after tank_viewed while the prompt is drawn")
    func tankReportCarriesThePromptImpression() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: Self.activeTank(), recorder: recorder) {
            _ = $0.reduce(canReadSteps: false)
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.tabReappeared)
        await store.finish()

        #expect(await Self.trackedIDs(recorder) == [.tankViewed, .tankConnectHealthViewed])
        #expect(await recorder.commands.last == .track(.init(
            id: .tankConnectHealthViewed,
            properties: Self.stepsConnectPromptPayload
        )))
    }

    /// Both ways the prompt is absent from a report: steps readable, and a completed tank,
    /// which hides the prompt whatever the access is. Neither may count an impression.
    @Test("a report of the tank carries no prompt impression when steps are readable or the tank is complete")
    func tankReportWithoutThePromptCountsNothing() async {
        let readableRecorder = RecordingAnalyticsProvider()
        let readable = Self.makeStore(currentTank: Self.activeTank(), recorder: readableRecorder)
        readable.exhaustivity = .off(showSkippedAssertions: false)
        await readable.send(.tabReappeared)
        await readable.finish()
        #expect(await Self.trackedIDs(readableRecorder) == [.tankViewed])

        let completedRecorder = RecordingAnalyticsProvider()
        let completed = Self.makeStore(
            currentTank: Self.activeTank(completedAt: Self.fixedNow),
            recorder: completedRecorder
        ) {
            _ = $0.reduce(canReadSteps: false)
        }
        completed.exhaustivity = .off(showSkippedAssertions: false)
        await completed.send(.tabReappeared)
        await completed.finish()
        #expect(await Self.trackedIDs(completedRecorder) == [.tankViewed])
    }

    /// The impression the access answer's arrival sends, and the re-check behind it: the send is
    /// a hop behind the push that raised it, and a prompt gone by then was never seen.
    @Test("stepsConnectPromptAppeared reports the prompt's impression, and nothing once the prompt is gone")
    func stepsConnectPromptAppearedTracksWhileShowing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: Self.activeTank(), recorder: recorder) {
            _ = $0.reduce(canReadSteps: false)
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.stepsConnectPromptAppeared)
        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .tankConnectHealthViewed, properties: Self.stepsConnectPromptPayload)),
        ])

        let goneRecorder = RecordingAnalyticsProvider()
        let gone = Self.makeStore(currentTank: Self.activeTank(), recorder: goneRecorder)
        gone.exhaustivity = .off(showSkippedAssertions: false)
        await gone.send(.stepsConnectPromptAppeared)
        await gone.finish()
        #expect(await goneRecorder.commands == [], "steps are readable, so there was no prompt to see")
    }

    // MARK: - Completed-tank "Start a new tank"

    @Test(
        "startNewTankTapped leaves navigation and tracking to the stack",
        arguments: [false, true]
    )
    func startNewTankIsHandledByTheStack(isPremium: Bool) async {
        let completed = Self.activeTank(completedAt: Self.fixedNow)
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: completed,
            entitlement: isPremium ? .lifetime : .notSubscribed,
            recorder: recorder
        )
        await store.send(.startNewTankTapped) {
            // Every Tank action refreshes the scene's rendering inputs, even when
            // navigation itself belongs to the parent stack.
            let journeys = BundledJourneyRepository()
            $0.simulation.reduce(
                tank: completed,
                growthSegment: $0.displayedGrowthSegment,
                stepsSegment: $0.displayedStepsSegment,
                journey: journeys.journey(id: completed.journeyID)
                    ?? journeys.defaultJourney(for: completed.companionSpecies.theme),
                reduceMotion: $0.reduceMotion
            )
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("completedRecord resolves the archived record by tankID once the tank is completed")
    func completedRecordResolvesByTankID() {
        let completed = Self.activeTank(completedAt: Self.fixedNow)
        let record = Self.galleryRecord(for: completed)
        let other = Self.galleryRecord(
            for: Self.activeTank(completedAt: Self.fixedNow),
            id: UUID(uuidString: "DD000000-0000-0000-0000-0000000000FF")!,
            tankID: UUID(uuidString: "BB000000-0000-0000-0000-0000000000FF")!
        )
        let state = TankFeature.State(
            currentTank: Shared(value: completed),
            lifetimeSteps: Shared(value: 0),
            lifetimeTanksStarted: Shared(value: 1),
            galleryRecords: Shared(value: [other, record]),
            daysActive: Shared(value: [])
        )
        #expect(state.completedRecord == record)

        let activeState = TankFeature.State(
            currentTank: Shared(value: Self.activeTank()),
            lifetimeSteps: Shared(value: 0),
            lifetimeTanksStarted: Shared(value: 1),
            galleryRecords: Shared(value: [record]),
            daysActive: Shared(value: [])
        )
        #expect(activeState.completedRecord == nil)
    }

    @Test("shareCompletionTapped on a completed tank → shares the matured creature portrait; tracks tankCompletionShareTapped")
    func shareCompletionSharesMaturePortrait() async {
        let completed = Self.activeTank(
            journeyID: BundledJourneyRepository.JourneyID.freshwaterDrift,
            completedAt: Self.fixedNow
        )
        // 6 days rather than the fixture default of 1, so the assertion can't
        // pass on a coincidence with a hardcoded 1.
        let record = Self.galleryRecord(for: completed, daysToComplete: 6)
        let sharer = RecordingSharingService()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: completed,
            lifetimeTanksStarted: 1,
            galleryRecords: [record],
            sharingService: sharer,
            recorder: recorder
        )
        // pushSimulationInputs mutates `state.simulation` after every action;
        // this test asserts the share request + analytics, not render inputs.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.shareCompletionTapped)

        await store.finish()
        let matureIndex = max(0, record.species.growthStages.count - 1)
        // The card's water is the journey's TERMINAL keyframe: a completed tank
        // is shared as the scene its creature matured in, never the one it
        // hatched in. Resolved here from the same bundled catalog the reducer
        // reads, so a wiring change that dropped the scene fails this.
        let expectedScene = JourneyScene(
            journey: BundledJourneyRepository().journey(
                id: BundledJourneyRepository.JourneyID.freshwaterDrift
            )!,
            progress: 1
        )
        #expect(
            await sharer.shared
                == [.creaturePortrait(record, stageIndex: matureIndex, scene: expectedScene)]
        )
        // Journey + days-to-complete are what the trophy is OF: the scene it
        // was raised in and how long it took. No stage - an archived creature is
        // terminal by definition.
        #expect(await recorder.commands == [
            .track(.init(
                id: .tankCompletionShareTapped,
                properties: [
                    .tankId:         .string(record.tankID.uuidString),
                    .speciesId:      .string(record.species.id),
                    .theme:          .string(record.theme.analyticsName),
                    .tankOrdinal:    .int(record.tankOrdinal),
                    .journeyId:      .string(BundledJourneyRepository.JourneyID.freshwaterDrift),
                    .daysToComplete: .int(6),
                ]
            )),
        ])
    }

    @Test("shareCompletionTapped still shares (a tank-derived record) when the archived record isn't in galleryRecords")
    func shareCompletionFallsBackToTankDerivedRecord() async {
        let completed = Self.activeTank(
            journeyID: BundledJourneyRepository.JourneyID.freshwaterDrift,
            completedAt: Self.fixedNow
        )
        let sharer = RecordingSharingService()
        let recorder = RecordingAnalyticsProvider()
        // No archived record for this tank — mirrors DEBUG's in-memory gallery
        // resetting to its seed on relaunch while the completed tank persists.
        let store = Self.makeStore(
            currentTank: completed,
            lifetimeTanksStarted: 1,
            galleryRecords: [],
            sharingService: sharer,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        // Precondition: the archived record is unresolvable, so the old
        // `completedRecord` guard would have made Share a silent no-op.
        #expect(store.state.completedRecord == nil)

        await store.send(.shareCompletionTapped)
        await store.finish()

        let shared = await sharer.shared
        #expect(shared.count == 1)
        guard case let .creaturePortrait(record, stageIndex, scene) = shared.first else {
            Issue.record("expected a creaturePortrait share")
            return
        }
        #expect(record.tankID == completed.id)
        #expect(record.creatureName == completed.companionName)
        #expect(record.species == completed.companionSpecies)
        #expect(stageIndex == completed.companionSpecies.growthStages.count - 1)
        // The scene survives the record fallback: it is resolved off the tank's
        // own journey id, which the derived record carries.
        #expect(scene?.journeyID == BundledJourneyRepository.JourneyID.freshwaterDrift)
        #expect(scene?.progress == 1)
        // Analytics fires off the same derived record - including the two
        // fields the fallback has to synthesise: the journey copied off the tank
        // and a days-to-complete measured from its `startedAt` (a day before
        // `fixedNow`, so 2).
        #expect(await recorder.commands == [
            .track(.init(
                id: .tankCompletionShareTapped,
                properties: [
                    .tankId:         .string(completed.id.uuidString),
                    .speciesId:      .string(completed.companionSpecies.id),
                    .theme:          .string(completed.companionSpecies.theme.analyticsName),
                    .tankOrdinal:    .int(completed.tankOrdinal),
                    .journeyId:      .string(BundledJourneyRepository.JourneyID.freshwaterDrift),
                    .daysToComplete: .int(2),
                ]
            )),
        ])
    }

    @Test("completedSceneAppeared on a completed tank replays the bloom and starts the cancellable celebration beat")
    func completedSceneAppearedReplaysBloom() async {
        let completed = Self.activeTank(completedAt: Self.fixedNow)
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: completed,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.completedSceneAppeared)
        await store.receive(\.simulation.completionBloom)
        #expect(store.state.simulation.activeStageTransition != nil)

        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)
        #expect(store.state.simulation.activeStageTransition == nil)

        // `.completionBloom` on a completed tank also started the periodic
        // celebration-beat loop. Turn Reduce Motion on, then let the next
        // beat tick fire — the beat handler self-cancels the loop under RM,
        // so the test can finish with no effect left in flight.
        await store.send(.reduceMotionChanged(true))
        await clock.advance(
            by: .seconds(CreatureSimulationFeature.celebrationBeatInterval)
        )
        await store.receive(\.simulation.celebrationBeat)
        await store.finish()
        #expect(store.state.simulation.activeReaction == nil)
    }

    @Test("completedSceneAppeared on an in-progress tank is a no-op (no bloom)")
    func completedSceneAppearedNoOpWhenActive() async {
        let store = Self.makeStore(currentTank: Self.activeTank())
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.completedSceneAppeared)
        // Tank not completed → guarded `.none`, no simulation effect.
        #expect(store.state.simulation.activeStageTransition == nil)
    }

    @Test("the archival event says what the finished tank WAS — theme, species, journey, and how long it took")
    func tankArchivedCarriesWhatCompleted() async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeTanksStarted: 2,  // not the first tank → no review-prompt effect
            now: Self.fixedNow,
            continuousClock: clock,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.delegate(.tankCompleted)))
        await store.receive(\.simulation.completionBloom)
        await store.receive(\.delegate.tankCompleted)
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)
        // Same wind-down as the neighbouring completion test: Reduce Motion on,
        // then one tick so the celebration-beat loop self-cancels and the store
        // finishes with nothing in flight.
        await store.send(.reduceMotionChanged(true))
        await clock.advance(
            by: .seconds(CreatureSimulationFeature.celebrationBeatInterval)
        )
        await store.receive(\.simulation.celebrationBeat)
        await store.finish()

        // Without theme / species / days-to-complete on this event, "does
        // completion rate differ by biome?" and "do tanks really take the
        // modelled 5 / 7.5 / 10 days?" are both unanswerable — the tank is
        // gone from `currentTank` by the time anything else could say.
        // `days_to_complete` is 2 because `activeTank()` started a day before
        // `fixedNow`, and it is computed here rather than read off the
        // archived record, which this pass hasn't written yet.
        #expect(await recorder.commands.contains(.track(.init(
            id: .tankArchivedToGallery,
            properties: [
                .tankId:         .string(Self.tankID.uuidString),
                .tankOrdinal:    .int(1),
                .theme:          .string(SpeciesTheme.freshwater.analyticsName),
                .speciesId:      .string("goldfish"),
                .journeyId:      .string(Self.activeTank().journeyID),
                .daysToComplete: .int(2),
            ]
        ))))
    }

    @Test("tank_created fires once the tank exists, carrying the id it was actually given, and brings the view event with it")
    func tankCreatedFiresAfterCreationWithRealID() async throws {
        let newTankID = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000002")!
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: nil,
            lifetimeTanksStarted: 0,
            now: Self.fixedNow,
            uuid: UUIDGenerator { newTankID },
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        let freshwaterDrift = BundledJourneyRepository().defaultJourney(for: .freshwater)
        await store.send(.newTankConfirmed(
            theme: .freshwater,
            journey: freshwaterDrift,
            species: Self.goldfish,
            name: "Goldie",
            variantID: nil
        ))
        await store.finish()

        // Tracked on `.delegate(.tankStarted)`, not on `.newTankConfirmed`:
        // the analytics closure runs ahead of the reducer, so on the confirm
        // action the tank does not exist yet — and its id can't be borrowed
        // from the `uuid` dependency either, since drawing one there would
        // consume the value the tank itself is about to take. Asserting the
        // REAL id here is what would catch that regression.
        let recorded = await recorder.commands
        try #require(recorded.count == 2)
        #expect(recorded[0] == .track(.init(
            id: .tankCreated,
            properties: [
                .tankId:      .string(newTankID.uuidString),
                .theme:       .string(SpeciesTheme.freshwater.analyticsName),
                .speciesId:   .string("goldfish"),
                .journeyId:   .string(freshwaterDrift.id),
                .tankOrdinal: .int(1),
                // The new-tank funnel's last step, split by tier like every step before it.
                .isPremium:   .bool(false),
            ]
        )))

        // The view event pairing with the `screen(.tank)` the navigation stack announces on
        // the confirm, and it is on this delegate for the same reason `tank_created` is: on
        // `.newTankConfirmed` the tank does not exist, so a payload built there would
        // describe the previous creature or none at all. Asserting the NEW id is what would
        // catch a move back to the earlier action - the payload would still be well-formed,
        // just about the wrong tank.
        if case let .track(event) = recorded[1] {
            #expect(event.id == .tankViewed)
            #expect(event.properties[.tankId] == .string(newTankID.uuidString))
            #expect(event.properties[.speciesId] == .string("goldfish"))
            #expect(event.properties[.creatureStageIndex] == .int(0))
        } else {
            Issue.record("expected tank_viewed after tank_created, got \(recorded[1])")
        }
    }

    @Test("progression.tankCompleted archives the tank and fires the celebratory haptic + in-scene bloom")
    func tankCompletedFiresHapticAndBloom() async {
        let spy = SpyHapticsService()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeTanksStarted: 2,  // not the first tank → no review-prompt effect
            // Archival's daily-effort effect reads per-day steps; the in-memory
            // mock returns [] rather than Issue.record-ing.
            hapticsService: spy,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.delegate(.tankCompleted)))

        // Auto-archived at the completion instant.
        #expect(store.state.galleryRecords.count == 1)
        #expect(store.state.currentTank?.completedAt != nil)

        await store.receive(\.simulation.completionBloom)
        await store.receive(\.delegate.tankCompleted)

        // Bloom stage-transition timer clears.
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)

        // The completed tank also started the periodic celebration-beat
        // loop; turn Reduce Motion on and let the next tick self-cancel it
        // so the store finishes with nothing in flight.
        await store.send(.reduceMotionChanged(true))
        await clock.advance(
            by: .seconds(CreatureSimulationFeature.celebrationBeatInterval)
        )
        await store.receive(\.simulation.celebrationBeat)
        await store.finish()

        // The payoff buzz fired exactly once, at the completion moment.
        #expect(await spy.celebrateCount == 1)
        // The archival breakdown effect froze a non-empty per-day series onto
        // the just-archived record (the patch lands during finish()).
        #expect(store.state.galleryRecords.first?.dailyEffort.isEmpty == false)
    }

    @Test("assembleDailyEffort maps per-day steps in day order")
    func assembleDailyEffortMapsSteps() {
        let d1 = DayKey(year: 2026, month: 6, day: 1)
        let d2 = DayKey(year: 2026, month: 6, day: 2)
        let d3 = DayKey(year: 2026, month: 6, day: 3)
        let steps = [
            DayCount(day: d1, count: 5_000),
            DayCount(day: d2, count: 12_000),
            DayCount(day: d3, count: 8_000),
        ]

        #expect(TankFeature.assembleDailyEffort(steps: steps) == [
            DayEffort(steps: 5_000),
            DayEffort(steps: 12_000),
            DayEffort(steps: 8_000),
        ])
    }

    @Test("completing a tank with sound on switches the ambient loop to the celebration cue")
    func tankCompletedSwitchesAudioToCelebration() async {
        let active = Self.activeTank()
        let audio = RecordingAmbientAudioService()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: active,
            lifetimeTanksStarted: 2,  // not the first tank → no review-prompt effect
            soundEnabled: true,
            hapticsService: SpyHapticsService(),
            ambientAudioService: audio,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Becoming visible starts the active journey's loop.
        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
            $0.audioJourneyID = active.journeyID
            $0.ambientAudioSequence = 1
        }

        // Completion flips the loop to the celebration cue — the journey id is
        // unchanged at completion, so the reducer-level switch in the
        // tankCompleted handler is the only thing that does it.
        await store.send(.progression(.delegate(.tankCompleted))) {
            $0.audioJourneyID = AmbientAudioID.tankComplete
            $0.ambientAudioSequence = 2
        }

        // Settle the completion bloom + celebration-beat loop (their own
        // behavior is asserted in tankCompletedFiresHapticAndBloom; here we
        // only care about the audio switch).
        await store.receive(\.simulation.completionBloom)
        await store.receive(\.delegate.tankCompleted)
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)
        await store.send(.reduceMotionChanged(true))
        await clock.advance(by: .seconds(CreatureSimulationFeature.celebrationBeatInterval))
        await store.receive(\.simulation.celebrationBeat)
        await store.finish()

        #expect(await audio.calls == [
            .play(journeyID: active.journeyID),
            .play(journeyID: AmbientAudioID.tankComplete),
        ])
    }

    /// The reported bug: open the app onto a tank whose bars are BOTH already full, watch it
    /// complete on its own, and the celebration screen arrives over the journey loop - fixed only
    /// by relaunching. This drives that exact path: the scene becomes visible on an unarchived
    /// tank (journey loop starts), then `onLoad` runs Progression's launch reconcile, which
    /// finds both bars terminal and archives it.
    ///
    /// It is the sibling of the test above through the OTHER completion door - `tankCompleted` is
    /// the live one, `tankCompletedOnLaunch` the reconciled one - and it exists to say where the
    /// fault is NOT. The reducer decides correctly here, and in every other ordering of the launch
    /// events too (the reconcile before the scene appears, the app inactive on the first frame, a
    /// step delivery landing later): whichever way they interleave, the last thing the reducer
    /// asks for is the celebration loop. So a reducer that decides right is not sufficient, which
    /// is what the next test is about.
    @Test("a tank reconciled at launch also asks for the celebration loop")
    func tankCompletedOnLaunchSwitchesAudioToCelebration() async {
        let active = Self.activeTank(journeyID: BundledJourneyRepository.JourneyID.freshwaterDrift)
        let audio = RecordingAmbientAudioService()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: active,
            // The bar terminal on the first frame - 40,000 of the tank-#1 step budget - on a
            // tank that was never archived. The state a user opens the app into when the bar
            // filled while it was closed.
            lifetimeSteps: 40_000,
            lifetimeTanksStarted: 2,  // not the first tank → no review-prompt effect
            soundEnabled: true,
            hapticsService: SpyHapticsService(),
            ambientAudioService: audio,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        // The view appears first (`.onAppear` precedes the `.task`-backed `.onLoad`), so the
        // journey loop is the one playing when the reconcile lands - which is what makes the
        // switch, rather than a single fresh start, the thing under test.
        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
            $0.audioJourneyID = active.journeyID
            $0.ambientAudioSequence = 1
        }
        await store.send(.onLoad)

        await Self.settleCompletion(store: store, clock: clock)

        #expect(store.state.currentTank?.isCompleted == true)
        #expect(store.state.audioJourneyID == AmbientAudioID.tankComplete)
        #expect(store.state.ambientAudioSequence == 2)
        #expect(await audio.calls == [
            .play(journeyID: active.journeyID),
            .play(journeyID: AmbientAudioID.tankComplete),
        ])
    }

    /// The regression for the reported bug, and the reason `ambientAudioSequence` exists.
    ///
    /// Completing a tank leaves TWO ambient commands in flight - play the journey loop, then play
    /// the celebration loop over it - carried by two SEPARATE `Effect.run` tasks raised in two
    /// separate reducer turns. Nothing outside the service's own contract decides which of them
    /// reaches the engine first: they are unstructured tasks handing work to an actor, and Swift
    /// guarantees no ordering between them. The real service makes the window wide, because `play`
    /// decodes ~900 KB of AAC before it starts a loop.
    ///
    /// Landed in the other order, the engine used to end up looping the JOURNEY on the celebration
    /// screen - and stay there, because `updateAmbientAudio` guards on `state.audioJourneyID`,
    /// which already read `tank-complete`, so every later lifecycle tick decided there was nothing
    /// to do. Only a relaunch cleared it, an already-archived tank issuing one command and having
    /// nothing to race. That was the reported symptom exactly, restart included.
    ///
    /// So the invariant is not "the reducer asks for the right loop" - the test above shows it did
    /// that even while the bug was live - it is **the engine ends up on the right loop, whichever
    /// order the commands land in**. The assertion on `commands` is what keeps the failure
    /// readable: it proves the reducer still issued both, so a red line below it can only mean the
    /// ordering broke.
    @Test("the celebration loop wins however the two commands land")
    func celebrationLoopWinsWhicheverOrderTheCommandsLand() async {
        let active = Self.activeTank(journeyID: BundledJourneyRepository.JourneyID.freshwaterDrift)
        let audio = QueuedAmbientAudioService()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: active,
            lifetimeTanksStarted: 2,
            soundEnabled: true,
            hapticsService: SpyHapticsService(),
            ambientAudioService: audio,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        await store.send(.progression(.delegate(.tankCompleted)))

        await Self.settleCompletion(store: store, clock: clock)

        // The reducer's half of the contract, unchanged: it asked for the journey loop, then for
        // the celebration loop. If this line ever fails, the diagnosis below it is the wrong one.
        // Typed rather than inline, because `commands` is `[String?]` and a bare array literal of
        // non-optionals is a different type to the comparison.
        let issued = await audio.commands
        let expectedIssue: [String?] = [active.journeyID, AmbientAudioID.tankComplete]
        #expect(issued == expectedIssue)

        // Both commands are in flight at once; let them reach the engine last-first - the order
        // that used to leave the journey loop playing under the celebration screen.
        await audio.landLastFirst()
        let sounding = await audio.nowPlaying
        #expect(sounding == AmbientAudioID.tankComplete,
                "the celebration screen is up, but the engine is looping \(sounding ?? "nothing")")
    }

    /// Runs the completion tail - bloom, parent broadcast, stage transition, one celebration beat -
    /// so `store.finish()` can drain. Its behaviour is asserted in `tankCompletedFiresHapticAndBloom`;
    /// the audio tests only need it settled. `reduceMotionChanged(true)` is what stops the beat
    /// from repeating forever.
    /// Advances the test clock across the leg of the steps bar's travel that is in flight,
    /// timed exactly as the reducer timed it.
    ///
    /// Read off the travel's own pace rather than recomputed from the constants, because a
    /// leg's duration is a pace times a distance and the pace is a division: recomputed
    /// another way it can disagree in the last bit, and a clock advanced a hair short of the
    /// leg's sleep leaves the leg unfinished and the test waiting on an action that never
    /// comes. Call it right after receiving the leg's `stepsBarLegStarted`, so the pace it
    /// reads is the one that leg set off at: the travel paces every leg afresh.
    fileprivate static func advanceLeg(
        of store: TestStoreOf<TankFeature>,
        clock: TestClock<Duration>,
        from: Double,
        to: Double
    ) async throws {
        let travel = try #require(store.state.stepsBarTravel)
        await clock.advance(by: .seconds(travel.legDuration(from: from, to: to)))
    }

    fileprivate static func settleCompletion(store: TestStoreOf<TankFeature>, clock: TestClock<Duration>) async {
        await store.receive(\.simulation.completionBloom)
        await store.receive(\.delegate.tankCompleted)
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)
        await store.send(.reduceMotionChanged(true))
        await clock.advance(by: .seconds(CreatureSimulationFeature.celebrationBeatInterval))
        await store.receive(\.simulation.celebrationBeat)
        await store.finish()
    }

    // MARK: - Completion archival

    /// The tank-completion push is gone (it could only fire from a backgrounded
    /// process, and the case it existed for - a tank finishing while the app is
    /// dead - is the one iOS is least willing to relaunch for), so the three tests
    /// that lived here asserting when it fired went with it. What is still worth
    /// pinning is the launch-reconcile path: a distinct action that has to archive
    /// the same way the live completion does.
    @Test("a launch-reconciled completion archives the tank")
    func tankCompletedOnLaunchArchives() async {
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeTanksStarted: 2,  // not the first tank → no review-prompt effect
            hapticsService: SpyHapticsService(),
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.delegate(.tankCompletedOnLaunch)))

        // Settle the bloom stage-transition timer + periodic celebration beat so
        // store.finish() ends with nothing in flight (same dance as the haptic test).
        await clock.advance(by: StageTransition.duration)
        await store.send(.reduceMotionChanged(true))
        await clock.advance(by: .seconds(CreatureSimulationFeature.celebrationBeatInterval))
        await store.finish()

        #expect(store.state.galleryRecords.count == 1)
        #expect(store.state.currentTank?.completedAt != nil)
    }

    // MARK: - Reaction sound effects

    @Test("a creature reaction plays its one-shot effect when the scene is audible")
    func reactionPlaysSoundEffectWhenAudible() async throws {
        let active = Self.activeTank()
        let sfx = RecordingSoundEffectService()
        let store = Self.makeStore(
            currentTank: active,
            soundEnabled: true,
            // Recording (not the default Inert) so the ambient `play` that
            // becoming-visible kicks off completes instead of suspending forever.
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Sound on + visible + foregrounded (default) = the scene is audible.
        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
            $0.audioJourneyID = active.journeyID
        }
        // A double tap picks a reaction (from the store's seeded generator) and
        // flips `simulation.activeReaction`, which the Tank `onChange` hook turns
        // into a one-shot play of that reaction's own cue.
        await store.send(.simulation(.creatureDoubleTapped))
        let reaction = try #require(store.state.simulation.activeReaction)
        await store.finish()

        #expect(await sfx.calls == [.play(name: reaction.soundEffectName)])
    }

    @Test("a creature reaction is silent when sound is off")
    func reactionSilentWhenSoundOff() async {
        let active = Self.activeTank()
        let sfx = RecordingSoundEffectService()
        let store = Self.makeStore(
            currentTank: active,
            soundEnabled: false,
            soundEffectService: sfx
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Visible + foregrounded, but sound is off → the gate suppresses it (and
        // sound-off means no ambient `play` fires, so the default Inert ambient
        // service is never touched).
        await store.send(.sceneVisibilityChanged(true)) { $0.isSceneVisible = true }
        await store.send(.simulation(.creatureDoubleTapped))
        await store.finish()

        #expect(await sfx.calls == [])
    }

    // MARK: - Stage-transition sound effect

    @Test("a growth-stage transition with sound on plays the stage-up cue")
    func stageTransitionPlaysStageUp() async {
        let active = Self.activeTank()
        let sfx = RecordingSoundEffectService()
        let store = Self.makeStore(
            currentTank: active,
            soundEnabled: true,
            // Recording so the ambient `play` from becoming visible completes.
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
            $0.audioJourneyID = active.journeyID
        }
        // A growth-stage advance flips `activeStageTransition` non-nil, which the
        // Tank hook turns into the one-shot stage-up flourish. (The default
        // ImmediateClock fires the transition timer right away and clears it, but
        // the nil->non-nil edge already played the cue.)
        await store.send(.simulation(.stageAdvanced(stage: Self.goldfish.growthStages[1], index: 1)))
        await store.finish()

        #expect(await sfx.calls == [.play(name: "stage-up")])
    }

    // MARK: - Thunder (one-shot, scheduled against the lightning)

    /// Pins the reducer's wall clock to the weather epoch, so `elapsed` is a
    /// known number and the strike schedule under test is the real one.
    ///
    /// `WeatherClock.epoch` is a process-wide `static let` on purpose - the
    /// picture owns the clock and the audio is scheduled against it, because
    /// sound is off by default and a visual that phased off audio would have
    /// nothing to read. Rather than make it injectable for the tests' benefit,
    /// the tests meet it where it is.
    private static func stormNow(elapsed: Double) -> Date {
        WeatherClock.epoch.addingTimeInterval(elapsed)
    }

    private static func seedThunderstorm(_ state: inout TankFeature.State) {
        state.$weatherEnabled.withLock { $0 = true }
        state.locationAuthorization = .allowed
        state.forecast = TankForecast(
            fetchedAt: stormNow(elapsed: 0),
            condition: .thunderstorm,
            temperature: .init(value: 18, unit: .celsius),
            sunrise: nil,
            sunset: nil,
            isDaylight: true,
            hours: [],
            attribution: .init(legalURL: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!)
        )
    }

    @Test("a storm tank with sound on fires the scheduled cue at strike + lag")
    func thunderFiresOnTheStrikeSchedule() async {
        let clock = TestClock()
        let sfx = RecordingSoundEffectService()
        let strike = StormFlashView.nextStrike(after: 0)
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            soundEnabled: true,
            now: Self.stormNow(elapsed: 0),
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx,
            continuousClock: clock,
            configureState: Self.seedThunderstorm
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.isThunderAudible)

        // Nothing yet: the strike is still ahead.
        await clock.advance(by: .seconds(strike.time + ThunderCue.lag - 0.05))
        #expect(await sfx.calls.isEmpty)

        // Crossing strike + lag sounds that slot's cue, and only that one.
        await clock.advance(by: .seconds(0.05))
        #expect(await sfx.calls == [.play(name: strike.cue.soundEffectName)])

        await store.send(.sceneVisibilityChanged(false))
        await store.finish()
    }

    @Test("thunder keeps rolling: the next strike sounds its own cue")
    func thunderContinuesToTheFollowingStrike() async {
        let clock = TestClock()
        let sfx = RecordingSoundEffectService()
        let first = StormFlashView.nextStrike(after: 0)
        let second = StormFlashView.nextStrike(after: first.time)
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            soundEnabled: true,
            now: Self.stormNow(elapsed: 0),
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx,
            continuousClock: clock,
            configureState: Self.seedThunderstorm
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.sceneVisibilityChanged(true))

        // The reducer's `date` is frozen at the epoch, so each wait is measured
        // from elapsed 0 - the cursor is what advances, not the clock's origin.
        await clock.advance(by: .seconds(first.time + ThunderCue.lag))
        await clock.advance(by: .seconds(second.time + ThunderCue.lag))
        #expect(
            await sfx.calls == [
                .play(name: first.cue.soundEffectName),
                .play(name: second.cue.soundEffectName),
            ]
        )

        await store.send(.sceneVisibilityChanged(false))
        await store.finish()
    }

    @Test("a tank without a storm never schedules thunder")
    func noThunderWithoutAStorm() async {
        let clock = TestClock()
        let sfx = RecordingSoundEffectService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(
                journeyID: BundledJourneyRepository.JourneyID.freshwaterDrift
            ),
            soundEnabled: true,
            now: Self.stormNow(elapsed: 0),
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        #expect(!store.state.isThunderAudible)
        await clock.advance(by: .seconds(120))
        #expect(await sfx.calls.isEmpty)

        // The tank is still on screen, so the chrome's midnight refresh is armed and
        // sleeping on this clock. Take the screen away so it cancels and `finish()` has
        // nothing left to drain - `backgroundingCancelsThunder` and
        // `completedTankSilencesThunder` need no such line because the state each of
        // them ends in already closes that gate.
        await store.send(.sceneVisibilityChanged(false))
        await store.finish()
    }

    /// The backdrop suppresses the whole weather layer under Reduce Motion, so
    /// there is no flash to answer. Thunder with no lightning is worse than the
    /// silent lightning this change set out to fix.
    @Test("Reduce Motion silences thunder, because it also removes the flash")
    func reduceMotionSilencesThunder() async {
        let clock = TestClock()
        let sfx = RecordingSoundEffectService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            soundEnabled: true,
            now: Self.stormNow(elapsed: 0),
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx,
            continuousClock: clock,
            configureState: Self.seedThunderstorm
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.isThunderAudible)

        await store.send(.reduceMotionChanged(true))
        #expect(!store.state.isThunderAudible)
        await clock.advance(by: .seconds(120))
        #expect(await sfx.calls.isEmpty)

        // The tank is still on screen, so the chrome's midnight refresh is armed and
        // sleeping on this clock. Take the screen away so it cancels and `finish()` has
        // nothing left to drain - `backgroundingCancelsThunder` and
        // `completedTankSilencesThunder` need no such line because the state each of
        // them ends in already closes that gate.
        await store.send(.sceneVisibilityChanged(false))
        await store.finish()
    }

    @Test("backgrounding cancels the scheduler rather than leaving it sleeping")
    func backgroundingCancelsThunder() async {
        let clock = TestClock()
        let sfx = RecordingSoundEffectService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            soundEnabled: true,
            now: Self.stormNow(elapsed: 0),
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx,
            continuousClock: clock,
            configureState: Self.seedThunderstorm
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.isThunderAudible)
        await store.send(.foregroundChanged(false))
        #expect(!store.state.isThunderAudible)
        await clock.advance(by: .seconds(120))
        #expect(await sfx.calls.isEmpty)
        await store.finish()
    }

    @Test("turning sound off silences thunder with the bed it belongs to")
    func soundToggleSilencesThunder() async {
        let clock = TestClock()
        let sfx = RecordingSoundEffectService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            soundEnabled: true,
            now: Self.stormNow(elapsed: 0),
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx,
            continuousClock: clock,
            configureState: Self.seedThunderstorm
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.isThunderAudible)
        await store.send(.soundToggled)
        #expect(!store.state.isThunderAudible)
        await clock.advance(by: .seconds(120))
        #expect(await sfx.calls.isEmpty)

        // The tank is still on screen, so the chrome's midnight refresh is armed and
        // sleeping on this clock. Take the screen away so it cancels and `finish()` has
        // nothing left to drain - `backgroundingCancelsThunder` and
        // `completedTankSilencesThunder` need no such line because the state each of
        // them ends in already closes that gate.
        await store.send(.sceneVisibilityChanged(false))
        await store.finish()
    }

    /// Completing the tank leaves the weather sky and switches to the
    /// celebration loop. Any scheduled thunder has to stop at that transition.
    ///
    /// Completed through the real archive action, because the scheduler is
    /// cancelled by a change handler that only sees a transition happening inside
    /// an action - which is where completion happens in the app. Marking the tank
    /// complete from outside, as this used to, made `isThunderAudible` false before
    /// any action ran, so no transition was seen and the loop kept playing.
    @Test("a completed tank stops thunder, leaving the celebration loop the screen")
    func completedTankSilencesThunder() async {
        let clock = TestClock()
        let sfx = RecordingSoundEffectService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeTanksStarted: 2,  // not the first tank → no review-prompt effect
            soundEnabled: true,
            now: Self.stormNow(elapsed: 0),
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx,
            continuousClock: clock,
            configureState: Self.seedThunderstorm
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.isThunderAudible)

        await store.send(.progression(.delegate(.tankCompleted)))
        #expect(!store.state.isThunderAudible)
        await clock.advance(by: .seconds(120))
        // Thunder cues only: the completion bloom plays its own stage-up sound here.
        let thunderCues = ThunderCue.allCases.map {
            RecordingSoundEffectService.Call.play(name: $0.soundEffectName)
        }
        let calls = await sfx.calls
        #expect(!calls.contains { thunderCues.contains($0) })

        // Stops the celebration beat repeating, so `finish()` can drain.
        await store.send(.reduceMotionChanged(true))
        await clock.advance(by: .seconds(CreatureSimulationFeature.celebrationBeatInterval))
        await store.finish()
    }

    // MARK: - Ambient audio lifecycle

    @Test("becoming visible while foregrounded with a tank plays that journey's loops")
    func ambientPlaysWhenVisibleAndForeground() async {
        let active = Self.activeTank()
        let audio = RecordingAmbientAudioService()
        let store = Self.makeStore(currentTank: active, soundEnabled: true, ambientAudioService: audio)
        // First action with a tank populates state.simulation via the
        // pushSimulationInputs wrapper; that diff is covered in
        // CreatureSimulationFeatureTests, so we assert only the audio contract.
        store.exhaustivity = .off(showSkippedAssertions: false)

        // isForeground defaults true, so becoming the visible tab is enough.
        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
            $0.audioJourneyID = active.journeyID
            $0.ambientAudioSequence = 1
        }
        await store.finish()
        #expect(await audio.calls == [.play(journeyID: active.journeyID)])
    }

    @Test("enabling sound from outside the scene starts the loop on reevaluate")
    func ambientStartsWhenSoundEnabledExternally() async {
        let active = Self.activeTank()
        let audio = RecordingAmbientAudioService()
        let store = Self.makeStore(currentTank: active, soundEnabled: false, ambientAudioService: audio)
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Visible + foregrounded, but sound is off → nothing plays yet.
        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.audioJourneyID == nil)

        // Sound enabled from OUTSIDE the tank (the Settings toggle writes the same
        // shared key without routing through `.soundToggled`). The view's
        // onChange(soundEnabled) bridges that to a reevaluate — which must start
        // the loop. Regression: there was previously no such reevaluate, so the
        // loop stayed silent until the in-scene speaker was toggled off then on.
        store.state.$soundEnabled.withLock { $0 = true }
        await store.send(.ambientAudioReevaluate)
        await store.finish()

        #expect(await audio.calls == [.play(journeyID: active.journeyID)])
    }

    @Test("backgrounding the app stops the ambient loops")
    func ambientStopsOnBackground() async {
        let active = Self.activeTank()
        let audio = RecordingAmbientAudioService()
        let store = Self.makeStore(currentTank: active, soundEnabled: true, ambientAudioService: audio)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
            $0.audioJourneyID = active.journeyID
            $0.ambientAudioSequence = 1
        }
        await store.send(.foregroundChanged(false)) {
            $0.isForeground = false
            $0.audioJourneyID = nil
            $0.ambientAudioSequence = 2
        }
        await store.finish()
        #expect(await audio.calls == [.play(journeyID: active.journeyID), .stop])
    }

    @Test("leaving the Home tab stops the ambient loops")
    func ambientStopsOnDisappear() async {
        let active = Self.activeTank()
        let audio = RecordingAmbientAudioService()
        let store = Self.makeStore(currentTank: active, soundEnabled: true, ambientAudioService: audio)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
            $0.audioJourneyID = active.journeyID
            $0.ambientAudioSequence = 1
        }
        await store.send(.sceneVisibilityChanged(false)) {
            $0.isSceneVisible = false
            $0.audioJourneyID = nil
            $0.ambientAudioSequence = 2
        }
        await store.finish()
        #expect(await audio.calls == [.play(journeyID: active.journeyID), .stop])
    }

    @Test("becoming visible with no tank issues no audio command")
    func ambientSilentWithoutTank() async {
        let audio = RecordingAmbientAudioService()
        let store = Self.makeStore(currentTank: nil, soundEnabled: true, ambientAudioService: audio)

        // No tank → desired journey is nil and audioJourneyID was already nil,
        // so the reducer issues nothing. No tank also means no simulation diff,
        // so this stays exhaustive.
        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
        }
        await store.finish()
        #expect(await audio.calls == [])
    }

    @Test("with sound off, becoming visible plays nothing")
    func ambientGatedOffWhenSoundDisabled() async {
        let active = Self.activeTank()
        let audio = RecordingAmbientAudioService()
        let store = Self.makeStore(currentTank: active, soundEnabled: false, ambientAudioService: audio)
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Visible + foregrounded + a tank, but sound is off → no playback.
        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
        }
        await store.finish()
        #expect(await audio.calls == [])
    }

    @Test("the speaker toggle starts then stops the soundscape, tracking the state each tap lands on")
    func soundToggleStartsThenStops() async {
        let active = Self.activeTank()
        let audio = RecordingAmbientAudioService()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: active,
            soundEnabled: false,
            ambientAudioService: audio,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Visible + foregrounded, sound still off → silent.
        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
        }
        // Tap the speaker on → the journey loop starts. The sequence counts up
        // only where the desired loop actually changed, so the silent
        // `sceneVisibilityChanged` above did not burn a number.
        await store.send(.soundToggled) {
            $0.audioJourneyID = active.journeyID
            $0.ambientAudioSequence = 1
        }
        // Tap it off → stops.
        await store.send(.soundToggled) {
            $0.audioJourneyID = nil
            $0.ambientAudioSequence = 2
        }
        await store.finish()
        #expect(await audio.calls == [.play(journeyID: active.journeyID), .stop])
        // `enabled` reports the state each tap RESULTS in — true then false —
        // not the pre-tap state the analytics closure actually reads.
        #expect(await recorder.commands == [
            .track(.init(id: .tankSoundToggled, properties: [.enabled: .bool(true)])),
            .track(.init(id: .tankSoundToggled, properties: [.enabled: .bool(false)])),
        ])
    }

    // MARK: - Progress share (active tank)

    @Test("shareProgressTapped on an active tank → shares a day-N progress card built from the same values the bars render; tracks tankProgressShareTapped")
    func shareProgressSharesDayNCard() async {
        // Started 1 day before `fixedNow` → Day 2.
        let active = Self.activeTank(journeyID: BundledJourneyRepository.JourneyID.freshwaterDrift)
        let sharer = RecordingSharingService()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: active,
            // 16,052 of tank #1's 40,000 - a tank-cumulative total that differs
            // from today's own 5,888 below, which is the whole point of showing
            // both on the card.
            lifetimeSteps: 16_052,
            lifetimeTanksStarted: 1,
            healthKitService: StubTodayStepsHealthKitService(todaySteps: 5_888),
            sharingService: sharer,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.shareProgressTapped)
        await store.finish()

        let shared = await sharer.shared
        #expect(shared.count == 1)
        guard case let .tankProgress(data) = shared.first else {
            Issue.record("expected a tankProgress share")
            return
        }
        #expect(data.creatureName == active.companionName)
        #expect(data.species == active.companionSpecies)
        #expect(data.theme == active.companionSpecies.theme)
        #expect(data.dayNumber == 2)
        // Tank #1's budget, and the growth-segment count snapshotted on the
        // tank — the exact values the Home tab's bar uses.
        #expect(data.stepBudget == ProgressionBudgets.stepsBudget(forTankOrdinal: 1))
        #expect(data.segmentsPerBar == active.growthSegmentsPerBar)
        #expect(data.stepDelta == 16_052)
        #expect(data.todaySteps == 5_888)
        // 16,052 of 40,000 over a 4-segment growth bar → segment 1 → the fry
        // sprite. The card draws the stage, so this is what says which creature
        // the image actually shows.
        #expect(data.stageIndex == 1)
        // The water the card is drawn on: this tank's journey, at the fraction
        // its own steps bar is showing. Not the terminal keyframe — an active
        // card depicts the scene mid-journey, which is what makes it differ
        // from the completion trophy.
        let expectedProgress = 16_052.0 / Double(ProgressionBudgets.stepsBudget(forTankOrdinal: 1))
        #expect(data.scene?.journeyID == BundledJourneyRepository.JourneyID.freshwaterDrift)
        #expect(data.scene?.progress == expectedProgress)
        #expect(
            data.scene?.keyframe
                == BundledJourneyRepository()
                    .journey(id: BundledJourneyRepository.JourneyID.freshwaterDrift)!
                    .keyframe(atProgress: expectedProgress)
        )

        // Stage + journey say what the card DREW, and the stage here is the
        // same segment-1 `fry` asserted on the card payload above - so the
        // event and the image can be checked against each other.
        #expect(await recorder.commands == [
            .track(.init(
                id: .tankProgressShareTapped,
                properties: [
                    .tankId:             .string(active.id.uuidString),
                    .speciesId:          .string(active.companionSpecies.id),
                    .theme:              .string(active.companionSpecies.theme.analyticsName),
                    .tankOrdinal:        .int(active.tankOrdinal),
                    .journeyId:          .string(BundledJourneyRepository.JourneyID.freshwaterDrift),
                    .dayNumber:          .int(2),
                    .creatureStage:      .string("fry"),
                    .creatureStageIndex: .int(1),
                ]
            )),
        ])
    }

    @Test("shareProgressTapped drops today's steps when the Health read fails, rather than sharing a false zero")
    func shareProgressOmitsTodayStepsOnFailedRead() async {
        let sharer = RecordingSharingService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeTanksStarted: 1,
            healthKitService: StubTodayStepsHealthKitService(todaySteps: nil),
            sharingService: sharer
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.shareProgressTapped)
        await store.finish()

        guard case let .tankProgress(data) = (await sharer.shared).first else {
            Issue.record("expected a tankProgress share")
            return
        }
        #expect(data.todaySteps == nil)
    }

    @Test("shareProgressTapped is a no-op on a completed tank (that screen shares the trophy portrait instead); tracks nothing")
    func shareProgressNoOpWhenCompleted() async {
        let sharer = RecordingSharingService()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(completedAt: Self.fixedNow),
            lifetimeTanksStarted: 1,
            healthKitService: UnimplementedHealthKitService(),
            sharingService: sharer,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.shareProgressTapped)
        await store.finish()

        #expect(await sharer.shared.isEmpty)
        #expect(await recorder.commands == [])
    }

    @Test("shareProgressTapped is a no-op with no tank at all")
    func shareProgressNoOpWhenEmpty() async {
        let sharer = RecordingSharingService()
        let store = Self.makeStore(
            currentTank: nil,
            healthKitService: UnimplementedHealthKitService(),
            sharingService: sharer
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.shareProgressTapped)
        await store.finish()

        #expect(await sharer.shared.isEmpty)
    }

}

// MARK: - Today's walk

extension TankFeatureTests {

    /// Today, as the reducer keys it.
    fileprivate static var walkToday: DayKey { DayKey(fixedNow) }

    /// The read the tank makes, in the shape `dailySteps` answers it: the seven days before
    /// `fixedNow` at `usual` steps each, then today at `today`.
    fileprivate static func walkWeek(today: Int, usual: Int = 4_300) -> [DayCount] {
        let calendar = Calendar.current
        let window = DailyWalk.window(endingAt: fixedNow, calendar: calendar)
        var days: [DayCount] = []
        var cursor = window.from
        while cursor < window.to {
            let isToday = calendar.isDate(cursor, inSameDayAs: fixedNow)
            days.append(DayCount(day: DayKey(cursor, calendar: calendar), count: isToday ? today : usual))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return days
    }

    /// The event the cheer reports, carrying the connect prompt's shape - the tank and the
    /// day of it, never a number of steps.
    fileprivate static func tracked(
        _ id: AnalyticsEventId,
        in recorder: RecordingAnalyticsProvider
    ) async -> [AnalyticsCommand] {
        await recorder.commands.filter { command in
            if case let .track(event) = command { return event.id == id }
            return false
        }
    }

    /// The answer the whole feature waits for. A week at 4,300 sets a 4,800 goal, and today's
    /// count comes out of the same read - which is also why the goal lands in the shared slice
    /// the reminders read.
    @Test("a read of today's walk takes today's steps and sets the goal from the week before")
    func readSetsTodaysWalk() async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 2_900)),
            configureState: { _ = $0.reduce(canReadSteps: true) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshDailyWalk)
        let walk = DailyWalk(day: Self.walkToday, steps: 2_900, goal: 4_800)
        await store.receive(\.dailyWalkLoaded, walk)
        await store.finish()

        #expect(store.state.dailyWalk == walk)
        #expect(store.state.dailyWalkGoal == 4_800)
        // Not met, so nothing to cheer.
        #expect(store.state.dailyWalkCheeredDay == 0)
    }

    /// A week with nothing in it - a new phone, one left on a desk - has no average to set a
    /// goal from, so the goal starts where the reader said their days are, on the onboarding
    /// tour's activity page, and at 5,000 for a reader who was never asked. A week that does
    /// say something wins over the answer, whichever way. The goal is kept for the reminders
    /// either way.
    @Test(
        "a week too thin for a goal starts it from the tour's activity answer; a real week wins over it",
        arguments: [
            (nil, 0, 5_000),
            (.sitting, 0, 3_500),
            (.onFeet, 0, 7_500),
            (.very, 0, 10_000),
            (.very, 4_300, 4_800),
            (.sitting, 9_500, 10_000),
        ] as [(OnboardingProfile.Activity?, Int, Int)]
    )
    func thinWeekGoalFollowsTheActivityAnswer(activity: OnboardingProfile.Activity?, usual: Int, goal: Int) async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            onboardingProfile: OnboardingProfile(activity: activity),
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_200, usual: usual)),
            configureState: { _ = $0.reduce(canReadSteps: true) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshDailyWalk)
        await store.receive(\.dailyWalkLoaded, DailyWalk(day: Self.walkToday, steps: 1_200, goal: goal))
        await store.finish()

        #expect(store.state.dailyWalkGoal == goal)
    }

    /// `canReadSteps` starts true so the connect prompt never flashes, and reading the walk on
    /// that optimism would draw "Today 0 / 5,000" to somebody with no access at all. So no
    /// trigger reads until HealthSync's answer has arrived, and a denial reads nothing either.
    @Test(
        "nothing reads today's walk before the access answer, or after a denial",
        arguments: [nil, false] as [Bool?]
    )
    func noReadWithoutReadableSteps(answer: Bool?) async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            healthKitService: UnimplementedHealthKitService(),
            configureState: { state in
                if let answer { _ = state.reduce(canReadSteps: answer) }
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshDailyWalk)
        await store.send(.foregroundChanged(true))
        await store.send(.dayChanged)
        await store.finish()

        #expect(store.state.dailyWalk == nil)
    }

    /// A delivery is new steps, and today's count is the one number it moves that the tank does
    /// not already hold - so it reads the walk as well as moving the bar.
    @Test("a step delivery reads today's walk again")
    func stepDeliveryReadsTodaysWalk() async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 3_400)),
            configureState: { _ = $0.reduce(canReadSteps: true) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.stepsChanged))
        await store.receive(\.dailyWalkLoaded, DailyWalk(day: Self.walkToday, steps: 3_400, goal: 4_800))
        await store.finish()
    }

    /// Met, in front of somebody: the creature loops, the payoff buzz plays, the cheer is
    /// reported - and all of it once, because a second read of the same met walk is the
    /// ordinary case (every delivery re-reads it) and must cheer nothing.
    @Test("a goal met on screen is cheered once: the loop, the payoff buzz and tank_daily_walk_met")
    func metGoalIsCheeredOnce() async {
        let recorder = RecordingAnalyticsProvider()
        let haptics = RecordingHapticsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            dailyWalkGoal: 4_800,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 5_200)),
            hapticsService: haptics,
            recorder: recorder,
            configureState: { state in
                _ = state.reduce(canReadSteps: true)
                state.isSceneVisible = true
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshDailyWalk)
        await store.receive(\.dailyWalkLoaded)
        await store.receive(\.simulation.dailyWalkMet)
        #expect(store.state.simulation.activeReaction == .loop)
        #expect(store.state.dailyWalkCheeredDay == Self.walkToday.compactValue)
        await store.receive(\.simulation.reactionFinished)

        await store.send(.refreshDailyWalk)
        await store.receive(\.dailyWalkLoaded)
        await store.finish()

        #expect(await haptics.calls == [.dailyWalkMet])
        #expect(await Self.tracked(.tankDailyWalkMet, in: recorder) == [
            .track(.init(id: .tankDailyWalkMet, properties: Self.stepsConnectPromptPayload)),
        ])
    }

    /// A goal met while nobody is looking is owed, not spent: the cheer waits for the tab to
    /// come back rather than playing to a screen nobody can see - and it is not written down as
    /// played until it does, so the return still gets it.
    @Test("a goal met with the tank out of sight is cheered when the tank is back")
    func metGoalOutOfSightWaitsForTheTank() async {
        let haptics = RecordingHapticsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            dailyWalkGoal: 4_800,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 5_200)),
            hapticsService: haptics,
            configureState: { state in
                _ = state.reduce(canReadSteps: true)
                state.isSceneVisible = false
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshDailyWalk)
        await store.receive(\.dailyWalkLoaded)
        #expect(store.state.dailyWalkCheeredDay == 0)

        await store.send(.sceneVisibilityChanged(true))
        await store.receive(\.simulation.dailyWalkMet)
        #expect(store.state.dailyWalkCheeredDay == Self.walkToday.compactValue)
        await store.finish()

        #expect(await haptics.calls == [.dailyWalkMet])
    }

    /// A sheet over the tank hides the creature, so the loop waits for it to close.
    @Test("a goal met under a sheet is cheered when the sheet closes")
    func metGoalUnderASheetWaitsForIt() async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            dailyWalkGoal: 4_800,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 5_200)),
            configureState: { state in
                _ = state.reduce(canReadSteps: true)
                state.isSceneVisible = true
                state.walkReminders = WalkRemindersFeature.State(reminders: Shared(value: []))
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshDailyWalk)
        await store.receive(\.dailyWalkLoaded)
        #expect(store.state.dailyWalkCheeredDay == 0)

        await store.send(.walkReminders(.presented(.delegate(.dismissed))))
        await store.receive(\.simulation.dailyWalkMet)
        await store.finish()
    }

    /// Two ways a met walk is not today's news: it was already cheered today - the persisted day
    /// is what stops a relaunch cheering it again - or it was read before midnight and the new
    /// day's read has not landed yet. Neither may play. Landed directly rather than read, so the
    /// walk the cheer is asked about is exactly the one named here.
    @Test("a walk already cheered today, or read yesterday, is not cheered")
    func noCheerForAnOldWalk() async {
        let yesterday = DayKey(Self.fixedNow.addingTimeInterval(-86_400))
        for (walk, cheered) in [
            (DailyWalk(day: Self.walkToday, steps: 6_000, goal: 4_800), Self.walkToday.compactValue),
            (DailyWalk(day: yesterday, steps: 6_000, goal: 4_800), 0),
        ] {
            let haptics = RecordingHapticsService()
            let store = Self.makeStore(
                currentTank: Self.activeTank(),
                // The goal the walk carries, so landing it leaves the goal as it was.
                dailyWalkGoal: 4_800,
                dailyWalkCheeredDay: cheered,
                hapticsService: haptics,
                configureState: { state in
                    _ = state.reduce(canReadSteps: true)
                    state.isSceneVisible = true
                }
            )
            store.exhaustivity = .off(showSkippedAssertions: false)

            await store.send(.dailyWalkLoaded(walk))
            await store.finish()

            #expect(store.state.dailyWalkCheeredDay == cheered)
            #expect(store.state.simulation.activeReaction == nil)
            #expect(await haptics.calls == [])
        }
    }

    /// The reminders' words are fixed when they are queued, so the first reading of the walk
    /// queues them for what they now say: the running tank's creature by name, today's goal,
    /// and what walking it buys the creature - the line under the bar. Switched-off reminders
    /// are left out.
    @Test("reading the walk queues the reminders naming the creature, the goal and the next stage")
    func readingTheWalkQueuesPersonalReminders() async {
        let notifications = CapturingReminderNotificationsService()
        let tank = Self.activeTank()
        let store = Self.makeStore(
            currentTank: tank,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_200)),
            notificationsService: notifications,
            configureState: { _ = $0.reduce(canReadSteps: true) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshDailyWalk)
        await store.receive(\.dailyWalkLoaded)
        await store.finish()

        let companion = WalkReminderCompanion(tank: tank, lifetimeSteps: 0)
        // 1,200 of 4,800 walked, and the first stage line 10,000 steps into a first tank:
        // 3,600 today and 6,400 after, two more days at the goal.
        let projection = DailyWalkProjection(milestone: .nextStage, daysFromToday: 2)
        #expect(companion != nil)
        #expect(await notifications.lastTitle == WalkReminderPlan.title(companion: companion))
        #expect(await notifications.lastBody == WalkReminderPlan.body(
            goal: 4_800,
            companion: companion,
            projection: projection,
            now: Self.fixedNow
        ))
        #expect(await notifications.lastReminderIDs.count == 2)
    }

    /// A reading that changes nothing a reminder says - the usual one - queues nothing.
    @Test("a second identical reading of the walk queues nothing")
    func identicalReadingQueuesNothing() async {
        let notifications = CapturingReminderNotificationsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_200)),
            notificationsService: notifications,
            configureState: { _ = $0.reduce(canReadSteps: true) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshDailyWalk)
        await store.receive(\.dailyWalkLoaded)
        await store.send(.refreshDailyWalk)
        await store.receive(\.dailyWalkLoaded)
        await store.finish()

        #expect(await notifications.calls == 1)
    }

    /// A reminder to walk, arriving after the walk, is a nag: once a reading finds today's goal
    /// met, the reminders are queued again without today's.
    @Test("a met goal re-queues the reminders without today's")
    func metGoalDropsTodaysReminders() async {
        let notifications = CapturingReminderNotificationsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 5_000)),
            notificationsService: notifications,
            configureState: { _ = $0.reduce(canReadSteps: true) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshDailyWalk)
        await store.receive(\.dailyWalkLoaded)
        await store.finish()

        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: Self.fixedNow)!
        let first = await notifications.lastRequests?.first
        #expect(first?.fireDate.day == calendar.component(.day, from: tomorrow))
    }

    /// Nothing to re-queue without a reminder that fires.
    @Test("a moved goal queues nothing when no reminder is switched on")
    func movedGoalWithNoEnabledRemindersQueuesNothing() async {
        let notifications = CapturingReminderNotificationsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            reminderSchedule: [WalkReminder(hour: 8, minute: 0, isEnabled: false)],
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_200)),
            notificationsService: notifications,
            configureState: { _ = $0.reduce(canReadSteps: true) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshDailyWalk)
        await store.receive(\.dailyWalkLoaded)
        await store.finish()

        #expect(store.state.dailyWalkGoal == 4_800)
        #expect(await notifications.lastBody == nil)
    }

    /// The sheet is handed the goal the tank keeps, so a reminder added there states the same
    /// goal the tank shows.
    @Test("the reminders sheet is seated with the tank's goal")
    func remindersSheetGetsTheGoal() async {
        let store = Self.makeStore(currentTank: Self.activeTank(), dailyWalkGoal: 4_800)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.remindersPillTapped)
        #expect(store.state.walkReminders?.dailyWalkGoal == 4_800)
        await store.finish()
    }

    /// What keeping the walk up buys, read off the LIVE count: tank #1's goldfish has its first
    /// line at 10,000 steps, 9,000 are walked, and 1,000 of today's 1,900 remaining cross it -
    /// so today. At 2,000 walked the same walk leaves 8,000 to go, 1,900 of them today and the
    /// rest at 4,800 a day: two days out.
    @Test("the projection counts from the tank's live steps and today's walk")
    func projectionReadsTheLiveCount() {
        let walk = DailyWalk(day: Self.walkToday, steps: 2_900, goal: 4_800)

        let near = Self.makeStore(currentTank: Self.activeTank(), lifetimeSteps: 9_000, dailyWalk: walk).state
        #expect(near.dailyWalkProjection == DailyWalkProjection(milestone: .nextStage, daysFromToday: 0))

        let far = Self.makeStore(currentTank: Self.activeTank(), lifetimeSteps: 2_000, dailyWalk: walk).state
        #expect(far.dailyWalkProjection == DailyWalkProjection(milestone: .nextStage, daysFromToday: 2))

        let completed = Self.makeStore(
            currentTank: Self.activeTank(completedAt: Self.fixedNow),
            dailyWalk: walk
        ).state
        #expect(completed.dailyWalkProjection == nil)
    }

    // MARK: The shared slice

    /// Every write to the slice is a file save and a snapshot pushed to the widget and the
    /// watch, and most reads say nothing new - a return, a tab switch or a delivery that brought
    /// no steps today reads the walk already held. So a read writes only when it moves the walk.
    /// Counted off the slice's publisher, which is the one place a write shows: writing the same
    /// value again leaves nothing different behind.
    @Test("a read writes today's walk to the shared slice, and the same read again writes nothing")
    func readWritesTheSliceOnlyWhenItMoves() async {
        let slice = Shared<DailyWalk?>(value: nil)
        let writes = LockIsolated<[DailyWalk?]>([])
        let observation = slice.publisher.dropFirst().sink { walk in
            writes.withValue { $0.append(walk) }
        }
        defer { observation.cancel() }
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            // The goal the read sets, so landing it leaves the goal as it was.
            dailyWalkGoal: 4_800,
            dailyWalkShared: slice,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 2_900)),
            configureState: { _ = $0.reduce(canReadSteps: true) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        let walk = DailyWalk(day: Self.walkToday, steps: 2_900, goal: 4_800)

        await store.send(.refreshDailyWalk)
        await store.receive(\.dailyWalkLoaded, walk)
        await store.send(.refreshDailyWalk)
        await store.receive(\.dailyWalkLoaded, walk)
        await store.finish()

        #expect(slice.wrappedValue == walk)
        #expect(writes.value == [walk])
    }

    /// A walk that moved is written, the later one replacing the earlier.
    @Test("a read that moves today's walk writes the new one")
    func movedReadWritesTheNewWalk() async {
        let earlier = DailyWalk(day: Self.walkToday, steps: 1_200, goal: 4_800)
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            dailyWalkGoal: 4_800,
            dailyWalk: earlier,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 3_400)),
            configureState: { _ = $0.reduce(canReadSteps: true) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshDailyWalk)
        await store.receive(\.dailyWalkLoaded)
        await store.finish()

        #expect(store.state.dailyWalk == DailyWalk(day: Self.walkToday, steps: 3_400, goal: 4_800))
    }

    /// A relaunch draws the walk kept from an earlier launch at once, before HealthSync has said
    /// steps are still readable - but cheers it only once it has: the answer either confirms the
    /// walk or clears it. The walk here is met, uncheered and on screen, so the answer is the only
    /// thing between it and the cheer.
    @Test("a walk kept from an earlier launch is cheered only once HealthSync has answered", arguments: [false, true])
    func keptWalkIsCheeredOnlyAfterTheAccessAnswer(answered: Bool) async {
        let haptics = RecordingHapticsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            // The goal the kept walk carries, so a read after the answer leaves it as it was.
            dailyWalkGoal: 4_800,
            dailyWalk: DailyWalk(day: Self.walkToday, steps: 5_200, goal: 4_800),
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 5_200)),
            hapticsService: haptics,
            configureState: { state in
                if answered { _ = state.reduce(canReadSteps: true) }
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        await store.finish()

        let cheeredDay = answered ? Self.walkToday.compactValue : 0
        let buzzes: [RecordingHapticsService.Call] = answered ? [.dailyWalkMet] : []
        #expect(store.state.dailyWalkCheeredDay == cheeredDay)
        #expect(await haptics.calls == buzzes)
    }

    /// No surface may go on drawing a walk that can no longer move, so a denial clears it, where a
    /// readable answer leaves it. A locked phone's read never reaches this as a denial (HealthSync
    /// keeps the answer it last had), so it keeps its walk.
    @Test("a denied access answer clears today's walk; a readable one keeps it")
    func deniedAccessClearsTheWalk() {
        let walk = DailyWalk(day: Self.walkToday, steps: 2_900, goal: 4_800)
        var state = Self.makeStore(currentTank: Self.activeTank(), dailyWalk: walk).state

        // The effects - a read, a prompt impression - are the reducer's to run; this is the state.
        _ = state.reduce(canReadSteps: true)
        #expect(state.dailyWalk == walk)

        _ = state.reduce(canReadSteps: false)
        #expect(state.dailyWalk == nil)
    }
}

// MARK: - The widget how-to

extension TankFeatureTests {

    /// The tour's hand-off owes the widget how-to for the places the reader picked. Nothing
    /// slides up on its own: the buddy says its hello, and once that line is read it stays and
    /// offers the how-to in place. The offer waits for an answer - a tap on the diver keeps it -
    /// and "Show me how" puts the how-to up and sends the buddy away behind it, once.
    @Test("after its hello the buddy offers the owed widget how-to, and Show me how opens it")
    func buddyOffersTheWidgetGuideAfterItsHello() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let guide = try #require(WidgetGuide(placements: [.homeScreen, .lockScreen]))
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            diverHelloDay: 0,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
            continuousClock: clock,
            recorder: recorder,
            configureState: {
                _ = $0.reduce(canReadSteps: true)
                $0.reduce(widgetGuideOwed: guide)
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        let hello = try #require(store.state.diverVisit)
        #expect(hello.moment == .hello, "the hello comes first")
        #expect(store.state.widgetGuide == nil, "nothing slides up over the tank on its own")
        await store.receive(\.diverVisitShown)
        await clock.advance(by: TankFeature.diverArrival)
        await store.receive(\.diverArrived)

        let helloLine = try await Self.readHelloAnnouncement(store, clock: clock)
        await clock.advance(by: Self.diverReadingWait(helloLine))
        await store.receive(\.diverDepartureDue)
        let offer = try #require(store.state.diverVisit)
        #expect(offer.id == hello.id, "the same buddy, staying rather than rising again")
        #expect(offer.moment == .widgetSuggestion)
        #expect(offer.line == .widgetSuggestion(name: "Goldie"))
        #expect(offer.phase == .talking)
        #expect(offer.asksAboutWidgetGuide)
        #expect(!offer.isDepartureScheduled)
        await store.receive(\.diverVisitShown)

        // It waits for the answer, and a tap on the diver keeps the question.
        await clock.advance(by: .seconds(60))
        await store.send(.diverTapped)
        #expect(store.state.diverVisit?.line == .widgetSuggestion(name: "Goldie"))
        #expect(store.state.diverVisit?.phase == .talking)
        #expect(store.state.widgetGuide == nil)

        await store.send(.diverWidgetGuideTapped)
        #expect(store.state.widgetGuide == guide)
        #expect(store.state.widgetGuideOwed == nil)
        #expect(store.state.diverVisit?.phase == .leaving)
        await clock.advance(by: TankFeature.diverDeparture)
        await store.receive(\.diverLeft)
        #expect(store.state.diverVisit == nil)

        await store.send(.binding(.set(\.widgetGuide, nil)))
        #expect(store.state.diverVisit == nil, "answered, the offer is not made again")
        await store.finish()

        #expect(await Self.tracked(.diverVisitShown, in: recorder) == [
            .track(.init(id: .diverVisitShown, properties: Self.diverPayload("hello"))),
            .track(.init(id: .diverVisitShown, properties: Self.diverPayload("widget_suggestion"))),
        ])
        #expect(await Self.tracked(.diverWidgetGuideOpened, in: recorder) == [
            .track(.init(id: .diverWidgetGuideOpened, properties: Self.diverPayload("widget_suggestion"))),
        ])
        #expect(await Self.tracked(.diverLineTapped, in: recorder) == [], "the tap kept the question")
    }

    /// With the day's hello said, an owed offer rises on its own on the next look, goes when
    /// nobody is looking and comes back on the look after. "Not now" drops it: the buddy says
    /// the how-to is in Settings, leaves once that is read, and does not ask again.
    @Test("the offer comes back on each look until it is answered, and Not now drops it")
    func buddyWidgetOfferComesBackUntilDeclined() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let guide = try #require(WidgetGuide(placements: [.watch]))
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
            continuousClock: clock,
            recorder: recorder,
            configureState: {
                _ = $0.reduce(canReadSteps: true)
                $0.reduce(widgetGuideOwed: guide)
                $0.isSceneVisible = false
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.diverVisit?.moment == .widgetSuggestion)
        #expect(store.state.diverVisit?.phase == .arriving)

        await store.send(.sceneVisibilityChanged(false))
        #expect(store.state.diverVisit == nil)
        #expect(store.state.widgetGuideOwed == guide, "unanswered, the offer is still owed")

        await store.send(.sceneVisibilityChanged(true))
        let offer = try #require(store.state.diverVisit)
        #expect(offer.moment == .widgetSuggestion)
        await clock.advance(by: TankFeature.diverArrival)
        await store.receive(\.diverArrived)
        #expect(store.state.diverVisit?.isDepartureScheduled == false, "it stays for an answer")

        await store.send(.diverWidgetGuideDeclined)
        #expect(store.state.widgetGuideOwed == nil)
        #expect(store.state.widgetGuide == nil)
        #expect(store.state.diverVisit?.line == .widgetSuggestionDeclined)
        #expect(store.state.diverVisit?.asksAboutWidgetGuide == false)
        #expect(store.state.diverVisit?.isDepartureScheduled == true)

        await clock.advance(by: Self.diverReadingWait(.widgetSuggestionDeclined))
        await store.receive(\.diverDepartureDue)
        #expect(store.state.diverVisit?.phase == .leaving)
        await clock.advance(by: TankFeature.diverDeparture)
        await store.receive(\.diverLeft)
        #expect(store.state.diverVisit == nil)

        await store.send(.sceneVisibilityChanged(false))
        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.diverVisit == nil, "turned down, the offer is not made again")
        await store.finish()

        #expect(await Self.tracked(.diverWidgetGuideDeclined, in: recorder) == [
            .track(.init(id: .diverWidgetGuideDeclined, properties: Self.diverPayload("widget_suggestion"))),
        ])
        #expect(await Self.tracked(.diverWidgetGuideOpened, in: recorder) == [])
    }

    /// "Not now" said while the diver is still rising: its answer waits for the arrival, and it
    /// leaves after reading it rather than staying for an answer it already has.
    @Test("Not now while the buddy is still rising leaves after the answer is read")
    func declinedWhileArrivingStillLeaves() async throws {
        let clock = TestClock()
        let guide = try #require(WidgetGuide(placements: [.homeScreen]))
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
            continuousClock: clock,
            configureState: {
                _ = $0.reduce(canReadSteps: true)
                $0.reduce(widgetGuideOwed: guide)
                $0.isSceneVisible = false
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.diverVisit?.phase == .arriving)
        await store.send(.diverWidgetGuideDeclined)
        #expect(store.state.diverVisit?.line == .widgetSuggestionDeclined)

        await clock.advance(by: TankFeature.diverArrival)
        await store.receive(\.diverArrived)
        #expect(store.state.diverVisit?.isDepartureScheduled == true)
        await clock.advance(by: Self.diverReadingWait(.widgetSuggestionDeclined))
        await store.receive(\.diverDepartureDue)
        await clock.advance(by: TankFeature.diverDeparture)
        await store.receive(\.diverLeft)
        #expect(store.state.diverVisit == nil)
        await store.finish()
    }

    @Test("the prompt waits for a tap and the buddy's widget offer waits for the caption")
    func firstTankGreetingPrecedesWidgetGuide() async throws {
        let clock = TestClock()
        let tank = Self.activeTank()
        let guide = try #require(WidgetGuide(placements: [.homeScreen]))
        let store = Self.makeStore(
            currentTank: tank,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
            continuousClock: clock
        ) {
            $0.isSceneVisible = true
            $0.firstTankGreeting = TankFeature.FirstTankGreeting(tankID: tank.id)
            _ = $0.reduce(canReadSteps: true)
            $0.reduce(widgetGuideOwed: guide)
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.externalPresentationChanged(false))
        #expect(store.state.firstTankGreeting?.phase == .settling)
        await clock.advance(by: .milliseconds(999))
        #expect(store.state.firstTankGreeting?.phase == .settling)
        await clock.advance(by: .milliseconds(1))
        await store.receive(\.firstTankGreetingPromptDue)
        #expect(store.state.visibleFirstTankGreeting == .prompt)

        await clock.advance(by: .seconds(30))
        #expect(store.state.visibleFirstTankGreeting == .prompt)
        #expect(store.state.simulation.activeReaction == nil)
        #expect(store.state.diverVisit == nil)
        #expect(store.state.widgetGuide == nil)
        #expect(store.state.widgetGuideOwed == guide)

        await store.send(.simulation(.creatureTapped))
        #expect(store.state.visibleFirstTankGreeting == .caption)
        #expect(store.state.simulation.activeReaction == .welcome)
        #expect(store.state.diverVisit == nil)

        await clock.advance(by: Reaction.welcome.duration)
        await store.receive(\.simulation.reactionFinished)
        await clock.advance(by: .seconds(3) - Reaction.welcome.duration)
        await store.receive(\.firstTankGreetingCaptionEnded)
        #expect(store.state.firstTankGreeting == nil)
        #expect(store.state.diverVisit?.moment == .widgetSuggestion)
        #expect(store.state.widgetGuide == nil)
        await store.skipInFlightEffects()
        await store.finish()
    }

    @Test("the prompt waits for a clear tank and survives a cover in the same session")
    func firstTankGreetingWaitsForVisibilityWithReduceMotion() async {
        let clock = TestClock()
        let tank = Self.activeTank()
        let store = Self.makeStore(currentTank: tank, continuousClock: clock) {
            $0.isSceneVisible = true
            $0.externallyCovered = true
            $0.firstTankGreeting = TankFeature.FirstTankGreeting(tankID: tank.id)
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.reduceMotionChanged(true))
        #expect(store.state.firstTankGreeting?.phase == .waiting)
        await store.send(.externalPresentationChanged(false))
        await clock.advance(by: .milliseconds(500))
        await store.send(.externalPresentationChanged(true))
        await clock.advance(by: .seconds(1))
        #expect(store.state.firstTankGreeting?.phase == .waiting)

        await store.send(.externalPresentationChanged(false))
        await clock.advance(by: .seconds(1))
        await store.receive(\.firstTankGreetingPromptDue)
        await store.send(.externalPresentationChanged(true))
        await clock.advance(by: .seconds(10))
        #expect(store.state.visibleFirstTankGreeting == nil)
        #expect(store.state.firstTankGreeting?.phase == .prompt)

        await store.send(.externalPresentationChanged(false))
        #expect(store.state.visibleFirstTankGreeting == .prompt)
        await store.send(.simulation(.creatureTapped))
        #expect(store.state.visibleFirstTankGreeting == .caption)
        #expect(store.state.simulation.activeReaction == nil)
        await clock.advance(by: .seconds(3))
        await store.receive(\.firstTankGreetingCaptionEnded)
        await store.finish()
    }

    @Test("ignoring the greeting keeps the guide closed and neither returns on relaunch")
    func ignoredFirstTankGreetingStaysInItsSession() async throws {
        let clock = TestClock()
        let tank = Self.activeTank()
        let guide = try #require(WidgetGuide(placements: [.homeScreen]))
        let store = Self.makeStore(currentTank: tank, continuousClock: clock) {
            $0.isSceneVisible = true
            $0.firstTankGreeting = TankFeature.FirstTankGreeting(tankID: tank.id)
            $0.reduce(widgetGuideOwed: guide)
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.externalPresentationChanged(false))
        await clock.advance(by: .seconds(1))
        await store.receive(\.firstTankGreetingPromptDue)
        await clock.advance(by: .seconds(30))
        #expect(store.state.visibleFirstTankGreeting == .prompt)
        #expect(store.state.widgetGuide == nil)
        #expect(store.state.widgetGuideOwed == guide)
        await store.finish()

        let relaunched = Self.makeStore(currentTank: tank, continuousClock: clock) {
            $0.isSceneVisible = true
        }
        relaunched.exhaustivity = .off(showSkippedAssertions: false)
        await relaunched.send(.externalPresentationChanged(false))
        await clock.advance(by: .seconds(10))
        #expect(relaunched.state.firstTankGreeting == nil)
        #expect(relaunched.state.visibleFirstTankGreeting == nil)
        #expect(relaunched.state.widgetGuide == nil)
        await relaunched.finish()
    }

    @Test("completing a tank before its first greeting does not release the guide")
    func abandonedFirstTankGreetingDropsWidgetGuide() async throws {
        let tank = Self.activeTank(completedAt: Self.fixedNow)
        let guide = try #require(WidgetGuide(placements: [.homeScreen]))
        let store = Self.makeStore(currentTank: tank) {
            $0.isSceneVisible = true
            $0.firstTankGreeting = TankFeature.FirstTankGreeting(tankID: tank.id, phase: .prompt)
            $0.reduce(widgetGuideOwed: guide)
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.externalPresentationChanged(false))
        #expect(store.state.firstTankGreeting == nil)
        #expect(store.state.widgetGuideOwed == nil)
        #expect(store.state.widgetGuide == nil)
        #expect(store.state.diverVisit == nil)
        await store.finish()
    }

    /// Owed is not offered yet: the buddy offers the how-to only on a tank, on screen, with
    /// nothing over it. Each of those clearing is an action, and asking after every action is
    /// what brings the offer when the last of them clears.
    @Test("the widget offer waits while there is no tank, the tank is out of sight or a sheet is over it")
    func widgetOfferWaitsForAClearTank() async throws {
        let guide = try #require(WidgetGuide(placements: [.watch]))

        let noTank = Self.makeStore(
            currentTank: nil,
            configureState: {
                $0.isSceneVisible = true
                _ = $0.reduce(canReadSteps: true)
                $0.reduce(widgetGuideOwed: guide)
            }
        )
        noTank.exhaustivity = .off(showSkippedAssertions: false)
        await noTank.send(.reduceMotionChanged(true))
        #expect(noTank.state.diverVisit == nil)
        #expect(noTank.state.widgetGuide == nil)
        #expect(noTank.state.widgetGuideOwed == guide)
        await noTank.finish()

        let outOfSight = Self.makeStore(
            currentTank: Self.activeTank(),
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
            configureState: {
                $0.isSceneVisible = false
                _ = $0.reduce(canReadSteps: true)
                $0.reduce(widgetGuideOwed: guide)
            }
        )
        outOfSight.exhaustivity = .off(showSkippedAssertions: false)
        await outOfSight.send(.reduceMotionChanged(true))
        #expect(outOfSight.state.diverVisit == nil)
        await outOfSight.send(.sceneVisibilityChanged(true))
        #expect(outOfSight.state.diverVisit?.moment == .widgetSuggestion)
        #expect(outOfSight.state.widgetGuide == nil, "offered, never put up on its own")
        await outOfSight.skipInFlightEffects()
        await outOfSight.finish()

        let covered = Self.makeStore(
            currentTank: Self.activeTank(),
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
            configureState: {
                $0.isSceneVisible = true
                _ = $0.reduce(canReadSteps: true)
                $0.walkReminders = WalkRemindersFeature.State(reminders: Shared(value: []))
                $0.reduce(widgetGuideOwed: guide)
            }
        )
        covered.exhaustivity = .off(showSkippedAssertions: false)
        await covered.send(.reduceMotionChanged(true))
        #expect(covered.state.diverVisit == nil)
        await covered.send(.walkReminders(.presented(.delegate(.dismissed))))
        #expect(covered.state.diverVisit?.moment == .widgetSuggestion)
        await covered.skipInFlightEffects()
        await covered.finish()
    }

    /// The buddy has nothing to offer once the how-to is up: "Show me how" with nothing owed (a
    /// second tap racing the first) changes nothing, and "Show me how" on a visit that is not
    /// asking (the hello) is not an answer.
    @Test("Show me how does nothing unless the buddy is asking and the how-to is owed")
    func showMeHowNeedsAnOffer() async throws {
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            diverHelloDay: 0,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
            continuousClock: clock,
            configureState: { _ = $0.reduce(canReadSteps: true) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.diverVisit?.moment == .hello)
        await store.send(.diverWidgetGuideTapped)
        await store.send(.diverWidgetGuideDeclined)
        #expect(store.state.diverVisit?.moment == .hello)
        #expect(store.state.diverVisit?.phase == .arriving)
        #expect(store.state.widgetGuide == nil)
        await store.skipInFlightEffects()
        await store.finish()
    }
}

// MARK: - Fixtures

extension TankFeatureTests {

    fileprivate static let fixedNow: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 5; c.day = 10
        c.hour = 9;    c.minute = 0
        return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
    }()

    fileprivate static let goldfish = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
            GrowthStage(id: "fry",       nameKey: "GrowthStage.Fry"),
            GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
            GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
        ],
        symbolPlaceholder: "fish.fill"
    )

    /// A second species, for the one guard that has to distinguish them: the
    /// sheet is presented for one creature, and writing another's morph id onto
    /// this tank would resolve to no art at all.
    fileprivate static let betta = Species(
        id: "betta",
        theme: .freshwater,
        scientificName: "Betta splendens",
        conservationStatus: .vulnerable,
        growthStages: goldfish.growthStages,
        symbolPlaceholder: "fish.fill"
    )

    /// The shipped shape: a species offers more than one morph, so the sheet
    /// carries a selector and a switch is a real thing to test.
    fileprivate static let goldfishMorphs = [
        CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
        CreatureVariant(id: "sarasa", speciesID: "goldfish"),
    ]

    fileprivate static let tankID = UUID(uuidString: "11111111-0000-0000-0000-000000000001")!

    /// `journeyID` defaults to the empty string a pre-journey persisted tank
    /// decodes to (render paths fall back to the theme default) - the tests
    /// that only need *a* tank keep it, and the ones that assert on the journey
    /// pass a real catalog id.
    /// `startedAt` defaults to a day before `fixedNow`, so the day counter reads
    /// Day 2 - overridable for the one test that moves the clock across a local
    /// midnight and asserts the counter follows.
    fileprivate static func activeTank(
        ordinal: Int = 1,
        journeyID: String = "",
        startedAt: Date? = nil,
        completedAt: Date? = nil,
        variantID: String? = nil
    ) -> Tank {
        Tank(
            id: tankID,
            startedAt: startedAt ?? fixedNow.addingTimeInterval(-86400),
            tankStartStepsSnapshot: 0,
            tankOrdinal: ordinal,
            companionSpecies: goldfish,
            journeyID: journeyID,
            // The two counts tank creation really snapshots for this species:
            // the goldfish's 5 stages give a 4-segment growth bar - one segment
            // per stage transition - while the v1 journeys all pace their
            // scenery over 5. Spelled out rather than left to the initializer's
            // defaults, and deliberately DIFFERENT: a fixture where the two
            // matched would pass whichever of them a bar-shaped value was
            // actually reading, which is the whole thing these tests check.
            growthSegmentsPerBar: 4,
            stepsSegmentsPerBar: 5,
            companionName: "Goldie",
            decorPlacements: [],
            completedAt: completedAt,
            variantID: variantID
        )
    }

    /// A bare `State` for the pure state-derivation tests - no TestStore, no
    /// dependencies, because nothing here sends an action.
    fileprivate static func state(
        tank: Tank?,
        // Value-backed rather than left to `State.init`'s `.iapEntitlements`
        // default, which resolves the real persisted key and so reads whatever
        // the machine has on disk.
        entitlement: Entitlement = .notSubscribed
    ) -> TankFeature.State {
        TankFeature.State(
            currentTank: Shared(value: tank),
            lifetimeSteps: Shared(value: 0),
            lifetimeTanksStarted: Shared(value: 1),
            galleryRecords: Shared(value: []),
            daysActive: Shared(value: []),
            entitlement: Shared(value: entitlement)
        )
    }

    /// Builds the archived record the completion handler would have written
    /// for `tank` (matched back to it by `tankID`). `id` / `tankID` are
    /// overridable so a test can seed a non-matching sibling record.
    fileprivate static func galleryRecord(
        for tank: Tank,
        id: UUID = UUID(uuidString: "DD000000-0000-0000-0000-000000000009")!,
        tankID: UUID? = nil,
        daysToComplete: Int = 1
    ) -> GalleryRecord {
        GalleryRecord(
            id: id,
            tankID: tankID ?? tank.id,
            tankOrdinal: tank.tankOrdinal,
            creatureName: tank.companionName,
            species: tank.companionSpecies,
            theme: tank.companionSpecies.theme,
            journeyID: tank.journeyID,
            growthSegmentsPerBar: tank.growthSegmentsPerBar,
            stepsSegmentsPerBar: tank.stepsSegmentsPerBar,
            startedAt: tank.startedAt,
            completedAt: tank.completedAt ?? fixedNow,
            daysToComplete: daysToComplete,
            totalSteps: 50_000,
            seed: 1
        )
    }

    /// PostHog derives `$screen_name` from the most recent `$screen` event and stamps it onto
    /// every event that follows. Tank once announced `.screen(.tank)` from `.onLoad` only, so
    /// after a presented sheet announced its own screen nothing re-announced Tank when that
    /// sheet closed, and every later Tank event was attributed to the sheet.
    ///
    /// The view event is asserted alongside the screen because the two have to stay a pair:
    /// `tank_viewed` is only comparable against `$screen: tank` if it fires wherever the
    /// screen does.
    ///
    /// Observed in production on the Settings → paywall pair during the App Review session on
    /// 2026-08-30, where three `settings_*` events arrived carrying `screen: paywall` minutes
    /// after the paywall had gone. This is the same defect, and Tank is where it costs most:
    /// it is the Home tab, so in ordinary use a good share of Tank events are recorded
    /// after a sheet has closed over them.
    ///
    /// Tank's own sheet is covered - walk reminders - by both routes it closes by: they
    /// arrive as different actions, and a fix that handles only one leaves the bug in
    /// place. A close button reaches the parent as a child delegate, while an interactive
    /// swipe-down nils the presentation without the child emitting anything at all - the
    /// commoner gesture, and the easier one to miss. (The Stats sheet was covered here too,
    /// until it became the Progress tab.)
    ///
    /// The paywall is not here. It is the one sheet Tank never presents from the tank screen:
    /// both call sites are in the navigation stack and neither pops first, so it always sits
    /// over a pushed picker and dismissing it reveals that picker. Covered where the stack is
    /// visible, in `TankNavigationStackFeatureTests`.
    @Test("dismissing any sheet re-announces the Tank screen, so later events stop reading the sheet's",
          arguments: TankSheetDismissal.allCases)
    func sheetDismissalRestoresScreenAttribution(dismissal: TankSheetDismissal) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            recorder: recorder,
            configureState: { dismissal.present(on: &$0) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(dismissal.action) {
            dismissal.clear(on: &$0)
        }

        await store.finish()
        let recorded = await recorder.commands
        // `contains` rather than an exact list: the point is that Tank announces itself
        // again, not that nothing else may be recorded alongside it. The view event is
        // matched on its id alone for the same reason - its payload is the whole creature
        // context, and restating it here would make this suite a second copy of the
        // `.onLoad` test that already owns that assertion.
        #expect(
            recorded.contains(.screen(.tank)),
            "Tank must re-announce its screen when the sheet closes (\(dismissal)); without it every later Tank event is misattributed to the sheet"
        )
        #expect(
            recorded.contains { command in
                if case let .track(event) = command { return event.id == .tankViewed }
                return false
            },
            "the view event must travel with the screen (\(dismissal)); without it `tank_viewed` counts fewer appearances than `$screen: tank` reports"
        )

        // The gesture half of a sheet's dismissal EVENT, which is a separate question from
        // the screen above and was missing until this. A close button reaches the child's
        // own `.closeTapped` and is reported from inside the sheet, but a swipe-down is
        // absorbed by this body's `.ifLet` and never reaches that reducer at all - so
        // without the parent emitting it, the commoner gesture left a visit with no
        // recorded outcome. Same hole the paywall carried.
        //
        // Filtered against every dismissal event this suite knows about rather than
        // against the one route's, so the assertion holds in both directions: a route that
        // owes an event records exactly it, and a route that owes none records none of
        // them - which is what stops a close button double-counting alongside its child.
        let dismissalEventIDs: Set<AnalyticsEventId> = [.walkRemindersDismissed]
        let recordedDismissals: [AnalyticsCommand] = recorded.filter { command in
            if case let .track(event) = command { return dismissalEventIDs.contains(event.id) }
            return false
        }
        let expectedDismissals: [AnalyticsCommand] = dismissal.expectedDismissalEvent.map { [$0] } ?? []
        #expect(
            recordedDismissals == expectedDismissals,
            "wrong dismissal event(s) from \(dismissal): only a swipe-down owes one from here - a close button is reported by the sheet itself"
        )
    }

    /// The paywall's dismissal EVENT is this feature's, even though its screen is not.
    ///
    /// The split is not a preference. `TankFeature` is scoped into the navigation stack as
    /// an earlier builder element, so by the time the stack's analytics map runs this
    /// reducer has finished and its `.ifLet` has already nil'd the presentation - a read of
    /// `state.tank.paywall` from up there is always nil, which is how the first attempt at
    /// this shipped as unreachable code. This map runs before that `.ifLet`, so it is the
    /// only place a swipe can still be told what it dismissed.
    ///
    /// Only this route. The sheet draws no close button and a full-screen cover has no
    /// swipe, so the hard gate never actually produces one - this is the backstop, driven
    /// here as the parent action, against a presentation that some day lets one close.
    @Test("swiping the paywall away reports the dismissal with the entry point that opened it")
    func paywallSwipeReportsDismissal() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            recorder: recorder,
            configureState: { $0.presentPaywall(entryPoint: .launchGate, presentation: .guided) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.paywall(.dismiss))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .paywallDismissed,
                properties: [
                    .entryPoint:   .string("launch_gate"),
                    .presentation: .string("guided"),
                ]
            )),
        ])
    }

    fileprivate static func makeStore(
        currentTank: Tank? = nil,
        lifetimeSteps: Int = 0,
        // A box the test keeps a handle on, for the one thing a plain Int cannot
        // express: a step count that MOVES. A delivery is `.stepsChanged` with no
        // payload - the reducer re-reads the shared slice - so a test of a segment
        // crossing has to write the new total into the same box the store reads.
        lifetimeStepsShared: Shared<Int>? = nil,
        lifetimeTanksStarted: Int = 0,
        galleryRecords: [GalleryRecord] = [],
        daysActive: Set<DayKey> = [],
        // Injected rather than left to the production `.fileStorage(URL.walkReminders)`
        // default, so every store gets its own schedule. Three reminders with two of them
        // enabled: the pill's count and the schedule's length are DIFFERENT numbers, so a
        // test asserting on either can't pass by reading the other.
        reminderSchedule: [WalkReminder] = [
            WalkReminder(hour: 8, minute: 0, isEnabled: true),
            WalkReminder(hour: 12, minute: 30, isEnabled: true),
            WalkReminder(hour: 18, minute: 0, isEnabled: false),
        ],
        soundEnabled: Bool = false,
        // Value-backed rather than left to `State.init`'s `.iapEntitlements`
        // default, which resolves the real persisted key and so reads whatever
        // the machine's App Group container happens to hold. That was survivable
        // while only the paywall branches looked at it; `tank_viewed` now reports
        // it, so an entitlement left on disk by another run could flip an
        // assertion in a test that says nothing about subscriptions.
        entitlement: Entitlement = .notSubscribed,
        // Value-backed like the entitlement, so a banner is drawn only where a test asks for one.
        subscriptionEnding: SubscriptionEnding? = nil,
        // Value-backed for the same reason: both are persisted app-storage keys, and a goal
        // or a cheered day left behind by another run would move today's-walk assertions.
        dailyWalkGoal: Int = 0,
        dailyWalkCheeredDay: Int = 0,
        // Value-backed as well: a persisted file, and a walk left behind by another test - or
        // shared between the cases of a parameterized one - would move today's-walk assertions.
        dailyWalk: DailyWalk? = nil,
        // A box the test keeps a handle on, for the one thing a plain value cannot express:
        // what is written to the slice, rather than what it ends up holding.
        dailyWalkShared: Shared<DailyWalk?>? = nil,
        // Value-backed as well: a persisted file, and an answer to the tour left behind by
        // another test would move the goal a thin week starts from.
        onboardingProfile: OnboardingProfile = OnboardingProfile(),
        // The day the diving buddy last said hello. Today's (`now`'s) by default, so the day's
        // hello stays out of every test that is not about it: a hello is a visit, with its own
        // state, timers and event. The buddy's tests pass `0`, a buddy that has never said one.
        diverHelloDay: Int? = nil,
        // Value-backed: a persisted file, and lines left used by another test would change the
        // line the buddy picks.
        diverLineHistory: DiverLineHistory = .fresh,
        // A box the test keeps a handle on, to see what the buddy writes back to its history.
        diverLineHistoryShared: Shared<DiverLineHistory>? = nil,
        now: Date = fixedNow,
        // Overrides `now` entirely, for the one thing a fixed instant cannot express: a
        // clock that MOVES. The day-scoped chrome's refresh reports a boundary only when
        // the day it wakes on differs from the day it was armed against, so a test of
        // that has to advance the date alongside the `TestClock`.
        date: DateGenerator? = nil,
        uuid: UUIDGenerator = .incrementing,
        // Only the archival breakdown effect queries HealthKit (per-day steps);
        // the in-memory mock returns a clean per-day series so completion tests
        // don't hang (Inert) or fail (Unimplemented) on it.
        healthKitService: any HealthKitService & Sendable = MockHealthKitService(),
        reviewPromptService: any ReviewPromptService = InertReviewPromptService(),
        // Completing default (not Inert), same reason as the haptics and sound
        // services below: the reminders sheet this feature presents reads
        // authorization on load, and a suspend-forever stub would hang
        // `store.finish()`. Tests that assert what was scheduled pass their own.
        notificationsService: any NotificationsService = PassthroughNotificationsService(),
        // Completing default (not Inert), same reason as the sound service
        // below: a stage advance fires the milestone buzz, so a suspend-forever
        // stub would hang `store.finish()` across much of this suite. Tests that
        // assert which haptic fired pass their own spy.
        hapticsService: any HapticsService = RecordingHapticsService(),
        sharingService: any SharingService & Sendable = InertSharingService(),
        ambientAudioService: any AmbientAudioService & Sendable = InertAmbientAudioService(),
        // Completing default (not Inert): the reaction + stage-transition SFX
        // hooks fire incidentally in sound-on tests (a celebration beat, the
        // completion bloom), and a suspend-forever stub would hang store.finish().
        // Tests that assert which effects fire pass their own recorder.
        soundEffectService: any SoundEffectService & Sendable = RecordingSoundEffectService(),
        // Empty by default rather than the bundled catalog, mirroring the naming
        // step's own harness: with nothing on offer `.onLoad` populates no
        // offers and no button, so every pre-existing assertion here stays
        // about tanks. The morph tests pass their own roster.
        variantRepository: any VariantRepository & Sendable = StubVariantRepository(),
        continuousClock: any Clock<Duration> = ImmediateClock(),
        recorder: RecordingAnalyticsProvider? = nil,
        // Applied after the shared slices are built, for the handful of tests that need a
        // state the factory's parameters don't reach - a presented sheet, for instance.
        configureState: (inout TankFeature.State) -> Void = { _ in }
    ) -> TestStoreOf<TankFeature> {
        var initialState = TankFeature.State(
            currentTank: Shared(value: currentTank),
            lifetimeSteps: lifetimeStepsShared ?? Shared(value: lifetimeSteps),
            lifetimeTanksStarted: Shared(value: lifetimeTanksStarted),
            galleryRecords: Shared(value: galleryRecords),
            daysActive: Shared(value: daysActive),
            reminderSchedule: Shared(value: reminderSchedule),
            soundEnabled: Shared(value: soundEnabled),
            weatherEnabled: Shared(value: false),
            entitlement: Shared(value: entitlement),
            subscriptionEnding: Shared(value: subscriptionEnding),
            dailyWalk: dailyWalkShared ?? Shared(value: dailyWalk),
            dailyWalkGoal: Shared(value: dailyWalkGoal),
            dailyWalkCheeredDay: Shared(value: dailyWalkCheeredDay),
            onboardingProfile: Shared(value: onboardingProfile),
            diverLineHistory: diverLineHistoryShared ?? Shared(value: diverLineHistory),
            diverHelloDay: Shared(value: diverHelloDay ?? DayKey(now).compactValue)
        )
        configureState(&initialState)
        return TestStore(initialState: initialState) {
            TankFeature()
        } withDependencies: {
            if let date { $0.date = date } else { $0.date.now = now }
            $0.uuid = uuid
            // English, so the diving buddy's lines - and so how long one takes to read - are
            // the same on every machine.
            $0.locale = Locale(identifier: "en_US")
            $0.locationService      = DeniedLocationService()
            $0.weatherService       = UnimplementedWeatherService()
            $0.healthKitService     = healthKitService
            $0.notificationsService = notificationsService
            $0.reviewPromptService  = reviewPromptService
            $0.hapticsService       = hapticsService
            $0.sharingService       = sharingService
            $0.ambientAudioService  = ambientAudioService
            $0.soundEffectService   = soundEffectService
            $0.variantRepository    = variantRepository
            $0.speciesRepository    = UnimplementedSpeciesRepository()
            // Journey is passed in explicitly via `.newTankConfirmed` (post
            // Journey-Picker step), so tank creation doesn't need this — but the
            // two share actions do: each resolves the tank's journey into the
            // card's water, falling back to `defaultJourney(for:)` on a miss.
            // The bundled live impl is also what the tests look up to construct
            // the expected payload.
            $0.journeyRepository    = BundledJourneyRepository()
            // Empty-provider impl so the `.analytics` modifier's `.run`
            // completes immediately. `InertAnalyticsService` suspends
            // forever, which leaves every tracked action in-flight and
            // fails TestStore's exhaustive-effects check. Tests that assert
            // emitted events pass a `RecordingAnalyticsProvider`.
            $0.analyticsService     = AnalyticsServiceImpl(
                providers: [recorder].compactMap { $0 }
            )
            // Default ImmediateClock is inert for the existing suite (no
            // TankFeature test triggers a clock effect); the stage-transition
            // forwarding test injects a TestClock to control the
            // CreatureSimulation timer deterministically.
            $0.continuousClock      = continuousClock
            // Seeded rather than left unset: a completed tank's celebration beat
            // and a double tap on the creature both pick a reaction at random,
            // and the unset dependency records an issue the moment it is read.
            // Most completion tests stop the beat with Reduce Motion before its
            // first pick, but `completedTankSilencesThunder` cannot - Reduce
            // Motion silences thunder by itself - so its beat keeps firing.
            $0.withRandomNumberGenerator = WithRandomNumberGenerator(LCRNG(seed: 1))
        }
    }
}

// MARK: - Morph purchase stub

/// Records which transactions were committed, so a test can assert the credit
/// was closed exactly once and only for a tank that actually carries a morph.
/// Scriptable morph roster.
///
/// Empty by default, so a test that says nothing about morphs gets a tank with
/// no button on it - the shape every pre-existing assertion here was written
/// against, and the one a premium species has for real.
private struct StubVariantRepository: VariantRepository {
    var variants: [CreatureVariant] = []
    func allVariants() -> [CreatureVariant] { variants }
    func variants(forSpeciesID id: String) -> [CreatureVariant] {
        variants.filter { $0.speciesID == id }
    }
}

// MARK: - Completion-handler stubs

/// A notifications service whose every member completes immediately, used as the
/// `makeStore` default.
///
/// It was introduced for the tank-completion push, whose effect would otherwise
/// hang on the inert stub. That push is gone; what keeps this here is the
/// walk-reminders sheet, the one thing under Tank that still reads notification
/// authorization, and the re-queue that follows a moved goal.
private struct PassthroughNotificationsService: NotificationsService {
    func requestAuthorization() async throws -> Bool { true }
    func isAuthorized() async -> Bool { true }
    func scheduleReminders(_ requests: [WalkReminderRequest]) async throws {}
    func cancelAllReminders() async {}
}

/// Scripted "steps since midnight" for the progress-share tests. Only
/// `cumulativeSteps` is modelled — the share effect is the sole caller — and a
/// `nil` script makes it throw, which is how a denied or failing Health read
/// reaches the card as "no today's steps" rather than a false zero. Every other
/// member is unreachable in these tests and returns a neutral value rather than
/// suspending, so `store.finish()` can't hang on an accidental call.
private struct StubTodayStepsHealthKitService: HealthKitService, Sendable {
    let todaySteps: Int?

    func requestAuthorization() async throws -> Bool { true }
    func cumulativeSteps(since startDate: Date) async throws -> Int {
        guard let todaySteps else { throw StubError.boom }
        return todaySteps
    }
    func dailySteps(from: Date, to: Date) async throws -> [DayCount] { [] }
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { $0.finish() } }
}

/// Today's walk as Health would answer it: a fixed day series for `dailySteps`, which is the
/// only member the walk reads. `cumulativeSteps` answers too, so an incidental probe finds steps
/// rather than a denial; everything else is unreachable here and returns a neutral value.
private struct StubWalkHealthKitService: HealthKitService, Sendable {
    let days: [DayCount]

    func requestAuthorization() async throws -> Bool { true }
    func cumulativeSteps(since startDate: Date) async throws -> Int { days.last?.count ?? 0 }
    func dailySteps(from: Date, to: Date) async throws -> [DayCount] { days }
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { $0.finish() } }
}

/// Records the last schedule it was asked to queue, so a test can assert what a re-queued
/// reminder says and that one was queued at all.
private actor CapturingReminderNotificationsService: NotificationsService {
    private(set) var lastRequests: [WalkReminderRequest]?
    private(set) var calls = 0

    /// The first request's words - the next reminder to fire.
    var lastTitle: String? { lastRequests?.first?.title }
    var lastBody: String? { lastRequests?.first?.body }
    /// The reminders the requests belong to, each once.
    var lastReminderIDs: Set<UUID> { Set(lastRequests?.map(\.reminderID) ?? []) }

    func requestAuthorization() async throws -> Bool { true }
    func isAuthorized() async -> Bool { true }
    func scheduleReminders(_ requests: [WalkReminderRequest]) async throws {
        lastRequests = requests
        calls += 1
    }
    func cancelAllReminders() async {}
}

/// An ambient service that models the ENGINE - what is actually sounding - rather than recording
/// what it was asked for, and holds each command until the test decides it lands.
///
/// `RecordingAmbientAudioService` answers "what did the reducer ask for", which is the question
/// the reducer tests need. It cannot answer "what is playing", and the two differ exactly when
/// two commands are in flight at once: each ambient effect is its own unstructured `Effect.run`
/// task handing work to an actor, so the order they REACH the engine is not the order they were
/// issued in and nothing outside this protocol pins it down.
///
/// So `play` and `stop` only queue, and `landLastFirst()` applies the queue in reverse - a legal
/// arrival order, not a contrived one. Landing applies the protocol's ordering rule (drop anything
/// older than the newest applied), which is the ONE thing this double borrows from the real
/// service: without it no engine could recover, and the test would only be restating that. What is
/// left under test is the caller's half - that it stamps its commands in decision order - and a
/// reducer that stamped them equal, or backwards, still fails here.
private actor QueuedAmbientAudioService: AmbientAudioService {

    /// Every command the reducer issued, in the order it issued them. `nil` is `stop`.
    private(set) var commands: [String?] = []

    /// What the engine is sounding once the queued commands have landed.
    private(set) var nowPlaying: String?

    private var pending: [(loop: String?, sequence: Int)] = []
    private var lastAppliedSequence = Int.min

    func play(journeyID: String, sequence: Int) async { enqueue(journeyID, sequence) }

    func stop(sequence: Int) async { enqueue(nil, sequence) }

    /// The weather layer is a separate axis with its own sequence, and nothing here exercises it.
    func setWeather(_ loop: String?, sequence: Int) async {}

    private func enqueue(_ loop: String?, _ sequence: Int) {
        commands.append(loop)
        pending.append((loop, sequence))
    }

    /// Lands the queued commands last-first - the newest reaches the engine before the one it
    /// superseded, which is the arrival order that used to leave the wrong loop playing.
    func landLastFirst() {
        for command in pending.reversed() {
            guard command.sequence > lastAppliedSequence else { continue }
            lastAppliedSequence = command.sequence
            nowPlaying = command.loop
        }
    }
}

/// Records how many times each buzz fired, so the completion test can assert the
/// celebration happens exactly once at the completion moment and the crossing
/// tests can assert the stage buzz fires once per segment walked.
private actor SpyHapticsService: HapticsService {
    private(set) var celebrateCount = 0
    private(set) var stageAdvancedCount = 0
    private(set) var dailyWalkMetCount = 0
    func celebrate() async { celebrateCount += 1 }
    func stageAdvanced() async { stageAdvancedCount += 1 }
    func dailyWalkMet() async { dailyWalkMetCount += 1 }
}

/// Every way the walk-reminders sheet, presented over the Tank, can close, as the actions
/// they reach the parent as. The Stats sheet had the same two routes until it became the
/// Progress tab.
///
/// Internal rather than `private` because it is a parameter of an `@Test` method, and Swift
/// requires the method to be no more visible than its parameter types.
enum TankSheetDismissal: CaseIterable, Sendable {
    case remindersCloseButton
    /// An interactive swipe-down. `ifLet` nils the presentation and the child never emits a
    /// delegate, so a fix hung off the delegate alone would silently miss this route.
    case remindersSwipeDown
    // The paywall is deliberately absent from this suite, which is about the SCREEN being
    // re-announced. It is only ever presented over a pushed picker, so dismissing it
    // reveals that picker rather than the tank, and only the navigation stack can see
    // which - `TankNavigationStackFeatureTests` covers that half.
    //
    // Its dismissal EVENT is the other way round and is covered above, in
    // `paywallSwipeReportsDismissal`: the stack cannot read the sheet by the time its map
    // runs, so `TankFeature` is the only place that route can be counted.

    var action: TankFeature.Action {
        switch self {
        case .remindersCloseButton: return .walkReminders(.presented(.delegate(.dismissed)))
        case .remindersSwipeDown:   return .walkReminders(.dismiss)
        }
    }

    /// The dismissal EVENT this route owes from the parent, if any.
    ///
    /// Only the swipe-downs do. A close button reaches the child's own `.closeTapped` and
    /// is reported from inside the sheet; a swipe-down is absorbed by this body's `.ifLet`
    /// and never reaches that reducer at all, so the parent is the only place it can be
    /// counted.
    ///
    /// The payload reads empty because the reminders schedule is seeded deliberately empty
    /// by `present(on:)`. The number is not the point - what those counts MEAN is pinned
    /// where they are produced, in `WalkRemindersFeatureTests`. What this owns is that the
    /// event fires on this route at all, carrying its payload rather than nothing.
    var expectedDismissalEvent: AnalyticsCommand? {
        switch self {
        case .remindersSwipeDown:
            return .track(.init(
                id: .walkRemindersDismissed,
                properties: [.reminderCount: .int(0), .enabledCount: .int(0)]
            ))
        case .remindersCloseButton:
            return nil
        }
    }

    /// Seeds the sheet this case dismisses, so the store starts in the state the dismissal
    /// is meant to leave.
    func present(on state: inout TankFeature.State) {
        switch self {
        case .remindersCloseButton, .remindersSwipeDown:
            // In-memory rather than the production fileStorage default, so this suite
            // gets an isolated schedule instead of sharing one across cases.
            state.walkReminders = WalkRemindersFeature.State(reminders: Shared(value: []))
        }
    }

    func clear(on state: inout TankFeature.State) {
        switch self {
        case .remindersCloseButton, .remindersSwipeDown: state.walkReminders = nil
        }
    }
}

// MARK: - Resubscribe banner

extension TankFeatureTests {

    /// A free trial cancelled with 55 hours, 57 minutes and 2 seconds left - Cal AI's own
    /// screenshot, which reads "2 days" beside a 55:57:02 countdown.
    fileprivate static let trialEnding = SubscriptionEnding(
        endsAt: fixedNow.addingTimeInterval(55 * 3_600 + 57 * 60 + 2),
        isFreeTrial: true,
        plan: .yearly
    )

    /// What the banner's two events carry for `trialEnding`.
    fileprivate static let trialEndingProperties: [AnalyticsParameterId: AnalyticsValue] = [
        .isFreeTrial: .bool(true),
        .daysLeft:    .int(2),
        .plan:        .string("yearly"),
    ]

    @Test("the banner is drawn while a subscription is ending, on a running or a finished tank")
    func bannerShowsWhileASubscriptionIsEnding() {
        let running = Self.makeStore(
            currentTank: Self.activeTank(),
            entitlement: Entitlement(status: .trialActive(until: Self.trialEnding.endsAt)),
            subscriptionEnding: Self.trialEnding
        )
        #expect(running.state.showsResubscribeBanner)

        let finished = Self.makeStore(
            currentTank: Self.activeTank(completedAt: Self.fixedNow),
            entitlement: Entitlement(status: .trialActive(until: Self.trialEnding.endsAt)),
            subscriptionEnding: Self.trialEnding
        )
        #expect(finished.state.showsResubscribeBanner)
    }

    @Test("no banner while nothing is ending, with no tank, or for a Lifetime owner")
    func noBannerWithoutACancellation() {
        let renewing = Self.makeStore(
            currentTank: Self.activeTank(),
            entitlement: Entitlement(status: .subscribed(renewsOn: Self.trialEnding.endsAt))
        )
        #expect(!renewing.state.showsResubscribeBanner)

        let tankless = Self.makeStore(currentTank: nil, subscriptionEnding: Self.trialEnding)
        #expect(!tankless.state.showsResubscribeBanner)

        // A subscription winding down beside a Lifetime purchase: the reader keeps everything
        // when it ends, so there is nothing to resubscribe for.
        let lifetime = Self.makeStore(
            currentTank: Self.activeTank(),
            entitlement: .lifetime,
            subscriptionEnding: Self.trialEnding
        )
        #expect(!lifetime.state.showsResubscribeBanner)
    }

    @Test("the banner's impression reports the period ending and the days left")
    func bannerImpressionIsReported() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            entitlement: Entitlement(status: .trialActive(until: Self.trialEnding.endsAt)),
            subscriptionEnding: Self.trialEnding,
            recorder: recorder
        )
        // The reducer settles what the tank draws after every action, which these cases say
        // nothing about: what they assert is the analytics.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.resubscribeBannerAppeared)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .tankResubscribeBannerViewed, properties: Self.trialEndingProperties)),
        ])
    }

    @Test("a cancelled paid plan draws no banner, reports nothing and opens no offer")
    func paidPlanEndingShowsNoBanner() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            entitlement: Entitlement(status: .subscribed(renewsOn: Self.fixedNow.addingTimeInterval(336 * 86_400))),
            subscriptionEnding: SubscriptionEnding(
                endsAt: Self.fixedNow.addingTimeInterval(336 * 86_400),
                isFreeTrial: false,
                plan: .yearly
            ),
            recorder: recorder
        )
        #expect(!store.state.showsResubscribeBanner)
        // The reducer settles what the tank draws after every action, which these cases say
        // nothing about: what they assert is the analytics and the missing offer.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.resubscribeBannerAppeared)
        await store.send(.resubscribeBannerTapped)

        await store.finish()
        #expect(store.state.resubscribeOffer == nil)
        #expect(await recorder.commands == [])
    }

    @Test("tapping Resubscribe opens the special offer on its own, and reports the tap")
    func tappingOpensTheSpecialOffer() async throws {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            entitlement: Entitlement(status: .trialActive(until: Self.trialEnding.endsAt)),
            subscriptionEnding: Self.trialEnding,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.resubscribeBannerTapped)

        let offer = try #require(store.state.resubscribeOffer)
        #expect(offer.entryPoint == .resubscribeBanner)
        #expect(offer.presentation == .specialOffer)
        // Its own slot, never the hard gate's.
        #expect(store.state.paywall == nil)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .tankResubscribeBannerTapped, properties: Self.trialEndingProperties)),
        ])
    }

    @Test("a tap opens nothing and reports nothing with no banner, or over a paywall")
    func tapWithoutABannerDoesNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let renewing = Self.makeStore(currentTank: Self.activeTank(), recorder: recorder)
        renewing.exhaustivity = .off(showSkippedAssertions: false)
        await renewing.send(.resubscribeBannerTapped)
        #expect(renewing.state.resubscribeOffer == nil)

        let gated = Self.makeStore(
            currentTank: Self.activeTank(),
            entitlement: Entitlement(status: .trialActive(until: Self.trialEnding.endsAt)),
            subscriptionEnding: Self.trialEnding,
            recorder: recorder
        ) {
            $0.paywall = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        }
        gated.exhaustivity = .off(showSkippedAssertions: false)
        await gated.send(.resubscribeBannerTapped)
        #expect(gated.state.resubscribeOffer == nil)

        await renewing.finish()
        await gated.finish()
        #expect(await recorder.commands == [])
    }

    @Test("closing the offer takes it down, reports the dismissal and announces the tank again")
    func closingTheOfferRevealsTheTank() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            entitlement: Entitlement(status: .trialActive(until: Self.trialEnding.endsAt)),
            subscriptionEnding: Self.trialEnding,
            recorder: recorder
        ) {
            $0.resubscribeOffer = PaywallFeature.State(entryPoint: .resubscribeBanner, presentation: .specialOffer)
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.resubscribeOffer(.presented(.delegate(.dismissed))))
        #expect(store.state.resubscribeOffer == nil)
        await store.receive(\.screenReappeared)

        await store.finish()
        let recorded = await recorder.commands
        let dismissals = recorded.filter {
            if case .track(let event) = $0 { return event.id == .paywallDismissed }
            return false
        }
        #expect(dismissals.count == 1)
        #expect(recorded.contains(.screen(.tank)))
    }

    @Test("a purchase from the offer takes it down and announces the tank again")
    func purchaseClosesTheOffer() async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            entitlement: Entitlement(status: .trialActive(until: Self.trialEnding.endsAt)),
            subscriptionEnding: Self.trialEnding
        ) {
            $0.resubscribeOffer = PaywallFeature.State(entryPoint: .resubscribeBanner, presentation: .specialOffer)
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        let outcome = PaywallFeature.Outcome(
            entitlement: Entitlement(status: .subscribed(renewsOn: Self.trialEnding.endsAt))
        )
        await store.send(.resubscribeOffer(.presented(.delegate(.subscribed(outcome)))))
        #expect(store.state.resubscribeOffer == nil)
        // It starts no tank, as the hard gate's purchase can.
        #expect(store.state.currentTank?.id == Self.tankID)
        await store.receive(\.screenReappeared)
    }

    @Test("the hard gate going up takes the offer down: one full-screen cover at a time")
    func gateReplacesTheOffer() {
        var state = Self.makeStore(currentTank: Self.activeTank(), subscriptionEnding: Self.trialEnding).state
        state.resubscribeOffer = PaywallFeature.State(entryPoint: .resubscribeBanner, presentation: .specialOffer)

        state.presentPaywall(entryPoint: .launchGate, presentation: .guided)

        #expect(state.resubscribeOffer == nil)
        #expect(state.paywall?.entryPoint == .launchGate)
    }

    // MARK: What the banner says

    @Test("the headline counts whole days, then hours, then under an hour")
    func remainingRoundsDown() {
        let now = Self.fixedNow
        #expect(ResubscribeBannerCopy.remaining(until: Self.trialEnding.endsAt, now: now) == .days(2))
        #expect(ResubscribeBannerCopy.remaining(until: now.addingTimeInterval(86_400), now: now) == .days(1))
        #expect(ResubscribeBannerCopy.remaining(until: now.addingTimeInterval(86_399), now: now) == .hours(23))
        #expect(ResubscribeBannerCopy.remaining(until: now.addingTimeInterval(3_600), now: now) == .hours(1))
        #expect(ResubscribeBannerCopy.remaining(until: now.addingTimeInterval(3_599), now: now) == .underAnHour)
        #expect(ResubscribeBannerCopy.remaining(until: now.addingTimeInterval(-60), now: now) == .underAnHour)
    }

    @Test("the countdown runs hours past 24, and is not drawn past 99 hours")
    func countdownSplitsTheTime() {
        let now = Self.fixedNow
        let countdown = ResubscribeBannerCopy.countdown(until: Self.trialEnding.endsAt, now: now)
        #expect(countdown?.hours == 55)
        #expect(countdown?.minutes == 57)
        #expect(countdown?.seconds == 2)

        let lastDrawn = ResubscribeBannerCopy.countdown(until: now.addingTimeInterval(99 * 3_600 + 3_599), now: now)
        #expect(lastDrawn?.hours == 99)
        #expect(ResubscribeBannerCopy.countdown(until: now.addingTimeInterval(100 * 3_600), now: now) == nil)
    }

    @Test("days left round down and never go below zero")
    func daysLeftRoundDown() {
        let now = Self.fixedNow
        #expect(ResubscribeBannerCopy.daysLeft(until: Self.trialEnding.endsAt, now: now) == 2)
        #expect(ResubscribeBannerCopy.daysLeft(until: now.addingTimeInterval(3_600), now: now) == 0)
        #expect(ResubscribeBannerCopy.daysLeft(until: now.addingTimeInterval(-3_600), now: now) == 0)
    }
}

// MARK: - The diving buddy's visits

extension TankFeatureTests {

    /// Today, as the buddy keys its hello.
    fileprivate static var buddyToday: DayKey { DayKey(fixedNow) }

    /// What both buddy events carry: the creature context the tank's view events share, and
    /// the visit's moment. Never anything of the line.
    fileprivate static func diverPayload(
        _ moment: String,
        stage: String = "hatchling",
        index: Int = 0
    ) -> [AnalyticsParameterId: AnalyticsValue] {
        [
            .tankId:             .string(tankID.uuidString),
            .speciesId:          .string("goldfish"),
            .journeyId:          .string(""),
            .creatureStage:      .string(stage),
            .creatureStageIndex: .int(index),
            .moment:             .string(moment),
        ]
    }

    /// How long a line stays up once the diver has arrived: the shared reveal's reading time
    /// for it in English, then the hold.
    fileprivate static func diverReadingWait(_ line: DiverLine) -> Duration {
        let words = RevealedWords(line.text(locale: Locale(identifier: "en_US"))).count
        let reading = WordRevealRenderer.readingTime(words: words, reveals: true, reduceMotion: false)
        return .seconds(reading + TankFeature.diverHold)
    }

    /// The day's hello opens on this for the fixture tank: its day (it started the day before
    /// `fixedNow`) and its first stage, in English.
    fileprivate static var helloAnnouncement: DiverLine {
        .dayAndStage(
            day: TankDayCounter.dayNumber(startedAt: activeTank().startedAt, now: fixedNow),
            name: "Goldie",
            stage: "Hatchling"
        )
    }

    /// Reads the day's opening announcement out: the hello's visit, talking, holds it for its
    /// reading time, then says its hello in place. Returns the hello it moved on to.
    @discardableResult
    fileprivate static func readHelloAnnouncement(
        _ store: TestStoreOf<TankFeature>,
        clock: TestClock<Duration>,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws -> DiverLine {
        let visit = try #require(store.state.diverVisit, sourceLocation: sourceLocation)
        guard case .dayAndStage = visit.line else {
            Issue.record("the hello should open on the day and the stage", sourceLocation: sourceLocation)
            return visit.line
        }
        let hello = try #require(visit.nextLine, sourceLocation: sourceLocation)
        await clock.advance(by: diverReadingWait(visit.line))
        await store.receive(\.diverDepartureDue)
        #expect(store.state.diverVisit?.id == visit.id, "the same visit", sourceLocation: sourceLocation)
        #expect(store.state.diverVisit?.moment == .hello, sourceLocation: sourceLocation)
        #expect(store.state.diverVisit?.line == hello, sourceLocation: sourceLocation)
        #expect(store.state.diverVisit?.nextLine == nil, sourceLocation: sourceLocation)
        #expect(store.state.diverVisit?.phase == .talking, sourceLocation: sourceLocation)
        #expect(store.state.diverVisit?.isDepartureScheduled == true, sourceLocation: sourceLocation)
        return hello
    }

    /// The hello story's first part, as a buddy that has said nothing yet tells it. The story
    /// names only the companion and draws on no chance, so any seed gives the same pick.
    fileprivate static func firstHello(history: DiverLineHistory = .fresh) -> DiverPick {
        DiverLinePicker.pick(
            .hello,
            context: DiverLineContext(name: "Goldie"),
            history: history,
            today: buddyToday,
            seed: 0
        )
    }

    /// The whole hello: the first look of the day brings it, the diver rises, says what day it is
    /// and the creature's stage, then its hello line, each read and held, and ducks away - with
    /// the story's first part written to the persisted history, the day written down, and one
    /// `diver_visit_shown` and nothing else reported.
    @Test("the first look of the day brings the buddy's hello: it rises, says the day and the stage, then its hello, and ducks away")
    func helloVisitsOnTheFirstLookOfTheDay() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let history = Shared(value: DiverLineHistory.fresh)
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            diverHelloDay: 0,
            diverLineHistoryShared: history,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
            continuousClock: clock,
            recorder: recorder,
            configureState: { _ = $0.reduce(canReadSteps: true) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        let visit = try #require(store.state.diverVisit)
        let first = Self.firstHello()
        #expect(visit.moment == .hello)
        #expect(visit.phase == .arriving)
        #expect(visit.pose == .wave)
        #expect(visit.expression == .happy)
        #expect(visit.line == Self.helloAnnouncement)
        #expect(visit.nextLine == first.line)
        #expect(history.wrappedValue == first.history)
        #expect(store.state.diverHelloDay == Self.buddyToday.compactValue)
        await store.receive(\.diverVisitShown)

        await clock.advance(by: TankFeature.diverArrival)
        await store.receive(\.diverArrived)
        #expect(store.state.diverVisit?.phase == .talking)
        #expect(store.state.diverVisit?.isDepartureScheduled == true)

        // The announcement first, then the hello in place.
        let hello = try await Self.readHelloAnnouncement(store, clock: clock)
        #expect(hello == first.line)

        // Up for as long as the line takes to read and the hold after it, and no shorter.
        let wait = Self.diverReadingWait(first.line)
        await clock.advance(by: wait - .milliseconds(50))
        await store.skipReceivedActions()
        #expect(store.state.diverVisit?.phase == .talking)
        await clock.advance(by: .milliseconds(50))
        await store.receive(\.diverDepartureDue)
        #expect(store.state.diverVisit?.phase == .leaving)
        await clock.advance(by: TankFeature.diverDeparture)
        await store.receive(\.diverLeft)
        #expect(store.state.diverVisit == nil)
        await store.finish()

        // The arrival, the departure and the exit are the visit's own bookkeeping: untracked.
        #expect(await recorder.commands == [
            .track(.init(id: .diverVisitShown, properties: Self.diverPayload("hello"))),
        ])
    }

    /// The tour hands the reader over under a curtain of bubbles. The buddy says nothing under
    /// it, and its first word comes two seconds after it has gone, so the reader takes in their
    /// tank first; the visit rises its arrival's length before that.
    @Test("after the tour's hand-off curtain the buddy's first word comes two seconds after it has gone")
    func helloWaitsTwoSecondsAfterTheHandOffCurtain() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            diverHelloDay: 0,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
            continuousClock: clock,
            recorder: recorder,
            configureState: { state in
                _ = state.reduce(canReadSteps: true)
                state.isSceneVisible = false
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        // The tank appears under the curtain: no hello there.
        await store.send(.handOffCurtainChanged(true))
        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.diverVisit == nil)
        // Reported again unchanged: nothing.
        await store.send(.handOffCurtainChanged(true))

        // The curtain goes: still quiet, until its quiet is over.
        await store.send(.handOffCurtainChanged(false))
        #expect(store.state.diverQuietAfterHandOff)
        #expect(store.state.diverVisit == nil)
        await clock.advance(by: TankFeature.diverHandOffQuiet - .milliseconds(1))
        #expect(store.state.diverVisit == nil)
        await clock.advance(by: .milliseconds(1))
        await store.receive(\.diverHandOffQuietEnded)
        #expect(store.state.diverVisit?.moment == .hello)
        #expect(store.state.diverVisit?.phase == .arriving)

        // Its line starts coming in two seconds after the curtain went.
        await clock.advance(by: TankFeature.diverArrival)
        await store.receive(\.diverArrived)
        #expect(store.state.diverVisit?.phase == .talking)
        #expect(TankFeature.diverHandOffQuiet + TankFeature.diverArrival == .seconds(2))

        await store.skipInFlightEffects()
        await store.skipReceivedActions()
        // The curtain's comings and goings are untracked; only the visit is reported.
        #expect(await recorder.commands == [
            .track(.init(id: .diverVisitShown, properties: Self.diverPayload("hello"))),
        ])
    }

    /// A hello is owed to the first look, not spent on a tank nobody can see; a visit the screen
    /// stops showing ends there; and the day's hello is the day's only one.
    @Test("the hello waits for somebody to look, ends when they look away, and comes once a day")
    func helloWaitsForALookAndComesOncePerDay() async {
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            diverHelloDay: 0,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
            continuousClock: clock,
            configureState: { state in
                _ = state.reduce(canReadSteps: true)
                state.isSceneVisible = false
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.refreshDailyWalk)
        await store.receive(\.dailyWalkLoaded)
        #expect(store.state.diverVisit == nil)
        #expect(store.state.diverHelloDay == 0)

        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.diverVisit?.moment == .hello)

        await store.send(.sceneVisibilityChanged(false))
        #expect(store.state.diverVisit == nil)

        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.diverVisit == nil)
        await store.finish()
    }

    /// The hello comes on the daily cheer's conditions, readable steps aside, and with nothing
    /// else on the tank: not before HealthSync has answered, not while the first tank's greeting
    /// is waiting for its tap, not under a sheet, not twice in a day.
    @Test("no hello before the access answer, during the first tank's greeting, under a sheet, or twice a day")
    func helloWaitsForTheCheersConditions() async {
        let cases: [(String, Int, (inout TankFeature.State) -> Void)] = [
            ("no access answer yet", 0, { _ in }),
            ("first tank's greeting", 0, { state in
                _ = state.reduce(canReadSteps: true)
                state.firstTankGreeting = TankFeature.FirstTankGreeting(tankID: Self.tankID, phase: .prompt)
            }),
            ("a sheet over the tank", 0, { state in
                _ = state.reduce(canReadSteps: true)
                state.walkReminders = WalkRemindersFeature.State(reminders: Shared(value: []))
            }),
            ("already said today", Self.buddyToday.compactValue, { _ = $0.reduce(canReadSteps: true) }),
        ]
        for (name, helloDay, configure) in cases {
            let store = Self.makeStore(
                currentTank: Self.activeTank(),
                diverHelloDay: helloDay,
                healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
                configureState: { state in
                    configure(&state)
                    state.isSceneVisible = false
                }
            )
            store.exhaustivity = .off(showSkippedAssertions: false)

            await store.send(.sceneVisibilityChanged(true))
            #expect(store.state.diverVisit == nil, "\(name)")
            #expect(store.state.diverHelloDay == helloDay, "\(name)")
            await store.finish()
        }
    }

    /// Steps that cannot be read do not keep the buddy away. Its hello is then the line that
    /// points at the connect note under the bar, said in the story's place: the story stays
    /// where it was, for the first hello once steps arrive. Reported as the day's hello, and
    /// gone like one once read.
    @Test("with steps unreadable the buddy still says hello, pointing at the connect note, and the story waits")
    func helloWithoutStepsPointsAtTheConnectNote() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let history = Shared(value: DiverLineHistory.fresh)
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            diverHelloDay: 0,
            diverLineHistoryShared: history,
            continuousClock: clock,
            recorder: recorder,
            configureState: { state in
                _ = state.reduce(canReadSteps: false)
                state.isSceneVisible = false
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        #expect(store.state.showsStepsConnectPrompt)

        await store.send(.sceneVisibilityChanged(true))
        let visit = try #require(store.state.diverVisit)
        #expect(visit.moment == .hello)
        #expect(visit.pose == .wave)
        #expect(visit.line == Self.helloAnnouncement)
        #expect(visit.nextLine == .stepsAccessNeeded(name: "Goldie"))
        #expect(history.wrappedValue == .fresh)
        #expect(store.state.diverHelloDay == Self.buddyToday.compactValue)
        await store.receive(\.diverVisitShown)

        await clock.advance(by: TankFeature.diverArrival)
        await store.receive(\.diverArrived)
        let hello = try await Self.readHelloAnnouncement(store, clock: clock)
        await clock.advance(by: Self.diverReadingWait(hello))
        await store.receive(\.diverDepartureDue)
        await clock.advance(by: TankFeature.diverDeparture)
        await store.receive(\.diverLeft)
        #expect(store.state.diverVisit == nil)
        await store.finish()

        #expect(await Self.tracked(.diverVisitShown, in: recorder) == [
            .track(.init(id: .diverVisitShown, properties: Self.diverPayload("hello"))),
        ])
    }

    /// The story carries on from the history the last launch persisted: tomorrow's hello is its
    /// second part, not its first again.
    @Test("the next day's hello tells the story's next part, from the persisted history")
    func helloStoryCarriesOnFromThePersistedHistory() async throws {
        let told = Self.firstHello().history
        let yesterday = try #require(Self.buddyToday.adding(days: -1, in: .current))
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            diverHelloDay: yesterday.compactValue,
            diverLineHistory: told,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
            continuousClock: clock,
            configureState: { state in
                _ = state.reduce(canReadSteps: true)
                state.isSceneVisible = false
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        let second = Self.firstHello(history: told)
        #expect(store.state.diverVisit?.nextLine == second.line)
        #expect(store.state.diverVisit?.nextLine != Self.firstHello().line)
        #expect(store.state.diverLineHistory == second.history)
        #expect(store.state.diverLineHistory.storyPartsTold == 2)

        await store.send(.sceneVisibilityChanged(false))
        await store.finish()
    }

    /// A goal met before the day's first look is both moments due at once: the cheer goes, the
    /// buddy comes for the high five with it, and that visit is the day's hello.
    @Test("a goal met before the day's first look brings the high five in the hello's place")
    func goalMetTakesTheHellosPlace() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            dailyWalkGoal: 4_800,
            dailyWalk: DailyWalk(day: Self.buddyToday, steps: 5_200, goal: 4_800),
            diverHelloDay: 0,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 5_200)),
            continuousClock: clock,
            recorder: recorder,
            configureState: { state in
                _ = state.reduce(canReadSteps: true)
                state.isSceneVisible = false
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        let visit = try #require(store.state.diverVisit)
        #expect(visit.moment == .goalMet)
        #expect(visit.pose == .highFive)
        #expect(visit.expression == .happy)
        #expect(store.state.dailyWalkCheeredDay == Self.buddyToday.compactValue)
        #expect(store.state.diverHelloDay == Self.buddyToday.compactValue)
        // The loop the high five lands on starts with it.
        await store.receive(\.simulation.dailyWalkMet)
        #expect(store.state.simulation.activeReaction == .loop)

        // Through the loop, the visit and its exit: no hello follows it.
        await clock.advance(by: .seconds(60))
        await store.skipReceivedActions()
        #expect(store.state.diverVisit == nil)
        await store.finish()

        #expect(await Self.tracked(.diverVisitShown, in: recorder) == [
            .track(.init(id: .diverVisitShown, properties: Self.diverPayload("goal_met"))),
        ])
    }

    /// A goal met while the hello is on screen turns that visit into the goal's: one buddy, in
    /// place, saying the goal's line - reported as a second moment, not a second visit.
    @Test("a goal met while the hello is up turns the same visit into the high five")
    func goalMetTurnsTheHelloIntoTheHighFive() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            dailyWalkGoal: 4_800,
            diverHelloDay: 0,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 5_200)),
            continuousClock: clock,
            recorder: recorder,
            configureState: { state in
                _ = state.reduce(canReadSteps: true)
                state.isSceneVisible = true
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        // The read is asked for with no walk known yet, so nothing stops the hello.
        await store.send(.refreshDailyWalk)
        let hello = try #require(store.state.diverVisit)
        #expect(hello.moment == .hello)
        await store.receive(\.diverVisitShown)

        await store.receive(\.dailyWalkLoaded)
        let goal = try #require(store.state.diverVisit)
        #expect(goal.id == hello.id)
        #expect(goal.moment == .goalMet)
        #expect(goal.line != hello.line)
        // The high five is said instead of the day's announcement and hello, not before either.
        #expect(goal.nextLine == nil)
        await store.receive(\.simulation.dailyWalkMet)

        await clock.advance(by: .seconds(60))
        await store.skipReceivedActions()
        await store.finish()

        #expect(await Self.tracked(.diverVisitShown, in: recorder) == [
            .track(.init(id: .diverVisitShown, properties: Self.diverPayload("hello"))),
            .track(.init(id: .diverVisitShown, properties: Self.diverPayload("goal_met"))),
        ])
    }

    /// A stage-up brings the buddy in, amazed, as it starts. The next stage-up of a run, before
    /// the buddy has gone, keeps the same visit; it leaves only once the stage-ups are over.
    /// Every transformation starts and ends exactly when it would with no buddy at all.
    @Test("a run of stage-ups gets one visit, which stays through all of them and never delays one")
    func stageUpVisitStaysThroughARun() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            continuousClock: clock,
            recorder: recorder,
            configureState: { state in
                _ = state.reduce(canReadSteps: true)
                state.isSceneVisible = true
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        let stages = Self.goldfish.growthStages

        await store.send(.simulation(.stageAdvanced(stage: stages[1], index: 1)))
        let visit = try #require(store.state.diverVisit)
        #expect(visit.moment == .stageUp)
        #expect(visit.pose == .wave)
        #expect(visit.expression == .amazed)
        #expect(store.state.simulation.activeStageTransition != nil)
        await store.receive(\.diverVisitShown)

        await clock.advance(by: TankFeature.diverArrival)
        await store.receive(\.diverArrived)
        // In place, and staying while the stage-up plays.
        #expect(store.state.diverVisit?.phase == .talking)
        #expect(store.state.diverVisit?.isDepartureScheduled == false)

        await clock.advance(by: StageTransition.duration - TankFeature.diverArrival)
        await store.receive(\.simulation.stageTransitionFinished)
        #expect(store.state.diverVisit?.isDepartureScheduled == true)

        // The next stage-up of the run, before the buddy has gone: the same visit stays.
        await store.send(.simulation(.stageAdvanced(stage: stages[2], index: 2)))
        #expect(store.state.simulation.activeStageTransition != nil)
        #expect(store.state.diverVisit?.id == visit.id)
        #expect(store.state.diverVisit?.isDepartureScheduled == false)

        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)
        #expect(store.state.diverVisit?.isDepartureScheduled == true)

        await clock.advance(by: Self.diverReadingWait(visit.line))
        await store.receive(\.diverDepartureDue)
        await clock.advance(by: TankFeature.diverDeparture)
        await store.receive(\.diverLeft)
        #expect(store.state.diverVisit == nil)
        await store.finish()

        #expect(await Self.tracked(.diverVisitShown, in: recorder) == [
            .track(.init(id: .diverVisitShown, properties: Self.diverPayload("stage_up"))),
        ])
    }

    /// The buddy peeks in as the bar stops at its line, and the stage-up the bar stopped for
    /// starts on the very next action and finishes on time, the travel ending with it, exactly
    /// as `stageUpPlaysWhenTheBarReachesItsLine` has it with no buddy.
    @Test("the buddy's stage-up visit holds up neither the bar's travel nor the stage-up")
    func stageUpVisitDelaysNothing() async throws {
        let steps = Shared<Int>(value: 9_000)
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeStepsShared: steps,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
            continuousClock: clock,
            configureState: { state in
                _ = state.reduce(canReadSteps: true)
                state.isSceneVisible = true
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.progression(.start))

        steps.withLock { $0 = 10_000 }
        await store.send(.progression(.stepsChanged))
        await store.receive(\.progression.delegate.creatureAdvanced)
        // Nothing yet: the bar is still short of its line.
        #expect(store.state.diverVisit == nil)

        await store.receive(\.stepsBarLegStarted)
        try await Self.advanceLeg(of: store, clock: clock, from: 9_000, to: 10_000)
        await store.receive(\.stepsBarLegFinished)
        // In as the bar stops at the line, a beat before the transformation.
        #expect(store.state.diverVisit?.moment == .stageUp)
        await store.receive(\.simulation.stageAdvanced)
        #expect(store.state.simulation.activeStageTransition != nil)
        #expect(store.state.displayedStageIndex == 1)

        await clock.advance(by: TankFeature.diverArrival)
        await store.receive(\.diverArrived)
        await clock.advance(by: StageTransition.duration - TankFeature.diverArrival)
        await store.receive(\.simulation.stageTransitionFinished)
        #expect(store.state.simulation.activeStageTransition == nil)
        #expect(store.state.stepsBarTravel == nil)
        #expect(store.state.diverVisit?.isDepartureScheduled == true)

        await clock.advance(by: .seconds(60))
        await store.skipReceivedActions()
        #expect(store.state.diverVisit == nil)
        await store.finish()
    }

    /// The completed tank's visit arrives with the completion bloom, which plays as it always
    /// has, cheering - and stays: no line read or tap sends it away.
    @Test("a completed tank brings the buddy cheering with the bloom, and it stays, a tap included")
    func completedVisitArrivesWithTheBloomAndStays() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeSteps: 40_000,
            lifetimeTanksStarted: 1,
            continuousClock: clock,
            recorder: recorder,
            configureState: { state in
                _ = state.reduce(canReadSteps: true)
                state.isSceneVisible = true
                // Stops the celebration beat repeating, so `finish()` can drain.
                state.reduceMotion = true
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.delegate(.tankCompletedOnLaunch)))
        let visit = try #require(store.state.diverVisit)
        #expect(visit.moment == .completed)
        #expect(visit.pose == .raised)
        #expect(visit.expression == .cheering)
        // The bloom plays as it would with no buddy, sent by the archival ahead of the visit's
        // report.
        await store.receive(\.simulation.completionBloom)
        #expect(store.state.simulation.activeStageTransition != nil)
        await store.receive(\.diverVisitShown)

        await clock.advance(by: TankFeature.diverArrival)
        await store.receive(\.diverArrived)
        #expect(store.state.diverVisit?.phase == .talking)
        #expect(store.state.diverVisit?.isDepartureScheduled == false)

        await clock.advance(by: .seconds(120))
        await store.skipReceivedActions()
        #expect(store.state.diverVisit?.id == visit.id)
        #expect(store.state.diverVisit?.phase == .talking)

        await store.send(.diverTapped)
        #expect(store.state.diverVisit?.line != visit.line)
        #expect(store.state.diverVisit?.isDepartureScheduled == false)
        await clock.advance(by: .seconds(120))
        await store.skipReceivedActions()
        #expect(store.state.diverVisit?.phase == .talking)
        await store.finish()

        let completed = Self.diverPayload("completed", stage: "mature", index: 4)
        #expect(await Self.tracked(.diverVisitShown, in: recorder) == [
            .track(.init(id: .diverVisitShown, properties: completed)),
        ])
        #expect(await Self.tracked(.diverLineTapped, in: recorder) == [
            .track(.init(id: .diverLineTapped, properties: completed)),
        ])
    }

    /// A buddy on screen when the tank completes - a stage-up's, at the last stage - turns to
    /// the completion in place rather than leaving and coming back.
    @Test("a buddy already on screen when the tank completes turns to the completion in place")
    func visitOnScreenTurnsToTheCompletion() async throws {
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeSteps: 40_000,
            lifetimeTanksStarted: 1,
            configureState: { state in
                _ = state.reduce(canReadSteps: true)
                state.isSceneVisible = true
                state.reduceMotion = true
                state.diverVisitCount = 1
                state.diverVisit = TankFeature.DiverVisit(
                    id: 1,
                    tankID: Self.tankID,
                    moment: .stageUp,
                    line: .greeting,
                    phase: .talking,
                    isDepartureScheduled: true
                )
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.delegate(.tankCompletedOnLaunch)))
        let visit = try #require(store.state.diverVisit)
        #expect(visit.id == 1)
        #expect(visit.moment == .completed)
        #expect(visit.phase == .talking)
        #expect(visit.isDepartureScheduled == false)
        await store.skipReceivedActions()
        await store.finish()
    }

    /// A tap is a new line from the taps' pools, counted in the persisted history, and the wait
    /// to leave starts over for it: past where the first line's wait would have ended, the buddy
    /// is still there.
    @Test("a tap brings another line, persisted in the history, and starts the wait to leave over")
    func tapBringsAnotherLineAndResetsTheWait() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let history = Shared(value: DiverLineHistory.fresh)
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            diverHelloDay: 0,
            diverLineHistoryShared: history,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
            continuousClock: clock,
            recorder: recorder,
            configureState: { _ = $0.reduce(canReadSteps: true) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        await store.receive(\.diverVisitShown)
        await clock.advance(by: TankFeature.diverArrival)
        await store.receive(\.diverArrived)
        let hello = try await Self.readHelloAnnouncement(store, clock: clock)

        await clock.advance(by: Self.diverReadingWait(hello) - .milliseconds(100))
        await store.send(.diverTapped)
        let tapped = try #require(store.state.diverVisit).line
        #expect(tapped != hello)
        #expect(history.wrappedValue.day == Self.buddyToday)
        #expect(history.wrappedValue.linesToday == 1)
        #expect(history.wrappedValue.storyPartsTold == 1)

        await clock.advance(by: .milliseconds(200))
        await store.skipReceivedActions()
        #expect(store.state.diverVisit?.phase == .talking)

        await clock.advance(by: Self.diverReadingWait(tapped) - .milliseconds(200))
        await store.receive(\.diverDepartureDue)
        #expect(store.state.diverVisit?.phase == .leaving)
        // The diver stays on screen: a tap while the line fades begins a visit of its own.
        await store.send(.diverTapped)
        let again = try #require(store.state.diverVisit)
        #expect(again.id == 2)
        #expect(again.moment == .tapped)
        #expect(again.phase == .arriving)
        await clock.advance(by: TankFeature.diverArrival)
        await store.receive(\.diverArrived)
        await clock.advance(by: Self.diverReadingWait(again.line))
        await store.receive(\.diverDepartureDue)
        await clock.advance(by: TankFeature.diverDeparture)
        await store.receive(\.diverLeft)
        #expect(store.state.diverVisit == nil)
        await store.finish()

        #expect(await Self.tracked(.diverLineTapped, in: recorder) == [
            .track(.init(id: .diverLineTapped, properties: Self.diverPayload("hello"))),
            .track(.init(id: .diverLineTapped, properties: Self.diverPayload("tapped"))),
        ])
    }

    /// A tap while the buddy announces the day and the stage moves straight on to its hello,
    /// which gets its own time to be read, rather than drawing a joke in front of it.
    @Test("a tap on the day's announcement moves on to the hello")
    func tapOnTheAnnouncementMovesOnToTheHello() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let history = Shared(value: DiverLineHistory.fresh)
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            diverHelloDay: 0,
            diverLineHistoryShared: history,
            healthKitService: StubWalkHealthKitService(days: Self.walkWeek(today: 1_000)),
            continuousClock: clock,
            recorder: recorder,
            configureState: { _ = $0.reduce(canReadSteps: true) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
        await store.receive(\.diverVisitShown)
        await clock.advance(by: TankFeature.diverArrival)
        await store.receive(\.diverArrived)
        let visit = try #require(store.state.diverVisit)
        #expect(visit.line == Self.helloAnnouncement)
        let hello = try #require(visit.nextLine)

        await clock.advance(by: .milliseconds(500))
        await store.send(.diverTapped)
        #expect(store.state.diverVisit?.line == hello)
        #expect(store.state.diverVisit?.nextLine == nil)
        // No tap line drawn: the hello was already picked.
        #expect(history.wrappedValue.linesToday == 0)

        // The hello's own reading time, from the tap.
        await clock.advance(by: Self.diverReadingWait(hello) - .milliseconds(50))
        await store.skipReceivedActions()
        #expect(store.state.diverVisit?.phase == .talking)
        await clock.advance(by: .milliseconds(50))
        await store.receive(\.diverDepartureDue)
        #expect(store.state.diverVisit?.phase == .leaving)
        await clock.advance(by: TankFeature.diverDeparture)
        await store.receive(\.diverLeft)
        await store.finish()
    }

    /// The diver is always on the tank: a tap on it at rest, between visits, begins a `tapped`
    /// visit with a line from the taps' pools, which goes like a hello's; both of its events
    /// carry the `tapped` moment.
    @Test("a tap on the resting diver begins a tapped visit")
    func tapOnTheRestingDiverBeginsAVisit() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            diverHelloDay: Self.buddyToday.compactValue,
            continuousClock: clock,
            recorder: recorder,
            configureState: { state in
                _ = state.reduce(canReadSteps: true)
                state.isSceneVisible = true
            }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)
        #expect(store.state.showsDiver)
        #expect(store.state.diverVisit == nil)

        await store.send(.diverTapped)
        let visit = try #require(store.state.diverVisit)
        #expect(visit.moment == .tapped)
        #expect(visit.phase == .arriving)
        await store.receive(\.diverVisitShown)
        await clock.advance(by: TankFeature.diverArrival)
        await store.receive(\.diverArrived)
        await clock.advance(by: Self.diverReadingWait(visit.line))
        await store.receive(\.diverDepartureDue)
        await clock.advance(by: TankFeature.diverDeparture)
        await store.receive(\.diverLeft)
        #expect(store.state.diverVisit == nil)
        await store.finish()

        #expect(await Self.tracked(.diverLineTapped, in: recorder) == [
            .track(.init(id: .diverLineTapped, properties: Self.diverPayload("tapped"))),
        ])
        #expect(await Self.tracked(.diverVisitShown, in: recorder) == [
            .track(.init(id: .diverVisitShown, properties: Self.diverPayload("tapped"))),
        ])
    }

    /// The diving buddy's line centres itself under the creature's resting bottom edge: the
    /// band's middle and half the creature's drawn height, once both are known.
    @Test("the creature's resting bottom edge needs the band and the creature's height")
    func creatureRestingBottomNeedsBothMeasures() {
        var state = Self.makeStore(currentTank: Self.activeTank()).state
        #expect(state.creatureRestingBottomY == nil)

        state.simulation.bandCenterY = 400
        #expect(state.creatureRestingBottomY == nil)

        state.simulation.creatureDisplayHeight = 180
        #expect(state.creatureRestingBottomY == CGFloat(490))

        state.simulation.bandCenterY = nil
        #expect(state.creatureRestingBottomY == nil)
    }

    /// The steps panel steps aside whenever the buddy shows buttons (the widget offer today),
    /// until the line starts to go; a line without buttons, the answer "Not now" brings
    /// included, leaves the panel up.
    @Test("the steps panel steps aside while the buddy shows buttons")
    func stepsPanelStepsAsideForButtons() {
        var state = Self.makeStore(currentTank: Self.activeTank()).state
        #expect(state.diverHidesStepsPanel == false)

        state.diverVisit = TankFeature.DiverVisit(
            id: 1,
            tankID: Self.tankID,
            moment: .hello,
            line: .greeting,
            phase: .talking,
            isDepartureScheduled: true
        )
        #expect(state.diverHidesStepsPanel == false)

        state.diverVisit = TankFeature.DiverVisit(
            id: 2,
            tankID: Self.tankID,
            moment: .widgetSuggestion,
            line: .widgetSuggestion(name: "Goldie"),
            phase: .arriving,
            isDepartureScheduled: false
        )
        #expect(state.diverHidesStepsPanel)
        state.diverVisit?.phase = .talking
        #expect(state.diverHidesStepsPanel)

        state.diverVisit?.line = .widgetSuggestionDeclined
        #expect(state.diverHidesStepsPanel == false)

        state.diverVisit?.line = .widgetSuggestion(name: "Goldie")
        state.diverVisit?.phase = .leaving
        #expect(state.diverHidesStepsPanel == false)
    }

    /// No tank, no diver.
    @Test("the diver is drawn only on a tank")
    func diverNeedsATank() {
        #expect(Self.makeStore(currentTank: nil).state.showsDiver == false)
        #expect(Self.makeStore(currentTank: Self.activeTank()).state.showsDiver)
    }

    /// The weather lines' context, from the sky the tank draws.
    @Test("the buddy's weather follows the sky: rain, snow, cloud, night, heat, cold and sun")
    func diverWeatherFollowsTheSky() {
        func sky(_ condition: SkyCondition, _ daylight: TankForecast.Daylight = .day, celsius: Double? = nil) -> TankForecast {
            var forecast = MockWeatherService.forecast(condition: condition, daylight: daylight, now: Self.fixedNow)
            if let celsius { forecast.temperature = Measurement(value: celsius, unit: .celsius) }
            return forecast
        }
        #expect(TankFeature.diverWeather(nil, at: Self.fixedNow) == nil)
        #expect(TankFeature.diverWeather(sky(.rain), at: Self.fixedNow) == .rain)
        #expect(TankFeature.diverWeather(sky(.thunderstorm), at: Self.fixedNow) == .rain)
        #expect(TankFeature.diverWeather(sky(.snow), at: Self.fixedNow) == .snow)
        #expect(TankFeature.diverWeather(sky(.fog), at: Self.fixedNow) == .cloudy)
        #expect(TankFeature.diverWeather(sky(.clear, .night), at: Self.fixedNow) == .night)
        #expect(TankFeature.diverWeather(sky(.clear, celsius: 31), at: Self.fixedNow) == .hot)
        #expect(TankFeature.diverWeather(sky(.partlyCloudy, celsius: 1), at: Self.fixedNow) == .cold)
        #expect(TankFeature.diverWeather(sky(.clear, celsius: 18), at: Self.fixedNow) == .sun)
    }
}
