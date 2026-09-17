import Analytics
import AppDependencies
import AppTesting
import AudioServices
import ComposableArchitecture
import CreatureSimulation
import Foundation
import Models
import MorphOffer
import Paywall
import Progression
import SharedUI
import Sharing
import Stats
import Testing
import WaterLog

@testable import Tank

@MainActor
struct TankFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - Empty state

    @Test(
        "createFirstTankTapped emits .delegate(.openNewTankFlow) for the parent NavigationStack to push; tracks the tap with the tier",
        arguments: [false, true]
    )
    func createFirstTankRequestsPush(isPremium: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: nil,
            lifetimeTanksStarted: 0,
            // A subscriber meets the empty state too - a lifetime owner on a new device, before
            // anything is restored - so the tier genuinely varies here.
            entitlement: isPremium ? .lifetime : .notSubscribed,
            recorder: recorder
        )

        await store.send(.createFirstTankTapped)
        await store.receive(\.delegate.openNewTankFlow)

        await store.finish()
        // The first step of a funnel read per tier: the empty state's `tank_viewed` splits by
        // it, and the flow's own first event cannot stand in, since the completed tank's
        // button leads there as well.
        #expect(await recorder.commands == [
            .track(.init(id: .tankCreateFirstTapped, properties: [.isPremium: .bool(isPremium)])),
        ])
    }

    // MARK: - New-tank confirm

    // MARK: - Colour morphs

    /// The purchase's commit seam. The credit is deliberately held open until
    /// the tank that spends it exists, so this must fire only once the tank is
    /// written - and from inside the `if let newTank` guard, because outside it
    /// the credit would be burned with no tank to show for it.
    ///
    /// `morph_applied` rides the same creation, and says the morph was paid for:
    /// `is_premium` is what separates this route from a subscriber's free one
    /// below, which used to arrive as the identical payload.
    @Test("a tank confirmed with a morph carries it, and finishes the transaction that paid")
    func newTankWithMorphCommitsTheTransaction() async throws {
        let committed = LockIsolated<[UInt64]>([])
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: nil,
            lifetimeTanksStarted: 0,
            pendingMorph: PendingMorph(variantID: "shubunkin", transactionID: 42),
            morphPurchaseService: RecordingMorphPurchaseService(committed: committed),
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
        #expect(store.state.currentTank?.purchasedMorphs == ["shubunkin": 42])
        #expect(committed.value == [42])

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

    /// A subscriber's morph costs nothing, so no transaction is stamped and
    /// nothing is committed - and an unspent credit they happen to be holding
    /// from before they subscribed survives for if they ever lapse.
    ///
    /// Its `morph_applied` reads premium, which is the only thing on the event
    /// that tells a free apply from the paid one above.
    @Test("a subscriber's tank carries the morph but spends no credit")
    func premiumTankSpendsNoCredit() async throws {
        let committed = LockIsolated<[UInt64]>([])
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: nil,
            lifetimeTanksStarted: 0,
            pendingMorph: PendingMorph(variantID: "shubunkin", transactionID: 42),
            morphPurchaseService: RecordingMorphPurchaseService(committed: committed),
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

        #expect(store.state.currentTank?.variantID == "shubunkin", "they still get the morph")
        #expect(store.state.currentTank?.purchasedMorphs.isEmpty == true, "nothing paid for it")
        #expect(committed.value.isEmpty)
        #expect(store.state.pendingMorph?.transactionID == 42, "the credit is untouched")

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
        #expect(store.state.morphOffers.count == 2)
        #expect(store.state.showsMorphButton)

        await store.send(.morphButtonTapped)
        #expect(store.state.morphOffer?.species.id == "goldfish")
        #expect(store.state.morphOffer?.variants == Self.goldfishMorphs)
        // The funnel's whole question is whether this surface converts better
        // than the one that opens once a fortnight, which one merged count
        // cannot answer.
        #expect(store.state.morphOffer?.entryPoint == .tank)

        await store.finish()
        let recorded = await recorder.commands
        // The whole payload, not just the id. This event is the denominator the tank
        // surface's downstream `morph_offer_opened` is read against, so it names its own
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
                .hasCredit:        .bool(false),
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
        #expect(store.state.morphOffer?.variant?.id == "sarasa")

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
                .hasCredit:        .bool(false),
            ]
        ))))
    }

    /// A morph is pigment, so applying one to a creature that is already
    /// swimming costs a sprite swap. Mid-tank abandonment is what the rules
    /// forbid; mutating a live tank is what the rename has always done.
    @Test("applying a morph mid-tank writes it to the live tank and spends the credit")
    func midTankApplyWritesAndCommits() async {
        let committed = LockIsolated<[UInt64]>([])
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            pendingMorph: PendingMorph(variantID: "shubunkin", transactionID: 42),
            morphPurchaseService: RecordingMorphPurchaseService(committed: committed),
            variantRepository: StubVariantRepository(variants: Self.goldfishMorphs),
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.send(.morphButtonTapped)
        await store.send(.morphOffer(.presented(.delegate(.applied(variantID: "sarasa")))))
        await store.finish()

        // The morph button draws from this same field - the creature actually in
        // the tank - so the apply changes its art and its VoiceOver label with no
        // state of its own to keep in step.
        #expect(store.state.currentTank?.variantID == "sarasa")
        #expect(store.state.currentTank?.purchasedMorphs == ["sarasa": 42])
        #expect(committed.value == [42], "the credit is closed only once the tank carries it")
        #expect(store.state.morphOffer == nil)

        // A free user's apply, paid for with the credit just spent - and the
        // event says so. The subscriber's free switch below arrives with
        // `is_premium` true and is otherwise the same payload.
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

    /// $0.99 buys ONE morph, so a second variety is a second purchase - and the
    /// tank has to remember both, or a third tap would bill for something the
    /// user already owns.
    @Test("a second variety is a second purchase, and the first stays owned")
    func secondVarietyIsASecondPurchase() async {
        let committed = LockIsolated<[UInt64]>([])
        let store = Self.makeStore(
            currentTank: Self.activeTank(
                variantID: "shubunkin",
                purchasedMorphs: ["shubunkin": 42]
            ),
            // The credit a fresh purchase of sarasa has just written.
            pendingMorph: PendingMorph(variantID: "sarasa", transactionID: 99),
            morphPurchaseService: RecordingMorphPurchaseService(committed: committed),
            variantRepository: StubVariantRepository(variants: Self.goldfishMorphs)
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.send(.morphButtonTapped)
        // The sheet prices per selection, so it has to be told which varieties
        // are already bought: a free user's credit is spent and gone by the
        // time they come back, and nothing else on the sheet remembers.
        #expect(store.state.morphOffer?.ownedVariantIDs == ["shubunkin"])
        // And it opens on the morph the creature is actually wearing, not on
        // whichever happens to be first in the catalog.
        #expect(store.state.morphOffer?.selectedVariantID == "shubunkin")

        await store.send(.morphOffer(.presented(.delegate(.applied(variantID: "sarasa")))))
        await store.finish()

        #expect(store.state.currentTank?.variantID == "sarasa")
        #expect(
            store.state.currentTank?.purchasedMorphs == ["shubunkin": 42, "sarasa": 99],
            "both stay owned - going back to shubunkin must not bill a third time"
        )
        #expect(committed.value == [99])
    }

    /// The other half of that rule, and what keeps it fair: re-selecting a
    /// variety this tank has already bought costs nothing. Paying twice for the
    /// same thing is not something an undo may cost.
    @Test("going back to a morph already bought for this tank spends nothing")
    func reselectingAnOwnedMorphIsFree() async {
        let committed = LockIsolated<[UInt64]>([])
        let store = Self.makeStore(
            currentTank: Self.activeTank(
                variantID: "sarasa",
                purchasedMorphs: ["shubunkin": 42, "sarasa": 99]
            ),
            pendingMorph: PendingMorph(variantID: "marble", transactionID: 7),
            morphPurchaseService: RecordingMorphPurchaseService(committed: committed),
            variantRepository: StubVariantRepository(variants: Self.goldfishMorphs)
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.send(.morphButtonTapped)
        await store.send(.morphOffer(.presented(.delegate(.applied(variantID: "shubunkin")))))
        await store.finish()

        #expect(store.state.currentTank?.variantID == "shubunkin")
        #expect(store.state.currentTank?.purchasedMorphs == ["shubunkin": 42, "sarasa": 99])
        #expect(committed.value.isEmpty)
        #expect(store.state.pendingMorph?.transactionID == 7, "the unrelated credit is untouched")
    }

    /// The way back off a morph. Until this existed, $0.99 bought a colour the
    /// user was then stuck with for the rest of the tank - a fortnight, with no
    /// undo - which is the one thing a purchase made to be *changed* mid-tank
    /// could not be.
    @Test("taking a morph off charges nothing and keeps what the tank has bought")
    func revertingToCanonicalCostsNothing() async {
        let committed = LockIsolated<[UInt64]>([])
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(
                variantID: "sarasa",
                purchasedMorphs: ["shubunkin": 42, "sarasa": 99]
            ),
            pendingMorph: PendingMorph(variantID: "marble", transactionID: 7),
            morphPurchaseService: RecordingMorphPurchaseService(committed: committed),
            variantRepository: StubVariantRepository(variants: Self.goldfishMorphs),
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.send(.morphButtonTapped)
        // The sheet can only offer the way back if it is told what this tank has
        // bought, which is also what keeps putting the morph back on free.
        #expect(store.state.morphOffer?.offersCanonical == true)

        await store.send(.morphOffer(.presented(.delegate(.applied(variantID: nil)))))
        await store.finish()

        #expect(store.state.currentTank?.variantID == nil)
        #expect(
            store.state.currentTank?.purchasedMorphs == ["shubunkin": 42, "sarasa": 99],
            "the record of what was paid for survives, so putting either back on is free"
        )
        #expect(committed.value.isEmpty, "nothing was bought, so no transaction is closed")
        #expect(store.state.pendingMorph?.transactionID == 7, "and no credit is spent")

        let recorded = await recorder.commands
        // Its own id, and it names the morph that came OFF - the funnel's
        // terminal step is not something a change of mind completes. The whole
        // payload, because it is `morph_applied`'s shape on purpose so the two
        // read against each other, `is_premium` included.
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

    /// The cap preference and the buyer cohort both ask about the money rather
    /// than the sprite, so neither may be revoked by a change of colour.
    @Test("a tank that has taken its morph off still counts as having carried one")
    func revertedTankStillCountsAsCommissioned() {
        let reverted = Self.activeTank(purchasedMorphs: ["shubunkin": 42])
        #expect(reverted.variantID == nil)
        #expect(reverted.everCarriedMorph)

        #expect(Self.activeTank(variantID: "sarasa").everCarriedMorph, "a subscriber records no purchase")
        #expect(!Self.activeTank().everCarriedMorph)
    }

    /// Where the two predicates part company, which is the whole reason there are two.
    ///
    /// `everCarriedMorph` answers "did somebody commission this creature" and counts a
    /// subscriber's free apply, which is right for the free-tier cap's kept-slot
    /// preference. `everPurchasedMorph` answers "did money change hands" and does not,
    /// which is what the `has_bought_morph` cohort needs: counting subscribers as buyers
    /// contaminated it with exactly the users least able to convert again.
    @Test("a subscriber's free morph is carried but never bought")
    func subscriberMorphIsNotAPurchase() {
        let subscriber = Self.activeTank(variantID: "sarasa")
        #expect(subscriber.everCarriedMorph)
        #expect(!subscriber.everPurchasedMorph, "premium records no purchase, so it buys nobody into the cohort")

        // The case the wider predicate was widened for is covered by the narrow one too:
        // a revert clears the applied id and deliberately leaves the purchase standing.
        let reverted = Self.activeTank(purchasedMorphs: ["shubunkin": 42])
        #expect(reverted.everPurchasedMorph, "a payer who changed their mind is still a payer")

        #expect(!Self.activeTank().everPurchasedMorph)
    }

    /// Premium is free on every tank, on its own account rather than through a
    /// credit - so a subscriber switching costs nothing and touches nothing.
    ///
    /// Its `morph_applied` reads premium. Before that property rode the event, a
    /// device log held two bought morphs and two subscriber freebies that nothing
    /// could tell apart, while the funnel heads already split by tier.
    @Test("a subscriber applying a morph mid-tank stamps no transaction")
    func midTankApplyForSubscriberStampsNothing() async {
        let committed = LockIsolated<[UInt64]>([])
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            pendingMorph: PendingMorph(variantID: "shubunkin", transactionID: 42),
            morphPurchaseService: RecordingMorphPurchaseService(committed: committed),
            variantRepository: StubVariantRepository(variants: Self.goldfishMorphs),
            recorder: recorder
        ) {
            $0.$entitlement.withLock { $0 = .lifetime }
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.send(.morphButtonTapped)
        await store.send(.morphOffer(.presented(.delegate(.applied(variantID: "shubunkin")))))
        await store.finish()

        #expect(store.state.currentTank?.variantID == "shubunkin")
        #expect(store.state.currentTank?.purchasedMorphs.isEmpty == true)
        #expect(committed.value.isEmpty)
        #expect(store.state.pendingMorph?.transactionID == 42, "the credit is waiting if they lapse")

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
        #expect(store.state.morphOffer == nil)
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
            $0.morphOffer = MorphOfferFeature.State(
                species: Self.goldfish,
                variants: Self.goldfishMorphs,
                entryPoint: .tank
            )
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.morphOffer(.presented(.delegate(.applied(variantID: "sarasa")))))
        await store.finish()

        #expect(store.state.currentTank?.variantID == nil)
        #expect(
            store.state.currentTank?.purchasedMorphs.isEmpty == true,
            "and nothing was charged for the morph it refused"
        )
        #expect(store.state.morphOffer == nil, "the sheet closes either way")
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
            $0.morphOffer = MorphOfferFeature.State(
                species: Self.betta,
                variants: [CreatureVariant(id: "marble", speciesID: "betta")],
                entryPoint: .creatureNaming
            )
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.morphOffer(.presented(.delegate(.applied(variantID: "marble")))))
        await store.finish()

        #expect(store.state.currentTank?.variantID == nil)
        #expect(store.state.morphOffer == nil)
    }

    /// A declined offer must not stamp a live credit's transaction onto a
    /// canonical tank, or the next tank would find its credit already spent.
    @Test("a tank confirmed without a morph stamps nothing and commits nothing")
    func newTankWithoutMorphLeavesTheCreditAlone() async {
        let committed = LockIsolated<[UInt64]>([])
        let store = Self.makeStore(
            currentTank: nil,
            lifetimeTanksStarted: 0,
            pendingMorph: PendingMorph(variantID: "shubunkin", transactionID: 42),
            morphPurchaseService: RecordingMorphPurchaseService(committed: committed)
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

        #expect(store.state.currentTank?.variantID == nil)
        #expect(store.state.currentTank?.purchasedMorphs.isEmpty == true)
        #expect(committed.value.isEmpty, "the credit is still unspent and must survive")
        #expect(store.state.pendingMorph != nil)
    }

    /// The morph has to survive archival, because the gallery record is what
    /// every later surface draws from - the entry screen, both share cards -
    /// and it is what exempts the creature from the free-tier cap.
    @Test("archival freezes the morph onto the gallery record")
    func archivalCarriesTheMorphForward() async {
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(
                variantID: "shubunkin",
                purchasedMorphs: ["shubunkin": 42]
            ),
            lifetimeTanksStarted: 2,
            hydrationRepository: MockHydrationRepository(),
            notificationsService: PassthroughNotificationsService(),
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.delegate(.tankCompleted)))

        #expect(store.state.galleryRecords.first?.variantID == "shubunkin")
        #expect(store.state.galleryRecords.first?.purchasedMorphs == ["shubunkin": 42])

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
                // stages → 4 water segments, one per stage transition) and
                // the journey's segment count (5 for the v1 default
                // freshwater drift). Locks the per-tank bar density even if
                // the bundled catalog rebalances either count later.
                waterSegmentsPerBar: 4,
                stepsSegmentsPerBar: 5,
                // Snapshotted at creation for the same reason the two segment
                // counts are, and one sharper one: the credited water count is
                // derived from the lifetime log, so a cap read live would
                // recompute over water already banked and could walk an
                // in-flight creature backwards.
                dailyWaterLogCap: ProgressionBudgets.defaultDailyWaterLogCap,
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
    /// circle, at a 10 pt gap. The two rows of interest are the subscriber's five
    /// (two counts, three circles) and the free tier's six.
    @Test(
        "the pill grid's top row is never narrower than its bottom row",
        arguments: [
            [52.0, 52, 38, 38, 38],          // subscriber: W R S * ^
            [52.0, 52, 38, 38, 38, 38],      // free: the same plus the crown
            [52.0, 52],                      // degenerate: two counts
            [38.0, 38, 38],                  // the completed screen's circles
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

    /// Both shipped rows break at three, which is the property that makes the grid
    /// 162 pt wide whether or not the crown is there - so subscribing moves no text
    /// in that arrangement at all. It also pins the narrowness half of the rule:
    /// taking the *first* satisfying split rather than any later one, since moving
    /// the break later only grows the top row.
    @Test(
        "both tiers' rows break at three, so the grid is one width",
        arguments: [
            ([52.0, 52, 38, 38, 38], 3),
            ([52.0, 52, 38, 38, 38, 38], 3),
        ] as [([CGFloat], Int)]
    )
    func pillSplitLandsAtThree(widths: [CGFloat], expected: Int) {
        #expect(QuickStatPillsView.splitIndex(widths: widths, spacing: 10) == expected)
    }

    /// The rule the single-row arrangement is gated on: **the pills must fit inside
    /// half the row.** `ViewThatFits` picks a branch on its ideal width, so claiming
    /// twice the block's own width is how that arrangement declines any row it cannot
    /// have half of - stated here as the invariant it is, independent of any canvas.
    ///
    /// Widths are the shipped blocks: three circles (134 pt) on the completed screen,
    /// the subscriber's five pills (258) and the free tier's six (306), plus a bound
    /// on either side.
    @Test(
        "a row the single arrangement accepts holds the pills in half of it",
        arguments: [38.0, 134, 258, 306, 516] as [CGFloat]
    )
    func pillsNeverCrossHalfOfAnAcceptedRow(pills: CGFloat) {
        // Across every name length the row can meet, from empty to longer than the
        // pills themselves - the half must hold whichever term is binding.
        for text in [0.0, 52, 163, 400] as [CGFloat] {
            let ideal = HalvedPillRow.idealWidth(text: text, pills: pills, spacing: 10)
            #expect(pills <= ideal / 2)
        }
    }

    /// What the half rule resolves to on the canvases that ship. A branch is taken
    /// when its ideal width is inside the row's, and the row is the screen minus the
    /// floating chrome's two 20 pt insets.
    ///
    /// The active tank's block is 258 pt for a subscriber and 306 with the Premium
    /// crown, so it crosses half of every phone row and clears half of an iPad's: the
    /// grid on a phone, one row on an iPad, both tiers alike. The completed screen's
    /// three circles are 134 pt, inside half of even the narrowest row, so that screen
    /// stays a single row everywhere. Neither is special-cased - both fall out of the
    /// same comparison, which is the reason the rule is stated over widths rather than
    /// as a size-class check that would have had to carve the completed screen back out.
    @Test(
        "the half rule puts the active tank in the grid on every phone",
        arguments: [
            // row width, pills width, is the single row taken
            (335.0, 258.0, false),   // 375 pt phone, subscriber
            (335.0, 306.0, false),   // 375 pt phone, free tier
            (400.0, 258.0, false),   // 440 pt phone, subscriber - the widest shipping
            (400.0, 306.0, false),   // 440 pt phone, free tier
            (984.0, 258.0, true),    // iPad portrait, subscriber
            (984.0, 306.0, true),    // iPad portrait, free tier
            (335.0, 134.0, true),    // completed screen, narrowest phone
        ] as [(CGFloat, CGFloat, Bool)]
    )
    func halfRuleArrangementPerCanvas(row: CGFloat, pills: CGFloat, takesSingleRow: Bool) {
        // "Guppy" - short enough that the pills are the binding term, which is what
        // this rule is about. A long name can still force the step down on its own.
        let ideal = HalvedPillRow.idealWidth(text: 52, pills: pills, spacing: 10)
        #expect((ideal <= row) == takesSingleRow)
    }

    // MARK: - Premium pill

    /// The gate, stated as the truth table it is. `showsPremiumPill` is read in
    /// two places that must never disagree - the view, which decides whether the
    /// crown is drawn, and the reducer, which re-checks it before presenting -
    /// so it is worth pinning directly rather than only through its effects.
    @Test(
        "the premium pill is shown to a free user on every screen but the completed one",
        arguments: [
            (Entitlement.notSubscribed, false, true),
            (.notSubscribed, true, false),   // completed: the trophy screen is not a sale
            (.lifetime, false, false),
            (Entitlement(status: .subscribed(renewsOn: nil)), false, false),
            (Entitlement(status: .trialActive(until: .distantFuture)), false, false),
        ] as [(Entitlement, Bool, Bool)]
    )
    func premiumPillVisibility(entitlement: Entitlement, completed: Bool, expected: Bool) {
        let state = Self.state(
            tank: Self.activeTank(completedAt: completed ? Self.fixedNow : nil),
            hydrationLog: [],
            entitlement: entitlement
        )
        #expect(state.showsPremiumPill == expected)
    }

    /// The empty state carries it too, which reverses the first cut. That exclusion
    /// was "onboarding has just presented the paywall" - true for a few seconds, and
    /// then not: a user who declined it comes back here on every launch until they
    /// start a tank. It also contradicted the pill's own premise, since this is the
    /// screen the app opens on for anyone without a tank.
    @Test(
        "a user with no tank sees the pill, unless they have already paid",
        arguments: [(Entitlement.notSubscribed, true), (.lifetime, false)] as [(Entitlement, Bool)]
    )
    func premiumPillOnEmptyState(entitlement: Entitlement, expected: Bool) {
        let state = Self.state(tank: nil, hydrationLog: [], entitlement: entitlement)
        #expect(state.showsPremiumPill == expected)
    }

    /// The tap works from the empty state, not just from a tank - the reducer's
    /// guard reads `showsPremiumPill`, so a phase it excluded would open nothing
    /// however the view was wired.
    /// It also reports a *different* entry point. The control is identical on the
    /// two screens and the person is not - one is mid-tank, the other has not
    /// started - so the split is the same one `gallery_locked_biome` makes against
    /// `theme_locked`, and summing them would hide whichever surface is weaker.
    @Test("the premium pill opens the paywall from the empty state, as its own entry point")
    func premiumPillPresentsFromEmptyState() async {
        let store = Self.makeStore(currentTank: nil, entitlement: .notSubscribed)

        await store.send(.premiumPillTapped) {
            $0.paywall = PaywallFeature.State(
                entryPoint: .emptyTankPill,
                presentation: .standard
            )
        }
    }

    /// The standard sheet, not the guided pager - somebody who reaches for a crown
    /// is asking what it costs, and this pill is re-tappable on any day of a tank,
    /// so a pitch they have already read would stand between them and the prices
    /// every time. Asserting the presentation as well as the entry point is the
    /// point: a `.guided` here would still open a paywall and would still
    /// attribute correctly, so only this catches it.
    ///
    /// `tank_pill` rather than `empty_tank_pill` because a tank exists - the
    /// reducer derives that from the phase, so this and its empty-state twin below
    /// are what pin the two apart.
    @Test("the premium pill opens the standard paywall, attributed to the active pill")
    func premiumPillPresentsStandardPaywall() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            entitlement: .notSubscribed,
            recorder: recorder
        )
        // The first action with a tank fills `state.simulation` through the
        // `pushSimulationInputs` wrapper, which is covered in
        // CreatureSimulationFeatureTests - so this asserts the paywall only.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.premiumPillTapped) {
            $0.paywall = PaywallFeature.State(
                entryPoint: .tankPill,
                presentation: .standard
            )
        }
        await store.finish()

        // Deliberately no event of its own: `paywall_viewed` fires on the sheet
        // this action seats and already carries the entry point, so a tap event
        // would be 1:1 with it and would double-count the top of the funnel.
        #expect(await recorder.commands == [])
    }

    /// The reducer's own copy of the gate. The button cannot be on screen for a
    /// subscriber, but a tap can land in the same turn a purchase lands in the
    /// shared slice - and a paywall opening on somebody who has just paid is the
    /// worst version of this control.
    @Test(
        "a subscriber's premium-pill tap opens nothing",
        arguments: [
            Entitlement.lifetime,
            Entitlement(status: .subscribed(renewsOn: nil)),
            Entitlement(status: .trialActive(until: .distantFuture)),
        ]
    )
    func premiumPillIsRefusedForSubscribers(entitlement: Entitlement) async {
        let store = Self.makeStore(currentTank: Self.activeTank(), entitlement: entitlement)
        // Off for the same reason as above: the tap still fills `state.simulation`,
        // which is not what this case is about.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.premiumPillTapped)
        #expect(store.state.paywall == nil)
    }

    /// The crown's denominator. Every other paywall entry point is a gate, so its
    /// tap count is its own intent signal; this one is a button that is simply
    /// there, and "does a standing upsell get tapped" cannot be read without
    /// knowing how often it was on screen. `is_premium: false` on anything but a
    /// completed tank IS one impression of it - the pill and this property are the
    /// same Bool, so the empty state counts exactly as an active tank does.
    @Test(
        "tank_viewed reports the tier, which is what gives the pill an impression count",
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

    // MARK: - Completion paywall

    @Test("the guided paywall cadence is completions 1, 3, 6, 9...")
    func tankCompletedPaywallCadence() {
        let fires = (0...12).filter {
            TankFeature.presentsTankCompletedPaywall(ordinal: $0, entitlement: .notSubscribed)
        }
        #expect(fires == [1, 3, 6, 9, 12])
    }

    @Test("archival presents the guided paywall on the completion cadence, live or reconciled at launch",
          arguments: Array(1...10), [false, true])
    func completionPresentsGuidedPaywall(ordinal: Int, reconciledAtLaunch: Bool) async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(ordinal: ordinal),
            lifetimeTanksStarted: ordinal,
            daysActive: Set((0..<3).map { DayKey(Self.fixedNow.addingTimeInterval(Double(-86400 * $0))) }),
            hydrationRepository: MockHydrationRepository(),
            reviewPromptService: UnimplementedReviewPromptService(),
            hapticsService: SpyHapticsService(),
            continuousClock: clock,
            recorder: recorder
        ) { $0.reduceMotion = true }
        store.exhaustivity = .off(showSkippedAssertions: false)
        #expect(store.state.paywall == nil)

        await store.send(.progression(.delegate(reconciledAtLaunch ? .tankCompletedOnLaunch : .tankCompleted)))
        #expect(store.state.currentTank?.completedAt == Self.fixedNow)
        #expect(store.state.galleryRecords.map(\.tankOrdinal) == [ordinal])
        let expected: PaywallFeature.State? = [1, 3, 6, 9].contains(ordinal)
            ? .init(entryPoint: .tankCompleted, presentation: .guided)
            : nil
        #expect(store.state.paywall == expected)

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
            .waterLogCount: .int(0),
            .daysToComplete: .int(2),
        ]))))
    }

    @Test("premium users never receive the completion paywall", arguments: [1, 3, 6, 9], [
        Entitlement.lifetime,
        Entitlement(status: .subscribed(renewsOn: nil)),
        Entitlement(status: .trialActive(until: .distantFuture)),
    ])
    func premiumCompletionSkipsPaywall(ordinal: Int, entitlement: Entitlement) async {
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(ordinal: ordinal),
            lifetimeTanksStarted: ordinal,
            hydrationRepository: MockHydrationRepository(),
            hapticsService: SpyHapticsService(),
            continuousClock: clock
        ) {
            $0.$entitlement.withLock { $0 = entitlement }
            $0.reduceMotion = true
        }
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.progression(.delegate(.tankCompleted)))
        #expect(store.state.currentTank?.isCompleted == true)
        #expect(store.state.paywall == nil)
        await store.receive(\.simulation.completionBloom)
        await store.receive(\.delegate.tankCompleted)
        await clock.advance(by: StageTransition.duration)
        await store.finish()
    }

    @Test("dismissing the completion paywall keeps the archived tank and does not repeat the offer")
    func dismissedCompletionPaywallDoesNotReopen() async {
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            hydrationRepository: MockHydrationRepository(),
            hapticsService: SpyHapticsService(),
            continuousClock: clock
        ) { $0.reduceMotion = true }
        store.exhaustivity = .off(showSkippedAssertions: false)
        await store.send(.progression(.delegate(.tankCompleted)))
        #expect(store.state.paywall?.presentation == .guided)
        await store.receive(\.simulation.completionBloom)
        await store.receive(\.delegate.tankCompleted)
        await clock.advance(by: StageTransition.duration)
        await store.finish()

        await store.send(.paywall(.presented(.delegate(.dismissed))))
        #expect(store.state.paywall == nil)
        // A duplicate completion cannot archive again or reopen the modal.
        await store.send(.progression(.delegate(.tankCompleted)))
        await store.send(.completedSceneAppeared)
        await store.receive(\.simulation.completionBloom)
        await clock.advance(by: StageTransition.duration)
        await store.finish()
        #expect(store.state.paywall == nil)
        #expect(store.state.currentTank?.isCompleted == true)
        #expect(store.state.galleryRecords.count == 1)
    }

    @Test("creating a tank never triggers the completion paywall", arguments: [1, 3, 6, 9])
    func tankCreationPresentsNoPaywall(ordinal: Int) async {
        let store = Self.makeStore(currentTank: nil, lifetimeTanksStarted: ordinal - 1)
        store.exhaustivity = .off(showSkippedAssertions: false)
        let journey = BundledJourneyRepository().defaultJourney(for: .freshwater)
        await store.send(.newTankConfirmed(
            theme: .freshwater, journey: journey, species: Self.goldfish, name: "Goldie",
            variantID: nil
        ))
        await store.receive(\.progression.tankStarted)
        #expect(store.state.currentTank?.tankOrdinal == ordinal)
        #expect(store.state.currentTank?.isCompleted == false)
        #expect(store.state.paywall == nil)
    }

    // MARK: - Tank viewed

    @Test("onLoad names the creature, its stage and its scene, so tank-tab engagement splits by all three")
    func onLoadTracksViewWithCreatureContext() async {
        let active = Self.activeTank(journeyID: BundledJourneyRepository.JourneyID.freshwaterDrift)
        // 6 logs against tank #1's 15-log budget over the 5-segment default bar
        // is segment 2 - deliberately NOT the segment a fresh tank sits at, so a
        // stage wired to a constant instead of to the water bar fails here.
        let log = Shared<[HydrationEntry]>(value: Self.waterEntries(6, after: active.startedAt))
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: active,
            hydrationLog: log,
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
                    .soundEnabled:       .bool(false),
                    .isPremium:          .bool(false),
                    .waterSegment:       .int(2),
                    .stepsSegment:       .int(0),
                ]
            )),
        ])
    }

    /// Nothing anywhere else reports steps progress: `progression_steps_bar_filled`
    /// fires only at a full bar and `tank_archived_to_gallery` only on completion,
    /// so a tank whose owner has access but isn't walking - unfinishable, because
    /// completion is AND-gated - emitted no signal at all.
    @Test(
        "onLoad reports how far the steps bar has filled, as a segment index",
        arguments: [(0, 0), (8_000, 1), (20_000, 2), (40_000, 5), (61_000, 5)]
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
        // reports 5, the same as 40,000 does. The overshoot is exactly the part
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
        // Completion is AND-gated, so a completed tank's steps bar is full by
        // construction. Emitting the 5 would put it in the same column as a tank
        // stuck at 5 waiting on water, which is the opposite state.
        #expect(event.properties[.stepsSegment] == nil)
        // Same rule, same reason: a completed tank's water bar is terminal too.
        #expect(event.properties[.waterSegment] == nil)
        #expect(event.properties[.creatureStageIndex] != nil)
    }

    /// The reason `water_segment` is carried at all rather than read off
    /// `creature_stage_index`. The two were the same number until the creature's stage became
    /// monotonic, and a deletion is where they part: the bar follows the log down and the
    /// creature holds.
    ///
    /// Asserted as a pair with different values, because equal ones would pass whichever of
    /// the two the payload was actually reading. A device log on 2026-09-05 is the case this
    /// pins: eight deletions took the water bar to zero and `tank_viewed` still reported stage
    /// index 1, which without this reads as four credited logs.
    @Test("after a deletion the reported water bar and creature stage differ")
    func waterSegmentAndStageDivergeAfterADeletion() async {
        var tank = Self.activeTank()
        tank.raiseStageFloor(to: 2)
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: tank,
            // One log left of the six that got the creature to stage 2, so the bar is back at
            // segment 0 while the floor holds the creature where the user last saw it.
            hydrationLog: Shared(value: Self.waterEntries(1, after: tank.startedAt)),
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.finish()

        guard let event = await Self.tankViewedEvent(recorder) else {
            Issue.record("expected a tracked view event")
            return
        }
        #expect(event.properties[.waterSegment] == .int(0))
        #expect(event.properties[.creatureStageIndex] == .int(2))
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
        // Sound is the exception and stays: the preference has a value whether
        // or not a tank does.
        #expect(await recorder.commands == [
            .screen(.tank),
            .track(.init(
                id: .tankViewed,
                properties: [
                    .soundEnabled: .bool(false),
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
                    .soundEnabled:       .bool(false),
                    .isPremium:          .bool(false),
                    .waterSegment:       .int(0),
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

    /// Two things can seat a paywall between a load out of sight and the first activation: a
    /// completion reconciled at launch, and a background step delivery that finishes the tank.
    /// Either way the sheet was up before the tab was in front of anyone, so the activation
    /// leaves the report to the navigation stack's reveal - reporting here as well would count
    /// the tank twice, once under the sheet and once when it closes. The flag clears regardless,
    /// so no later return reports it either.
    @Test("a completion paywall seated before the first activation leaves the report to the reveal")
    func paywallBeforeFirstActivationLeavesTheReportToTheReveal() async {
        let clock = TestClock()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(ordinal: 1),
            lifetimeTanksStarted: 1,
            hydrationRepository: MockHydrationRepository(),
            continuousClock: clock,
            recorder: recorder
        ) { $0.reduceMotion = true }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.foregroundChanged(false))
        await store.send(.onLoad)
        await store.send(.progression(.delegate(.tankCompletedOnLaunch)))
        let completionPaywall: PaywallFeature.State? = PaywallFeature.State(
            entryPoint: .tankCompleted,
            presentation: .guided
        )
        #expect(store.state.paywall == completionPaywall)
        await store.receive(\.simulation.completionBloom)
        await store.receive(\.delegate.tankCompleted)
        await clock.advance(by: StageTransition.duration)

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

    /// The gap `counted_toward_tank` leaves. That property fires only on logs
    /// that fall PAST the allowance, so a user who logs exactly four - the
    /// intended case, and the one the notice is written for - emits nothing and
    /// is invisible. This is the standing state, so it is both the reach rate
    /// and the notice's impression count.
    @Test(
        "onLoad reports whether the day's water allowance is already spent",
        arguments: [(3, false), (4, true), (11, true)]
    )
    func onLoadTracksWaterCapReached(loggedToday: Int, expected: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(dailyWaterLogCap: 4),
            hydrationLog: Shared(
                value: Self.waterEntries(loggedToday, after: Self.fixedNow.addingTimeInterval(-3600))
            ),
            now: Self.fixedNow,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.finish()

        guard let event = await Self.tankViewedEvent(recorder) else {
            Issue.record("expected a tracked view event")
            return
        }
        #expect(event.properties[.waterCapReached] == .bool(expected))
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

    /// `true` and "the notice is on screen" are meant to be the same statement,
    /// so the property doubles as the impression count. Asserted against the
    /// view-layer predicate rather than restated, since a drift between the two
    /// would silently turn the impression number into something else.
    @Test("the reported state and the notice's visibility are one statement")
    func capReachedMatchesNoticeVisibility() {
        for loggedToday in [0, 3, 4, 9] {
            let state = Self.state(
                tank: Self.activeTank(dailyWaterLogCap: 4),
                hydrationLog: Self.waterEntries(
                    loggedToday,
                    after: Self.fixedNow.addingTimeInterval(-3600)
                )
            )
            #expect(
                (state.dailyWaterCapReached(now: Self.fixedNow) == true)
                == state.showsDailyWaterCapNotice(now: Self.fixedNow)
            )
        }
    }

    /// Absent, not `false`, wherever there is no allowance - otherwise opens
    /// that never had a cap land in the denominator of a rate they were never
    /// part of, and pre-cap tanks drag it down for as long as they run.
    @Test("no allowance means the property is absent, not false")
    func capReachedAbsentWithoutAnAllowance() async {
        let cases: [(String, Tank?)] = [
            ("no tank", nil),
            ("pre-cap tank", Self.activeTank()),
            ("completed tank", Self.activeTank(dailyWaterLogCap: 4, completedAt: Self.fixedNow)),
        ]
        for (label, tank) in cases {
            let recorder = RecordingAnalyticsProvider()
            let store = Self.makeStore(
                currentTank: tank,
                hydrationLog: Shared(
                    value: Self.waterEntries(9, after: Self.fixedNow.addingTimeInterval(-3600))
                ),
                now: Self.fixedNow,
                recorder: recorder
            )
            store.exhaustivity = .off(showSkippedAssertions: false)

            await store.send(.onLoad)
            await store.finish()

            guard let event = await Self.tankViewedEvent(recorder) else {
                Issue.record("expected a tracked view event for \(label)")
                return
            }
            #expect(event.properties[.waterCapReached] == nil, "\(label) should carry no cap state")
        }
    }

    // MARK: - Quick add water

    @Test("quickAddWaterTapped on completed tank is a no-op")
    func quickAddOnCompletedTankNoOp() async {
        let completed = Self.activeTank(completedAt: Self.fixedNow)
        let store = Self.makeStore(currentTank: completed)
        // pushSimulationInputs mutates `state.simulation` from defaults to
        // populated on the first action — covered in CreatureSimulationFeatureTests.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        // No effect (no .receive), no Tank-owned state mutation expected.
    }

    @Test("quickAddWaterTapped logs via repository, dispatches progression, and emits delegate")
    func quickAddDispatchesEverywhere() async {
        let active = Self.activeTank()
        let entry = HydrationEntry(
            id: UUID(uuidString: "BB000000-0000-0000-0000-000000000001")!,
            loggedAt: Self.fixedNow
        )

        let store = Self.makeStore(
            currentTank: active,
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry))
        )
        // The action travels through Tank → Progression's `Scope`, and the
        // inner reducer mutates Progression-scoped fields (lastWaterSegment,
        // lastCreatureStage) plus the shared tank backing in addition to the
        // top-level mutations Tank itself applies. Asserting every nested
        // mutation in TestStore's exhaustive diff is brittle for composed
        // reducers — same pragmatic concession the Gallery / Settings test
        // suites make. The action *order* and the dispatched delegates are
        // still verified below, which is the contract that matters.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.receive(\.waterLogResult.success)
        await store.receive(\.progression.waterLogged)
        await store.receive(\.delegate.waterLogged)
    }

    // MARK: - Water log cooldown

    /// A log made `age` seconds before `fixedNow`, for seeding the cooldown.
    private static func recentEntry(age: TimeInterval) -> HydrationEntry {
        HydrationEntry(
            id: UUID(uuidString: "CC000000-0000-0000-0000-000000000001")!,
            loggedAt: fixedNow.addingTimeInterval(-age)
        )
    }

    @Test("a tap inside the ten-second cooldown records nothing")
    func quickAddInsideCooldownIsNoOp() async {
        let log = Shared<[HydrationEntry]>(value: [Self.recentEntry(age: 2)])
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            hydrationLog: log,
            now: Self.fixedNow,
            // Unimplemented: reaching the repository at all is the failure this
            // test is looking for.
            hydrationRepository: UnimplementedHydrationRepository()
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.finish()

        // No effect ran, so nothing was persisted and no praise was raised —
        // a refused tap pays out in no currency at all.
        #expect(log.wrappedValue.count == 1)
        #expect(store.state.waterPraise == nil)
        // And it does not open or extend a window of its own: the ring belongs
        // to the log that landed, so a refused tap cannot keep resetting it.
        #expect(store.state.waterCooldownEndsAt == nil)
    }

    @Test(
        "a refused tap emits water_log_throttled with its tank and source, and no water_logged",
        arguments: [WaterLogSource.tankFab, .watch]
    )
    func quickAddInsideCooldownTracksThrottled(_ source: WaterLogSource) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            hydrationLog: Shared(value: [Self.recentEntry(age: 2)]),
            now: Self.fixedNow,
            hydrationRepository: UnimplementedHydrationRepository(),
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(source))
        await store.finish()

        #expect(await recorder.commands == [.track(.init(
            id: .waterLogThrottled,
            properties: [
                .source:      .string(source.rawValue),
                .tankId:      .string(Self.tankID.uuidString),
                .tankOrdinal: .int(1),
                .speciesId:   .string("goldfish"),
                .dayNumber:   .int(2),
                // The seeded log only — this tap persisted nothing.
                .todayCount:  .int(1),
            ]
        ))])
    }

    @Test("a tap once the cooldown has elapsed logs normally")
    func quickAddAfterCooldownLogs() async {
        let entry = HydrationEntry(
            id: UUID(uuidString: "CC000000-0000-0000-0000-000000000002")!,
            loggedAt: Self.fixedNow
        )
        let log = Shared<[HydrationEntry]>(value: [Self.recentEntry(age: 10)])
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            hydrationLog: log,
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry), log: log)
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.receive(\.waterLogResult.success)
        await store.finish()

        #expect(log.wrappedValue.count == 2)
    }

    /// The cooldown is a rule about the person, not the tank, so a tap on a
    /// tankless or completed home screen must still fall out as a plain no-op
    /// rather than reporting itself as throttled.
    @Test("a tap on a completed tank is a no-op and emits nothing, not even a throttle")
    func quickAddOnCompletedTankTracksNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(completedAt: Self.fixedNow),
            hydrationLog: Shared(value: [Self.recentEntry(age: 2)]),
            now: Self.fixedNow,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.finish()

        #expect(await recorder.commands == [])
    }

    // MARK: - Water log haptic

    @Test("a FAB log fires the confirmation tap once")
    func fabLogFiresTheConfirmationTap() async {
        let entry = HydrationEntry(
            id: UUID(uuidString: "DD000000-0000-0000-0000-000000000001")!,
            loggedAt: Self.fixedNow
        )
        let spy = SpyHapticsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry)),
            hapticsService: spy
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.receive(\.waterLogResult.success)
        await store.finish()

        #expect(await spy.waterLoggedCount == 1)
        // The tank is nowhere near both bars full, so the payoff buzz must not
        // have fired - the two are different events at different intensities.
        #expect(await spy.celebrateCount == 0)
    }

    /// The sheet is the FAB's other door onto the same event, and it reaches the
    /// haptic through a different action - so covering only the FAB would let
    /// the sheet lose its tap silently.
    @Test("a sheet log fires the confirmation tap too")
    func sheetLogFiresTheConfirmationTap() async {
        let entry = HydrationEntry(
            id: UUID(uuidString: "DD000000-0000-0000-0000-000000000002")!,
            loggedAt: Self.fixedNow
        )
        let spy = SpyHapticsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            hydrationLog: Shared(value: [entry]),
            now: Self.fixedNow,
            hapticsService: spy
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Through the real presentation path, so the delegate lands on a mounted
        // sheet rather than tripping TCA's nil-child runtime warning.
        await store.send(.viewWaterLogsTapped)
        await store.send(.waterLog(.presented(.delegate(.logged(entry)))))
        await store.finish()

        #expect(await spy.waterLoggedCount == 1)
    }

    /// The no-payout rule. A tap inside the ten-second window records nothing,
    /// and a haptic is a payout like any other - it is what would keep a burst
    /// tapper's thumb moving after the count has stopped.
    @Test("a tap refused by the cooldown fires no haptic")
    func throttledTapFiresNoHaptic() async {
        let spy = SpyHapticsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            hydrationLog: Shared(value: [Self.recentEntry(age: 2)]),
            now: Self.fixedNow,
            hapticsService: spy
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.finish()

        #expect(await spy.waterLoggedCount == 0)
    }

    /// A wrist log routes through the phone's own `quickAddWaterTapped`, so the
    /// source is the only thing standing between it and a phone buzzing in a
    /// pocket for a tap made on another device.
    @Test("a watch log does not buzz the phone")
    func watchLogDoesNotBuzzThePhone() async {
        let entry = HydrationEntry(
            id: UUID(uuidString: "DD000000-0000-0000-0000-000000000003")!,
            loggedAt: Self.fixedNow
        )
        let spy = SpyHapticsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry)),
            hapticsService: spy
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.watch))
        await store.receive(\.waterLogResult.success)
        await store.finish()

        #expect(await spy.waterLoggedCount == 0)
    }

    /// The one cue that reports a state change the user did not just cause, so
    /// unlike every other haptic in the app it has a visibility gate: the ring
    /// it closes lives on the tank screen, and a buzz owed to a button nobody
    /// is looking at is just a buzz.
    @Test("the cooldown closing buzzes while the tank screen is up")
    func cooldownFinishedBuzzesWhenSceneVisible() async {
        let entry = HydrationEntry(
            id: UUID(uuidString: "DD000000-0000-0000-0000-000000000004")!,
            loggedAt: Self.fixedNow
        )
        let spy = SpyHapticsService()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry)),
            hapticsService: spy,
            continuousClock: clock
        ) { $0.isSceneVisible = true }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.receive(\.waterLogResult.success)

        // Nine seconds in the button is still inert, so nothing is owed yet.
        await clock.advance(by: .seconds(9))
        #expect(await spy.cooldownFinishedCount == 0)

        await clock.advance(by: .seconds(1))
        await store.receive(\.waterCooldownFinished)
        await store.finish()

        #expect(await spy.cooldownFinishedCount == 1)
        // The log's own tap is a separate cue and fired at its own moment.
        #expect(await spy.waterLoggedCount == 1)
    }

    /// The gate, from the other side. A tank whose scene is off screen - the
    /// Gallery tab is up, or the app is in a pocket ten seconds after a wrist
    /// log - still clears its window, and must do it silently.
    @Test("the cooldown closing off screen clears the window without buzzing")
    func cooldownFinishedIsSilentWhenSceneHidden() async {
        let entry = HydrationEntry(
            id: UUID(uuidString: "DD000000-0000-0000-0000-000000000005")!,
            loggedAt: Self.fixedNow
        )
        let spy = SpyHapticsService()
        let clock = TestClock()
        // `isSceneVisible` is false out of `State.init` - the view turns it on
        // in `onAppear` - so this is the default rather than a contrivance.
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry)),
            hapticsService: spy,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.receive(\.waterLogResult.success)
        await clock.advance(by: .seconds(WaterLogCooldown.interval))
        await store.receive(\.waterCooldownFinished)
        await store.finish()

        // The state change still happened - only the announcement is withheld.
        #expect(store.state.waterCooldownEndsAt == nil)
        #expect(store.state.waterPraise == nil)
        #expect(await spy.cooldownFinishedCount == 0)
    }

    // MARK: - Water praise

    @Test("a counted log opens the cooldown window and raises the praise; the clock closes both")
    func waterCooldownAndPraiseClearTogether() async {
        let entry = HydrationEntry(
            id: UUID(uuidString: "CC000000-0000-0000-0000-000000000003")!,
            loggedAt: Self.fixedNow
        )
        let log = Shared<[HydrationEntry]>(value: [])
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            hydrationLog: log,
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry), log: log),
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.receive(\.waterLogResult.success)
        #expect(store.state.waterPraise == 1)
        // The button's ring reads off this, so it has to be a real end date
        // rather than a bool - the ring is a countdown, not an indicator.
        #expect(store.state.waterCooldownEndsAt
            == Self.fixedNow.addingTimeInterval(WaterLogCooldown.interval))

        await clock.advance(by: .seconds(WaterLogCooldown.interval))
        await store.receive(\.waterCooldownFinished)
        #expect(store.state.waterPraise == nil)
        #expect(store.state.waterCooldownEndsAt == nil)
    }

    /// A sheet log opens the same window and raises the same congratulation as a
    /// FAB log. Both branches call `beginWaterCooldown`, and only the FAB one was
    /// covered - so the sheet path could have lost it silently.
    @Test("a log made in the sheet opens the window and raises the praise too")
    func sheetLogOpensTheWindow() async {
        let entry = HydrationEntry(
            id: UUID(uuidString: "CC000000-0000-0000-0000-000000000007")!,
            loggedAt: Self.fixedNow
        )
        let log = Shared<[HydrationEntry]>(value: [entry])
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            hydrationLog: log,
            now: Self.fixedNow,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Present through the real path so the delegate lands on a mounted
        // sheet rather than tripping TCA's nil-child runtime warning.
        await store.send(.viewWaterLogsTapped)
        await store.send(.waterLog(.presented(.delegate(.logged(entry)))))
        #expect(store.state.waterPraise == 1)
        #expect(store.state.waterCooldownEndsAt
            == Self.fixedNow.addingTimeInterval(WaterLogCooldown.interval))

        await clock.advance(by: .seconds(WaterLogCooldown.interval))
        await store.receive(\.waterCooldownFinished)
        #expect(store.state.waterCooldownEndsAt == nil)
    }

    /// A sheet log closes quick-add for its ten seconds too, from the FAB and from
    /// the wrist.
    ///
    /// The sheet stamps its entry with the moment it opened, so after a sheet that
    /// sat open for a minute the newest entry reads a minute old, and a guard that
    /// read entry timestamps alone let the next tap straight through. The throttle
    /// event is asserted as well because it mirrors the guard: a mirror left on
    /// the old rule would drop exactly these taps from `water_log_throttled`.
    @Test(
        "a tap inside a sheet log's window is refused, though the sheet stamped its entry earlier",
        arguments: [WaterLogSource.tankFab, .watch]
    )
    func quickAddInsideSheetLogWindowIsRefused(_ source: WaterLogSource) async {
        let recorder = RecordingAnalyticsProvider()
        let sheetOpened = Self.fixedNow.addingTimeInterval(-60)
        let sheetEntry = HydrationEntry(
            id: UUID(uuidString: "CC000000-0000-0000-0000-000000000008")!,
            loggedAt: sheetOpened
        )
        // The sheet persists its entry before it reports the log, so it is already here.
        let log = Shared<[HydrationEntry]>(value: [sheetEntry])
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            hydrationLog: log,
            now: sheetOpened,
            // Unimplemented: reaching the repository at all is the failure this
            // test is looking for.
            hydrationRepository: UnimplementedHydrationRepository(),
            continuousClock: clock,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.viewWaterLogsTapped)
        store.dependencies.date.now = Self.fixedNow
        await store.send(.waterLog(.presented(.delegate(.logged(sheetEntry)))))
        await store.send(.waterLog(.presented(.delegate(.dismissed))))

        await clock.advance(by: .seconds(7))
        store.dependencies.date.now = Self.fixedNow.addingTimeInterval(7)
        await store.send(.quickAddWaterTapped(source))

        #expect(log.wrappedValue.count == 1)
        // A refused tap opens no window of its own, so the ring is still the sheet log's.
        #expect(store.state.waterCooldownEndsAt
            == Self.fixedNow.addingTimeInterval(WaterLogCooldown.interval))

        // Let the sheet log's window close, so nothing is left in flight.
        await clock.advance(by: .seconds(3))
        await store.receive(\.waterCooldownFinished)
        await store.finish()

        let throttled = await recorder.commands.filter { command in
            if case let .track(event) = command { return event.id == .waterLogThrottled }
            return false
        }
        #expect(throttled == [.track(.init(
            id: .waterLogThrottled,
            properties: [
                .source:      .string(source.rawValue),
                .tankId:      .string(Self.tankID.uuidString),
                .tankOrdinal: .int(1),
                .speciesId:   .string("goldfish"),
                .dayNumber:   .int(2),
                // The sheet's entry only - this tap persisted nothing.
                .todayCount:  .int(1),
            ]
        ))])
    }

    /// A wrist log while the sheet is open closes the sheet's button for that log's
    /// window.
    ///
    /// The sheet's guard knows the logs it made and the ones it loaded, and nothing
    /// else, so until the tank passed the wrist log in, a sheet tap straight after
    /// it logged again inside that log's window.
    @Test("a wrist log while the sheet is open refuses the sheet's next tap")
    func watchLogWhileSheetOpenRefusesTheSheetTap() async {
        let watchEntry = HydrationEntry(
            id: UUID(uuidString: "CC000000-0000-0000-0000-00000000000A")!,
            loggedAt: Self.fixedNow
        )
        let log = Shared<[HydrationEntry]>(value: [])
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            hydrationLog: log,
            now: Self.fixedNow,
            // Returns the wrist's entry for any add, so a sheet tap that got through
            // would persist a second copy of it.
            hydrationRepository: StubHydrationRepository(addOutcome: .success(watchEntry), log: log),
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.viewWaterLogsTapped)
        await store.send(.quickAddWaterTapped(.watch))
        await store.receive(\.waterLogResult.success)
        await store.receive(\.waterLog.presented.loggedElsewhere, Self.fixedNow)

        store.dependencies.date.now = Self.fixedNow.addingTimeInterval(3)
        await store.send(.waterLog(.presented(.logTapped)))

        // Let both windows close, so nothing is left in flight.
        await clock.advance(by: .seconds(WaterLogCooldown.interval))
        await store.finish()

        #expect(log.wrappedValue == [watchEntry])
    }

    /// A sheet reopened straight after a log in the sheet closes its button for that
    /// log's window.
    ///
    /// A reopened sheet seeds its guard from today's entries, and a sheet entry
    /// carries the moment its own sheet opened - so it read the log it had just made
    /// as long past and let the next tap through. The tank now hands it the last
    /// log it accepted.
    @Test("a sheet reopened inside its last log's window refuses its next tap")
    func sheetReopenedInsideItsLogWindowRefusesTheTap() async {
        let sheetOpened = Self.fixedNow.addingTimeInterval(-60)
        let sheetEntry = HydrationEntry(
            id: UUID(uuidString: "CC000000-0000-0000-0000-00000000000B")!,
            loggedAt: sheetOpened
        )
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            // The first sheet persisted its entry before it reported the log.
            hydrationLog: Shared(value: [sheetEntry]),
            now: sheetOpened,
            // Unimplemented: a tap in the reopened sheet that reached the repository
            // is the failure this test is looking for.
            hydrationRepository: UnimplementedHydrationRepository(),
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.viewWaterLogsTapped)
        store.dependencies.date.now = Self.fixedNow
        await store.send(.waterLog(.presented(.delegate(.logged(sheetEntry)))))
        await store.send(.waterLog(.presented(.delegate(.dismissed))))

        store.dependencies.date.now = Self.fixedNow.addingTimeInterval(3)
        await store.send(.viewWaterLogsTapped)
        await store.send(.waterLog(.presented(.logTapped)))

        // Let the first sheet log's window close, so nothing is left in flight.
        await clock.advance(by: .seconds(WaterLogCooldown.interval))
        await store.finish()
    }

    /// `cancelInFlight` on the window's timer. The guard reads the wall clock and
    /// the timer runs on the monotonic one, so a log can land inside a running
    /// window when the wall clock jumps ahead - a time sync, or the user setting
    /// the clock. When it does, the new window has to run its full ten seconds:
    /// without `cancelInFlight` the first log's timer closes it three seconds in,
    /// so the ring clears while the reducer's guard is still refusing.
    ///
    /// Two FAB taps seven seconds apart on both clocks, which is what this used to
    /// send, never reach the timer, and neither does a sheet log followed by a FAB
    /// tap: the guard refuses both, see `quickAddInsideSheetLogWindowIsRefused`.
    @Test("a second log restarts the window rather than inheriting the first one's timer")
    func secondLogRestartsTheWindow() async {
        let first = HydrationEntry(
            id: UUID(uuidString: "CC000000-0000-0000-0000-000000000008")!,
            loggedAt: Self.fixedNow
        )
        let later = Self.fixedNow.addingTimeInterval(WaterLogCooldown.interval)
        let second = HydrationEntry(
            id: UUID(uuidString: "CC000000-0000-0000-0000-000000000009")!,
            loggedAt: later
        )
        let log = Shared<[HydrationEntry]>(value: [])
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            hydrationLog: log,
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(first), log: log),
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.receive(\.waterLogResult.success)
        #expect(store.state.waterCooldownEndsAt
            == Self.fixedNow.addingTimeInterval(WaterLogCooldown.interval))

        // Seven seconds on the timer's clock, ten on the wall clock: the guard
        // allows the second log while the first window's timer is still running.
        await clock.advance(by: .seconds(7))
        store.dependencies.date.now = later
        store.dependencies.hydrationRepository =
            StubHydrationRepository(addOutcome: .success(second), log: log)
        await store.send(.quickAddWaterTapped(.tankFab))
        await store.receive(\.waterLogResult.success)
        #expect(store.state.waterCooldownEndsAt
            == later.addingTimeInterval(WaterLogCooldown.interval))

        // The first log's timer would have fired here. It was cancelled, so the
        // window is still open. Skipped first, so a `waterCooldownFinished` that
        // did arrive would show in `store.state` instead of hiding behind the last
        // action the store seated.
        await clock.advance(by: .seconds(3))
        await store.skipReceivedActions(strict: false)
        #expect(store.state.waterCooldownEndsAt
            == later.addingTimeInterval(WaterLogCooldown.interval))

        await clock.advance(by: .seconds(7))
        await store.receive(\.waterCooldownFinished)
        #expect(store.state.waterCooldownEndsAt == nil)
    }

    /// The praise position is today's raw count - the same number the "Today"
    /// pill shows - so the line agrees with what the user is looking at.
    @Test("the praise counts the day's logs")
    func waterPraiseCountsTodaysLogs() async {
        let entry = HydrationEntry(
            id: UUID(uuidString: "CC000000-0000-0000-0000-000000000004")!,
            loggedAt: Self.fixedNow
        )
        // Two earlier logs today, the newest well outside the cooldown, so this
        // tap lands as the day's third.
        let log = Shared<[HydrationEntry]>(value: [
            Self.recentEntry(age: 600),
            HydrationEntry(
                id: UUID(uuidString: "CC000000-0000-0000-0000-000000000005")!,
                loggedAt: Self.fixedNow.addingTimeInterval(-300)
            ),
        ])
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(dailyWaterLogCap: 4),
            hydrationLog: log,
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry), log: log),
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.receive(\.waterLogResult.success)
        #expect(store.state.waterPraise == 3)

        await clock.advance(by: .seconds(WaterLogCooldown.interval))
    }

    /// Praise is raised for EVERY persisted log, including one past the daily
    /// allowance. It was gated below the cap at first, which meant a tank that
    /// had already met its allowance never showed a congratulation at all — and
    /// it was the wrong rule besides: the cap is about the tank, so a log past it
    /// grew no creature but was still a glass of water the person drank.
    ///
    /// The copy is what keeps it honest — past the cap the position lands on the
    /// variant that praises the habit and claims no progress — and the praise
    /// takes the shared slot for its ten seconds before the standing cap notice
    /// returns.
    @Test("a log past the daily allowance still raises praise, and takes the slot from the cap notice")
    func waterPraiseIsRaisedPastTheCap() async {
        let entry = HydrationEntry(
            id: UUID(uuidString: "CC000000-0000-0000-0000-000000000006")!,
            loggedAt: Self.fixedNow
        )
        let log = Shared<[HydrationEntry]>(value: (1...3).map { i in
            HydrationEntry(
                id: UUID(uuidString: "CC000000-0000-0000-0000-00000000001\(i)")!,
                loggedAt: Self.fixedNow.addingTimeInterval(-TimeInterval(i) * 300)
            )
        })
        // A TestClock, not the makeStore default: an `ImmediateClock` closes the
        // window in the same breath it opens, so both fields would read back nil
        // and the test would pass for the wrong reason.
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(dailyWaterLogCap: 4),
            hydrationLog: log,
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry), log: log),
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.receive(\.waterLogResult.success)

        // Four logs today, so the `More` copy — which claims no tank progress.
        #expect(store.state.waterPraise == 4)
        // The cap notice is still the standing state underneath; the view gives
        // the slot to the praise only while it is up.
        #expect(store.state.showsDailyWaterCapNotice(now: Self.fixedNow))
        // And the ring runs here too. Past the allowance is exactly when someone
        // is hammering the button, so it is the one state the countdown is most
        // needed in - a ring that went quiet here would go quiet when it matters
        // most.
        #expect(store.state.waterCooldownEndsAt
            == Self.fixedNow.addingTimeInterval(WaterLogCooldown.interval))

        // Drain the window so no effect is left in flight, and confirm the cap
        // notice is what the slot falls back to.
        await clock.advance(by: .seconds(WaterLogCooldown.interval))
        await store.receive(\.waterCooldownFinished)
        #expect(store.state.waterPraise == nil)
        #expect(store.state.showsDailyWaterCapNotice(now: Self.fixedNow))
    }

    /// The canonical `water_logged` payload for a log made on `activeTank()` —
    /// tank #1, a goldfish, started a day before `fixedNow` (so Day 2), with
    /// exactly one log recorded today.
    private static func expectedWaterLogged(source: WaterLogSource) -> AnalyticsCommand {
        .track(.init(
            id: .waterLogged,
            properties: [
                .source:      .string(source.rawValue),
                .tankId:      .string(tankID.uuidString),
                .tankOrdinal: .int(1),
                .speciesId:   .string("goldfish"),
                .dayNumber:   .int(2),
                .todayCount:  .int(1),
                // `activeTank()` is uncapped, so every log it takes counts.
                .countedTowardTank: .bool(true),
            ]
        ))
    }

    @Test(
        "quick-add logs the canonical water_logged with tank context, attributed to its source",
        arguments: [WaterLogSource.tankFab, .watch]
    )
    func quickAddTracksCanonicalWaterLogged(_ source: WaterLogSource) async {
        let entry = HydrationEntry(
            id: UUID(uuidString: "BB000000-0000-0000-0000-000000000002")!,
            loggedAt: Self.fixedNow
        )
        let recorder = RecordingAnalyticsProvider()
        // Shared with the stub so `add` writes through the way the live
        // repository does — `today_count` reads the hydration slice, so a stub
        // that only returns an entry without persisting it would report 0.
        let log = Shared<[HydrationEntry]>(value: [])
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            hydrationLog: log,
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry), log: log),
            recorder: recorder
        )
        // One log on a fresh tank #1 stays below the first water-segment
        // threshold, so this is the only tracked event — no stage / completion
        // analytics to crowd the assertion.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(source))
        await store.finish()

        // Tracked on the RESULT, not the tap: a tap that fails to persist is
        // not a log. See `quickAddFailureIsNotALoggedWater` below.
        #expect(await recorder.commands == [Self.expectedWaterLogged(source: source)])
    }

    @Test("a sheet log emits the same canonical water_logged, tagged as the sheet")
    func sheetLogTracksCanonicalWaterLogged() async {
        let entry = HydrationEntry(
            id: UUID(uuidString: "BB000000-0000-0000-0000-000000000003")!,
            loggedAt: Self.fixedNow
        )
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            // The sheet's own repository call already persisted the entry by the
            // time it delegates up, so the slice is seeded rather than written
            // through — which is also why Tank's repository is never touched here.
            hydrationLog: Shared(value: [entry]),
            now: Self.fixedNow,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Present through the real path so the delegate lands on a mounted sheet.
        await store.send(.viewWaterLogsTapped)
        await store.send(.waterLog(.presented(.delegate(.logged(entry)))))
        await store.finish()

        // Identical shape to the quick-add case — one act, one event, one
        // payload, differing only in which surface it names.
        #expect(await recorder.commands == [
            // The number the Water pill was showing: one entry is seeded, and
            // opening the sheet changes no count. It is the denominator
            // `water_log_dismissed` is read against.
            .track(.init(id: .tankViewLogsTapped, properties: [.todayCount: .int(1)])),
            Self.expectedWaterLogged(source: .sheet),
        ])
    }

    /// The ledger's other side. `water_logged` counts additions with the tank they belong
    /// to, and before this a removal produced nothing the tank could be read from, so a
    /// tank's credited count could not be reconstructed from the stream at all.
    ///
    /// The hydration slice is seeded with the SURVIVORS rather than written through, because
    /// that is what the live path presents: the sheet's repository removes the entry before
    /// it delegates up, so `today_count` here is already post-delete. Seeding the pre-delete
    /// state instead would still produce a passing-looking number that is off by one.
    ///
    /// The three asserted numbers are deliberately all different - ordinal 1, day 2, count 3
    /// - so none of them can be reading another's source.
    @Test("deleting a log emits the canonical water_log_deleted with the tank it belonged to")
    func sheetDeleteTracksCanonicalWaterLogDeleted() async {
        let removed = UUID(uuidString: "BB000000-0000-0000-0000-000000000004")!
        let survivors = (5...7).map { suffix in
            HydrationEntry(
                id: UUID(uuidString: "BB000000-0000-0000-0000-00000000000\(suffix)")!,
                loggedAt: Self.fixedNow
            )
        }
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            hydrationLog: Shared(value: survivors),
            now: Self.fixedNow,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.viewWaterLogsTapped)
        await store.send(.waterLog(.presented(.delegate(.deletedEntry(removed)))))
        await store.finish()

        #expect(await recorder.commands == [
            // Matches the delete's own count here only because the slice is seeded
            // post-delete (see the note above). On the live path the tap comes first
            // and would report 4; nothing about that is being asserted here.
            .track(.init(id: .tankViewLogsTapped, properties: [.todayCount: .int(3)])),
            .track(.init(
                id: .waterLogDeleted,
                properties: [
                    .tankId:      .string(Self.tankID.uuidString),
                    .tankOrdinal: .int(1),
                    .speciesId:   .string("goldfish"),
                    .dayNumber:   .int(2),
                    .todayCount:  .int(3),
                ]
            )),
        ])
    }

    /// The guard, and the reason it is not theoretical: the deletion payload is built from
    /// `currentTank`, so without it a removal made with no tank would report a creature and
    /// a day that do not exist. Mirrors `waterLoggedCommands`, which guards the same way.
    @Test("a deletion with no active tank reports nothing")
    func deleteWithoutTankIsNotTracked() async {
        let recorder = RecordingAnalyticsProvider()
        // The sheet is seated directly rather than through `viewWaterLogsTapped`, so the
        // presented action lands on a mounted child while `currentTank` stays nil.
        let store = Self.makeStore(
            now: Self.fixedNow,
            recorder: recorder,
            configureState: { $0.waterLog = WaterLogFeature.State(entryDate: Self.fixedNow) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.waterLog(.presented(.delegate(.deletedEntry(Self.tankID)))))
        await store.finish()

        #expect(await recorder.commands == [])
    }

    @Test("a quick-add that fails to persist is not counted as a water log")
    func quickAddFailureIsNotALoggedWater() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .failure(.boom)),
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.finish()

        #expect(await recorder.commands == [])
    }

    // MARK: - Daily water cap

    /// The cap is invisible in the data without this property: nothing else in
    /// the payload says how often it binds. The log still fires `water_logged`
    /// - it persisted, it rippled, it reached HealthKit - it just reports that
    /// it went nowhere.
    @Test("a log past the day's cap still tracks water_logged, marked as not counted")
    func overCapLogTracksAsNotCounted() async {
        let capped = Self.activeTank(dailyWaterLogCap: 4)
        // Four already logged today, so the tap under test is the fifth.
        let log = Shared<[HydrationEntry]>(
            value: Self.waterEntries(4, after: Self.fixedNow.addingTimeInterval(-3600))
        )
        let entry = HydrationEntry(
            id: UUID(uuidString: "BB000000-0000-0000-0000-000000000005")!,
            loggedAt: Self.fixedNow
        )
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: capped,
            hydrationLog: log,
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry), log: log),
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.finish()

        // Filtered rather than compared whole: the fourth log of the day
        // crossed a segment, so a `progression_creature_advanced` rides along
        // and is not what this test is about.
        #expect(await Self.waterLoggedEvents(recorder) == [
            .init(
                id: .waterLogged,
                properties: [
                    .source:      .string(WaterLogSource.tankFab.rawValue),
                    .tankId:      .string(Self.tankID.uuidString),
                    .tankOrdinal: .int(1),
                    .speciesId:   .string("goldfish"),
                    .dayNumber:   .int(2),
                    // The raw today count, which the cap never touches: the
                    // pill reports what the user did.
                    .todayCount:  .int(5),
                    .countedTowardTank: .bool(false),
                ]
            ),
        ])
    }

    @Test("the log that reaches the day's cap still counts")
    func capReachingLogCounts() async {
        let capped = Self.activeTank(dailyWaterLogCap: 4)
        let log = Shared<[HydrationEntry]>(
            value: Self.waterEntries(3, after: Self.fixedNow.addingTimeInterval(-3600))
        )
        let entry = HydrationEntry(
            id: UUID(uuidString: "BB000000-0000-0000-0000-000000000004")!,
            loggedAt: Self.fixedNow
        )
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: capped,
            hydrationLog: log,
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry), log: log),
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.finish()

        #expect(await Self.waterLoggedEvents(recorder) == [
            .init(
                id: .waterLogged,
                properties: [
                    .source:      .string(WaterLogSource.tankFab.rawValue),
                    .tankId:      .string(Self.tankID.uuidString),
                    .tankOrdinal: .int(1),
                    .speciesId:   .string("goldfish"),
                    .dayNumber:   .int(2),
                    .todayCount:  .int(4),
                    .countedTowardTank: .bool(true),
                ]
            ),
        ])
    }

    /// Every `water_logged` the recorder saw, in order. The cap tests seed a
    /// day's worth of logs, so a segment crossing often fires alongside the
    /// event under test - filtering keeps the assertion about the one payload
    /// that matters instead of restating the whole progression cascade.
    private static func waterLoggedEvents(
        _ recorder: RecordingAnalyticsProvider
    ) async -> [AnalyticsEvent] {
        let commands = await recorder.commands
        return commands.compactMap { command in
            guard case let .track(event) = command, event.id == .waterLogged else { return nil }
            return event
        }
    }

    /// The bar renders the credited count while the archived record and the
    /// analytics report the raw one. Two numbers, deliberately, and the split
    /// is what stops the cap under-reporting a habit the app is measuring.
    @Test("the water bar's count is capped while the reported one is not")
    func creditedAndRawCountsDiverge() {
        let capped = Self.activeTank(dailyWaterLogCap: 4)
        let state = Self.state(
            tank: capped,
            hydrationLog: Self.waterEntries(22, after: capped.startedAt)
        )

        #expect(state.progression.computedCreditedWaterLogCount == 4)
        #expect(state.progression.computedWaterLogCount == 22)
    }

    // MARK: - Daily water cap notice

    /// Appears at the log that *reaches* the cap and stays until midnight, so
    /// the user knows where they stand before tapping a fifth time rather than
    /// after. Because it only ever exists once the allowance is met, it can
    /// never read as an unmet daily target.
    @Test(
        "the notice appears from the fourth log of the day, not before",
        arguments: [(0, false), (1, false), (3, false), (4, true), (9, true)]
    )
    func noticeAppearsAtTheCap(loggedToday: Int, expected: Bool) {
        let state = Self.state(
            tank: Self.activeTank(dailyWaterLogCap: 4),
            hydrationLog: Self.waterEntries(
                loggedToday,
                after: Self.fixedNow.addingTimeInterval(-3600)
            )
        )

        #expect(state.showsDailyWaterCapNotice(now: Self.fixedNow) == expected)
    }

    @Test("an uncapped tank never shows the notice, however much is logged")
    func uncappedTankNeverShowsNotice() {
        let state = Self.state(
            tank: Self.activeTank(),
            hydrationLog: Self.waterEntries(22, after: Self.fixedNow.addingTimeInterval(-3600))
        )

        #expect(state.showsDailyWaterCapNotice(now: Self.fixedNow) == false)
    }

    /// A finished tank has no logging left to explain, and no tank at all has
    /// no creature to name in the sentence.
    @Test("the notice is suppressed on a completed tank and with no tank at all")
    func noticeSuppressedOffTheActiveTank() {
        let completed = Self.state(
            tank: Self.activeTank(dailyWaterLogCap: 4, completedAt: Self.fixedNow),
            hydrationLog: Self.waterEntries(9, after: Self.fixedNow.addingTimeInterval(-3600))
        )
        #expect(completed.showsDailyWaterCapNotice(now: Self.fixedNow) == false)

        let empty = Self.state(tank: nil, hydrationLog: [])
        #expect(empty.showsDailyWaterCapNotice(now: Self.fixedNow) == false)
    }

    /// Yesterday's spent allowance does not follow the user into today - the cap
    /// is a per-day rule, so the notice clears at midnight.
    @Test("the notice clears once the calendar day rolls over")
    func noticeClearsNextDay() {
        let capped = Self.activeTank(dailyWaterLogCap: 4)
        let state = Self.state(
            tank: capped,
            hydrationLog: Self.waterEntries(6, after: Self.fixedNow.addingTimeInterval(-86_400))
        )

        #expect(state.showsDailyWaterCapNotice(now: Self.fixedNow) == false)
    }

    /// The test above proves the *derivation* clears at midnight. These three are about
    /// the clock that derivation is handed, which is a different thing and is where the
    /// bug was: nothing told the tank the day had rolled over, so a screen held open
    /// across midnight kept rendering yesterday's answer.
    ///
    /// **The device recording this was written from**, at 01:05 and 01:06 on the 18th:
    /// the Water pill read 4 and the notice read "Today's water is in - keep sipping,
    /// Electric eel grows again tomorrow" while, between the two frames, a log landed and
    /// the water bar moved 21/30 -> 22/30. The bar was right and the two day-scoped
    /// readings were a day stale, which is exactly the split to expect: the reducer reads
    /// `@Dependency(\.date.now)` fresh on every action, so the log was credited against
    /// today, while `ActiveTankContent` had read the clock once and SwiftUI never asked
    /// it again. A water log mutates `hydrationLog`; neither `TankView.body` nor
    /// `ActiveTankContent.body` observes that slice, so only the bar's own subtree was
    /// invalidated and the frozen `now` it had been handed rode along unchanged. (It also
    /// explains why the day counter still said "Day 14", and why the staleness cleared
    /// itself on a stage advance - that writes `currentTank`, which `TankView` does
    /// observe, so the whole subtree was rebuilt and the clock re-read.)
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
        // 23:30 on the tank's second day: four logs already in, so the notice is up, and
        // half an hour of the day left to run.
        let lateEvening = dayStart.addingTimeInterval(23.5 * 3600)
        // `startOfDay` over the added day rather than +86,400, matching how the reducer
        // finds the boundary: a DST day is 23 or 25 hours as its zone says, and a zone
        // whose clocks skip midnight still resolves to a real instant.
        let nextMidnight = calendar.startOfDay(
            for: calendar.date(byAdding: .day, value: 1, to: dayStart)!
        )
        let afterMidnight = nextMidnight.addingTimeInterval(6 * 60)

        // Dated 08:01-08:04 the same day - after `activeTank()`'s `startedAt`, so they
        // all count toward the tank, and on the same calendar day as `lateEvening`.
        let log = Self.waterEntries(4, after: dayStart.addingTimeInterval(8 * 3600))

        // The clock the app reads, moved by hand alongside the `TestClock`. The refresh
        // reports a boundary only when the day it wakes on differs from the day it armed
        // against, so a frozen date would (correctly) report nothing at all.
        let wallClock = LockIsolated(lateEvening)
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(dailyWaterLogCap: 4),
            hydrationLog: Shared(value: log),
            date: DateGenerator { wallClock.value },
            hydrationRepository: MockHydrationRepository(),
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        // Arming the refresh is what putting the tank in front of someone means.
        await store.send(.sceneVisibilityChanged(true))

        // The day's allowance is spent, so the notice is on screen. This half is the
        // derivation, and it was always correct - it is the premise, not the assertion.
        #expect(store.state.showsDailyWaterCapNotice(now: store.state.chromeNow ?? lateEvening))

        // Cross into the next day. Nothing about the hydration log changes - the user is
        // asleep - which is the whole point: the only thing that moves is the clock.
        wallClock.setValue(afterMidnight)
        await clock.advance(by: .seconds(nextMidnight.timeIntervalSince(lateEvening) + 1))

        // THE ASSERTION. Without this reaching the reducer the chrome has no way to learn
        // the day changed, and keeps drawing yesterday's notice over today's bar.
        await store.receive(\.dayChanged)

        // And what the chrome now renders from says the allowance is unspent again.
        let chromeNow = store.state.chromeNow
        #expect(chromeNow == afterMidnight)
        #expect(store.state.showsDailyWaterCapNotice(now: chromeNow!) == false)
        #expect(store.state.todayWaterLogCount(now: chromeNow!) == 0)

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
        // A box per store rather than one shared between them. Nothing here writes to it,
        // so sharing would work - but a `Shared` reference handed to two TestStores is the
        // shape that bites, and only the value matters to this test.
        let entries = Self.waterEntries(4, after: Self.fixedNow.addingTimeInterval(-3600))
        let stale = Self.fixedNow.addingTimeInterval(-86_400)

        // Path one: the boundary itself.
        let rollover = Self.makeStore(
            currentTank: Self.activeTank(dailyWaterLogCap: 4),
            hydrationLog: Shared(value: entries),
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
            currentTank: Self.activeTank(dailyWaterLogCap: 4),
            hydrationLog: Shared(value: entries),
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
        #expect(Self.state(tank: Self.activeTank(), hydrationLog: []).chromeNow == nil)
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
            currentTank: Self.activeTank(dailyWaterLogCap: 4),
            hydrationLog: Shared(value: Self.waterEntries(4, after: Self.fixedNow.addingTimeInterval(-3600))),
            lifetimeTanksStarted: 2,   // not the first tank, so no review-prompt effect
            // No `date:` - the default `now: fixedNow` already installs a constant
            // generator, which is all this test wants. (It is also the only form available
            // here: `fixedNow` is main-actor-isolated by the suite's `@MainActor`, so a
            // `DateGenerator` closure cannot reference it. The rollover test above needs
            // the closure form and reads a local `LockIsolated` box instead.)
            hydrationRepository: MockHydrationRepository(),
            notificationsService: PassthroughNotificationsService(),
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
            // attached after the `ifLet`s: a water log from the sheet finishing the tank
            // has to close it as surely as backgrounding does.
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
    /// because its parameter uses a fileprivate type"). `StatsFeatureSnapshotTests.Variant`
    /// is the same shape and the same access for the same reason - the `fileprivate static`
    /// fixtures further down this file are properties and methods, which have no such rule.
    enum DayClockExit: CaseIterable, Sendable {
        case background, tabAway, completion
    }

    // MARK: - Sheet presentations

    @Test("viewWaterLogsTapped presents the WaterLog sheet")
    func viewLogsPresentsSheet() async {
        let active = Self.activeTank()
        let store = Self.makeStore(currentTank: active)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.viewWaterLogsTapped) {
            $0.waterLog = .init(entryDate: Self.fixedNow)
        }
    }

    @Test("waterLog deletedEntry delegate forwards to progression.waterLogRemoved")
    func waterLogDeleteForwardsToProgression() async {
        let active = Self.activeTank()
        let removeID = UUID(uuidString: "AA000000-0000-0000-0000-000000000000")!
        let store = Self.makeStore(currentTank: active, now: Self.fixedNow)
        // Composed Tank → Progression scope mutates nested + shared fields;
        // the exhaustive diff is brittle here (same concession as the
        // quickAdd test). The behavior under test: the WaterLog sheet's
        // `.deletedEntry` delegate is forwarded to
        // `progression.waterLogRemoved` so the water bar / creature stage
        // re-derive after a swipe-delete.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.viewWaterLogsTapped) {
            $0.waterLog = .init(entryDate: Self.fixedNow)
        }
        await store.send(.waterLog(.presented(.delegate(.deletedEntry(removeID)))))
        await store.receive(\.progression.waterLogRemoved)
    }

    @Test("crossing a water segment forwards progression.creatureAdvanced into simulation.stageAdvanced; flag survives pushSimulationInputs and clears after the timer")
    func creatureAdvancedForwardsToSimulationStageTransition() async {
        // activeTank uses the Tank.init default 5-segment water bar; on
        // tank #1's 15-log budget the first segment threshold is the 3rd
        // log, so 2 pre-existing logs + this quick-add (= 3) crosses one
        // segment and ProgressionFeature emits `creatureAdvanced`.
        let active = Self.activeTank()
        let entry = HydrationEntry(
            id: UUID(uuidString: "CC000000-0000-0000-0000-000000000001")!,
            loggedAt: Self.fixedNow
        )
        // 2 pre-existing logs in the shared lifetime log; the stub's add appends
        // the 3rd, which crosses the first segment of the 5-segment default bar.
        let log = Shared<[HydrationEntry]>(value: Self.waterEntries(2, after: active.startedAt))
        let clock = TestClock()
        let spy = SpyHapticsService()
        let store = Self.makeStore(
            currentTank: active,
            hydrationLog: log,
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry), log: log),
            hapticsService: spy,
            continuousClock: clock
        )
        // Composed Tank → Progression → Simulation scopes mutate many
        // nested fields; assert the forwarding contract + the flag, not the
        // exhaustive diff (same concession as quickAddDispatchesEverywhere).
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.tankFab))
        await store.receive(\.waterLogResult.success)
        await store.receive(\.progression.waterLogged)
        await store.receive(\.progression.delegate.creatureAdvanced)
        await store.receive(\.simulation.stageAdvanced)

        // The forward set the transition flag, and the pushSimulationInputs
        // that runs after every action only recomputes render targets — it
        // did NOT clobber it.
        #expect(store.state.simulation.activeStageTransition != nil)

        // Lifecycle is reducer-canonical through the composed Scope too:
        // advancing the injected clock clears the flag.
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)
        #expect(store.state.simulation.activeStageTransition == nil)

        // The counted log also raised the water praise, whose clear rides the
        // same injected clock. Advance past its window so no effect is left in
        // flight; the expiry itself is asserted in `waterPraiseClearsAfterCooldown`.
        await clock.advance(by: .seconds(WaterLogCooldown.interval))

        await store.finish()
        // The crossing log is two events, and both are felt: the tap that
        // confirms the log, then the firmer hit for the growth it bought. This
        // tank is nowhere near both bars full, so the payoff buzz stays out of
        // it - that third one is what makes completion distinct.
        #expect(await spy.waterLoggedCount == 1)
        #expect(await spy.stageAdvancedCount == 1)
        #expect(await spy.celebrateCount == 0)
    }

    /// The buzz rides the *authoritative* advance rather than the water log
    /// that usually causes one, so it is owed even when the delegate arrives by
    /// another route - and it must not wait on a mounted scene to draw the
    /// flourish it accompanies.
    @Test("progression.creatureAdvanced fires the milestone buzz on its own")
    func creatureAdvancedFiresTheMilestoneBuzz() async {
        let spy = SpyHapticsService()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            now: Self.fixedNow,
            hapticsService: spy,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.delegate(.creatureAdvanced(
            ProgressionFeature.CreatureStageAdvance(
                stage: GrowthStage(id: "fry", nameKey: "GrowthStage.Fry"),
                index: 1
            )
        ))))
        await store.receive(\.simulation.stageAdvanced)
        await clock.advance(by: StageTransition.duration)
        await store.finish()

        #expect(await spy.stageAdvancedCount == 1)
        // No log was made, so nothing owes the confirmation tap.
        #expect(await spy.waterLoggedCount == 0)
    }

    // MARK: - Pill taps

    /// The tap is the Stats screen's only once-per-visit event - `stats_viewed` re-fires every
    /// time a locked card's paywall closes back over that screen - so it carries the tier the
    /// visit count is split by. Both tiers, because a property that only ever read `false`
    /// here would be indistinguishable from one hard-coded to it.
    @Test(
        "statsPillTapped presents the weekly stats sheet; tracks tankPillStatsTapped with the tier",
        arguments: [false, true]
    )
    func statsPillPresentsStats(isPremium: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            entitlement: isPremium ? .lifetime : .notSubscribed,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        #expect(store.state.stats == nil)
        await store.send(.statsPillTapped)
        #expect(store.state.stats != nil)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .tankPillStatsTapped, properties: [.isPremium: .bool(isPremium)])),
        ])
    }

    /// The pill exists because the reminders screen was unreachable in practice: its only
    /// door was a bell inside the water-log sheet, and across the whole install base
    /// `water_log_reminders_opened` had never fired. So the two things asserted here are the
    /// two the fix is made of - the tank presents the screen directly, and the new door is
    /// counted under an id of its own so the visits it produces can be told from the buried
    /// route's, which keeps its bell.
    @Test("remindersPillTapped presents the water-reminders sheet; tracks tankPillRemindersTapped")
    func remindersPillPresentsReminders() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        #expect(store.state.waterReminders == nil)
        await store.send(.remindersPillTapped)
        // Seated with this feature's own schedule, not one the child built for itself:
        // the pill's count and the sheet's list are the same store, so they cannot
        // disagree about what the user has set.
        #expect(store.state.waterReminders?.reminders == store.state.reminderSchedule)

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
        func count(_ schedule: [HydrationReminder]) -> Int {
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
            HydrationReminder(hour: 8, minute: 0, isEnabled: true),
            HydrationReminder(hour: 12, minute: 30, isEnabled: true),
            HydrationReminder(hour: 18, minute: 0, isEnabled: false),
        ]
        #expect(count(three) == 2)
        // Three on the list, none of them firing: the user gets no reminders, so the
        // pill must not report three at them.
        #expect(count(three.map { var r = $0; r.isEnabled = false; return r }) == 0)
        #expect(count([]) == 0)
    }

    /// The sheet's Connect prompt sends the user to the Health app and straight back to
    /// the sheet, which loaded once. The tank already carries the foreground signal and
    /// owns the presentation, so the return is forwarded from here.
    @Test("returning to the foreground with the stats sheet up asks it to re-probe steps access")
    func foregroundReturnRefreshesPresentedStats() async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            configureState: { $0.stats = StatsFeature.State() }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.foregroundChanged(true))
        await store.receive(\.stats.presented.refreshStepsAccess)
        await store.finish()
    }

    /// Guarded on presence, because a presented action sent to a nil child is a
    /// runtime warning - which the test store reports as a failure.
    @Test("returning to the foreground with no stats sheet sends it nothing")
    func foregroundReturnWithoutStatsIsQuiet() async {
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

    @Test("connectAppleHealthTapped tracks tankConnectHealthTapped with the prompt's payload and mutates nothing")
    func connectAppleHealthTapTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: Self.activeTank(), recorder: recorder)
        store.exhaustivity = .off(showSkippedAssertions: false)

        // No state change on purpose: iOS offers no in-app route to grant access
        // once it is decided, so the view opens the Health app and the reducer
        // only records the tap.
        await store.send(.connectAppleHealthTapped)
        #expect(store.state.canReadSteps == true)

        await store.finish()
        let recorded = await recorder.commands
        // The same payload the impression carries, so the tap rate splits the way its
        // denominator does. No water logged on this tank, so segment 0.
        #expect(recorded == [
            .track(.init(id: .tankConnectHealthTapped, properties: Self.stepsConnectPromptPayload)),
        ])
    }

    /// The payload the connect prompt's impression and tap share, for `activeTank()` with no
    /// water logged.
    private static var stepsConnectPromptPayload: [AnalyticsParameterId: AnalyticsValue] {
        [
            .tankId:       .string(tankID.uuidString),
            .tankOrdinal:  .int(1),
            .waterSegment: .int(0),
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
        covered.paywall = PaywallFeature.State(entryPoint: .tankPill)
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
        "startNewTankTapped emits .delegate(.openNewTankFlow); tracks tankStartNewTapped with the tier",
        arguments: [false, true]
    )
    func startNewTankEmitsDelegate(isPremium: Bool) async {
        let completed = Self.activeTank(completedAt: Self.fixedNow)
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: completed,
            entitlement: isPremium ? .lifetime : .notSubscribed,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.startNewTankTapped)
        await store.receive(\.delegate.openNewTankFlow)

        await store.finish()
        let recorded = await recorder.commands
        // Both tiers finish tanks and come through this button, so it is where a bare count
        // merged the most: the completed screen's `tank_viewed` splits by tier.
        #expect(recorded == [
            .track(.init(id: .tankStartNewTapped, properties: [.isPremium: .bool(isPremium)])),
        ])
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
            hydrationRepository: MockHydrationRepository(),
            notificationsService: PassthroughNotificationsService(),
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
                .waterLogCount:  .int(0),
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
            // Archival's daily-effort effect reads per-day water; the in-memory
            // mock returns [] rather than Issue.record-ing.
            hydrationRepository: MockHydrationRepository(),
            notificationsService: PassthroughNotificationsService(),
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

    @Test("assembleDailyEffort pairs per-day steps + water by DayKey (day order, missing water = 0)")
    func assembleDailyEffortPairsByDay() {
        let d1 = DayKey(year: 2026, month: 6, day: 1)
        let d2 = DayKey(year: 2026, month: 6, day: 2)
        let d3 = DayKey(year: 2026, month: 6, day: 3)
        let steps = [
            DayCount(day: d1, count: 5_000),
            DayCount(day: d2, count: 12_000),
            DayCount(day: d3, count: 8_000),
        ]
        // Water out of order, and no entry for d3 → joined by DayKey, missing = 0.
        let water = [
            DayCount(day: d2, count: 4),
            DayCount(day: d1, count: 2),
        ]

        #expect(TankFeature.assembleDailyEffort(steps: steps, water: water) == [
            DayEffort(steps: 5_000, waterLogs: 2),
            DayEffort(steps: 12_000, waterLogs: 4),
            DayEffort(steps: 8_000, waterLogs: 0),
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
            hydrationRepository: MockHydrationRepository(),
            notificationsService: PassthroughNotificationsService(),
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
            // Both bars terminal on the first frame - 40,000 of the tank-#1 step budget, and 15
            // of its 15-log water budget - on a tank that was never archived. The state a user
            // opens the app into when the last bar filled while it was closed.
            lifetimeSteps: 40_000,
            hydrationLog: Shared(value: (0..<15).map { _ in HydrationEntry(loggedAt: Self.fixedNow) }),
            lifetimeTanksStarted: 2,  // not the first tank → no review-prompt effect
            soundEnabled: true,
            hydrationRepository: MockHydrationRepository(),
            notificationsService: PassthroughNotificationsService(),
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
            hydrationRepository: MockHydrationRepository(),
            notificationsService: PassthroughNotificationsService(),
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

    // MARK: - Completion push gating

    @Test("a live completion while backgrounded schedules the milestone push")
    func tankCompletedBackgroundedSchedulesPush() async {
        let clock = TestClock()
        let notifications = RecordingNotificationsService()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeTanksStarted: 2,  // not the first tank → no review-prompt effect
            hydrationRepository: MockHydrationRepository(),
            notificationsService: notifications,
            applicationStateService: StubApplicationStateService(background: true),
            hapticsService: SpyHapticsService(),
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.delegate(.tankCompleted)))

        // Settle the bloom stage-transition timer + periodic celebration beat so
        // store.finish() ends with nothing in flight (same dance as the haptic test).
        await clock.advance(by: StageTransition.duration)
        await store.send(.reduceMotionChanged(true))
        await clock.advance(by: .seconds(CreatureSimulationFeature.celebrationBeatInterval))
        await store.finish()

        // Backgrounded → the gate let the push through.
        #expect(await notifications.scheduleMilestoneCount == 1)
        #expect(store.state.currentTank?.completedAt != nil)
    }

    @Test("a live completion while foregrounded suppresses the push (still archives)")
    func tankCompletedForegroundedSuppressesPush() async {
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeTanksStarted: 2,
            hydrationRepository: MockHydrationRepository(),
            // Unimplemented: if the foreground gate let a push through,
            // `scheduleMilestone` would fire and fail the test.
            notificationsService: UnimplementedNotificationsService(),
            applicationStateService: StubApplicationStateService(background: false),
            hapticsService: SpyHapticsService(),
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.delegate(.tankCompleted)))

        await clock.advance(by: StageTransition.duration)
        await store.send(.reduceMotionChanged(true))
        await clock.advance(by: .seconds(CreatureSimulationFeature.celebrationBeatInterval))
        await store.finish()

        // Archived even though no push fired — the gate only suppresses the banner.
        #expect(store.state.galleryRecords.count == 1)
        #expect(store.state.currentTank?.completedAt != nil)
    }

    @Test("a launch-reconciled completion archives without reading app-state or scheduling a push")
    func tankCompletedOnLaunchArchivesWithoutPush() async {
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            lifetimeTanksStarted: 2,
            hydrationRepository: MockHydrationRepository(),
            // The reconcile path never touches either — flag loudly if it does.
            notificationsService: UnimplementedNotificationsService(),
            applicationStateService: UnimplementedApplicationStateService(),
            hapticsService: SpyHapticsService(),
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.delegate(.tankCompletedOnLaunch)))

        await clock.advance(by: StageTransition.duration)
        await store.send(.reduceMotionChanged(true))
        await clock.advance(by: .seconds(CreatureSimulationFeature.celebrationBeatInterval))
        await store.finish()

        #expect(store.state.galleryRecords.count == 1)
        #expect(store.state.currentTank?.completedAt != nil)
    }

    // MARK: - Reaction sound effects

    @Test("a creature reaction plays its one-shot effect when the scene is audible")
    func reactionPlaysSoundEffectWhenAudible() async {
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
        // Double-tap is the one deterministic reaction (.fart) — no RNG needed;
        // it flips `simulation.activeReaction`, which the Tank `onChange` hook
        // turns into a one-shot play.
        await store.send(.simulation(.creatureDoubleTapped))
        await store.finish()

        #expect(await sfx.calls == [.play(name: "reaction-fart")])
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

    private static func stormTank() -> Tank {
        Self.activeTank(journeyID: BundledJourneyRepository.JourneyID.riverStorm)
    }

    @Test("a storm tank with sound on fires the scheduled cue at strike + lag")
    func thunderFiresOnTheStrikeSchedule() async {
        let clock = TestClock()
        let sfx = RecordingSoundEffectService()
        let strike = StormFlashView.nextStrike(after: 0)
        let store = Self.makeStore(
            currentTank: Self.stormTank(),
            soundEnabled: true,
            now: Self.stormNow(elapsed: 0),
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx,
            continuousClock: clock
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
            currentTank: Self.stormTank(),
            soundEnabled: true,
            now: Self.stormNow(elapsed: 0),
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx,
            continuousClock: clock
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

    @Test("a non-storm journey never schedules thunder")
    func noThunderWithoutAFallingBand() async {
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
            currentTank: Self.stormTank(),
            soundEnabled: true,
            now: Self.stormNow(elapsed: 0),
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx,
            continuousClock: clock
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
            currentTank: Self.stormTank(),
            soundEnabled: true,
            now: Self.stormNow(elapsed: 0),
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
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
            currentTank: Self.stormTank(),
            soundEnabled: true,
            now: Self.stormNow(elapsed: 0),
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true))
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

    /// The one place the picture and the sound part company on purpose: the
    /// flash keeps going on the finished-tank screen (it shares the active
    /// tank's backdrop), but the bed has switched to the celebration loop and
    /// thunder over *"Tank complete!"* would trample the payoff.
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
            currentTank: Self.stormTank(),
            lifetimeTanksStarted: 2,  // not the first tank → no review-prompt effect
            soundEnabled: true,
            now: Self.stormNow(elapsed: 0),
            hydrationRepository: MockHydrationRepository(),
            notificationsService: PassthroughNotificationsService(),
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx,
            continuousClock: clock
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
        // 6 logs after the tank started, 2 of them today, so the card's
        // tank-cumulative count and its "Today" line differ — the whole point
        // of showing both.
        let earlier = Self.waterEntries(4, after: active.startedAt)
        let today = (0..<2).map { i in
            HydrationEntry(
                id: UUID(uuidString: "BB000000-0000-0000-0000-\(String(format: "%012d", i))")!,
                loggedAt: Self.fixedNow.addingTimeInterval(TimeInterval(i + 1) * 60)
            )
        }
        let sharer = RecordingSharingService()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: active,
            lifetimeSteps: 16_052,
            hydrationLog: Shared(value: earlier + today),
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
        #expect(data.waterLogCount == 6)
        // Tank #1 budgets, and the per-tank segment counts snapshotted on the
        // tank — the exact values the Home tab's bars use.
        #expect(data.waterBudget == ProgressionBudgets.waterLogsBudget(forTankOrdinal: 1))
        #expect(data.stepBudget == ProgressionBudgets.stepsBudget(forTankOrdinal: 1))
        #expect(data.waterSegmentsPerBar == active.waterSegmentsPerBar)
        #expect(data.stepsSegmentsPerBar == active.stepsSegmentsPerBar)
        #expect(data.stepDelta == 16_052)
        #expect(data.todayWaterLogs == 2)
        #expect(data.todaySteps == 5_888)
        // 6 of 15 logs → segment 2 of the 5-segment bar → the juvenile sprite.
        #expect(data.stageIndex == ProgressionBudgets.growthStageIndex(
            forWaterSegment: 2,
            species: active.companionSpecies
        ))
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
        // same segment-2 `juvenile` asserted on the card payload above - so the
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
                    .waterLogCount:      .int(6),
                    .creatureStage:      .string("juvenile"),
                    .creatureStageIndex: .int(2),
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

    @Test("todayWaterLogCount counts only entries on the same calendar day as `now`")
    func todayWaterLogCountFiltersToToday() {
        let active = Self.activeTank()
        let state = TankFeature.State(
            currentTank: Shared(value: active),
            lifetimeSteps: Shared(value: 0),
            hydrationLog: Shared(value: [
                HydrationEntry(id: UUID(uuidString: "CC000000-0000-0000-0000-000000000001")!,
                               loggedAt: Self.fixedNow.addingTimeInterval(-86_400)),   // yesterday
                HydrationEntry(id: UUID(uuidString: "CC000000-0000-0000-0000-000000000002")!,
                               loggedAt: Self.fixedNow),                               // today
                HydrationEntry(id: UUID(uuidString: "CC000000-0000-0000-0000-000000000003")!,
                               loggedAt: Self.fixedNow.addingTimeInterval(3_600)),     // today
            ]),
            lifetimeTanksStarted: Shared(value: 1),
            galleryRecords: Shared(value: []),
            daysActive: Shared(value: [])
        )
        #expect(state.todayWaterLogCount(now: Self.fixedNow) == 2)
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
    /// `dailyWaterLogCap` defaults to `nil` - uncapped - so every existing
    /// fixture keeps crediting each log, which is also how a tank persisted
    /// before the cap shipped behaves.
    fileprivate static func activeTank(
        ordinal: Int = 1,
        journeyID: String = "",
        dailyWaterLogCap: Int? = nil,
        completedAt: Date? = nil,
        variantID: String? = nil,
        purchasedMorphs: [String: UInt64] = [:]
    ) -> Tank {
        Tank(
            id: tankID,
            startedAt: fixedNow.addingTimeInterval(-86400),
            tankStartStepsSnapshot: 0,
            tankOrdinal: ordinal,
            companionSpecies: goldfish,
            journeyID: journeyID,
            dailyWaterLogCap: dailyWaterLogCap,
            companionName: "Goldie",
            decorPlacements: [],
            completedAt: completedAt,
            variantID: variantID,
            purchasedMorphs: purchasedMorphs
        )
    }

    /// A bare `State` for the pure state-derivation tests - no TestStore, no
    /// dependencies, because nothing here sends an action.
    fileprivate static func state(
        tank: Tank?,
        hydrationLog: [HydrationEntry],
        // Value-backed rather than left to `State.init`'s `.iapEntitlements`
        // default, which resolves the real persisted key and so reads whatever
        // the machine has on disk. `showsPremiumPill` derives from it.
        entitlement: Entitlement = .notSubscribed
    ) -> TankFeature.State {
        TankFeature.State(
            currentTank: Shared(value: tank),
            lifetimeSteps: Shared(value: 0),
            hydrationLog: Shared(value: hydrationLog),
            lifetimeTanksStarted: Shared(value: 1),
            galleryRecords: Shared(value: []),
            daysActive: Shared(value: []),
            entitlement: Shared(value: entitlement)
        )
    }

    /// `count` water-log entries dated after `start` (so they all fall at/after
    /// a tank's `startedAt`). Water lives in the lifetime hydration log now; the
    /// per-tank count derives from these via `computedWaterLogCount`.
    fileprivate static func waterEntries(_ count: Int, after start: Date) -> [HydrationEntry] {
        (0..<count).map { i in
            HydrationEntry(
                id: UUID(uuidString: "AA000000-0000-0000-0000-\(String(format: "%012d", i))")!,
                loggedAt: start.addingTimeInterval(TimeInterval(i + 1) * 60)
            )
        }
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
            waterSegmentsPerBar: tank.waterSegmentsPerBar,
            stepsSegmentsPerBar: tank.stepsSegmentsPerBar,
            startedAt: tank.startedAt,
            completedAt: tank.completedAt ?? fixedNow,
            daysToComplete: daysToComplete,
            totalSteps: 50_000,
            totalWaterLogs: 0,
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
    /// it is the Home tab and every water log opens a sheet, so in ordinary use the majority
    /// of Tank events are recorded after a sheet has closed over them.
    ///
    /// All three of Tank's own sheets are covered - water log, water reminders, stats - and
    /// both routes each closes by: they arrive as different actions, and a fix that handles
    /// only some leaves the bug in place. A close button reaches the parent as a child
    /// delegate, while an interactive swipe-down nils the presentation without the child
    /// emitting anything at all - the commoner gesture, and the easier one to miss.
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
        // them - which is what stops a close button double-counting alongside its child,
        // and what keeps the stats sheet (which has no dismissal event at all) honest.
        let dismissalEventIDs: Set<AnalyticsEventId> = [.waterLogDismissed, .waterRemindersDismissed]
        let recordedDismissals: [AnalyticsCommand] = recorded.filter { command in
            if case let .track(event) = command { return dismissalEventIDs.contains(event.id) }
            return false
        }
        let expectedDismissals: [AnalyticsCommand] = dismissal.expectedDismissalEvent.map { [$0] } ?? []
        #expect(
            recordedDismissals == expectedDismissals,
            "wrong dismissal event(s) from \(dismissal): only a swipe-down owes one from here - a close button is reported by the sheet itself, and the stats sheet has none"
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
    /// Only the swipe. The ✕ reaches `PaywallFeature.closeTapped`, which reports it from
    /// inside the sheet, and this test drives the parent action directly - so a second
    /// event here would be a double count rather than a fix.
    @Test("swiping the paywall away reports the dismissal with the entry point that opened it")
    func paywallSwipeReportsDismissal() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(),
            recorder: recorder,
            configureState: { $0.presentPaywall(entryPoint: .themeLocked) }
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.paywall(.dismiss))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .paywallDismissed,
                properties: [
                    .entryPoint:   .string("theme_locked"),
                    .presentation: .string("standard"),
                ]
            )),
        ])
    }

    fileprivate static func makeStore(
        currentTank: Tank? = nil,
        lifetimeSteps: Int = 0,
        hydrationLog: Shared<[HydrationEntry]>? = nil,
        lifetimeTanksStarted: Int = 0,
        galleryRecords: [GalleryRecord] = [],
        daysActive: Set<DayKey> = [],
        // Injected rather than left to the production `.fileStorage(URL.waterReminders)`
        // default, so every store gets its own schedule. Three reminders with two of them
        // enabled: the pill's count and the schedule's length are DIFFERENT numbers, so a
        // test asserting on either can't pass by reading the other.
        reminderSchedule: [HydrationReminder] = [
            HydrationReminder(hour: 8, minute: 0, isEnabled: true),
            HydrationReminder(hour: 12, minute: 30, isEnabled: true),
            HydrationReminder(hour: 18, minute: 0, isEnabled: false),
        ],
        soundEnabled: Bool = false,
        // Value-backed rather than left to `State.init`'s `.iapEntitlements`
        // default, which resolves the real persisted key and so reads whatever
        // the machine's App Group container happens to hold. That was survivable
        // while only the paywall branches looked at it; `tank_viewed` now reports
        // it, so an entitlement left on disk by another run could flip an
        // assertion in a test that says nothing about subscriptions.
        entitlement: Entitlement = .notSubscribed,
        pendingMorph: PendingMorph? = nil,
        now: Date = fixedNow,
        // Overrides `now` entirely, for the one thing a fixed instant cannot express: a
        // clock that MOVES. The day-scoped chrome's refresh reports a boundary only when
        // the day it wakes on differs from the day it was armed against, so a test of
        // that has to advance the date alongside the `TestClock`.
        date: DateGenerator? = nil,
        uuid: UUIDGenerator = .incrementing,
        hydrationRepository: any HydrationRepository = UnimplementedHydrationRepository(),
        // Only the archival breakdown effect queries HealthKit (per-day steps);
        // the in-memory mock returns a clean per-day series so completion tests
        // don't hang (Inert) or fail (Unimplemented) on it.
        healthKitService: any HealthKitService & Sendable = MockHealthKitService(),
        reviewPromptService: any ReviewPromptService = InertReviewPromptService(),
        notificationsService: any NotificationsService = InertNotificationsService(),
        applicationStateService: any ApplicationStateService & Sendable = StubApplicationStateService(background: false),
        // Completing default (not Inert), same reason as the sound service
        // below: every persisted water log now fires the confirmation tap, so a
        // suspend-forever stub would hang `store.finish()` in most of this
        // suite. Tests that assert which haptic fired pass their own spy.
        hapticsService: any HapticsService = RecordingHapticsService(),
        sharingService: any SharingService & Sendable = InertSharingService(),
        ambientAudioService: any AmbientAudioService & Sendable = InertAmbientAudioService(),
        // Completing default (not Inert): the reaction + stage-transition SFX
        // hooks fire incidentally in sound-on tests (a celebration beat, the
        // completion bloom), and a suspend-forever stub would hang store.finish().
        // Tests that assert which effects fire pass their own recorder.
        soundEffectService: any SoundEffectService & Sendable = RecordingSoundEffectService(),
        // Unimplemented by default: only a tank carrying a morph should ever
        // reach it, so any other test touching it is the finding.
        morphPurchaseService: any MorphPurchaseService & Sendable = UnimplementedMorphPurchaseService(),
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
            lifetimeSteps: Shared(value: lifetimeSteps),
            hydrationLog: hydrationLog ?? Shared(value: []),
            lifetimeTanksStarted: Shared(value: lifetimeTanksStarted),
            galleryRecords: Shared(value: galleryRecords),
            daysActive: Shared(value: daysActive),
            reminderSchedule: Shared(value: reminderSchedule),
            soundEnabled: Shared(value: soundEnabled),
            entitlement: Shared(value: entitlement),
            pendingMorph: Shared(value: pendingMorph)
        )
        configureState(&initialState)
        return TestStore(initialState: initialState) {
            TankFeature()
        } withDependencies: {
            if let date { $0.date = date } else { $0.date.now = now }
            $0.uuid = uuid
            $0.hydrationRepository  = hydrationRepository
            $0.healthKitService     = healthKitService
            $0.notificationsService = notificationsService
            $0.applicationStateService = applicationStateService
            $0.reviewPromptService  = reviewPromptService
            $0.hapticsService       = hapticsService
            $0.sharingService       = sharingService
            $0.ambientAudioService  = ambientAudioService
            $0.soundEffectService   = soundEffectService
            $0.morphPurchaseService = morphPurchaseService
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
            // and a single tap on the creature both pick a reaction at random,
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

private struct RecordingMorphPurchaseService: MorphPurchaseService {
    let committed: LockIsolated<[UInt64]>

    func product() async throws -> MorphProductInfo {
        MorphProductInfo(displayPrice: "$0.99", price: 0.99, currencyCode: "USD")
    }
    func purchase(variantID: String) async throws {}
    func commitSpentMorph(transactionID: UInt64) async {
        committed.withValue { $0.append(transactionID) }
    }
    func reconcileUnfinished() async {}
}

// MARK: - Hydration repository stub

private struct StubHydrationRepository: HydrationRepository {

    enum Outcome {
        case success(HydrationEntry)
        case failure(StubError)
    }

    let addOutcome: Outcome
    /// When set, `add`/`delete` mutate this shared log (mirroring the live repo)
    /// so a Tank test sharing the same `hydrationLog` instance with the reducer
    /// sees the per-tank count change — needed for the crossing test.
    var log: Shared<[HydrationEntry]>? = nil

    func entries(on date: Date) async throws -> [HydrationEntry] { [] }

    func add(on date: Date) async throws -> HydrationEntry {
        switch addOutcome {
        case .success(let entry):
            log?.withLock { $0.append(entry) }
            return entry
        case .failure(let error): throw error
        }
    }

    func delete(id: UUID) async throws { log?.withLock { $0.removeAll { $0.id == id } } }

    func dailyCounts(from: Date, to: Date) async throws -> [DayCount] { [] }
}

// MARK: - Completion-handler stubs

/// Passthrough so `pushEffect`'s `scheduleMilestone` completes immediately
/// (the makeStore default `InertNotificationsService` suspends forever,
/// which would hang `store.finish()` on the completion path). Only
/// `scheduleMilestone` is exercised by the completion handler; the rest are
/// inert no-ops.
private struct PassthroughNotificationsService: NotificationsService {
    func requestAuthorization() async throws -> Bool { true }
    func isAuthorized() async -> Bool { true }
    func scheduleReminders(
        _ reminders: [HydrationReminder],
        title: String,
        body: String
    ) async throws {}
    func cancelAllReminders() async {}
    func scheduleMilestone(
        title: String,
        body: String,
        after delay: TimeInterval
    ) async throws {}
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
    func isWaterWriteAuthorized() async -> Bool { true }
    func cumulativeSteps(since startDate: Date) async throws -> Int {
        guard let todaySteps else { throw StubError.boom }
        return todaySteps
    }
    func dailySteps(from: Date, to: Date) async throws -> [DayCount] { [] }
    func monthlyAverageSteps(from: Date, to: Date) async throws -> [MonthAverage] { [] }
    func writeWater(on date: Date) async throws {}
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { $0.finish() } }
}

