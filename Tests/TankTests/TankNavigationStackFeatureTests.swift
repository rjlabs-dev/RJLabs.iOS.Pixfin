import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import MorphOffer
import Paywall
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
            $0.hydrationRepository  = UnimplementedHydrationRepository()
            $0.notificationsService = InertNotificationsService()
            $0.reviewPromptService  = InertReviewPromptService()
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
        }
        store.exhaustivity = .off(showSkippedAssertions: false)
        return store
    }

    // MARK: - Opening the flow

    @Test("tank .openNewTankFlow → appends theme step preselected to the first non-premium theme")
    func openNewTankFlowAppendsPreselectedThemePicker() async {
        let store = Self.makeStore()

        await store.send(.tank(.delegate(.openNewTankFlow))) {
            $0.path.append(.themePicker(ThemePickerFeature.State(selectedTheme: .freshwater)))
        }
        // Opened from Tank's own CTA, so nothing is carried in from elsewhere.
        #expect(store.state.pendingPreferredSpecies == nil)

        await store.finish()
    }

    // MARK: - Theme step

    @Test("themePicker .themeSelected → appends journey step seeded with the theme's default journey")
    func themeSelectedAppendsJourneyPickerSeededWithDefault() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.themePicker(ThemePickerFeature.State(selectedTheme: .freshwater)))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .themePicker(.delegate(.themeSelected(.freshwater)))
        ))) {
            $0.path.append(.journeyPicker(JourneyPickerFeature.State(
                theme: .freshwater,
                selectedJourney: Self.freshwaterDrift
            )))
        }

        await store.finish()
    }

    @Test("themePicker .subscribePromptTapped → presents the paywall on Tank, leaves the path intact")
    func themeSubscribePromptPresentsPaywall() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.themePicker(ThemePickerFeature.State(selectedTheme: .freshwater)))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .themePicker(.delegate(.subscribePromptTapped(.tropicalReef)))
        ))) {
            // The tapped theme rides the presentation, so the paywall's whole
            // funnel can be split by which paid biome gated the user.
            $0.tank.paywall = PaywallFeature.State(
                entryPoint: .themeLocked,
                lockedTheme: .tropicalReef
            )
        }
        // Path untouched — the theme picker stays put under the sheet.
        #expect(store.state.path.count == 1)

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
    @Test("creatureNaming .morphOfferRequested → presents the sheet on Tank, leaves the path intact")
    func morphOfferRequestPresentsOnTank() async {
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
            action: .creatureNaming(.delegate(.morphOfferRequested(
                species: Self.goldfish,
                variants: Self.goldfishMorphs
            )))
        ))) {
            $0.tank.morphOffer = MorphOfferFeature.State(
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
    @Test("morphOffer .applied → records the pick and starts the tank on it")
    func appliedMorphStartsTheTank() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.creatureNaming(CreatureNamingFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterDrift,
            species: Self.goldfish,
            // The credit the purchase has just written. Without one the morph
            // is not free and the step would confirm a canonical creature - so
            // this also pins the ordering the live flow depends on: the service
            // persists the credit before the sheet reports `.applied`.
            pendingMorph: Shared(value: PendingMorph(variantID: "sarasa", transactionID: 7))
        )))
        initial.tank.morphOffer = MorphOfferFeature.State(
            species: Self.goldfish,
            variants: Self.goldfishMorphs,
            entryPoint: .creatureNaming
        )
        let store = Self.makeStore(initial)

        await store.send(.tank(.morphOffer(.presented(.delegate(.applied(variantID: "sarasa")))))) {
            // Tank closes the sheet; this feature records the pick, then
            // confirms the naming step on the user's behalf.
            $0.tank.morphOffer = nil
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
        #expect(store.state.path.isEmpty, "the purchase finishes the flow - there is nothing left to confirm")
        #expect(store.state.tank.currentTank?.variantID == "sarasa")
    }

    /// The auto-confirm goes through the child's own `confirmTapped`, so the
    /// guard that already refuses a blank name refuses this too - and it is the
    /// only thing standing between a morph tap and a nameless tank, since the
    /// user can open the sheet before typing anything.
    @Test("morphOffer .applied with a blank name → records the pick, starts nothing")
    func appliedMorphWithoutANameStaysPut() async {
        var naming = CreatureNamingFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterDrift,
            species: Self.goldfish,
            pendingMorph: Shared(value: PendingMorph(variantID: "sarasa", transactionID: 7))
        )
        naming.creatureName = ""
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.creatureNaming(naming))
        initial.tank.morphOffer = MorphOfferFeature.State(
            species: Self.goldfish,
            variants: Self.goldfishMorphs,
            entryPoint: .creatureNaming
        )
        let store = Self.makeStore(initial)
        let namingID = store.state.path.ids[0]

        await store.send(.tank(.morphOffer(.presented(.delegate(.applied(variantID: "sarasa")))))) {
            $0.tank.morphOffer = nil
        }

        await store.finish()
        // See the test above: without draining, the guard this test exists to
        // prove is never reached and the assertion holds for the wrong reason.
        await store.skipReceivedActions()
        #expect(store.state.path.count == 1, "no name, no tank - the user stays where they are")
        #expect(
            store.state.path[id: namingID, case: \.creatureNaming]?.chosenVariantID == "sarasa",
            "the morph they paid for is still recorded, waiting on a name"
        )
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

    @Test("journeyPicker .subscribePromptTapped → presents the paywall on Tank")
    func journeySubscribePromptPresentsPaywall() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.journeyPicker(JourneyPickerFeature.State(theme: .tropicalReef)))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .journeyPicker(.delegate(.subscribePromptTapped(journey: Self.tropicalReefSwim)))
        ))) {
            // The journey's own theme, so a locked journey is comparable with a
            // locked theme on the same column.
            $0.tank.paywall = PaywallFeature.State(
                entryPoint: .journeyLocked,
                lockedTheme: .tropicalReef
            )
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
        initial.tank.paywall = PaywallFeature.State(entryPoint: .themeLocked)
        // In production the service publishes the fresh entitlement to
        // @Shared(.iapEntitlements) before the paywall emits `.subscribed`;
        // mirror that ordering here.
        initial.tank.$entitlement.withLock { $0 = .lifetime }
        let store = Self.makeStore(initial)
        let themeID = store.state.path.ids[0]
        let journeyID = store.state.path.ids[1]

        await store.send(.tank(.paywall(.presented(.delegate(.subscribed(.lifetime)))))) {
            $0.tank.paywall = nil
        }
        // No fan-out exists anymore: every picker reads the same shared
        // slice the service published, so previously-locked rows are
        // unlocked in place without the nav feature touching them.
        #expect(store.state.path[id: themeID, case: \.themePicker]?.entitlement == .lifetime)
        #expect(store.state.path[id: journeyID, case: \.journeyPicker]?.entitlement == .lifetime)

        await store.finish()
    }

    // MARK: - Onboarding offer

    /// A fresh install's entitlement slice reads `.notSubscribed` for a subscriber too, until the
    /// launch reconcile has answered - which is what showed a reinstalled subscriber the guided
    /// paywall straight after the tour. So the offer is only made on a confirmed answer, skipped
    /// on a premium one whether confirmed or not, and held otherwise.
    @Test("the onboarding offer is made, skipped or held by what StoreKit has said",
          arguments: [Entitlement.notSubscribed, .lifetime], [true, false])
    func onboardingOfferFollowsTheAnswer(entitlement: Entitlement, resolved: Bool) {
        var state = Self.onboardedState(entitlement: entitlement, resolved: resolved)

        state.offerOnboardingPaywall()

        let made = !entitlement.isPremium && resolved
        let held = !entitlement.isPremium && !resolved
        #expect(
            state.tank.paywall == (made ? Self.onboardingPaywall : nil),
            "made only on a confirmed free answer (\(entitlement.status), resolved: \(resolved))"
        )
        #expect(
            state.onboardingPaywallPending == held,
            "held only while a non-premium answer is unconfirmed (\(entitlement.status), resolved: \(resolved))"
        )
    }

    /// The held offer's other half: once StoreKit confirms the user doesn't pay, and they are still
    /// on the empty Tank tab the tour left them on, the offer is made.
    @Test("a held onboarding offer is made once StoreKit answers free")
    func heldOnboardingOfferIsMadeOnAFreeAnswer() {
        var state = Self.onboardedState(entitlement: .notSubscribed, resolved: false)
        state.offerOnboardingPaywall()

        // The reconcile publishes what StoreKit said and marks it resolved before it reports.
        state.$entitlementResolved.withLock { $0 = true }
        state.settleOnboardingPaywall(tankTabIsVisible: true)

        #expect(state.tank.paywall == Self.onboardingPaywall)
        #expect(!state.onboardingPaywallPending)
    }

    /// A held offer belongs to the empty Tank tab the tour handed over to, so an answer that the
    /// user already pays drops it, and so does anything that has moved them on from that screen:
    /// made then, it would land on top of something they chose to do.
    @Test("a held onboarding offer is dropped once the answer is premium or the user has moved on",
          arguments: OnboardingOfferDrop.allCases)
    func heldOnboardingOfferIsDropped(reason: OnboardingOfferDrop) {
        var state = Self.onboardedState(entitlement: .notSubscribed, resolved: false)
        state.offerOnboardingPaywall()

        var tankTabIsVisible = true
        switch reason {
        case .answeredPremium:
            state.tank.$entitlement.withLock { $0 = .lifetime }
        case .leftTheTab:
            tankTabIsVisible = false
        case .openedTheNewTankFlow:
            state.openNewTankFlow()
        case .startedATank:
            state.tank.$currentTank.withLock { $0 = Self.activeTank() }
        case .openedThePaywallFromTheCrown:
            state.tank.presentPaywall(entryPoint: .emptyTankPill)
        }
        state.$entitlementResolved.withLock { $0 = true }
        state.settleOnboardingPaywall(tankTabIsVisible: tankTabIsVisible)

        #expect(!state.onboardingPaywallPending, "settled either way, so nothing later can make it (\(reason))")
        #expect(
            state.tank.paywall == (reason == .openedThePaywallFromTheCrown
                ? PaywallFeature.State(entryPoint: .emptyTankPill)
                : nil),
            "no guided offer, and a sheet the user opened is left as it is (\(reason))"
        )
    }

    /// Every launch reports the reconcile, and only one that ended a tour before StoreKit answered
    /// has an offer held - so on any other launch, a free user sitting on the empty state included,
    /// the answer arriving must present nothing.
    @Test("settling with no onboarding offer held presents nothing")
    func settlingWithNoOfferHeldPresentsNothing() {
        var state = Self.onboardedState(entitlement: .notSubscribed, resolved: true)

        state.settleOnboardingPaywall(tankTabIsVisible: true)

        #expect(state.tank.paywall == nil)
    }

    /// Computed rather than stored: the paywall state carries `@Shared` references, and a static
    /// would bind them to whichever test first touched it.
    private static var onboardingPaywall: PaywallFeature.State {
        PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
    }

    /// The empty Tank tab a tour hands over to, with the three slices the offer reads value-backed
    /// rather than persisted: the cases of a parameterized test share persisted `@Shared`
    /// references, and these cases set them differently.
    private static func onboardedState(
        entitlement: Entitlement,
        resolved: Bool
    ) -> TankNavigationStackFeature.State {
        var state = TankNavigationStackFeature.State()
        state.tank = TankFeature.State(
            currentTank: Shared<Tank?>(value: nil),
            entitlement: Shared(value: entitlement)
        )
        state.$entitlementResolved = Shared(value: resolved)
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

    /// The paywall is the one sheet whose revealed screen the Tank feature cannot work out
    /// for itself: both call sites open it *without popping*, so it always sits over a pushed
    /// picker. Announcing `.tank` here - the obvious thing, and what an earlier cut of the
    /// sheet fix did - would be wrong every single time.
    @Test("dismissing the paywall announces the picker underneath it, not the tank",
          arguments: PaywallDismissal.allCases)
    func paywallDismissalAnnouncesTheScreenUnderneath(dismissal: PaywallDismissal) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.themePicker(ThemePickerFeature.State()))
        // Seated the way the real locked-theme route seats it, with the tapped
        // biome, so the dismissal below proves the attribution rides the whole
        // funnel rather than the impression alone.
        initial.tank.presentPaywall(entryPoint: .themeLocked, lockedTheme: .tropicalReef)
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(dismissal.action)

        await store.finish()
        let recorded = await recorder.commands
        #expect(
            recorded.contains(.screen(.themePicker)),
            "the paywall overlays the pushed picker, so dismissing it reveals the picker (\(dismissal))"
        )
        #expect(
            !recorded.contains(.screen(.tank)),
            "announcing the tank would be wrong: it is still underneath the picker, not on top"
        )
        #expect(
            !recorded.contains { command in
                if case let .track(event) = command { return event.id == .tankViewed }
                return false
            },
            "and no view event either: the tank was never revealed, so reporting one would inflate `tank_viewed` past the screens that justify it"
        )

        // The gesture half of the dismissal event. `.closeTapped` is the child's to report
        // and is covered in `PaywallFeatureTests`; these routes never run it - a swipe does
        // not reach the paywall at all - so without the parent emitting it, every swipe was
        // an impression with no dismissal and per-surface abandonment read low.
        //
        // Both directions, because the rule is conditional: subscribing closes the sheet
        // too and is a conversion rather than an abandonment, so it must NOT be counted.
        let recordedDismissal = recorded.contains(
            .track(.init(id: .paywallDismissed, properties: [
                .entryPoint:   .string("theme_locked"),
                .theme:        .string("tropical-reef"),
                .presentation: .string("standard"),
            ]))
        )
        #expect(
            recordedDismissal == (dismissal == .swipeDown),
            "only the swipe owes a dismissal event from here (\(dismissal)): the ✕ is reported by the paywall itself, and subscribing is a conversion"
        )
    }

    /// The fresh-install shape end to end. Finishing onboarding seats the guided paywall on the
    /// tank before the tab mounts, so the tab's own load happens under the sheet and the reveal
    /// is the first moment the tab is in front of anyone. The load used to report itself as
    /// well, so every fresh install counted its empty state - and the Premium crown impression
    /// `tank_viewed` stands for - twice.
    ///
    /// Every route the sheet closes by, because the reveal now carries the tab's whole report:
    /// a route that stopped revealing would leave a fresh install with no view event at all.
    @Test("the onboarding paywall's empty state is reported once, on the reveal",
          arguments: PaywallDismissal.allCases)
    func onboardingPaywallReportsTheTankOnce(dismissal: PaywallDismissal) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        // Pinned rather than read off the shared slices: the offer is withheld from a premium
        // entitlement, held while StoreKit has not answered, and a fresh install lands on the
        // empty state. Answered here, so the offer is made at the handover.
        initial.tank.$entitlement.withLock { $0 = .notSubscribed }
        initial.tank.$currentTank.withLock { $0 = nil }
        initial.$entitlementResolved.withLock { $0 = true }
        initial.offerOnboardingPaywall()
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
            recorded.filter { $0 == .screen(.tank) }.count == 1,
            "closing the sheet reveals the tank exactly once (\(dismissal))"
        )
        #expect(
            recorded.filter { command in
                if case let .track(event) = command { return event.id == .tankViewed }
                return false
            }.count == 1,
            "and reports its view once, so the empty state counts one Premium crown impression (\(dismissal))"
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
        initial.$entitlementResolved.withLock { $0 = true }
        initial.offerOnboardingPaywall()
        let currentTank = initial.tank.$currentTank
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(.tank(.onLoad))
        // CloudSync seats the slice itself and only then tells the tab.
        currentTank.withLock { $0 = Self.activeTank() }
        await store.send(.tank(.cloudRestoreCompleted))
        await store.send(PaywallDismissal.closeButton.action)

        await store.finish()
        let recorded = await recorder.commands
        let views = recorded.compactMap { command -> AnalyticsEvent? in
            guard case let .track(event) = command, event.id == .tankViewed else { return nil }
            return event
        }
        #expect(views.count == 1, "one report for one reveal, however many times the tab changed under the sheet")
        #expect(views.first?.properties[.speciesId] == .string("goldfish"))
    }

    /// A background step delivery that finishes a tank seats its completion paywall with nobody
    /// looking, so the user opens the app onto the sheet rather than the tank. The tab loaded out
    /// of sight and owed its report to the first activation, and the activation finds the sheet
    /// up and leaves the report to the reveal. One report, when the tank is finally in front of
    /// someone - not one for the activation and another when the sheet closes.
    @Test("a relaunch that opens onto a completion paywall reports the tank once, on the reveal",
          arguments: PaywallDismissal.allCases)
    func backgroundCompletionPaywallReportsTheTankOnce(dismissal: PaywallDismissal) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = TankNavigationStackFeature.State()
        initial.tank.$entitlement.withLock { $0 = .notSubscribed }
        var completed = Self.activeTank()
        completed.completedAt = Date(timeIntervalSinceReferenceDate: 86_400)
        initial.tank.$currentTank.withLock { $0 = completed }
        // Seated the way archival seats it.
        initial.tank.presentPaywall(entryPoint: .tankCompleted, presentation: .guided)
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
    /// neither a screen nor a view event - so `$screen_name` kept reading `morph_offer`, or
    /// `paywall` if the user had visited the upsell, for everything after it. A device log
    /// recorded eight events that way in one session, `water_logged` among them.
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
        initial.tank.morphOffer = MorphOfferFeature.State(
            species: Self.goldfish,
            variants: Self.goldfishMorphs,
            entryPoint: .tank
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
        initial.tank.morphOffer = MorphOfferFeature.State(
            species: Self.goldfish,
            variants: Self.goldfishMorphs,
            entryPoint: .creatureNaming
        )
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(.tank(.morphOffer(.presented(.delegate(.dismissed)))))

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

    private static func activeTank() -> Tank {
        Tank(
            startedAt: Date(timeIntervalSinceReferenceDate: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            companionName: "Goldie"
        )
    }

    @Test("openNewTankFlow(preferredSpecies:) opens on that species' theme and remembers it")
    func openNewTankFlowSeedsPreferredSpecies() {
        var state = TankNavigationStackFeature.State()
        state.tank.$entitlement.withLock { $0 = .lifetime }

        state.openNewTankFlow(preferredSpecies: Self.octopus)

        #expect(state.pendingPreferredSpecies == Self.octopus)
        #expect(state.path.count == 1)
        #expect(state.path[id: state.path.ids[0], case: \.themePicker]?.selectedTheme == .tropicalReef)
    }

    @Test("openNewTankFlow restarts the flow rather than stacking a second theme step on it")
    func openNewTankFlowRestartsAnOpenFlow() {
        var state = TankNavigationStackFeature.State()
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

    @Test("openNewTankFlow is a total no-op while a tank is in flight")
    func openNewTankFlowRefusesOverALiveTank() {
        var state = TankNavigationStackFeature.State()
        state.tank.$currentTank.withLock { $0 = Self.activeTank() }

        state.openNewTankFlow(preferredSpecies: Self.octopus)

        // The naming step's confirm writes `currentTank` unconditionally, so a
        // flow opened here would end by destroying the tank the user is on.
        #expect(state.path.isEmpty)
        #expect(state.pendingPreferredSpecies == nil)
    }

    @Test("openNewTankFlow allows a new flow once the current tank has completed")
    func openNewTankFlowAllowedAfterCompletion() {
        var state = TankNavigationStackFeature.State()
        var completed = Self.activeTank()
        completed.completedAt = Date(timeIntervalSinceReferenceDate: 86_400)
        state.tank.$currentTank.withLock { $0 = completed }

        state.openNewTankFlow()

        #expect(state.path.count == 1)
    }

    @Test("a premium species preselected by a free user downgrades to the default free theme")
    func openNewTankFlowDowngradesLockedSpecies() {
        var state = TankNavigationStackFeature.State()
        state.tank.$entitlement.withLock { $0 = .notSubscribed }

        state.openNewTankFlow(preferredSpecies: Self.octopus)

        // Otherwise the seed would hand a free user a lit Continue button into
        // a theme the picker itself refuses - a dead end mid-flow.
        #expect(state.pendingPreferredSpecies == nil)
        #expect(state.path[id: state.path.ids[0], case: \.themePicker]?.selectedTheme == .freshwater)
    }

    @Test("confirming the flow clears the seed along with the path")
    func confirmClearsSeed() async {
        var initial = TankNavigationStackFeature.State()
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

/// The three ways the paywall closes, which reach the stack as different actions.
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
        case .dismissed: return .tank(.morphOffer(.presented(.delegate(.dismissed))))
        case .swipeDown: return .tank(.morphOffer(.dismiss))
        case .applied:   return .tank(.morphOffer(.presented(.delegate(.applied(variantID: "shubunkin")))))
        }
    }
}

enum PaywallDismissal: CaseIterable, Sendable {
    case closeButton
    /// An interactive swipe-down, which the child never reports as a delegate.
    case swipeDown
    /// Subscribing closes it too, so it owes the same re-announcement.
    case subscribed

    var action: TankNavigationStackFeature.Action {
        switch self {
        case .closeButton: return .tank(.paywall(.presented(.delegate(.dismissed))))
        case .swipeDown:   return .tank(.paywall(.dismiss))
        case .subscribed:  return .tank(.paywall(.presented(.delegate(.subscribed(.lifetime)))))
        }
    }
}

/// What a held onboarding offer can be dropped for once StoreKit answers.
enum OnboardingOfferDrop: CaseIterable, Sendable {
    case answeredPremium
    case leftTheTab
    case openedTheNewTankFlow
    case startedATank
    case openedThePaywallFromTheCrown
}
