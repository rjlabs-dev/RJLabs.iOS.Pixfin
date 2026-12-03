import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import CreatureDetail
import Foundation
import Models
import Morph
import Paywall
import SharedUI
import Testing

@testable import Tank
@testable import ThemePicker

/// Covers the new-tank navigation wiring only — appending/collapsing path
/// steps and the paywall fan-out. Per the navigation-stack-feature rule, this
/// reducer's sole job is wiring delegate edges, so downstream child-state
/// diffs (TankFeature's `simulation` push, analytics) are intentionally not
/// asserted: exhaustivity is off and those are covered in their own suites.
@MainActor
struct TankNavigationStackFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let freshwaterDrift = BundledJourneyRepository()
        .defaultJourney(for: .freshwater)
    private static let tropicalReefSwim = BundledJourneyRepository()
        .defaultJourney(for: .tropicalReef)
    private static let goldfish = BundledSpeciesRepository()
        .species(in: .freshwater)[0]
    /// The shipped shape: a species carries more than one morph, so the sheet
    /// has a choice to report back.
    private static let goldfishMorphs = [
        CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
        CreatureVariant(id: "sarasa", speciesID: "goldfish"),
    ]

    private static func makeStore(
        _ initialState: TankNavigationStackFeature.State = .init(),
        recorder: RecordingAnalyticsProvider? = nil
    ) -> TestStoreOf<TankNavigationStackFeature> {
        let store = TestStore(initialState: initialState) {
            TankNavigationStackFeature()
        } withDependencies: {
            $0.date.now = Date(timeIntervalSinceReferenceDate: 0)
            $0.uuid = .incrementing
            $0.notificationsService = InertNotificationsService()
            $0.hapticsService       = InertHapticsService()
            $0.speciesRepository    = UnimplementedSpeciesRepository()
            $0.journeyRepository    = BundledJourneyRepository()
            // Empty-provider impl so the composed features' `.analytics`
            // `.run` completes immediately (InertAnalyticsService suspends
            // forever and would leave effects in-flight).
            $0.analyticsService     = AnalyticsServiceImpl(
                providers: [recorder].compactMap { $0 }
            )
            $0.continuousClock      = ImmediateClock()
            // Starting a tank fetches weather; denied keeps it from reading a location.
            $0.locationService      = DeniedLocationService()
            $0.weatherService       = UnimplementedWeatherService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)
        return store
    }

    // MARK: - Opening the flow

    /// Paying or not: the door is the naming step's confirm, not this tap.
    @Test("start-new tap opens the flow once, paying or not, and tracks the tier once", arguments: [false, true])
    func startNewTankTapIsHandledOnce(isPremium: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let initial = Self.gateState(
            entitlement: isPremium ? .lifetime : .notSubscribed,
            resolved: true
        )
        initial.tank.$currentTank.withLock {
            $0 = Self.activeTank(completedAt: Self.completionDate)
        }
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(.tank(.startNewTankTapped))
        await store.finish()
        #expect(store.state.path.count == 1)
        #expect(store.state.tank.paywall == nil)
        let afterFirstTap = store.state

        // The picker already covers the CTA. A second callback changes nothing.
        await store.send(.tank(.startNewTankTapped))
        await store.finish()
        #expect(store.state == afterFirstTap)
        #expect(await recorder.commands == [
            .track(.init(id: .tankStartNewTapped, properties: [.isPremium: .bool(isPremium)])),
        ])
    }

    /// Before StoreKit has answered, the tap opens the flow as it does after: nothing is held,
    /// since the door is further on. Later callbacks find the picker and are not new entries.
    @Test("start-new taps before StoreKit answers open the flow once and count once")
    func repeatedStartNewTapsBeforeStoreKitAnswersTrackOnce() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = Self.gateState(entitlement: .notSubscribed, resolved: false)
        initial.tank.$currentTank.withLock {
            $0 = Self.activeTank(completedAt: Self.completionDate)
        }
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(.tank(.startNewTankTapped))
        await store.finish()
        #expect(store.state.pendingHardGate == nil)
        #expect(store.state.tank.paywall == nil)
        #expect(store.state.path.count == 1)

        for _ in 0..<14 {
            await store.send(.tank(.startNewTankTapped))
        }
        await store.finish()

        #expect(store.state.path.count == 1)
        #expect(await recorder.commands == [
            .track(.init(id: .tankStartNewTapped, properties: [.isPremium: .bool(false)])),
        ], "callbacks while the flow is up must not become new funnel entries")
    }

    /// Over a completed tank - the only tank that admits a new flow, and now the
    /// only thing that can send this delegate: the empty state's CTA is gone, so
    /// a user with no tank is already looking at the theme step.
    @Test("tank .openNewTankFlow → pushes the theme step over the completed tank, with nothing preselected")
    func openNewTankFlowAppendsThemePicker() async {
        let initial = TankNavigationStackFeature.State()
        initial.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        // Starting a tank is a premium act under the hard paywall, so every
        // flow case in this suite is a subscriber's.
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        let store = Self.makeStore(initial)

        await store.send(.tank(.delegate(.openNewTankFlow))) {
            $0.path.append(.themePicker(ThemePickerFeature.State()))
        }
        // The step opens on no theme: the seed used to be the first non-premium
        // one, which is Freshwater - the free biome, pre-picked on the screen
        // selling four paid ones.
        #expect(store.state.path[id: store.state.path.ids[0], case: \.themePicker]?.selectedTheme == nil)
        // Opened from Tank's own CTA, so nothing is carried in from elsewhere.
        #expect(store.state.pendingPreferredSpecies == nil)

        await store.finish()
    }

    /// With no tank the tab's root already *is* the theme step, so there is
    /// nothing to push: the cross-tab hop resets that root instead. Pushing
    /// would put the same screen over itself.
    @Test("openNewTankFlow with no tank seeds the root theme step rather than pushing one")
    func openNewTankFlowSeedsRootWhenThereIsNoTank() {
        var state = TankNavigationStackFeature.State()
        state.tank.$entitlement.withLock { $0 = .lifetime }

        state.openNewTankFlow(preferredSpecies: Self.octopus)

        #expect(state.path.isEmpty)
        #expect(state.showsNewTankRoot)
        #expect(state.newTankRoot.selectedTheme == .tropicalReef)
        #expect(state.pendingPreferredSpecies == Self.octopus)
    }

    /// No gate on the theme step: the door is the naming step's confirm, for the root mount
    /// as for the pushed one.
    @Test("root theme step's Continue pushes the scene step without a subscription")
    func rootThemeSelectedPushesJourneyStepWithoutPremium() async {
        let store = Self.makeStore(Self.gateState(entitlement: .notSubscribed, resolved: true))

        await store.send(.newTankRoot(.delegate(.themeSelected(.freshwater)))) {
            $0.path.append(.journeyPicker(JourneyPickerFeature.State(theme: .freshwater)))
        }

        #expect(store.state.tank.paywall == nil)
        await store.finish()
    }

    /// The first free tank: a reader who has never started one, with no subscription, goes on
    /// to the scene step.
    @Test("root theme step's Continue pushes the scene step for a reader whose first tank is due")
    func rootThemeSelectedPushesJourneyStepForTheFirstTank() async {
        let store = Self.makeStore(Self.gateState(entitlement: .notSubscribed, resolved: true, tanksStarted: 0))

        await store.send(.newTankRoot(.delegate(.themeSelected(.freshwater)))) {
            $0.path.append(.journeyPicker(JourneyPickerFeature.State(theme: .freshwater)))
        }

        #expect(store.state.tank.paywall == nil)
        await store.finish()
    }

    @Test("root theme step's Continue pushes the scene step for a subscriber")
    func rootThemeSelectedPushesJourneyStep() async {
        let store = Self.makeStore(Self.gateState(entitlement: .lifetime, resolved: true))

        await store.send(.newTankRoot(.delegate(.themeSelected(.freshwater)))) {
            $0.path.append(.journeyPicker(JourneyPickerFeature.State(theme: .freshwater)))
        }

        await store.finish()
    }

    // MARK: - Theme step

    /// The scene step opens on nothing chosen, like the theme step before it. It
    /// used to be seeded with the theme's canonical default so Continue was
    /// reachable in one tap - a scene the app picked, rendered as the step's own
    /// backdrop, indistinguishable at a glance from one the user picked. The
    /// backdrop still shows that default, which is honest because a biome *has*
    /// been chosen; only the selection is withheld.
    @Test("themePicker .themeSelected → appends the journey step with nothing selected")
    func themeSelectedAppendsUnseededJourneyPicker() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.themePicker(ThemePickerFeature.State(selectedTheme: .freshwater)))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .themePicker(.delegate(.themeSelected(.freshwater)))
        ))) {
            $0.path.append(.journeyPicker(JourneyPickerFeature.State(theme: .freshwater)))
        }
        #expect(store.state.path[id: store.state.path.ids[1], case: \.journeyPicker]?.selectedJourney == nil)

        await store.finish()
    }

    /// The morph sheet belongs to Tank, not to the naming step that opens it.
    ///
    /// The naming step is a path element, and confirming a tank collapses the
    /// whole path - which cancels the in-flight effects of everything removed.
    /// A purchase owned there could be cancelled after StoreKit had already
    /// charged: money taken, no credit written, nothing on screen until the
    /// next launch. Presenting on Tank is the same fix the locked-theme paywall
    /// above already uses.
    @Test("creatureNaming .morphSheetRequested → presents the sheet on Tank, leaves the path intact")
    func morphSheetRequestPresentsOnTank() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.creatureNaming(CreatureNamingFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterDrift,
            species: Self.goldfish
        )))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .creatureNaming(.delegate(.morphSheetRequested(
                species: Self.goldfish,
                variants: Self.goldfishMorphs
            )))
        ))) {
            $0.tank.morphSheet = MorphFeature.State(
                species: Self.goldfish,
                variants: Self.goldfishMorphs,
                entryPoint: .creatureNaming
            )
        }
        // Path untouched - the naming step stays put under the sheet, so the
        // user returns to their half-typed name.
        #expect(store.state.path.count == 1)

        await store.finish()
    }

    /// The sheet is owned by Tank but the choice belongs to the naming step,
    /// which is where it has to survive until Confirm - the tank does not exist
    /// yet. So the confirmed morph has to travel back *down* into a path
    /// element, and it goes through the child's own `reduce(...)` rather than a
    /// direct write.
    ///
    /// This is also the only channel once a species offers more than one morph:
    /// the credit says a morph is free, never which one, and a subscriber
    /// applies one with no credit existing at all.
    ///
    /// And then the flow ends. Handing the user back to the naming screen was
    /// the first cut: after a purchase that row reads as a receipt above a Start
    /// tank button, asking somebody who has just paid to confirm again.
    @Test("morphSheet .applied → records the pick and starts the tank on it")
    func appliedMorphStartsTheTank() async {
        // Named first: the field opens empty, and a confirm with no name is refused (the test
        // below). A user who typed a name and then chose a morph starts the tank on that tap.
        var naming = CreatureNamingFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterDrift,
            species: Self.goldfish
        )
        naming.creatureName = "Goldie"
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.creatureNaming(naming))
        initial.tank.morphSheet = MorphFeature.State(
            species: Self.goldfish,
            variants: Self.goldfishMorphs,
            entryPoint: .creatureNaming
        )
        let store = Self.makeStore(initial)

        await store.send(.tank(.morphSheet(.presented(.delegate(.applied(variantID: "sarasa")))))) {
            // Tank closes the sheet; this feature records the pick, then
            // confirms the naming step on the user's behalf.
            $0.tank.morphSheet = nil
        }

        await store.finish()
        // Drained rather than left queued. A `TestStore` holds an effect-emitted
        // action until it is received, and this is the one flow in this file that
        // depends on a chain: `.applied` records the pick and sends
        // `confirmTapped`, which sends `.confirmed`, which collapses the path.
        // Without this the assertions below describe the first step and call it
        // the outcome - which is how the blank-name test below passed while
        // asserting nothing at all.
        await store.skipReceivedActions()
        #expect(store.state.path.isEmpty, "choosing a morph finishes the flow - there is nothing left to confirm")
        #expect(store.state.tank.currentTank?.variantID == "sarasa")
    }

    /// The auto-confirm goes through the child's own `confirmTapped`, so the
    /// guard that already refuses a blank name refuses this too - and it is the
    /// only thing standing between a morph tap and a nameless tank, since the
    /// user can open the sheet before typing anything. The field opens empty, so
    /// this is the ordinary path for a user who chose the morph first: the refusal
    /// raises the step's line and asks for the keyboard back, so they land on the
    /// field they still have to fill in.
    @Test("morphSheet .applied with a blank name → records the pick, starts nothing, asks for a name")
    func appliedMorphWithoutANameStaysPut() async {
        let naming = CreatureNamingFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterDrift,
            species: Self.goldfish
        )
        #expect(naming.creatureName.isEmpty, "the field opens empty")
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.creatureNaming(naming))
        initial.tank.morphSheet = MorphFeature.State(
            species: Self.goldfish,
            variants: Self.goldfishMorphs,
            entryPoint: .creatureNaming
        )
        let store = Self.makeStore(initial)
        let namingID = store.state.path.ids[0]

        await store.send(.tank(.morphSheet(.presented(.delegate(.applied(variantID: "sarasa")))))) {
            $0.tank.morphSheet = nil
        }

        await store.finish()
        // See the test above: without draining, the guard this test exists to
        // prove is never reached and the assertion holds for the wrong reason.
        await store.skipReceivedActions()
        #expect(store.state.path.count == 1, "no name, no tank - the user stays where they are")
        let step = store.state.path[id: namingID, case: \.creatureNaming]
        #expect(step?.chosenVariantID == "sarasa", "the morph they chose is still recorded, waiting on a name")
        #expect(step?.nameMissing == true, "the step says what it waits for")
        #expect(step?.nameRequests == 1, "and asks for the keyboard back")
    }

    // MARK: - Journey step

    @Test("journeyPicker .journeySelected → appends species step carrying theme + journey")
    func journeySelectedAppendsSpeciesPicker() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.journeyPicker(JourneyPickerFeature.State(theme: .freshwater)))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .journeyPicker(.delegate(.journeySelected(
                theme: .freshwater,
                journey: Self.freshwaterDrift
            )))
        ))) {
            $0.path.append(.speciesPicker(SpeciesPickerFeature.State(
                theme: .freshwater,
                journey: Self.freshwaterDrift
            )))
        }

        await store.finish()
    }

    // MARK: - Species step

    @Test("speciesPicker .speciesSelected → appends naming step carrying theme + journey + species")
    func speciesSelectedAppendsCreatureNaming() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.speciesPicker(SpeciesPickerFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterDrift
        )))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .speciesPicker(.delegate(.speciesSelected(
                theme: .freshwater,
                journey: Self.freshwaterDrift,
                species: Self.goldfish
            )))
        ))) {
            $0.path.append(.creatureNaming(CreatureNamingFeature.State(
                theme: .freshwater,
                journey: Self.freshwaterDrift,
                species: Self.goldfish
            )))
        }

        await store.finish()
    }

    // MARK: - Paywall purchase → pickers read the shared slice

    @Test("tank paywall .subscribed → dismisses the sheet; pushed pickers read premium from the shared slice")
    func paywallSubscribedDismissesAndPickersReadSharedSlice() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.themePicker(ThemePickerFeature.State(selectedTheme: .freshwater)))
        initial.path.append(.journeyPicker(JourneyPickerFeature.State(theme: .freshwater)))
        initial.tank.paywall = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        // In production the service publishes the fresh entitlement to
        // @Shared(.iapEntitlements) before the paywall emits `.subscribed`;
        // mirror that ordering here.
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        let store = Self.makeStore(initial)
        let themeID = store.state.path.ids[0]
        let journeyID = store.state.path.ids[1]

        await store.send(.tank(.paywall(.presented(.delegate(.subscribed(.init(entitlement: .lifetime))))))) {
            $0.tank.paywall = nil
        }
        // No fan-out exists anymore: every picker reads the same shared
        // slice the service published, so previously-locked rows are
        // unlocked in place without the nav feature touching them.
        #expect(store.state.path[id: themeID, case: \.themePicker]?.entitlement == .lifetime)
        #expect(store.state.path[id: journeyID, case: \.journeyPicker]?.entitlement == .lifetime)

        await store.finish()
    }

    // MARK: - A creature chosen on the paywall

    /// The whole point of the choice: the person picked a tank before paying - a creature
    /// in its water - so the cover comes down on that tank, already running. No picker
    /// offering the same creature again, and no naming step: a creature nobody named - one
    /// chosen on the paywall's own carousel - carries its species name, renameable from the
    /// tank like any other.
    ///
    /// And it is reported as the tank a finished flow reveals: the screen from here, then
    /// `tank_created` and `tank_viewed` from Tank once the tank exists - never an
    /// empty-state `tank_viewed` for the moment in between, which nobody saw.
    @Test("a purchase made with a creature chosen starts its tank, in the water it was chosen in")
    func paywallChoiceStartsItsTank() async throws {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        initial.tank = TankFeature.State(
            currentTank: Shared(value: nil),
            lifetimeTanksStarted: Shared(value: 0),
            // The service publishes the fresh entitlement before the paywall reports success.
            entitlement: Shared(value: .lifetime)
        )
        initial.tank.paywall = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(.tank(.paywall(.presented(.delegate(.subscribed(.init(
            entitlement: .lifetime,
            chosenSpecies: Self.octopus,
            // Not the reef's default scene, so this can tell the chosen water from it.
            chosenJourneyID: Self.moonlitReef
        ))))))) {
            $0.tank.paywall = nil
        }

        await store.finish()
        // Drained so the state below is the tank the chain committed: the stack sends
        // `newTankConfirmed`, and Tank builds the tank off it.
        await store.skipReceivedActions()
        #expect(store.state.path.isEmpty, "no picker: the creature was chosen, so the tank is started, not offered")
        #expect(store.state.pendingPreferredSpecies == nil)
        let tank = try #require(store.state.tank.currentTank, "the tank is running when the cover comes down")
        #expect(tank.companionSpecies == Self.octopus)
        #expect(tank.journeyID == Self.moonlitReef, "the water its tank swam in on the carousel, not the theme's default")
        #expect(tank.companionName == Self.octopus.defaultCompanionName, "the name the naming step suggests, since there is no naming step")
        #expect(tank.companionName == Self.octopus.suggestedName, "a pet name, never the species' own")
        #expect(tank.variantID == nil, "the choice is a species, so the creature starts in its own colouring")
        #expect(!tank.isCompleted)

        let recorded = await recorder.commands
        #expect(recorded.filter { $0 == .screen(.tank) }.count == 1)
        #expect(!recorded.contains(.screen(.themePicker)))
        let created = recorded.compactMap { command -> AnalyticsEvent? in
            guard case let .track(event) = command, event.id == .tankCreated else { return nil }
            return event
        }
        #expect(created.count == 1)
        #expect(created.first?.properties[.speciesId] == .string("octopus"))
        #expect(created.first?.properties[.journeyId] == .string(Self.moonlitReef))
        let views = recorded.enumerated().filter { _, command in
            if case let .track(event) = command { return event.id == .tankViewed }
            return false
        }
        #expect(views.count == 1, "one view, of the new tank - none for the empty state the cover came off")
        if let screenIndex = recorded.firstIndex(of: .screen(.tank)), let viewIndex = views.first?.offset {
            #expect(screenIndex < viewIndex, "the screen has to land first or PostHog stamps the view with the paywall")
        }
    }

    /// The tour names its companion before the price, so the tank its purchase starts carries
    /// the name the reader gave rather than the species' own.
    @Test("a purchase made with a creature the tour named starts its tank under that name")
    func paywallChoiceStartsItsTankUnderTheToursName() async throws {
        var initial = TankNavigationStackFeature.State()
        initial.tank.$currentTank.withLock { $0 = nil }
        initial.tank.paywall = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        let store = Self.makeStore(initial)

        await store.send(.tank(.paywall(.presented(.delegate(.subscribed(.init(
            entitlement: .lifetime,
            chosenSpecies: Self.octopus,
            chosenJourneyID: Self.moonlitReef,
            chosenName: "Inky"
        ))))))) {
            $0.tank.paywall = nil
        }

        await store.finish()
        await store.skipReceivedActions()
        let tank = try #require(store.state.tank.currentTank, "the tank is running when the cover comes down")
        #expect(tank.companionSpecies == Self.octopus)
        #expect(tank.companionName == "Inky", "the name the tour gave it, not the species'")
    }

    /// The tour's placement page promised to show the reader how to put their companion where
    /// they said ("We'll show you how"), so the purchase the tour led to owes the tank the widget
    /// how-to for those places. Owed rather than shown: the diving buddy offers it once the tank
    /// is in front of the reader, and puts it up only when they answer "Show me how"; in this
    /// test the tank is never on screen.
    @Test("a purchase made after the tour's placement page owes the widget how-to for the places it hands back")
    func paywallPlacesOweTheWidgetGuide() async throws {
        var initial = TankNavigationStackFeature.State()
        initial.tank.$currentTank.withLock { $0 = nil }
        initial.tank.paywall = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        let store = Self.makeStore(initial)
        let guide = try #require(WidgetGuide(placements: [.homeScreen, .watch]))

        await store.send(.tank(.paywall(.presented(.delegate(.subscribed(.init(
            entitlement: .lifetime,
            chosenSpecies: Self.octopus,
            chosenJourneyID: Self.moonlitReef,
            chosenName: "Inky",
            placements: [.homeScreen, .watch]
        ))))))) {
            $0.tank.paywall = nil
            $0.tank.widgetGuideOwed = guide
        }

        await store.finish()
        await store.skipReceivedActions()
        #expect(store.state.tank.currentTank != nil, "the tank is running when the cover comes down")
        #expect(store.state.tank.widgetGuideOwed == guide)
        #expect(store.state.tank.widgetGuide == nil, "nothing slides up over a tank nobody is looking at")
    }

    /// "Just in the app" asks for no how-to, and a purchase the tour did not lead to hands back
    /// no places at all. And the places are owed whether or not the purchase starts a tank: an
    /// entitlement slice lagging the purchase leaves the reader on the theme step, and the
    /// how-to then waits for the first tank they start.
    @Test("a purchase owes the how-to for the places it hands back, with or without a creature, and none for Just in the app or no places")
    func paywallPlacesOweOnlyWhatWasAskedFor() async {
        let cases: [(placements: Set<OnboardingProfile.Placement>?, owed: WidgetGuide?)] = [
            ([.lockScreen], WidgetGuide(placements: [.lockScreen])),
            ([.appOnly], nil),
            (nil, nil),
        ]
        for (placements, owed) in cases {
            var initial = TankNavigationStackFeature.State()
            initial.tank.paywall = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
            initial.tank.$entitlement.withLock { $0 = .lifetime }
            let store = Self.makeStore(initial)

            // No creature, so nothing starts: the owed how-to is all this purchase leaves.
            await store.send(.tank(.paywall(.presented(.delegate(.subscribed(.init(
                entitlement: .lifetime,
                placements: placements
            ))))))) {
                $0.tank.paywall = nil
            }

            await store.finish()
            #expect(store.state.tank.widgetGuideOwed == owed, "\(String(describing: placements))")
        }
    }

    /// Where the started tank swims. The carousel's scene when it is a real scene of the
    /// creature's own biome; the theme's default when the presenter named none, named one
    /// the catalog does not have, or named another biome's - a poison frog in deep-sea
    /// water is not a tank anyone could raise.
    @Test("a chosen tank swims in its carousel water when that fits, and in the theme's default otherwise")
    func chosenTankJourneyFallsBackToTheDefault() {
        let repository = BundledJourneyRepository()
        let reefDefault = repository.defaultJourney(for: .tropicalReef)

        #expect(
            TankNavigationStackFeature.journey(for: Self.octopus, chosenJourneyID: Self.moonlitReef, in: repository).id
                == Self.moonlitReef
        )
        #expect(
            TankNavigationStackFeature.journey(for: Self.octopus, chosenJourneyID: nil, in: repository) == reefDefault,
            "no journey named"
        )
        #expect(
            TankNavigationStackFeature.journey(for: Self.octopus, chosenJourneyID: "not-a-journey", in: repository) == reefDefault,
            "a journey the catalog does not have"
        )
        #expect(
            TankNavigationStackFeature.journey(
                for: Self.octopus,
                chosenJourneyID: BundledJourneyRepository.JourneyID.deepSeaDescent,
                in: repository
            ) == reefDefault,
            "another biome's water"
        )
    }

    /// Choosing is optional, and a purchase without a choice is exactly what it was: the
    /// cover comes down on whatever the tab was showing, which the reveal reports.
    ///
    /// **A tank, here, because that is the case the reveal has to carry.** A launch gate
    /// over a finished tank is the shape: the tab loaded under the cover and reported
    /// nothing, so the reveal owes both the screen and the view event. The tankless shape -
    /// a fresh install, where the cover comes off the flow's theme step instead - is
    /// `onboardingPaywallRevealAnnouncesNothingWithNoTank`, and the two answer differently
    /// on purpose: that step announces itself on mount, so the reveal stays silent for it.
    @Test("a purchase without a choice leaves them on the tank, which the reveal reports")
    func paywallWithoutAChoiceRevealsTheTank() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        initial.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        initial.tank.paywall = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(.tank(.paywall(.presented(.delegate(.subscribed(.init(entitlement: .lifetime))))))) {
            $0.tank.paywall = nil
        }
        #expect(store.state.path.isEmpty)
        #expect(store.state.pendingPreferredSpecies == nil)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.filter { $0 == .screen(.tank) }.count == 1)
    }

    /// The service publishes the entitlement before the paywall reports success, so this
    /// should never happen - but if the slice ever lagged the purchase, starting a tank
    /// would go through the premium gate and put the paywall straight back up over
    /// somebody who had just paid. They land on the tank tab instead, and start from its
    /// own CTA.
    @Test("a choice whose entitlement has not caught up starts nothing, and never puts the gate back up")
    func paywallChoiceWithALaggingSliceStaysOnTheTank() async {
        var initial = TankNavigationStackFeature.State()
        initial.tank.$currentTank.withLock { $0 = nil }
        initial.tank.paywall = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
        initial.tank.$entitlement.withLock { $0 = .notSubscribed }
        // Two tanks started before: a free tank would start whatever the slice said.
        initial.tank.$lifetimeTanksStarted = Shared(value: 2)
        initial.$entitlementResolved.withLock { $0 = true }
        let store = Self.makeStore(initial)

        await store.send(.tank(.paywall(.presented(.delegate(.subscribed(.init(
            entitlement: .lifetime,
            chosenSpecies: Self.octopus,
            chosenJourneyID: Self.moonlitReef
        ))))))) {
            $0.tank.paywall = nil
        }

        await store.finish()
        // Drained, so a tank started by an effect would be visible here rather than
        // leaving the nil below to pass for the wrong reason. Not strict, because the
        // passing case is exactly the one where nothing comes back to drain.
        await store.skipReceivedActions(strict: false)
        #expect(store.state.path.isEmpty)
        #expect(store.state.tank.paywall == nil)
        #expect(store.state.tank.currentTank == nil, "a free user is never handed a tank")
    }

    /// Mid-tank abandonment is forbidden, whatever was chosen. The hard gate lets anyone with
    /// a running tank past, so this is a guard rather than a path anyone takes - but the
    /// commit writes `currentTank` unconditionally, so without it a choice would silently
    /// destroy the creature somebody is raising.
    @Test("a choice never replaces a tank that is still running")
    func paywallChoiceNeverAbandonsARunningTank() async {
        var initial = TankNavigationStackFeature.State()
        let running = Self.activeTank()
        initial.tank.$currentTank.withLock { $0 = running }
        initial.tank.paywall = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        let store = Self.makeStore(initial)

        await store.send(.tank(.paywall(.presented(.delegate(.subscribed(.init(
            entitlement: .lifetime,
            chosenSpecies: Self.octopus,
            chosenJourneyID: Self.moonlitReef
        ))))))) {
            $0.tank.paywall = nil
        }

        await store.finish()
        await store.skipReceivedActions(strict: false)
        #expect(store.state.path.isEmpty)
        #expect(store.state.pendingPreferredSpecies == nil)
        #expect(store.state.tank.currentTank == running, "the goldfish they are raising, untouched")
    }

    // MARK: - The tour's hand-off

    /// The tour no longer ends on the paywall: a fresh install's reader walks the whole tour,
    /// chooses a companion and names it, and the gate lets them straight through - the first tank
    /// is free - owing them the tank a purchase on a paywall seeded by the tour would start: the
    /// same creature, in the water it was chosen in, under the tour's name, with the places the
    /// tour asked about. Paying or not, and without waiting for StoreKit's answer, which a first
    /// tank does not need.
    @Test("a fresh install's tour hands over to its companion's tank, whatever StoreKit says or has yet to say",
          arguments: [Entitlement.notSubscribed, .lifetime], [true, false])
    func freshInstallTourEndOwesTheHandOff(entitlement: Entitlement, resolved: Bool) throws {
        var state = Self.gateState(
            entitlement: entitlement,
            resolved: resolved,
            profile: Self.tourProfile(name: "Inky", placements: [.homeScreen]),
            tanksStarted: 0
        )

        state.evaluateHardGate(.onboardingCompleted)

        #expect(state.tank.paywall == nil, "no paywall at the tour's end")
        #expect(state.pendingHardGate == nil, "and nothing held for StoreKit")
        #expect(state.lastGateDecision?.outcome == .allowed)
        let handOff = try #require(state.tourHandOff, "owed what a purchase there would have started")
        #expect(handOff.chosenSpecies == Self.octopus)
        #expect(handOff.chosenJourneyID == Self.moonlitReef, "the water the tour swam in, not the theme's default")
        #expect(handOff.chosenName == "Inky")
        #expect(handOff.placements == [.homeScreen])
        #expect(state.owesTourHandOff)
    }

    /// A reader StoreKit already counts as premium is owed the hand-off too, even with a tank
    /// started before on the account.
    @Test("a reader who already pays is owed the tour's hand-off when the tour ends")
    func premiumTourEndOwesTheHandOff() throws {
        var state = Self.gateState(
            entitlement: .lifetime,
            resolved: true,
            profile: Self.tourProfile(name: "Inky", placements: [.homeScreen])
        )

        state.evaluateHardGate(.onboardingCompleted)

        #expect(state.tank.paywall == nil, "premium meets no gate")
        let handOff = try #require(state.tourHandOff, "and is owed what a purchase there would have started")
        #expect(handOff.chosenSpecies == Self.octopus)
        #expect(handOff.chosenName == "Inky")
        #expect(state.owesTourHandOff)
    }

    /// Owed only at the tour's end, for a companion the tour chose, where a tank could start at
    /// all. A launch long after the tour has no hand-off to make; a tour that chose nobody hands
    /// nothing over; a tank still running is never replaced; and a reader who does not pay and
    /// has started two tanks before - their free tanks spent - goes on to the new-tank flow,
    /// meeting no paywall until its naming confirm.
    @Test("the hand-off is owed only at the tour's end, for a companion, where a tank could start")
    func tourHandOffIsOwedOnlyWhereItCanBePaid() {
        var launch = Self.gateState(entitlement: .lifetime, resolved: true, profile: Self.tourProfile())
        launch.evaluateHardGate(.launchGate)
        #expect(launch.tourHandOff == nil, "the launch gate")

        var noCompanion = Self.gateState(entitlement: .notSubscribed, resolved: true, tanksStarted: 0)
        noCompanion.evaluateHardGate(.onboardingCompleted)
        #expect(noCompanion.tourHandOff == nil, "a tour that chose nobody")
        #expect(noCompanion.tank.paywall == nil, "who chooses on the theme step, the first tank free")

        var running = Self.gateState(entitlement: .lifetime, resolved: true, profile: Self.tourProfile())
        running.tank.$currentTank.withLock { $0 = Self.activeTank() }
        running.evaluateHardGate(.onboardingCompleted)
        #expect(running.tourHandOff == nil, "a tank still running")

        var spent = Self.gateState(entitlement: .notSubscribed, resolved: true, profile: Self.tourProfile())
        spent.evaluateHardGate(.onboardingCompleted)
        #expect(spent.tourHandOff == nil, "a free reader who has started two tanks before")
        #expect(spent.tank.paywall == nil, "goes on to the new-tank flow, whose naming confirm is the door")
    }

    /// The tour can end before StoreKit has answered, which holds the gate for a reader whose
    /// free tanks are spent. Settling it on a premium answer is the same moment as a tour that
    /// ended knowing, so it owes the same.
    @Test("a held gate that settles on premium owes the tour's hand-off")
    func heldGateSettlingOnPremiumOwesTheHandOff() {
        var state = Self.gateState(entitlement: .notSubscribed, resolved: false, profile: Self.tourProfile())
        state.evaluateHardGate(.onboardingCompleted)
        #expect(state.tourHandOff == nil, "nothing is owed while StoreKit has not answered")

        // The reconcile publishes what StoreKit said and marks it resolved before it reports.
        state.tank.$entitlement.withLock { $0 = .lifetime }
        state.$entitlementResolved.withLock { $0 = true }
        state.settleHardGate()

        #expect(state.tank.paywall == nil)
        #expect(state.tourHandOff?.chosenSpecies == Self.octopus)
    }

    /// A reader who does not pay is owed the hand-off only while their first tank is due, so the
    /// tank it starts is the free one: paid through the same path, it starts the companion's tank
    /// with no subscription at all.
    @Test("the hand-off, once due, starts a reader's free first tank without a subscription")
    func tourHandOffDueStartsTheFreeFirstTank() async throws {
        var initial = TankNavigationStackFeature.State()
        initial.tank = TankFeature.State(
            currentTank: Shared<Tank?>(value: nil),
            lifetimeTanksStarted: Shared(value: 0),
            entitlement: Shared(value: .notSubscribed)
        )
        initial.tourHandOff = Self.tourHandOff(name: "Inky")
        let store = Self.makeStore(initial)

        await store.send(.tourHandOffDue) {
            $0.tourHandOff = nil
        }

        await store.finish()
        await store.skipReceivedActions()
        let tank = try #require(store.state.tank.currentTank, "the companion's tank is running")
        #expect(tank.companionSpecies == Self.octopus)
        #expect(tank.companionName == "Inky")
        #expect(store.state.tank.paywall == nil)
    }

    /// A lapsed subscriber who reinstalls reads as never having started a tank until the restore
    /// brings their tank count back. Once it has, the free tanks are spent, so the hand-off
    /// due after the restore starts nothing for a reader who does not pay.
    @Test("the hand-off starts nothing for a free reader whose tank count the restore brought back")
    func tourHandOffDueStartsNothingOnceTheFreeTanksAreSpent() async {
        var initial = TankNavigationStackFeature.State()
        initial.tank = TankFeature.State(
            currentTank: Shared<Tank?>(value: nil),
            lifetimeTanksStarted: Shared(value: 2),
            entitlement: Shared(value: .notSubscribed)
        )
        initial.tourHandOff = Self.tourHandOff(name: "Inky")
        let store = Self.makeStore(initial)

        await store.send(.tourHandOffDue) {
            $0.tourHandOff = nil
        }

        await store.finish()
        await store.skipReceivedActions(strict: false)
        #expect(store.state.tank.currentTank == nil)
    }

    /// Paid through the purchase's own path, so it starts the tank a purchase would have: the
    /// tour's companion in its water, under its name, with the how-to owed for the places the
    /// tour asked about. And reported the same way - the screen from here, then `tank_created`
    /// and `tank_viewed` from Tank once the tank exists - with nothing for the theme step, which
    /// never showed while the hand-off waited.
    @Test("the hand-off, once due, starts the companion's tank under the tour's name, as a purchase would")
    func tourHandOffDueStartsTheCompanionsTank() async throws {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        initial.tank.$currentTank.withLock { $0 = nil }
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        initial.tourHandOff = Self.tourHandOff(name: "Inky", placements: [.homeScreen, .watch])
        let store = Self.makeStore(initial, recorder: recorder)
        let guide = try #require(WidgetGuide(placements: [.homeScreen, .watch]))

        await store.send(.tourHandOffDue) {
            $0.tourHandOff = nil
            $0.tank.widgetGuideOwed = guide
        }

        await store.finish()
        // Drained so the state below is the tank the chain committed.
        await store.skipReceivedActions()
        #expect(store.state.path.isEmpty)
        let tank = try #require(store.state.tank.currentTank, "the companion's tank is running")
        #expect(tank.companionSpecies == Self.octopus)
        #expect(tank.journeyID == Self.moonlitReef)
        #expect(tank.companionName == "Inky", "the name the tour gave it, not the species'")
        #expect(!tank.isCompleted)
        #expect(store.state.tank.widgetGuide == nil, "nothing slides up over a tank nobody is looking at")

        let recorded = await recorder.commands
        #expect(recorded.filter { $0 == .screen(.tank) }.count == 1)
        #expect(!recorded.contains(.screen(.themePicker)))
        let created = recorded.compactMap { command -> AnalyticsEvent? in
            guard case let .track(event) = command, event.id == .tankCreated else { return nil }
            return event
        }
        #expect(created.count == 1)
        #expect(created.first?.properties[.speciesId] == .string("octopus"))
        #expect(created.first?.properties[.journeyId] == .string(Self.moonlitReef))
        let views = recorded.enumerated().filter { _, command in
            if case let .track(event) = command { return event.id == .tankViewed }
            return false
        }
        #expect(views.count == 1, "one view, of the new tank")
        if let screenIndex = recorded.firstIndex(of: .screen(.tank)), let viewIndex = views.first?.offset {
            #expect(screenIndex < viewIndex, "the screen has to land first or PostHog stamps the view with the tour")
        }

        // Paid once: a second arrival finds nothing owed.
        await store.send(.tourHandOffDue)
        await store.finish()
        await store.skipReceivedActions(strict: false)
        #expect(store.state.tank.currentTank?.id == tank.id, "the tank it started, not a second one")
    }

    /// The restore the hand-off waits for can bring back a tank that is still running - a
    /// returning subscriber's, from before they reinstalled. That tank is theirs to finish, so the
    /// hand-off starts nothing over it, exactly as a purchase would not, and says nothing: the tank
    /// reported itself when it mounted.
    @Test("a hand-off due over a running tank the restore brought back starts nothing, and announces nothing")
    func tourHandOffDueNeverReplacesARunningTank() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        let restored = Self.activeTank()
        initial.tank.$currentTank.withLock { $0 = restored }
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        initial.tourHandOff = Self.tourHandOff(name: "Inky")
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(.tourHandOffDue) {
            $0.tourHandOff = nil
        }

        await store.finish()
        await store.skipReceivedActions(strict: false)
        #expect(store.state.tank.currentTank == restored, "the goldfish they are raising, untouched")
        let recorded = await recorder.commands
        #expect(!recorded.contains(.screen(.tank)))
        #expect(!recorded.contains { command in
            if case let .track(event) = command { return event.id == .tankCreated }
            return false
        })
    }

    /// A restored tank that has finished is in the gallery already, and a finished tank is what
    /// "Start a new tank" replaces, so the tour's companion starts over it as a purchase's would.
    @Test("a hand-off due over a finished tank the restore brought back starts the companion's tank")
    func tourHandOffDueStartsOverAFinishedTank() async throws {
        var initial = TankNavigationStackFeature.State()
        initial.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        initial.tourHandOff = Self.tourHandOff(name: "Inky")
        let store = Self.makeStore(initial)

        await store.send(.tourHandOffDue) {
            $0.tourHandOff = nil
        }

        await store.finish()
        await store.skipReceivedActions()
        let tank = try #require(store.state.tank.currentTank)
        #expect(tank.companionSpecies == Self.octopus)
        #expect(!tank.isCompleted)
    }

    /// When the restore takes too long, the hand-off is let go rather than paid: a tank started
    /// before a returning subscriber's own came back could take its place. The reader chooses on
    /// the theme step instead - and the how-to the tour promised still waits for the first tank
    /// they start, as it does when a purchase starts nothing.
    @Test("letting the hand-off go starts nothing, and still owes the how-to the tour asked for")
    func forgoingTheHandOffStillOwesTheWidgetGuide() {
        var state = TankNavigationStackFeature.State()
        state.tank.$currentTank.withLock { $0 = nil }
        state.tourHandOff = Self.tourHandOff(placements: [.lockScreen])

        state.forgoTourHandOff()

        #expect(state.tourHandOff == nil)
        #expect(!state.owesTourHandOff)
        #expect(state.tank.widgetGuideOwed == WidgetGuide(placements: [.lockScreen]))
        #expect(state.tank.currentTank == nil, "no tank is started")
    }

    /// While the hand-off waits, the tab draws the companion's water in place of whatever the
    /// hand-off would replace - the theme step, or a finished tank the restore brought back -
    /// so neither flashes up before the companion's tank. A running tank the restore brings back
    /// is never replaced, so it shows at once, and once nothing is owed the tab is itself again.
    @Test("the hand-off's water stands in for the theme step or a finished tank, never a running one")
    func tourHandOffBackdropReplacesOnlyWhatTheHandOffWould() {
        var state = TankNavigationStackFeature.State()
        state.tank.$currentTank.withLock { $0 = nil }
        #expect(!state.showsTourHandOffBackdrop, "nothing owed: the tab shows its root")

        state.tourHandOff = Self.tourHandOff(name: "Inky")
        #expect(state.showsTourHandOffBackdrop, "no tank: in place of the theme step")

        state.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        #expect(state.showsTourHandOffBackdrop, "a finished tank: in place of its celebration")

        state.tank.$currentTank.withLock { $0 = Self.activeTank() }
        #expect(!state.showsTourHandOffBackdrop, "a running tank shows at once")
    }

    /// A tour that chose the octopus in moonlit water - not the reef's default scene, so a test
    /// can tell the water it was chosen in from the one its theme would have given it.
    private static func tourProfile(
        name: String? = nil,
        placements: Set<OnboardingProfile.Placement>? = nil
    ) -> OnboardingProfile {
        OnboardingProfile(
            companionSpeciesID: "octopus",
            companionJourneyID: moonlitReef,
            companionName: name,
            placements: placements
        )
    }

    /// The hand-off `tourProfile` owes, as `evaluateHardGate` builds it.
    private static func tourHandOff(
        name: String? = nil,
        placements: Set<OnboardingProfile.Placement>? = nil
    ) -> PaywallFeature.Outcome {
        PaywallFeature.Outcome(
            entitlement: .lifetime,
            chosenSpecies: octopus,
            chosenJourneyID: moonlitReef,
            chosenName: name,
            placements: placements
        )
    }

    // MARK: - The hard gate

    /// A fresh install's entitlement slice reads `.notSubscribed` for a subscriber too, until
    /// the launch reconcile has answered - which is what showed a reinstalled subscriber the
    /// paywall straight after the tour. So the gate only shuts on a confirmed free answer, is
    /// open on a premium one whether confirmed or not, and is held otherwise.
    @Test("the gate shuts, opens or holds by what StoreKit has said",
          arguments: [Entitlement.notSubscribed, .lifetime], [true, false])
    func hardGateFollowsTheAnswer(entitlement: Entitlement, resolved: Bool) {
        var state = Self.gateState(entitlement: entitlement, resolved: resolved)

        state.evaluateHardGate(.newTankGate)

        let shut = !entitlement.isPremium && resolved
        let held = !entitlement.isPremium && !resolved
        #expect(
            state.tank.paywall == (shut ? Self.newTankPaywall : nil),
            "shut only on a confirmed free answer (\(entitlement.status), resolved: \(resolved))"
        )
        #expect(
            state.pendingHardGate == (held ? .newTankGate : nil),
            "held only while a non-premium answer is unconfirmed (\(entitlement.status), resolved: \(resolved))"
        )
    }

    /// The held gate's other half: once StoreKit confirms the user doesn't pay, the door shuts -
    /// and the reason it was reached for rides through, so the paywall still reports the moment
    /// that shut it rather than a generic one.
    @Test("a held gate shuts once StoreKit answers free, carrying the reason it was reached for")
    func heldGateShutsOnAFreeAnswer() {
        var state = Self.gateState(entitlement: .notSubscribed, resolved: false)
        state.evaluateHardGate(.newTankGate)

        // The reconcile publishes what StoreKit said and marks it resolved before it reports.
        state.$entitlementResolved.withLock { $0 = true }
        state.settleHardGate()

        #expect(state.tank.paywall == Self.newTankPaywall)
        #expect(state.pendingHardGate == nil)
    }

    /// The first reason to reach the gate is the one it keeps.
    ///
    /// A naming confirm made before StoreKit has answered can be followed by a launch cascade
    /// or a restore asking again, and without this the second relabels the first - or, since
    /// a launch shuts nothing on its own, lets it go. The tour's end held and asked again is
    /// kept the same way, and settles on a free answer into nothing, with no tank kept.
    @Test("a second evaluation while the gate is held keeps the first reason")
    func heldGateKeepsTheFirstReason() {
        var state = Self.gateState(entitlement: .notSubscribed, resolved: false)

        state.evaluateHardGate(.newTankGate)
        state.evaluateHardGate(.launchGate)
        #expect(state.pendingHardGate == .newTankGate)

        state.$entitlementResolved.withLock { $0 = true }
        state.settleHardGate()

        #expect(state.tank.paywall == Self.newTankPaywall,
                "the naming confirm is what shut the door, whatever asked again while it was held")

        var tour = Self.gateState(entitlement: .notSubscribed, resolved: false)
        tour.evaluateHardGate(.onboardingCompleted)
        tour.evaluateHardGate(.launchGate)
        #expect(tour.pendingHardGate == .onboardingCompleted)
        tour.$entitlementResolved.withLock { $0 = true }
        tour.settleHardGate()
        #expect(tour.tank.paywall == nil, "the tour's end shuts nothing without a kept tank")
        #expect(tour.pendingHardGate == nil)
    }

    /// **The free tanks.** A reader who has started fewer than two tanks is let through at every
    /// moment the gate is asked - and without waiting on StoreKit, which a free tank does not
    /// need - and may start one. Once two tanks have been started, the door is a paid one again.
    @Test("nobody with a free tank still due meets the door, and that tank may start",
          arguments: [true, false], [0, 1])
    func freeTanksAreFree(resolved: Bool, tanksStarted: Int) {
        for reason in [PaywallEntryPoint.onboardingCompleted, .launchGate, .newTankGate] {
            var state = Self.gateState(entitlement: .notSubscribed, resolved: resolved, tanksStarted: tanksStarted)
            state.evaluateHardGate(reason)
            #expect(state.tank.paywall == nil, "\(reason)")
            #expect(state.pendingHardGate == nil, "\(reason)")
            #expect(state.canStartNewTank, "\(reason)")
        }

        var spent = Self.gateState(entitlement: .notSubscribed, resolved: true, tanksStarted: 2, keptTank: true)
        #expect(!spent.canStartNewTank)
        spent.evaluateHardGate(.launchGate)
        #expect(spent.tank.paywall == Self.launchPaywall)
    }

    /// **A reinstall does not get its free tanks again.** Deleting the app deletes the tank
    /// count, which comes back from iCloud only with iCloud on and only after the launch
    /// restore. The Keychain's records of the first two tanks outlive the app, so a count of
    /// nought with both records is spent free tanks: the tour's end owes no hand-off, and the
    /// reader goes on to the new-tank flow, whose naming confirm is the door. With only the
    /// first record, the second tank is still free.
    @Test("the Keychain's records of two started tanks spend the free tanks on a reinstall")
    func keychainRecordsSpendTheFreeTanks() {
        let oneRecorded = Self.gateState(
            entitlement: .notSubscribed,
            resolved: true,
            tanksStarted: 0,
            firstTankStarted: true,
            secondTankStarted: false
        )
        #expect(oneRecorded.isFreeTankDue, "the second tank is still free")
        #expect(oneRecorded.canStartNewTank)

        var state = Self.gateState(
            entitlement: .notSubscribed,
            resolved: true,
            tanksStarted: 0,
            firstTankStarted: true,
            secondTankStarted: true
        )
        #expect(!state.isFreeTankDue)
        #expect(!state.canStartNewTank)

        state.evaluateHardGate(.onboardingCompleted)

        #expect(state.tourHandOff == nil, "the companion's tank would not be free")
        #expect(state.tank.paywall == nil, "the door waits for the new-tank flow's naming confirm")
    }

    /// **A tank kept at the door before it went free.** A reader who finished their first tank
    /// while only one was free, named the next and met the paywall, keeps that tank
    /// (`newTankDraft`). Once the second tank is free, the launch lets them through - and owes
    /// them that creature, or they open on their finished tank with nothing saying it waits.
    /// Only a launch owes it: the naming confirm starts its own tank, and the tour's end owes
    /// the tour's companion.
    @Test("a launch with a free tank due owes the start of the tank kept at the door")
    func launchWithAFreeTankDueOwesTheKeptTank() {
        var state = Self.gateState(entitlement: .notSubscribed, resolved: true, tanksStarted: 1, keptTank: true)
        state.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }

        state.evaluateHardGate(.launchGate)

        #expect(state.tank.paywall == nil, "the second tank is free, so the door is open")
        let handOff = PaywallFeature.keptTankHandOff(from: Self.octopusDraft, entitlement: .notSubscribed)
        #expect(state.tourHandOff == handOff)
        #expect(handOff.chosenSpecies == Self.octopus)
        #expect(handOff.chosenJourneyID == Self.tropicalReefSwim.id)
        #expect(handOff.chosenName == "Inky")
        #expect(handOff.chosenVariantID == "octopus-blue")

        var confirm = Self.gateState(entitlement: .notSubscribed, resolved: true, tanksStarted: 1, keptTank: true)
        confirm.evaluateHardGate(.newTankGate)
        #expect(confirm.tourHandOff == nil, "a naming confirm starts its own tank")

        var nothingKept = Self.gateState(entitlement: .notSubscribed, resolved: true, tanksStarted: 1)
        nothingKept.tank.$newTankDraft.withLock { $0 = nil }
        nothingKept.evaluateHardGate(.launchGate)
        #expect(nothingKept.tourHandOff == nil, "nothing named, so nothing owed")
    }

    /// Paid the way the tour's is, the kept tank starts as a purchase would start it - under
    /// its name, in its water and its colouring, over the finished tank - with no subscription,
    /// and spends the second free tank for good.
    @Test("the kept tank, once due, starts free and spends the second free tank")
    func keptTankHandOffStartsTheFreeSecondTank() async throws {
        var initial = Self.gateState(entitlement: .notSubscribed, resolved: true, tanksStarted: 1, keptTank: true)
        initial.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        initial.evaluateHardGate(.launchGate)
        let store = Self.makeStore(initial)

        await store.send(.tourHandOffDue) {
            $0.tourHandOff = nil
        }

        await store.finish()
        await store.skipReceivedActions()
        let tank = try #require(store.state.tank.currentTank)
        #expect(tank.companionSpecies == Self.octopus)
        #expect(tank.companionName == "Inky")
        #expect(tank.journeyID == Self.tropicalReefSwim.id)
        #expect(tank.variantID == "octopus-blue")
        #expect(!tank.isCompleted)
        #expect(store.state.tank.paywall == nil)
        #expect(store.state.tank.newTankDraft == nil)
        #expect(store.state.tank.lifetimeTanksStarted == 2)
        #expect(store.state.tank.secondTankStarted)
    }

    /// **The grace rule.** An unfinished tank is the one thing that opens the door without
    /// paying: the run you are on is the run you finish, and a hard paywall that repossessed a
    /// creature somebody was four days into raising would punish the user for walking. A
    /// *completed* tank grants nothing - it has been archived, and the run is over.
    @Test("an unfinished tank opens the door; a finished one does not",
          arguments: [true, false])
    func runningTankGrantsGrace(completed: Bool) {
        var state = Self.gateState(entitlement: .notSubscribed, resolved: true, keptTank: true)
        state.tank.$currentTank.withLock {
            $0 = Self.activeTank(completedAt: completed ? Self.completionDate : nil)
        }

        state.evaluateHardGate(.launchGate)

        #expect(
            state.tank.paywall == (completed ? Self.launchPaywall : nil),
            "the paywall follows the finished tank (completed: \(completed))"
        )
    }

    /// **A launch shuts the door only on a tank kept at it.** Somebody who finished their tank
    /// and closed the app without naming the next opens it as they left it - the completed
    /// tank, or the theme step with none - and meets the door at the next naming confirm.
    /// Once a tank has been named and stopped there, every launch brings the paywall back.
    @Test("a launch shuts the gate only on a tank kept at the naming confirm", arguments: [false, true])
    func launchGateNeedsAKeptTank(hasTank: Bool) {
        var state = Self.gateState(entitlement: .notSubscribed, resolved: true)
        // The cases of a parameterized test share the persisted key, and the other case
        // keeps a tank below.
        state.tank.$newTankDraft.withLock { $0 = nil }
        if hasTank { state.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) } }
        state.evaluateHardGate(.launchGate)
        #expect(state.tank.paywall == nil, "nothing named yet, so nothing shut")
        #expect(state.pendingHardGate == nil)

        var kept = Self.gateState(entitlement: .notSubscribed, resolved: true, keptTank: true)
        if hasTank { kept.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) } }
        kept.evaluateHardGate(.launchGate)
        #expect(kept.tank.paywall == Self.launchPaywall)
        #expect(kept.tank.paywall?.outcomeForExistingSubscriber(.lifetime)?.chosenSpecies == Self.octopus,
                "and it opens on the kept tank")
    }

    /// Before StoreKit has answered, a launch with nothing kept holds nothing either; a held
    /// naming confirm is not let go by a launch evaluation arriving after it.
    @Test("a launch holds no gate without a kept tank, and never lets a held naming confirm go")
    func launchDoesNotHoldWithoutAKeptTank() {
        var state = Self.gateState(entitlement: .notSubscribed, resolved: false)
        state.evaluateHardGate(.launchGate)
        #expect(state.pendingHardGate == nil)

        var held = Self.gateState(entitlement: .notSubscribed, resolved: false)
        held.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        held.gateNamedTank(Self.octopusDraft)
        held.evaluateHardGate(.launchGate)
        #expect(held.pendingHardGate == .newTankGate)
    }

    /// "Start a new tank" opens the flow for everybody: the reader chooses and names the next
    /// creature before meeting the door, so the paywall opens on a creature already theirs.
    @Test("asking for a new tank opens the flow, paying or not", arguments: [Entitlement.notSubscribed, .lifetime])
    func startingANewTankOpensTheFlow(entitlement: Entitlement) async {
        let initial = Self.gateState(entitlement: entitlement, resolved: true)
        initial.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        let store = Self.makeStore(initial)

        await store.send(.tank(.delegate(.openNewTankFlow)))

        #expect(store.state.path.count == 1)
        #expect(store.state.tank.paywall == nil)

        await store.finish()
    }

    // MARK: - The door: the naming confirm

    /// A naming step over a finished tank, as "Start a new tank" leads to it.
    private static func namingState(
        entitlement: Entitlement,
        resolved: Bool = true,
        tanksStarted: Int = 2
    ) -> TankNavigationStackFeature.State {
        var state = Self.gateState(entitlement: entitlement, resolved: resolved, tanksStarted: tanksStarted)
        state.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        state.path.append(.creatureNaming(CreatureNamingFeature.State(
            theme: .tropicalReef,
            journey: Self.tropicalReefSwim,
            species: Self.octopus
        )))
        return state
    }

    private static let octopusConfirm = CreatureNamingFeature.Delegate.confirmed(
        theme: .tropicalReef,
        journey: BundledJourneyRepository().defaultJourney(for: .tropicalReef),
        species: BundledSpeciesRepository().species(id: "octopus")!,
        name: "Inky",
        variantID: "octopus-blue"
    )

    private static var octopusDraft: NewTankDraft {
        NewTankDraft(species: octopus, journeyID: tropicalReefSwim.id, name: "Inky", variantID: "octopus-blue")
    }

    /// **Where grace ends.** Past the free tanks, a reader who does not pay meets the
    /// paywall on the naming confirm: the step stays, nothing starts, the tank just named is
    /// kept, and the paywall opens on it. The screen is the paywall's to announce.
    @Test("confirming a name without a subscription keeps the tank and puts the paywall up on it")
    func namingConfirmShutsTheGateOnTheNamedTank() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(Self.namingState(entitlement: .notSubscribed), recorder: recorder)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(id: id, action: .creatureNaming(.delegate(Self.octopusConfirm)))))
        await store.finish()

        #expect(store.state.path.count == 1, "the naming step stays under the paywall")
        #expect(store.state.tank.currentTank?.companionSpecies == Self.goldfish, "no tank started")
        #expect(store.state.tank.newTankDraft == Self.octopusDraft)
        #expect(store.state.tank.paywall == Self.newTankPaywall)
        // What a purchase on it would hand back: the tank just named, whole.
        let outcome = store.state.tank.paywall?.outcomeForExistingSubscriber(.lifetime)
        #expect(outcome?.chosenSpecies == Self.octopus)
        #expect(outcome?.chosenName == "Inky")
        #expect(outcome?.chosenJourneyID == Self.tropicalReefSwim.id)
        #expect(outcome?.chosenVariantID == "octopus-blue")
        let recorded = await recorder.commands
        #expect(!recorded.contains(.screen(.tank)))
    }

    /// **The second tank is free too.** A reader who does not pay, with their first tank
    /// finished, confirms the name of their second and it starts: no paywall, nothing kept, and
    /// the Keychain records the second free tank as spent.
    @Test("confirming the second tank's name without a subscription starts it")
    func namingConfirmStartsTheFreeSecondTank() async {
        let store = Self.makeStore(Self.namingState(entitlement: .notSubscribed, tanksStarted: 1))
        #expect(!store.state.tank.secondTankStarted)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(id: id, action: .creatureNaming(.delegate(Self.octopusConfirm))))) {
            $0.path = StackState()
        }
        await store.finish()
        await store.skipReceivedActions()

        #expect(store.state.tank.paywall == nil)
        #expect(store.state.tank.newTankDraft == nil)
        #expect(store.state.tank.currentTank?.companionSpecies == Self.octopus)
        #expect(store.state.tank.currentTank?.tankOrdinal == 2)
        #expect(store.state.tank.secondTankStarted)
        #expect(!store.state.canStartNewTank, "the third tank is a paid one")
    }

    /// A subscriber's confirm starts the tank, as it always has.
    @Test("confirming a name with a subscription starts the tank and keeps nothing")
    func namingConfirmStartsTheTankForASubscriber() async {
        let store = Self.makeStore(Self.namingState(entitlement: .lifetime))
        let id = store.state.path.ids[0]

        await store.send(.path(.element(id: id, action: .creatureNaming(.delegate(Self.octopusConfirm))))) {
            $0.path = StackState()
        }
        await store.finish()
        await store.skipReceivedActions()

        #expect(store.state.tank.paywall == nil)
        #expect(store.state.tank.newTankDraft == nil)
        #expect(store.state.tank.currentTank?.companionSpecies == Self.octopus)
        #expect(store.state.tank.currentTank?.variantID == "octopus-blue")
    }

    /// Before StoreKit has answered the gate holds rather than shutting, so the tank is kept
    /// and the step stays; once the answer is in, the paywall opens on it.
    @Test("a confirm before StoreKit answers keeps the tank and holds the gate")
    func namingConfirmHoldsTheGateUntilStoreKitAnswers() async {
        let store = Self.makeStore(Self.namingState(entitlement: .notSubscribed, resolved: false))
        let id = store.state.path.ids[0]

        await store.send(.path(.element(id: id, action: .creatureNaming(.delegate(Self.octopusConfirm)))))
        await store.finish()

        #expect(store.state.path.count == 1)
        #expect(store.state.pendingHardGate == .newTankGate)
        #expect(store.state.tank.paywall == nil)
        #expect(store.state.tank.newTankDraft == Self.octopusDraft)

        var state = store.state
        state.$entitlementResolved.withLock { $0 = true }
        state.settleHardGate()
        #expect(state.tank.paywall?.entryPoint == .newTankGate)
        #expect(state.tank.paywall?.outcomeForExistingSubscriber(.lifetime)?.chosenSpecies == Self.octopus)
    }

    /// The tank kept at the door is what a purchase starts - under its name, in its water and
    /// its colouring - and starting it clears the draft and keeps both free tanks spent in
    /// the Keychain for good.
    @Test("a purchase over a kept tank starts it, and clears it")
    func purchaseStartsTheKeptTank() async throws {
        let store = Self.makeStore(Self.namingState(entitlement: .notSubscribed))
        let id = store.state.path.ids[0]
        await store.send(.path(.element(id: id, action: .creatureNaming(.delegate(Self.octopusConfirm)))))
        await store.finish()
        let outcome = try #require(store.state.tank.paywall?.outcomeForExistingSubscriber(.lifetime))

        // The service publishes the fresh entitlement before the paywall reports success.
        store.state.tank.$entitlement.withLock { $0 = .lifetime }
        await store.send(.tank(.paywall(.presented(.delegate(.subscribed(outcome))))))
        await store.finish()
        await store.skipReceivedActions()

        #expect(store.state.path.isEmpty)
        let tank = try #require(store.state.tank.currentTank)
        #expect(tank.companionSpecies == Self.octopus)
        #expect(tank.companionName == "Inky")
        #expect(tank.journeyID == Self.tropicalReefSwim.id)
        #expect(tank.variantID == "octopus-blue")
        #expect(!tank.isCompleted)
        #expect(store.state.tank.newTankDraft == nil)
        #expect(store.state.tank.firstTankStarted)
        #expect(store.state.tank.secondTankStarted)
    }

    /// Every launch reports the reconcile, and only one that reached the gate before StoreKit
    /// answered has anything held - so on any other launch the answer arriving must change
    /// nothing.
    @Test("settling with no gate held presents nothing")
    func settlingWithNoGateHeldPresentsNothing() {
        var state = Self.gateState(entitlement: .notSubscribed, resolved: true)

        state.settleHardGate()

        #expect(state.tank.paywall == nil)
    }

    /// The paywall can go up from the saved entitlement before StoreKit answers. Once the answer
    /// says the reader pays it owes them the way out; while they do not, it owes nothing.
    @Test("a paywall already up owes an outcome only to a reader who pays")
    func paywallUpOwesAnOutcomeToASubscriber() {
        var state = Self.gateState(entitlement: .notSubscribed, resolved: true, keptTank: true)
        state.evaluateHardGate(.launchGate)
        #expect(state.tank.paywall != nil, "the precondition: the saved answer shut the gate")
        #expect(state.paywallOutcomeOwed == nil)

        state.tank.$entitlement.withLock { $0 = .lifetime }
        state.settleHardGate()

        #expect(state.tank.paywall != nil, "nothing was held, so settling does not touch it")
        #expect(state.paywallOutcomeOwed?.entitlement == .lifetime)
    }

    /// Computed rather than stored: the paywall state carries `@Shared` references, and a static
    /// would bind them to whichever test first touched it.
    private static var launchPaywall: PaywallFeature.State {
        PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
    }

    private static var newTankPaywall: PaywallFeature.State {
        PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)
    }

    /// The empty Tank tab, with the slices the gate reads value-backed rather than persisted: the
    /// cases of a parameterized test share persisted `@Shared` references, and these cases set
    /// them differently. `profile` is the tour's answers, which the gate reads for the hand-off it
    /// owes at the tour's end. `tanksStarted` is two by default - a reader who has raised
    /// creatures before, so the free tanks are spent and the door is a paid one; nought is a
    /// fresh install, and one leaves the second free tank due.
    ///
    /// `firstTankStarted` and `secondTankStarted` are the Keychain's records of the started
    /// tanks, which outlive the app; by default they agree with `tanksStarted`, as they do on
    /// any install that has not been deleted and reinstalled. The kept tank (`newTankDraft`)
    /// stays on its persisted key, because the paywall reads the same key when it opens.
    private static func gateState(
        entitlement: Entitlement,
        resolved: Bool,
        profile: OnboardingProfile = OnboardingProfile(),
        tanksStarted: Int = 2,
        firstTankStarted: Bool? = nil,
        secondTankStarted: Bool? = nil,
        keptTank: Bool = false
    ) -> TankNavigationStackFeature.State {
        var state = TankNavigationStackFeature.State()
        state.tank = TankFeature.State(
            currentTank: Shared<Tank?>(value: nil),
            lifetimeTanksStarted: Shared(value: tanksStarted),
            firstTankStarted: Shared(value: firstTankStarted ?? (tanksStarted > 0)),
            secondTankStarted: Shared(value: secondTankStarted ?? (tanksStarted > 1)),
            entitlement: Shared(value: entitlement),
            onboardingProfile: Shared(value: profile)
        )
        state.$entitlementResolved = Shared(value: resolved)
        // A tank named and stopped at the door, which is what a launch shuts the gate on.
        // Written to the persisted key, which the paywall reads too.
        if keptTank { state.tank.reduce(newTankDraft: Self.octopusDraft) }
        return state
    }

    // MARK: - Naming step → collapse + commit

    // MARK: - Screen attribution across the stack

    /// PostHog derives `$screen_name` from the most recent `$screen` event and stamps it onto
    /// everything that follows, so whenever the top of the stack changes the newly revealed
    /// screen has to announce itself again. A push needs no help - the pushed destination
    /// announces itself on its own load - but nothing else does.
    ///
    /// This is the same defect the sheet fix addressed, on the navigation axis: tapping back
    /// from a pushed picker used to leave every later tank event stamped `theme_picker`.
    @Test("popping announces the screen it reveals",
          arguments: [PopDepth.toPushedPicker, .toRoot])
    func popAnnouncesTheRevealedScreen(depth: PopDepth) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        // A completed tank, because that is the only thing the theme step is ever
        // *pushed* over: with no tank it is the tab's root instead, and popping to
        // the root would then reveal the picker rather than a tank.
        initial.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        initial.path.append(.themePicker(ThemePickerFeature.State()))
        if depth == .toPushedPicker {
            initial.path.append(.journeyPicker(JourneyPickerFeature.State(theme: .freshwater)))
        }
        let store = Self.makeStore(initial, recorder: recorder)
        let popped = store.state.path.ids[depth == .toPushedPicker ? 1 : 0]

        await store.send(.path(.popFrom(id: popped)))

        await store.finish()
        let recorded = await recorder.commands
        #expect(
            recorded.contains(.screen(depth.revealed)),
            "popping should announce \(depth.revealed), the screen now on top - otherwise every later event keeps the popped screen's name"
        )

        // Both directions, because the rule is conditional. A reveal of the tab ROOT owes
        // its view event too - `tank_viewed` is only comparable against `$screen: tank` if
        // it fires wherever the screen does - while a reveal of a pushed picker owes
        // nothing: the picker announces itself, and the stack has no business rebuilding a
        // payload it does not own.
        let announcedTankView = recorded.contains { command in
            if case let .track(event) = command { return event.id == .tankViewed }
            return false
        }
        #expect(
            announcedTankView == (depth.revealed == .tank),
            "revealing \(depth.revealed) should \(depth.revealed == .tank ? "carry" : "withhold") the tank's view event"
        )
    }

    /// The no-tank shape end to end, and **the case the empty state's removal changed most**.
    /// A gate that shuts as the tour hands over - for a reader whose free tanks are spent -
    /// seats the guided paywall before the tab mounts, so the tab's own load happens under the
    /// sheet and the reveal is the first moment it is in front of anyone.
    ///
    /// A fresh install has no tank, so what the cover comes off is the flow's **theme step**,
    /// not a tank - and that step is withheld from the hierarchy while the paywall is up, so
    /// it mounts on the way out and announces itself from its own `.onLoad`. Hence: no
    /// `tank_viewed` at all (there is no tank to view), and **no screen announced from the
    /// reveal either**, because the step speaks for itself and two announcements for one
    /// reveal is the defect this whole family of tests exists to catch.
    ///
    /// Every route the sheet closes by, because a route that behaved differently would be the
    /// one that leaked.
    @Test("a fresh install's reveal announces nothing: the theme step it uncovers speaks for itself",
          arguments: PaywallDismissal.allCases)
    func onboardingPaywallRevealAnnouncesNothingWithNoTank(dismissal: PaywallDismissal) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        // Pinned rather than read off the shared slices: the gate is open for a
        // premium entitlement, held while StoreKit has not answered, and open for a
        // reader with a free tank still due. This one has started two tanks before
        // and has none now, with StoreKit's answer in, so the door shuts.
        initial.tank.$entitlement.withLock { $0 = .notSubscribed }
        initial.tank.$currentTank.withLock { $0 = nil }
        initial.tank.$lifetimeTanksStarted = Shared(value: 2)
        initial.$entitlementResolved.withLock { $0 = true }
        // A tank kept at a naming confirm, the only thing the tour's end shuts the gate on.
        initial.tank.reduce(newTankDraft: Self.octopusDraft)
        initial.evaluateHardGate(.onboardingCompleted)
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(.tank(.onLoad))
        await store.finish()
        #expect(
            await recorder.commands == [],
            "the tab loaded under the sheet, so it owes nothing yet - not even the screen"
        )

        await store.send(dismissal.action)
        await store.finish()
        let recorded = await recorder.commands
        #expect(
            recorded == [],
            """
            the theme step mounts on the way out and announces itself, so the reveal adds nothing - \
            neither a screen nor a `tank_viewed` there is no tank for (\(dismissal))
            """
        )
    }

    /// A reinstall runs onboarding again, so its paywall is up when the CloudKit restore lands.
    /// Neither the covered load nor the covered restore reports, and the reveal reads the tank
    /// as it is by then - so the restored creature is on record once, with its species, rather
    /// than twice or as the empty state it no longer is.
    @Test("a restore that lands under the onboarding paywall is reported once, with its creature")
    func restoreUnderOnboardingPaywallReportsOnce() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        initial.tank.$entitlement.withLock { $0 = .notSubscribed }
        initial.tank.$currentTank.withLock { $0 = nil }
        // Two tanks started before, so the paywall is up: the free tanks are spent.
        initial.tank.$lifetimeTanksStarted = Shared(value: 2)
        initial.$entitlementResolved.withLock { $0 = true }
        // A tank kept at a naming confirm, the only thing the tour's end shuts the gate on.
        initial.tank.reduce(newTankDraft: Self.octopusDraft)
        initial.evaluateHardGate(.onboardingCompleted)
        let currentTank = initial.tank.$currentTank
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(.tank(.onLoad))
        // CloudSync seats the slice itself and only then tells the tab.
        currentTank.withLock { $0 = Self.activeTank() }
        await store.send(.tank(.cloudRestoreCompleted))
        await store.send(PaywallDismissal.subscribed.action)

        await store.finish()
        let recorded = await recorder.commands
        let views = recorded.compactMap { command -> AnalyticsEvent? in
            guard case let .track(event) = command, event.id == .tankViewed else { return nil }
            return event
        }
        #expect(views.count == 1, "one report for one reveal, however many times the tab changed under the sheet")
        #expect(views.first?.properties[.speciesId] == .string("goldfish"))
    }

    /// Requirement 1.1 as the tab sees it: the user finished their tank, killed the app, and
    /// opened it again - so the launch gate is up before the tab is in front of anyone. The tab
    /// loaded out of sight and owed its report to the first activation, and the activation finds
    /// the sheet up and leaves the report to the reveal. One report, when the tank is finally in
    /// front of someone - not one for the activation and another when the sheet closes.
    @Test("a launch that opens onto the hard gate reports the tank once, on the reveal",
          arguments: PaywallDismissal.allCases)
    func launchGateReportsTheTankOnce(dismissal: PaywallDismissal) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        initial.tank.$entitlement.withLock { $0 = .notSubscribed }
        initial.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        initial.tank.$lifetimeTanksStarted = Shared(value: 2)
        initial.$entitlementResolved.withLock { $0 = true }
        // A finished tank grants no grace, both free tanks are spent, and a tank was named and
        // kept at the door, so the launch gate shuts.
        initial.tank.reduce(newTankDraft: Self.octopusDraft)
        initial.evaluateHardGate(.launchGate)
        let store = Self.makeStore(initial, recorder: recorder)

        // The phase first, as the view delivers it, then the load it gates.
        await store.send(.tank(.foregroundChanged(false)))
        await store.send(.tank(.onLoad))
        await store.send(.tank(.foregroundChanged(true)))
        await store.finish()
        #expect(
            await recorder.commands == [],
            "the user opened the app onto the paywall, so the tab still owes nothing - not even the screen"
        )

        await store.send(dismissal.action)
        await store.finish()
        let recorded = await recorder.commands
        #expect(
            recorded.filter { $0 == .screen(.tank) }.count == 1,
            "closing the sheet reveals the tank exactly once (\(dismissal))"
        )
        #expect(
            recorded.filter { command in
                if case let .track(event) = command { return event.id == .tankViewed }
                return false
            }.count == 1,
            "and reports its view once, not a second time for the activation (\(dismissal))"
        )
    }

    /// The morph sheet was the one sheet on Tank that announced *nothing* when it closed -
    /// neither a screen nor a view event - so `$screen_name` kept reading `morph`, or
    /// `paywall` if the user had visited the upsell, for everything after it. A device log
    /// recorded eight events that way in one session.
    ///
    /// It belongs to this feature rather than to Tank for the paywall's reason exactly: the
    /// sheet is seated on Tank but opened from two places, and only the stack can see
    /// whether closing it revealed the tank or the pushed naming step underneath.
    @Test("dismissing the morph sheet on a running tank re-announces the tank",
          arguments: MorphSheetDismissal.allCases)
    func morphSheetDismissalAnnouncesTheTank(dismissal: MorphSheetDismissal) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        initial.tank.$currentTank.withLock { $0 = Self.activeTank() }
        initial.tank.morphSheet = MorphFeature.State(
            species: Self.goldfish,
            variants: Self.goldfishMorphs,
            entryPoint: .encyclopedia
        )
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(dismissal.action)

        await store.finish()
        let recorded = await recorder.commands
        #expect(
            recorded.contains(.screen(.tank)),
            "closing the sheet reveals the tank, so it owes its screen (\(dismissal))"
        )
        #expect(
            recorded.contains { command in
                if case let .track(event) = command { return event.id == .tankViewed }
                return false
            },
            "and its view event, so `tank_viewed` keeps counting what `$screen: tank` counts (\(dismissal))"
        )
    }

    /// The creature detail sheet reports no screen, but the morph sheet it opens over itself
    /// reports `morph`, so closing the detail sheet has to put `tank` back - the screen only,
    /// never `tank_viewed`, which would count every look at the creature as a tank view.
    @Test("closing the creature detail sheet re-announces the tank screen, without tank_viewed",
          arguments: CreatureDetailDismissal.allCases)
    func creatureDetailDismissalAnnouncesTheTankScreen(dismissal: CreatureDetailDismissal) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        let tank = Self.activeTank()
        initial.tank.$currentTank.withLock { $0 = tank }
        initial.tank.simulation.creatureDetail = CreatureDetailFeature.State(tank: tank)
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(dismissal.action)

        await store.finish()
        let recorded = await recorder.commands
        #expect(
            recorded.filter { $0 == .screen(.tank) }.count == 1,
            "closing the sheet reveals the tank, so it owes its screen once (\(dismissal))"
        )
        #expect(
            !recorded.contains { command in
                if case let .track(event) = command { return event.id == .tankViewed }
                return false
            },
            "the screen only - no tank view for a look at the creature (\(dismissal))"
        )
    }

    /// The sheet's other route. At the naming step it sits over a pushed picker, so closing
    /// it reveals the PICKER - announcing the tank there would be wrong every time, which is
    /// the whole reason this case cannot live on `TankFeature`.
    @Test("dismissing the morph sheet at the naming step re-announces the picker, not the tank")
    func morphSheetDismissalAtNamingAnnouncesThePicker() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.creatureNaming(CreatureNamingFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterDrift,
            species: Self.goldfish
        )))
        initial.tank.morphSheet = MorphFeature.State(
            species: Self.goldfish,
            variants: Self.goldfishMorphs,
            entryPoint: .creatureNaming
        )
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(.tank(.morphSheet(.presented(.delegate(.dismissed)))))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.screen(.themePickerNaming)))
        #expect(
            !recorded.contains(.screen(.tank)),
            "the tank is under the naming step, not on top of it"
        )
        // The SCREEN only. The four flow steps are a linear funnel, so re-reporting
        // `theme_picker_naming_viewed` here would count a step the user never left as
        // another entry into it and inflate every rate measured against it - the same rule
        // the pop case in this stack's analytics map states, and the reason a browse surface
        // like the Gallery's roster is treated differently.
        #expect(!recorded.contains { command in
            if case let .track(event) = command { return event.id == .themePickerNamingViewed }
            return false
        })
    }


    /// Confirming a name collapses the whole flow at once, which reveals the tank. The only
    /// route that empties the stack without a pop.
    @Test("confirming the new tank announces the tank screen")
    func confirmingAnnouncesTheTank() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.creatureNaming(CreatureNamingFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterDrift,
            species: Self.goldfish
        )))
        let store = Self.makeStore(initial, recorder: recorder)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .creatureNaming(.delegate(.confirmed(
                theme: .freshwater,
                journey: Self.freshwaterDrift,
                species: Self.goldfish,
                name: "Goldie",
                variantID: nil
            )))
        ))) {
            $0.path = StackState()
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.screen(.tank)))

        // The order is the assertion. This closure runs before the base reducer, so at the
        // moment the screen is announced the new tank does not exist - which is exactly why
        // the confirm case stays screen-only and `TankFeature` emits the paired view event
        // from its `tankStarted` delegate, once the tank is real. Reversed, or moved onto
        // the confirm, the view event would describe the previous creature or none at all.
        let screenIndex = recorded.firstIndex(of: .screen(.tank))
        let viewIndex = recorded.firstIndex { command in
            if case let .track(event) = command { return event.id == .tankViewed }
            return false
        }
        #expect(viewIndex != nil, "the collapse reveals the tank, so it owes a view event as well as a screen")
        if let screenIndex, let viewIndex {
            #expect(screenIndex < viewIndex, "the screen has to land first or PostHog stamps the view event with the picker")
        }
    }

    /// **The remount, and the regression it caused.** `TankView` is not mounted while the tab
    /// is rooted on the flow's theme step, so the instant a tank is seated SwiftUI builds it
    /// fresh and `.onLoad` fires - mid-session, where it used to fire once at launch. The
    /// confirm above already reports that moment (screen from the stack, `tank_created` and
    /// `tank_viewed` from Tank's `tankStarted`), so an unguarded load reported the first tank
    /// of every install twice. `tank_viewed` is the denominator every other tank-tab number
    /// is divided by, so a double there is not cosmetic.
    ///
    /// The store has no view, so the remount is simulated by sending the load the view would.
    @Test("the load that follows a confirm is the view remounting, and reports nothing")
    func loadAfterConfirmIsSilent() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.creatureNaming(CreatureNamingFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterDrift,
            species: Self.goldfish
        )))
        let store = Self.makeStore(initial, recorder: recorder)
        let id = store.state.path.ids[0]

        // Foreground first, or the load would be withheld for the background-relaunch
        // reason instead and the test would pass without exercising anything.
        await store.send(.tank(.foregroundChanged(true)))
        await store.send(.path(.element(
            id: id,
            action: .creatureNaming(.delegate(.confirmed(
                theme: .freshwater,
                journey: Self.freshwaterDrift,
                species: Self.goldfish,
                name: "Goldie",
                variantID: nil
            )))
        )))
        await store.finish()
        // Sliced from a baseline rather than reset: `RecordingAnalyticsProvider` is a shared
        // helper and records cumulatively.
        let afterConfirm = await recorder.commands.count

        await store.send(.tank(.onLoad))
        await store.finish()
        #expect(
            await recorder.commands.count == afterConfirm,
            "the tank was reported by the confirm; the remount owes nothing"
        )

        // And the suppression is spent, not sticky: a later load - a tab return, a relaunch -
        // reports normally.
        await store.send(.tank(.onLoad))
        await store.finish()
        #expect(
            await recorder.commands.dropFirst(afterConfirm).contains(.screen(.tank)),
            "only the one load is suppressed"
        )
    }

    @Test("creatureNaming .confirmed → collapses the entire flow off the path")
    func creatureNamingConfirmedCollapsesPath() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.creatureNaming(CreatureNamingFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterDrift,
            species: Self.goldfish
        )))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .creatureNaming(.delegate(.confirmed(
                theme: .freshwater,
                journey: Self.freshwaterDrift,
                species: Self.goldfish,
                name: "Goldie",
                variantID: nil
            )))
        ))) {
            $0.path = StackState()
        }
        // The confirmed flow forwards to Tank (`confirmNewTank` →
        // `.newTankConfirmed`); that commit is exhaustively covered in
        // TankFeatureTests. Here we only lock the path-collapse contract.
        #expect(store.state.path.isEmpty)

        await store.finish()
    }

    // MARK: - Cross-tab seeding ("raise this one next")

    private static let octopus = BundledSpeciesRepository().species(id: "octopus")!
    /// A reef scene that is not the reef's default, so a test can tell the water a creature
    /// was chosen in from the one its theme would have given it.
    private static let moonlitReef = BundledJourneyRepository.JourneyID.moonlitReef

    /// A day after `startedAt`, and after the stores' fixed `date.now` (the
    /// reference date itself), so a finished tank never reads as having completed
    /// the instant it began.
    private static let completionDate = Date(timeIntervalSinceReferenceDate: 86_400)

    private static func activeTank(completedAt: Date? = nil) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSinceReferenceDate: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            companionName: "Goldie",
            completedAt: completedAt
        )
    }

    /// Over a completed tank, so this exercises the *pushed* mount. The
    /// preselection survives the general "nothing is preselected" rule because
    /// the user really did choose it, on the Gallery screen they came from.
    @Test("openNewTankFlow(preferredSpecies:) opens on that species' theme and remembers it")
    func openNewTankFlowSeedsPreferredSpecies() {
        var state = TankNavigationStackFeature.State()
        state.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        state.tank.$entitlement.withLock { $0 = .lifetime }

        state.openNewTankFlow(preferredSpecies: Self.octopus)

        #expect(state.pendingPreferredSpecies == Self.octopus)
        #expect(state.path.count == 1)
        #expect(state.path[id: state.path.ids[0], case: \.themePicker]?.selectedTheme == .tropicalReef)
    }

    @Test("openNewTankFlow restarts the flow rather than stacking a second theme step on it")
    func openNewTankFlowRestartsAnOpenFlow() {
        var state = TankNavigationStackFeature.State()
        state.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        state.tank.$entitlement.withLock { $0 = .lifetime }
        // Mid-flow: the user walked to the species step and then jumped in from
        // the Gallery.
        state.openNewTankFlow()
        state.path.append(.journeyPicker(JourneyPickerFeature.State(theme: .freshwater)))

        state.openNewTankFlow(preferredSpecies: Self.octopus)

        // A second theme step pushed onto a live flow would corrupt the stack.
        #expect(state.path.count == 1)
        #expect(state.path[id: state.path.ids[0], case: \.themePicker]?.selectedTheme == .tropicalReef)
    }

    /// Premium, and value-backed rather than written into the persisted slice, so
    /// the live-tank guard is what this measures - `openNewTankFlow` refuses on two
    /// counts now, and a free state would let the gate pass the test for it.
    @Test("openNewTankFlow is a total no-op while a tank is in flight")
    func openNewTankFlowRefusesOverALiveTank() {
        var state = Self.gateState(entitlement: .lifetime, resolved: true)
        state.tank.$currentTank = Shared<Tank?>(value: Self.activeTank())

        state.openNewTankFlow(preferredSpecies: Self.octopus)

        // The naming step's confirm writes `currentTank` unconditionally, so a
        // flow opened here would end by destroying the tank the user is on.
        #expect(state.path.isEmpty)
        // And the root mount is untouched too. `path.isEmpty` alone stopped being
        // the whole story once a flow could open without pushing anything.
        #expect(state.newTankRoot.selectedTheme == nil)
        #expect(state.pendingPreferredSpecies == nil)
    }

    /// Premium for the reason above, and here it is load-bearing rather than tidy:
    /// on a free state the gate takes this tap, so the flow this asserts would never
    /// open.
    @Test("openNewTankFlow allows a new flow once the current tank has completed")
    func openNewTankFlowAllowedAfterCompletion() {
        var state = Self.gateState(entitlement: .lifetime, resolved: true)
        state.tank.$currentTank = Shared<Tank?>(value: Self.activeTank(completedAt: Self.completionDate))

        state.openNewTankFlow()

        #expect(state.path.count == 1)
    }

    /// **The cross-tab hop is gated too, and this is the case that says so.** It
    /// replaces a downgrade: a premium species preselected by a free user used to
    /// fall back to the default free theme, so the seed could not hand them a lit
    /// Continue into a theme the picker itself refused - a dead end mid-flow. That
    /// was freemium's answer, and there is no user past the guard who needs it:
    /// every theme is reachable once the flow opens at all. So the tap gets the
    /// gate, and the seed is never taken.
    ///
    /// The Gallery's "Raise this one next", called straight into `State`, opens the flow on
    /// that species for a reader who does not pay too: the door is the naming confirm.
    @Test("a free user asking to raise a species from the Gallery gets the flow, seeded")
    func openNewTankFlowFromTheGalleryOpensTheFlow() {
        var state = Self.gateState(entitlement: .notSubscribed, resolved: true)

        state.openNewTankFlow(preferredSpecies: Self.octopus)

        // No tank, so the flow is the root mount rather than a push.
        #expect(state.path.isEmpty)
        #expect(state.newTankRoot.selectedTheme == .tropicalReef)
        #expect(state.tank.paywall == nil)
        #expect(state.pendingPreferredSpecies == Self.octopus)
    }

    @Test("confirming the flow clears the seed along with the path")
    func confirmClearsSeed() async {
        var initial = TankNavigationStackFeature.State()
        // A completed tank, because the cross-tab hop PUSHES the flow only when
        // there is one to push it over. With no tank the tab's root already is
        // the theme step, so `openNewTankFlow` reseeds that root and leaves the
        // path empty - covered by `openNewTankFlowSeedsRootWhenThereIsNoTank`.
        initial.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        initial.openNewTankFlow(preferredSpecies: Self.octopus)
        initial.path.append(.creatureNaming(CreatureNamingFeature.State(
            theme: .tropicalReef,
            journey: Self.tropicalReefSwim,
            species: Self.octopus
        )))
        let store = Self.makeStore(initial)
        let namingID = store.state.path.ids[1]

        await store.send(.path(.element(
            id: namingID,
            action: .creatureNaming(.delegate(.confirmed(
                theme: .tropicalReef,
                journey: Self.tropicalReefSwim,
                species: Self.octopus,
                name: "Octavia",
                variantID: nil
            )))
        )))

        // Otherwise a later "Start a new tank" from the completed scene would
        // silently re-seed a stale species.
        #expect(store.state.path.isEmpty)
        #expect(store.state.pendingPreferredSpecies == nil)
        await store.finish()
    }

    @Test("themeSelected keeps the seed when the committed theme matches it")
    func themeSelectedKeepsMatchingSeed() async {
        var initial = TankNavigationStackFeature.State()
        // A completed tank, because the cross-tab hop PUSHES the flow only when
        // there is one to push it over. With no tank the tab's root already is
        // the theme step, so `openNewTankFlow` reseeds that root and leaves the
        // path empty - covered by `openNewTankFlowSeedsRootWhenThereIsNoTank`.
        initial.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        initial.openNewTankFlow(preferredSpecies: Self.octopus)
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .themePicker(.delegate(.themeSelected(.tropicalReef)))
        )))

        #expect(store.state.pendingPreferredSpecies == Self.octopus)
        await store.finish()
    }

    @Test("themeSelected drops the seed when the user commits to a different theme")
    func themeSelectedDropsMismatchedSeed() async {
        var initial = TankNavigationStackFeature.State()
        // A completed tank, because the cross-tab hop PUSHES the flow only when
        // there is one to push it over. With no tank the tab's root already is
        // the theme step, so `openNewTankFlow` reseeds that root and leaves the
        // path empty - covered by `openNewTankFlowSeedsRootWhenThereIsNoTank`.
        initial.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        initial.openNewTankFlow(preferredSpecies: Self.octopus)
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        // The species step lists `species(in: theme)`, so a species from another
        // theme could never be among the rows it would preselect. Committing the
        // theme is the only moment that mismatch is detectable.
        await store.send(.path(.element(
            id: id,
            action: .themePicker(.delegate(.themeSelected(.freshwater)))
        )))

        #expect(store.state.pendingPreferredSpecies == nil)
        await store.finish()
    }

    @Test("journeySelected hands the seed to the species step and keeps it for a re-entry")
    func journeySelectedPassesSeedToSpeciesPicker() async {
        var initial = TankNavigationStackFeature.State()
        // A completed tank, because the cross-tab hop PUSHES the flow only when
        // there is one to push it over. With no tank the tab's root already is
        // the theme step, so `openNewTankFlow` reseeds that root and leaves the
        // path empty - covered by `openNewTankFlowSeedsRootWhenThereIsNoTank`.
        initial.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        initial.openNewTankFlow(preferredSpecies: Self.octopus)
        initial.path.append(.journeyPicker(JourneyPickerFeature.State(theme: .tropicalReef)))
        let store = Self.makeStore(initial)
        let journeyID = store.state.path.ids[1]

        await store.send(.path(.element(
            id: journeyID,
            action: .journeyPicker(.delegate(.journeySelected(
                theme: .tropicalReef,
                journey: Self.tropicalReefSwim
            )))
        ))) {
            $0.path.append(.speciesPicker(SpeciesPickerFeature.State(
                theme: .tropicalReef,
                journey: Self.tropicalReefSwim,
                preselectedSpecies: Self.octopus
            )))
        }

        // Not cleared on consumption: backing out to change the journey and
        // coming forward again should land on the same preselection.
        #expect(store.state.pendingPreferredSpecies == Self.octopus)
        await store.finish()
    }

    @Test("popping the theme step drops the seed with the flow it seeded")
    func popFromThemeStepClearsSeed() async {
        var initial = TankNavigationStackFeature.State()
        // A completed tank, because the cross-tab hop PUSHES the flow only when
        // there is one to push it over. With no tank the tab's root already is
        // the theme step, so `openNewTankFlow` reseeds that root and leaves the
        // path empty - covered by `openNewTankFlowSeedsRootWhenThereIsNoTank`.
        initial.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        initial.openNewTankFlow(preferredSpecies: Self.octopus)
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.popFrom(id: id)))

        #expect(store.state.path.isEmpty)
        #expect(store.state.pendingPreferredSpecies == nil)
        await store.finish()
    }

    @Test("popping a step above the theme step leaves the seed alone")
    func popFromInnerStepKeepsSeed() async {
        var initial = TankNavigationStackFeature.State()
        // A completed tank, because the cross-tab hop PUSHES the flow only when
        // there is one to push it over. With no tank the tab's root already is
        // the theme step, so `openNewTankFlow` reseeds that root and leaves the
        // path empty - covered by `openNewTankFlowSeedsRootWhenThereIsNoTank`.
        initial.tank.$currentTank.withLock { $0 = Self.activeTank(completedAt: Self.completionDate) }
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        initial.openNewTankFlow(preferredSpecies: Self.octopus)
        initial.path.append(.journeyPicker(JourneyPickerFeature.State(theme: .tropicalReef)))
        let store = Self.makeStore(initial)
        let journeyID = store.state.path.ids[1]

        await store.send(.path(.popFrom(id: journeyID)))

        // Stepping back one screen is not abandoning the flow.
        #expect(store.state.pendingPreferredSpecies == Self.octopus)
        await store.finish()
    }

    /// The analytics gate matches the requested outcome by its string, since it
    /// cannot see this enum; this ties the two together, so a renamed raw value
    /// fails here rather than silently dropping the diagnostic in the background.
    @Test("only a requested paywall's gate decision leaves a backgrounded app")
    func onlyRequestedGateDecisionIsBackgroundDeliverable() {
        func event(_ outcome: TankNavigationStackFeature.GateDecision.Outcome) -> AnalyticsEvent {
            let decision = TankNavigationStackFeature.GateDecision(
                entryPoint: .launchGate,
                outcome: outcome,
                entitlementResolved: true,
                isPremium: false,
                tankStatus: "none"
            )
            return AnalyticsEvent(id: .paywallGateDecision, properties: decision.analyticsProperties)
        }

        #expect(event(.paywallRequested).isDeliverableInBackground)
        #expect(!event(.waiting).isDeliverableInBackground)
        #expect(!event(.allowed).isDeliverableInBackground)
    }
}