/// Deterministic app foreground/background for completion tests — the push gate
/// reads `isBackground()` live, so tests pin it rather than touch real
/// `UIApplication`.
private struct StubApplicationStateService: ApplicationStateService {
    let background: Bool
    func isBackground() async -> Bool { background }
}

/// Counts milestone-push scheduling so the backgrounded-completion test can
/// assert the push fired (the foreground / launch-reconcile tests use the
/// Unimplemented variant to assert it does NOT).
private actor RecordingNotificationsService: NotificationsService {
    private(set) var scheduleMilestoneCount = 0
    func requestAuthorization() async throws -> Bool { true }
    func isAuthorized() async -> Bool { true }
    func scheduleReminders(
        _ reminders: [HydrationReminder],
        title: String,
        body: String
    ) async throws {}
    func cancelAllReminders() async {}
    func scheduleMilestone(
        title: String,
        body: String,
        after delay: TimeInterval
    ) async throws {
        scheduleMilestoneCount += 1
    }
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

/// Records how many times each buzz fired, so the completion test can assert
/// the celebration happens exactly once at the completion moment and the
/// water-log tests can assert the confirmation tap fires once per landed log.
private actor SpyHapticsService: HapticsService {
    private(set) var celebrateCount = 0
    private(set) var stageAdvancedCount = 0
    private(set) var waterLoggedCount = 0
    private(set) var cooldownFinishedCount = 0
    func celebrate() async { celebrateCount += 1 }
    func stageAdvanced() async { stageAdvancedCount += 1 }
    func waterLogged() async { waterLoggedCount += 1 }
    func cooldownFinished() async { cooldownFinishedCount += 1 }
}

/// Every way a sheet presented over the Tank can close, as the actions they reach the parent
/// as. Tank presents three, and all three leave the same gap.
///
/// Internal rather than `private` because it is a parameter of an `@Test` method, and Swift
/// requires the method to be no more visible than its parameter types.
enum TankSheetDismissal: CaseIterable, Sendable {
    case waterLogCloseButton
    /// An interactive swipe-down. `ifLet` nils the presentation and the child never emits a
    /// delegate, so a fix hung off the delegate alone would silently miss this route.
    case waterLogSwipeDown
    case remindersCloseButton
    case remindersSwipeDown
    case statsCloseButton
    case statsSwipeDown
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
        case .waterLogCloseButton:  return .waterLog(.presented(.delegate(.dismissed)))
        case .waterLogSwipeDown:    return .waterLog(.dismiss)
        case .remindersCloseButton: return .waterReminders(.presented(.delegate(.dismissed)))
        case .remindersSwipeDown:   return .waterReminders(.dismiss)
        case .statsCloseButton:     return .stats(.presented(.delegate(.dismissed)))
        case .statsSwipeDown:       return .stats(.dismiss)
        }
    }

    /// The dismissal EVENT this route owes from the parent, if any.
    ///
    /// Only the swipe-downs do. A close button reaches the child's own `.closeTapped` and
    /// is reported from inside the sheet; a swipe-down is absorbed by this body's `.ifLet`
    /// and never reaches that reducer at all, so the parent is the only place it can be
    /// counted. The stats sheet owes nothing on either route - it has no dismissal event,
    /// only the `stats_viewed` impression that `screenReappeared` re-reports.
    ///
    /// Both payloads read empty, for different reasons: `WaterLogFeature.State`'s entries
    /// are internal to that target and cannot be seeded from here at all, while the
    /// reminders schedule is seeded deliberately empty by `present(on:)`. Neither number is
    /// the point - what those counts MEAN is pinned where they are produced, in
    /// `WaterLogFeatureTests` / `WaterRemindersFeatureTests`. What this owns is that the
    /// event fires on this route at all, carrying its payload rather than nothing.
    var expectedDismissalEvent: AnalyticsCommand? {
        switch self {
        case .waterLogSwipeDown:
            return .track(.init(id: .waterLogDismissed, properties: [.todayCount: .int(0)]))
        case .remindersSwipeDown:
            return .track(.init(
                id: .waterRemindersDismissed,
                properties: [.reminderCount: .int(0), .enabledCount: .int(0)]
            ))
        case .waterLogCloseButton, .remindersCloseButton, .statsCloseButton, .statsSwipeDown:
            return nil
        }
    }

    /// Seeds the sheet this case dismisses, so the store starts in the state the dismissal
    /// is meant to leave.
    func present(on state: inout TankFeature.State) {
        switch self {
        case .waterLogCloseButton, .waterLogSwipeDown:
            state.waterLog = WaterLogFeature.State()
        case .remindersCloseButton, .remindersSwipeDown:
            // In-memory rather than the production fileStorage default, so this suite
            // gets an isolated schedule instead of sharing one across cases.
            state.waterReminders = WaterRemindersFeature.State(reminders: Shared(value: []))
        case .statsCloseButton, .statsSwipeDown:
            state.stats = StatsFeature.State()
        }
    }

    func clear(on state: inout TankFeature.State) {
        switch self {
        case .waterLogCloseButton, .waterLogSwipeDown:   state.waterLog = nil
        case .remindersCloseButton, .remindersSwipeDown: state.waterReminders = nil
        case .statsCloseButton, .statsSwipeDown:         state.stats = nil
        }
    }
}