/// How far a pop unwinds the stack, and what that leaves on top.
///
/// Internal rather than `private` because it is a parameter of an `@Test` method, and Swift
/// requires the method to be no more visible than its parameter types.
enum PopDepth: Sendable {
    /// Two pushed, pop the upper one - the picker below is revealed.
    case toPushedPicker
    /// One pushed, pop it - the tank itself is revealed.
    case toRoot

    var revealed: AnalyticsScreen {
        switch self {
        case .toPushedPicker: return .themePicker
        case .toRoot:         return .tank
        }
    }
}

/// The three ways the morph sheet closes onto a running tank. Applying is here because it
/// closes the sheet exactly as a dismissal does - at the naming step it instead confirms the
/// step and collapses the flow, which is announced elsewhere and is why that case is
/// condition-gated rather than listed with these.
enum MorphSheetDismissal: CaseIterable, Sendable {
    case dismissed
    /// An interactive swipe-down, which the child never reports as a delegate.
    case swipeDown
    case applied

    var action: TankNavigationStackFeature.Action {
        switch self {
        case .dismissed: return .tank(.morphSheet(.presented(.delegate(.dismissed))))
        case .swipeDown: return .tank(.morphSheet(.dismiss))
        case .applied:   return .tank(.morphSheet(.presented(.delegate(.applied(variantID: "shubunkin")))))
        }
    }
}

/// The two ways the creature detail sheet closes: its close button, which commits a rename
/// and reports `dismissed`, and an interactive swipe-down, which the child never reports.
enum CreatureDetailDismissal: CaseIterable, Sendable {
    case closeButton
    case swipeDown

    var action: TankNavigationStackFeature.Action {
        switch self {
        case .closeButton: return .tank(.simulation(.creatureDetail(.presented(.delegate(.dismissed)))))
        case .swipeDown:   return .tank(.simulation(.creatureDetail(.dismiss)))
        }
    }
}

/// The one way the hard paywall closes.
///
/// It used to be three. The ✕ is gone from `PaywallView` and a full-screen cover
/// has no swipe-down at all - so a purchase is the only thing that takes the gate
/// down, and the only reveal there is. Kept as an enum rather than inlined so a
/// second route returning has somewhere obvious to go.
enum PaywallDismissal: CaseIterable, Sendable {
    case subscribed

    var action: TankNavigationStackFeature.Action {
        switch self {
        case .subscribed: return .tank(.paywall(.presented(.delegate(.subscribed(.init(entitlement: .lifetime))))))
        }
    }
}


