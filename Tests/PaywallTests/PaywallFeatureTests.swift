import Analytics
import AppDependencies
import AppTesting
import AudioServices
import ComposableArchitecture
import CreatureCarousel
import CreatureSimulation
import Foundation
import Models
import Onboarding
import Progression
import Sharing
import SharedUI
import Testing
import WidgetGuideUI

@testable import Paywall

@MainActor
struct PaywallFeatureTests {

    /// Eurozone prices — deliberately non-USD, with a decimal COMMA in the
    /// display string, so any code that reconstructs a number by parsing the
    /// formatted price fails loudly instead of silently reading 34,99 as 3499.
    /// Any fixed moment - `.onLoad` reads the week before it.
    fileprivate static let fixedNow = Date(timeIntervalSince1970: 1_789_000_000)

    fileprivate static let euroProducts = [
        SubscriptionProductInfo(plan: .monthly,  displayPrice: "5,99 €",  price: 5.99,  currencyCode: "EUR"),
        SubscriptionProductInfo(plan: .yearly,   displayPrice: "34,99 €", price: 34.99, currencyCode: "EUR"),
    ]

    init() {
        uncheckedUseMainSerialExecutor = true
        // The tank context every step of the funnel carries is read from the
        // tank slice at event time rather than stored on State (see
        // `PaywallFeature.tankContext`), so that slice is ambient here. Cleared
        // once per test, Swift Testing making a fresh instance for each, so the
        // absent-tank payloads these assertions expect cannot be moved by
        // leftover state. The gallery slice is cleared alongside it: it fed a
        // `has_bought_morph` cohort flag that retired with the $0.99 morph.
        @Shared(.currentTank) var currentTank: Tank?
        @Shared(.galleryRecords) var galleryRecords: [GalleryRecord]
        $currentTank.withLock { $0 = nil }
        $galleryRecords.withLock { $0 = [] }
        // The showcase's plan projects onto the next tank's budget, read from this
        // counter; a new install's is zero.
        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        $lifetimeTanksStarted.withLock { $0 = 0 }
        // The paywall the tour opens reads the companion the tour chose from the
        // tour's answers (`PaywallFeature.tourCompanion`), so they are ambient too.
        // Cleared, so only a test that writes one meets a seeded paywall.
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0 = OnboardingProfile() }
    }

    private static let octopus = Species(
        id: "octopus",
        theme: .tropicalReef,
        scientificName: "Octopus vulgaris",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "paralarva", nameKey: "GrowthStage.Paralarva"),
            GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "adult",     nameKey: "GrowthStage.Adult"),
        ],
        symbolPlaceholder: "circle.hexagongrid.fill"
    )

    private static let octopusTank = Tank(
        id: UUID(uuidString: "00000000-0000-0000-0000-0000000000AB")!,
        startedAt: Date(timeIntervalSince1970: 0),
        tankStartStepsSnapshot: 0,
        tankOrdinal: 3,
        companionSpecies: octopus,
        journeyID: "tropical-reef-swim",
        companionName: "Octavia"
    )

    private static let trialEntitlement = Entitlement(
        status: .trialActive(until: Date(timeIntervalSince1970: 1_800_000_000))
    )

    /// When a free trial started at `fixedNow` would end: what the reminder page draws its days
    /// from once it comes on screen.
    fileprivate static let reminderTrialEnd = Calendar.current.date(
        byAdding: .day, value: PaywallFeature.freeTrialDays, to: fixedNow
    )

    // MARK: - Plan selection

    @Test("planSelected switches between the two plans the page sells")
    func planSelectedUpdatesState() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.planSelected(.monthly)) { $0.selectedPlan = .monthly }
        await store.send(.planSelected(.yearly))  { $0.selectedPlan = .yearly }

        await store.finish()
        // Entry point on every step of the funnel, this one included: it sits
        // between the impression and the subscribe tap, which both carry it. The
        // presentation rides for the same reason.
        let entryPoint = AnalyticsValue.string(PaywallEntryPoint.launchGate.rawValue)
        let presentation = AnalyticsValue.string("standard")
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallPlanSelected,
                properties: [.plan: .string("monthly"), .entryPoint: entryPoint, .presentation: presentation]
            )),
            .track(.init(
                id: .paywallPlanSelected,
                properties: [.plan: .string("yearly"), .entryPoint: entryPoint, .presentation: presentation]
            )),
        ])
    }

    /// The plan already picked, tapped again, is not a second choice: the check is already on
    /// it. It changes nothing and reports nothing, as the carousel's creature does, so the
    /// per-plan counts are of picks rather than taps.
    @Test("planSelected on the plan already picked changes nothing and reports nothing")
    func planSelectedOnThePickedPlanDoesNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Yearly is preselected, so the first tap is on the plan already picked.
        await store.send(.planSelected(.yearly))
        await store.send(.planSelected(.monthly)) { $0.selectedPlan = .monthly }
        await store.send(.planSelected(.monthly))

        await store.finish()
        let entryPoint = AnalyticsValue.string(PaywallEntryPoint.launchGate.rawValue)
        let presentation = AnalyticsValue.string("standard")
        #expect(await recorder.commands == [
            .track(.init(
                id: .paywallPlanSelected,
                properties: [.plan: .string("monthly"), .entryPoint: entryPoint, .presentation: presentation]
            )),
        ])
    }

    /// Lifetime is no longer sold. `SubscriptionPlan.lifetime` stays, because a reader who
    /// bought it before is premium for good, but the page draws no card for it: a pick of it
    /// that got through anyway changes nothing and reports nothing. Nor does the special
    /// offer's discounted yearly plan have a card, which only the offer sells.
    @Test("planSelected ignores Lifetime and the special offer's plan, which the page does not sell",
          arguments: [SubscriptionPlan.lifetime, .yearlyDiscount])
    func planSelectedIgnoresPlansThePageDoesNotSell(plan: SubscriptionPlan) async {
        let recorder = RecordingAnalyticsProvider()
        let initial = PaywallFeature.State(entryPoint: .launchGate)
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.planSelected(plan))

        await store.finish()
        #expect(store.state.selectedPlan == .yearly)
        #expect(await recorder.commands == [])
    }

    // MARK: - onLoad → products + entitlement resolution

    /// Also the absent-tank baseline for the funnel: the suite clears
    /// `currentTank`, so an exact payload match here - and on every other event
    /// this suite asserts - is what pins the tank context to
    /// absent-rather-than-blank when there is no tank, which is the state
    /// onboarding's own placement fires in. A zero ordinal would read as a tank
    /// that exists.
    @Test("onLoad loads prices and attributes the impression to its entry point",
          arguments: PaywallEntryPoint.allCases.filter { $0 != .homeScreenGift })
    func onLoadLoadsPricesAndResolvesEntitlement(entryPoint: PaywallEntryPoint) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: entryPoint,
            // Every production site seats the guided flow; `.standard` survives
            // as a shape and is exercised by the rest of this suite.
            presentation: .guided
        )) {
            PaywallFeature()
        } withDependencies: {
            // `.onLoad` reads the last week of steps first. None here, so no week to show.
            $0.healthKitService = StubStepHistory()
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.weekRead, nil) { $0.hasReadWeek = true }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = SubscriptionProductInfo.mocksByPlan
            $0.priceLoadState = .loaded
        }
        await store.receive(\.entitlementResolved, .notSubscribed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:     .string(entryPoint.rawValue),
                // The shape the sheet was seated with, not one the entry point implies:
                // the impression has to split the way everything read against it does.
                .presentation:   .string("guided"),
            ])),
            .track(.init(id: .paywallPricesLoaded, properties: [
                .entryPoint:     .string(entryPoint.rawValue),
                .presentation:   .string("guided"),
                .productCount: .int(3),
            ])),
        ])
    }

    @Test("the Home Screen shortcut loads the gift directly without reading Health or loading twice")
    func homeScreenGiftLoadsDirectly() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = PaywallFeature.State(entryPoint: .homeScreenGift, presentation: .guided)
        #expect(initial.showsGift)
        #expect(!initial.showsSpecialOffer)
        #expect(initial.chosenSpecies == nil)
        let store = TestStore(initialState: initial) { PaywallFeature() } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = SubscriptionProductInfo.mocksByPlan
            $0.priceLoadState = .loaded
        }
        await store.receive(\.entitlementResolved, .notSubscribed)
        await store.send(.onLoad)
        await store.finish()

        #expect(await recorder.commands == [
            .screen(.paywallGift),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint: .string("home_screen_gift"), .presentation: .string("guided"),
            ])),
            .track(.init(id: .paywallGiftShown, properties: [
                .entryPoint: .string("home_screen_gift"), .presentation: .string("guided"),
            ])),
            .track(.init(id: .paywallPricesLoaded, properties: [
                .entryPoint: .string("home_screen_gift"), .presentation: .string("guided"),
                .productCount: .int(3),
            ])),
        ])
    }

    @Test("closing a shortcut gift or its opened offer dismisses the presentation", arguments: [false, true])
    func homeScreenGiftCloses(openGift: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .homeScreenGift, presentation: .guided
        )) { PaywallFeature() } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        if openGift {
            await store.send(.giftOpenTapped) {
                $0.showsGift = false
                $0.showsSpecialOffer = true
            }
            await store.send(.specialOfferCloseTapped)
        } else {
            await store.send(.giftCloseTapped)
        }
        await store.receive(\.delegate.dismissed)
        await store.finish()

        let funnel: [AnalyticsParameterId: AnalyticsValue] = [
            .entryPoint: .string("home_screen_gift"), .presentation: .string("guided"),
        ]
        let expected: [AnalyticsCommand] = openGift ? [
            .track(.init(id: .paywallGiftOpened, properties: funnel)),
            .screen(.paywallSpecialOffer),
            .track(.init(id: .paywallSpecialOfferShown, properties: funnel.merging([
                .plan: .string("yearly"),
            ]) { own, _ in own })),
            .track(.init(id: .paywallSpecialOfferClosed, properties: funnel)),
        ] : [
            .track(.init(id: .paywallGiftClosed, properties: funnel)),
        ]
        #expect(await recorder.commands == expected)
    }

    @Test("a shortcut offer with a missing price can retry", arguments: [SubscriptionPlan.monthly, .yearlyDiscount])
    func homeScreenGiftMissingPricesCanRetry(missingPlan: SubscriptionPlan) async {
        let incomplete = SubscriptionProductInfo.mocks.filter { $0.plan != missingPlan }
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .homeScreenGift, presentation: .guided
        )) { PaywallFeature() } withDependencies: {
            $0.subscriptionService = StubSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.productsResponse(.success(incomplete))) {
            $0.productInfos = Dictionary(uniqueKeysWithValues: incomplete.map { ($0.plan, $0) })
            $0.priceLoadState = .failed
        }
        await store.send(.retryProductsTapped) { $0.priceLoadState = .loading }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = SubscriptionProductInfo.mocksByPlan
            $0.priceLoadState = .loaded
        }
        await store.finish()
        #expect(store.state.specialOffer != nil)
    }

    /// The locked-theme route builds the paywall sheet twice, so `.onLoad` arrives twice.
    /// Measured on 2.1.1 and 2.1.2 and in a real user's session: `paywall_viewed` and
    /// `$screen paywall` both land in pairs ~5ms apart on that route, while entering from
    /// Settings fires exactly once.
    ///
    /// Both halves of the cost are asserted, because they are different problems.
    /// `paywall_viewed` is the top of the only conversion funnel there is, and inflating it
    /// on *one* entry point skews the comparison between entry points rather than merely
    /// doubling a total. The second StoreKit fetch is just waste, but it is waste on the
    /// path a user takes while deciding to pay.
    @Test("a duplicated view delivers onLoad twice; the second is a no-op")
    func repeatedOnLoadDoesNotDoubleCountOrRefetch() async {
        let recorder = RecordingAnalyticsProvider()
        let service = StubSubscriptionService(current: .notSubscribed)
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .newTankGate)) {
            PaywallFeature()
        } withDependencies: {
            // `.onLoad` reads the last week of steps first. None here, so no week to show.
            $0.healthKitService = StubStepHistory()
            $0.date.now = Self.fixedNow
            $0.subscriptionService = service
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.weekRead, nil) { $0.hasReadWeek = true }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = SubscriptionProductInfo.mocksByPlan
            $0.priceLoadState = .loaded
        }
        await store.receive(\.entitlementResolved, .notSubscribed)

        // The duplicate: no state change, no effect, nothing recorded.
        await store.send(.onLoad)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:     .string("new_tank_gate"),
                .presentation:   .string("standard"),
            ])),
            .track(.init(id: .paywallPricesLoaded, properties: [
                .entryPoint:     .string("new_tank_gate"),
                .presentation:   .string("standard"),
                .productCount: .int(3),
            ])),
        ])
    }

    /// Which tank the person was on, not just which surface presented the sheet
    /// - so a paywall presentation can be grouped by how far into the product
    /// they are, and joined to that tank's own lifecycle on `tank_id`.
    ///
    /// On every step rather than the impression alone, because the question it
    /// answers is a rate. It rode `paywall_viewed` only at first, and a device
    /// log then showed the purchase arriving with no tank beside a view that had
    /// one - with person profiles off, nothing can put the two back together.
    ///
    /// Deliberately only those two, and now the *only* axis the funnel has:
    /// the gate refinements went with the freemium gates that carried them, so
    /// `theme`, `species_id`, `card` and `variant_id` no longer appear on a
    /// `paywall_*` event at all. Still no growth stage: the gate only goes up over
    /// no tank or a finished one, so it would be absent or the last stage every time.
    @Test("the tank in hand rides the whole funnel")
    func tankRidesTheWholeFunnel() async {
        @Shared(.currentTank) var currentTank: Tank?
        $currentTank.withLock { $0 = Self.octopusTank }

        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            // `.onLoad` reads the last week of steps first. None here, so no week to show.
            $0.healthKitService = StubStepHistory()
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(
                current: .notSubscribed,
                purchase: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.weekRead, nil) { $0.hasReadWeek = true }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = SubscriptionProductInfo.mocksByPlan
            $0.priceLoadState = .loaded
        }
        await store.receive(\.entitlementResolved, .notSubscribed)
        await store.send(.planSelected(.monthly)) { $0.selectedPlan = .monthly }
        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, .init(entitlement: Self.trialEntitlement))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .tankId:         .string("00000000-0000-0000-0000-0000000000AB"),
                .tankOrdinal:    .int(3),
                .entryPoint:     .string("launch_gate"),
                .presentation:   .string("standard"),
            ])),
            .track(.init(id: .paywallPricesLoaded, properties: [
                .tankId:         .string("00000000-0000-0000-0000-0000000000AB"),
                .tankOrdinal:    .int(3),
                .entryPoint:     .string("launch_gate"),
                .presentation:   .string("standard"),
                .productCount: .int(3),
            ])),
            .track(.init(id: .paywallPlanSelected, properties: [
                .plan:         .string("monthly"),
                .tankId:       .string("00000000-0000-0000-0000-0000000000AB"),
                .tankOrdinal:  .int(3),
                .entryPoint:   .string("launch_gate"),
                .presentation: .string("standard"),
            ])),
            .track(.init(id: .paywallSubscribeTapped, properties: [
                .plan:         .string("monthly"),
                .tankId:       .string("00000000-0000-0000-0000-0000000000AB"),
                .tankOrdinal:  .int(3),
                .entryPoint:   .string("launch_gate"),
                .presentation: .string("standard"),
            ])),
            .track(.init(id: .paywallPurchaseSucceeded, properties: [
                .plan:           .string("monthly"),
                .tankId:         .string("00000000-0000-0000-0000-0000000000AB"),
                .tankOrdinal:    .int(3),
                .entryPoint:     .string("launch_gate"),
                .presentation:   .string("standard"),
                .revenue:        .decimal(9.99),
                .currency:       .string("USD"),
            ])),
        ])
    }

    /// A dismissal is the outcome a purchase is weighed against, so a
    /// per-ordinal conversion rate needs the tank on it as much as on the
    /// purchase - otherwise it has sales to count and no abandonments to set
    /// against them.
    ///
    /// One route, and it is not this feature's. The ✕ is gone and a full-screen
    /// cover has no swipe-down, so a dismissal can only reach analytics through a
    /// presenter calling `dismissedCommand(state:)`. Both halves are asserted: the
    /// builder carries the tank, and nothing inside the sheet reports one.
    @Test("a dismissal carries the tank, from the presenter's builder")
    func dismissalCarriesTheTank() async {
        @Shared(.currentTank) var currentTank: Tank?
        $currentTank.withLock { $0 = Self.octopusTank }

        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.finish()
        let dismissed = AnalyticsCommand.track(.init(id: .paywallDismissed, properties: [
            .tankId:       .string("00000000-0000-0000-0000-0000000000AB"),
            .tankOrdinal:  .int(3),
            .entryPoint:   .string("launch_gate"),
            .presentation: .string("standard"),
        ]))
        let recorded = await recorder.commands
        #expect(recorded == [])
        #expect(PaywallFeature.dismissedCommand(state: store.state) == dismissed)
    }

    /// Which shape the sheet took, on every step. It rode the old benefit rows'
    /// `paywall_benefit_viewed` alone at first, and a device log showed what that left: the
    /// depth profile could be split by presentation while the impression, the plan pick, the
    /// purchase and the dismissal it is weighed against could not. The guided flow and the
    /// standard sheet are different sales, so a conversion rate summed across them hides
    /// whichever is the weaker.
    ///
    /// Both shapes on ONE entry point, because the entry point is exactly what must not be
    /// needed to tell them apart. Each entry point opens a single shape today, but that is
    /// which call site passes `.guided` - wiring, not something an event can lean on.
    @Test("the presentation rides the whole funnel, the dismissal included",
          arguments: [PaywallFeature.Presentation.standard, .guided])
    func presentationRidesTheWholeFunnel(presentation: PaywallFeature.Presentation) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .launchGate,
            presentation: presentation
        )) {
            PaywallFeature()
        } withDependencies: {
            // `.onLoad` reads the last week of steps first. None here, so no week to show.
            $0.healthKitService = StubStepHistory()
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(
                current: .notSubscribed,
                purchase: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.receive(\.productsResponse.success)
        await store.receive(\.entitlementResolved)
        await store.send(.planSelected(.monthly))
        await store.send(.subscribeTapped)
        await store.receive(\.purchaseComplete.success)
        await store.receive(\.delegate.subscribed)

        await store.finish()
        let expected = AnalyticsValue.string(presentation.rawValue)
        let recorded = await recorder.commands
        let tracked = recorded.compactMap { command -> AnalyticsEvent? in
            guard case let .track(event) = command else { return nil }
            return event
        }
        #expect(tracked.map(\.id) == [
            .paywallViewed, .paywallPricesLoaded, .paywallPlanSelected, .paywallSubscribeTapped, .paywallPurchaseSucceeded,
        ])
        for event in tracked {
            #expect(
                event.properties[.presentation] == expected,
                "\(event.id.rawValue) should carry the shape it was shown in"
            )
        }
        // And the dismissal the sheet never sees, which presenters build from the same place.
        #expect(PaywallFeature.dismissedCommand(state: store.state) == .track(.init(
            id: .paywallDismissed,
            properties: [.entryPoint: .string("launch_gate"), .presentation: expected]
        )))
    }

    /// Where the reader told the onboarding tour they heard about Pixfin, on every step of the
    /// funnel and on the dismissal: the only per-reader channel data there is, since nothing
    /// else can join a sale to the TikTok video or the friend that brought the reader in, with
    /// person profiles off.
    ///
    /// On a gate the tour does not open, because where somebody heard about the app does not
    /// change when their trial lapses - which is how a channel is credited with the readers who
    /// buy at a later gate. The absent half is every other test in this suite: the tour's
    /// answers are cleared for each, and each asserts an exact payload with no source in it.
    @Test("where the reader heard about Pixfin rides the whole funnel, the dismissal included")
    func acquisitionSourceRidesTheWholeFunnel() async {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0.source = .tiktok }

        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)) {
            PaywallFeature()
        } withDependencies: {
            // `.onLoad` reads the last week of steps first. None here, so no week to show.
            $0.healthKitService = StubStepHistory()
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(
                current: .notSubscribed,
                purchase: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.receive(\.productsResponse.success)
        await store.receive(\.entitlementResolved)
        await store.send(.planSelected(.monthly))
        await store.send(.subscribeTapped)
        await store.receive(\.purchaseComplete.success)
        await store.receive(\.delegate.subscribed)

        await store.finish()
        let recorded = await recorder.commands
        let tracked = recorded.compactMap { command -> AnalyticsEvent? in
            guard case let .track(event) = command else { return nil }
            return event
        }
        #expect(tracked.map(\.id) == [
            .paywallViewed, .paywallPricesLoaded, .paywallPlanSelected, .paywallSubscribeTapped, .paywallPurchaseSucceeded,
        ])
        for event in tracked {
            #expect(
                event.properties[.acquisitionSource] == .string("tiktok"),
                "\(event.id.rawValue) should carry where the reader heard about Pixfin"
            )
        }
        #expect(PaywallFeature.dismissedCommand(state: store.state) == .track(.init(
            id: .paywallDismissed,
            properties: [
                .entryPoint:        .string("launch_gate"),
                .presentation:      .string("guided"),
                .acquisitionSource: .string("tiktok"),
            ]
        )))
    }

    @Test("onLoad keys each plan's StoreKit-localized price into state (non-USD currency threads through verbatim)")
    func onLoadThreadsLocalizedCurrency() async {
        let euroPrices = Self.euroProducts
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            // `.onLoad` reads the last week of steps first. None here, so no week to show.
            $0.healthKitService = StubStepHistory()
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed, productInfos: euroPrices)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.weekRead, nil) { $0.hasReadWeek = true }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = [
                .monthly: euroPrices[0],
                .yearly:  euroPrices[1],
            ]
            $0.priceLoadState = .loaded
        }
        await store.receive(\.entitlementResolved, .notSubscribed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:     .string("launch_gate"),
                .presentation:   .string("standard"),
            ])),
            .track(.init(id: .paywallPricesLoaded, properties: [
                .entryPoint:     .string("launch_gate"),
                .presentation:   .string("standard"),
                .productCount: .int(2),
            ])),
        ])
    }

    @Test("onLoad with a products-load failure flags .failed (drives the retry control); entitlement still resolves")
    func onLoadProductsFailureFlagsFailed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            // `.onLoad` reads the last week of steps first. None here, so no week to show.
            $0.healthKitService = StubStepHistory()
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed, productsError: StubError.boom)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.weekRead, nil) { $0.hasReadWeek = true }
        await store.receive(\.productsResponse.failure) {
            $0.priceLoadState = .failed   // productInfos stays empty → skeleton + retry
        }
        await store.receive(\.entitlementResolved, .notSubscribed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:     .string("launch_gate"),
                .presentation:   .string("standard"),
            ])),
            .track(.init(
                id: .paywallPricesLoadFailed,
                properties: [
                    .entryPoint: .string("launch_gate"), .presentation: .string("standard"),
                    .failureReason: .string("request_failed"), .errorCode: .string("unknown"),
                    .errorDomain: .string((StubError.boom as NSError).domain),
                    .errorNumber: .int((StubError.boom as NSError).code),
                ]
            )),
        ])
    }

    @Test("an empty products result is treated as a soft failure (offers retry rather than stranding skeletons)")
    func emptyProductsResultFlagsFailed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            // `.onLoad` reads the last week of steps first. None here, so no week to show.
            $0.healthKitService = StubStepHistory()
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed, productInfos: [])
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.weekRead, nil) { $0.hasReadWeek = true }
        await store.receive(\.productsResponse.success) {
            $0.priceLoadState = .failed   // empty success → failed, productInfos stays empty
        }
        await store.receive(\.entitlementResolved, .notSubscribed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:     .string("launch_gate"),
                .presentation:   .string("standard"),
            ])),
            .track(.init(
                id: .paywallPricesLoadFailed,
                properties: [
                    .entryPoint: .string("launch_gate"), .presentation: .string("standard"),
                    .failureReason: .string("no_products"), .productCount: .int(0),
                ]
            )),
        ])
    }

    @Test("a product request error is distinguished from a missing-product response")
    func productRequestErrorHasADifferentReasonFromMissingProducts() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)) {
            PaywallFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        let offlineError = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
        await store.send(.productsResponse(.failure(offlineError))) {
            $0.priceLoadState = .failed
        }
        await store.finish()
        #expect(await recorder.commands == [.track(.init(id: .paywallPricesLoadFailed, properties: [
            .entryPoint: .string("new_tank_gate"), .presentation: .string("guided"),
            .failureReason: .string("request_failed"), .errorCode: .string("unknown"),
            .errorDomain: .string(NSURLErrorDomain), .errorNumber: .int(NSURLErrorNotConnectedToInternet),
        ]))])
    }

    @Test("retryProductsTapped after a failure re-fetches and populates prices; tracks the retry")
    func retryReloadsPricesAfterFailure() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .launchGate)
        initial.priceLoadState = .failed
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.retryProductsTapped) {
            $0.priceLoadState = .loading
        }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = SubscriptionProductInfo.mocksByPlan
            $0.priceLoadState = .loaded
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallPricesRetryTapped,
                properties: [.entryPoint: .string("launch_gate"), .presentation: .string("standard")]
            )),
            .track(.init(id: .paywallPricesLoaded, properties: [
                .entryPoint: .string("launch_gate"), .presentation: .string("standard"),
                .productCount: .int(3),
            ])),
        ])
    }

    @Test("retryProductsTapped is a no-op unless prices are in the failed state")
    func retryIgnoredWhenNotFailed() async {
        let recorder = RecordingAnalyticsProvider()
        // Default state is .loading, not .failed — retry should do nothing.
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.retryProductsTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Subscribe flow

    /// A successful trial purchase immediately hands the entitlement back to the presenter.
    @Test("subscribeTapped → success with premium entitlement: emits delegate(.subscribed)")
    func subscribeSuccessEmitsDelegate() async throws {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(
                purchase: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, .init(entitlement: Self.trialEntitlement))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallSubscribeTapped,
                properties: [
                    .plan:         .string("yearly"),
                    .entryPoint:   .string("launch_gate"),
                    .presentation: .string("standard"),
                ]
            )),
            .track(.init(
                id: .paywallPurchaseSucceeded,
                properties: [
                    .plan:           .string("yearly"),
                    .entryPoint:     .string("launch_gate"),
                    .presentation:   .string("standard"),
                ]
            )),
        ])
    }

    @Test("a purchase with loaded prices reports revenue in the buyer's own currency")
    func subscribeSuccessReportsRevenue() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .launchGate)
        // Eurozone prices, so the assertion would fail if anything hardcoded a
        // USD figure or parsed the localized "34,99 €" string back to a number.
        initial.productInfos = Dictionary(
            Self.euroProducts.map { ($0.plan, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(
                purchase: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.subscribeTapped)
        await store.receive(\.purchaseComplete.success)
        await store.finish()

        #expect(await recorder.commands.contains(.track(.init(
            id: .paywallPurchaseSucceeded,
            properties: [
                .plan:           .string("yearly"),
                .entryPoint:     .string("launch_gate"),
                .presentation:   .string("standard"),
                .revenue:        .decimal(34.99),
                .currency:       .string("EUR"),
            ]
        ))))
    }

    @Test("subscribeTapped → success with non-premium entitlement: no delegate fires")
    func subscribeSuccessNonPremiumDoesNotFireDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .success(.notSubscribed)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallSubscribeTapped,
                properties: [.plan: .string("yearly"), .entryPoint: .string("launch_gate"), .presentation: .string("standard")]
            )),
            .track(.init(
                id: .paywallPurchaseSucceeded,
                // No `is_premium`, and this test is exactly why it was dropped: it is
                // the one state in which the flag was not constant - a success whose
                // derived entitlement is not premium - and the signal that matters
                // there is the withheld `delegate(.subscribed)` asserted above, not a
                // flag on the event that fired anyway.
                properties: [.plan: .string("yearly"), .entryPoint: .string("launch_gate"), .presentation: .string("standard")]
            )),
        ])
    }

    /// With no prices loaded the special offer cannot be drawn, so a cancel gets the plain
    /// message. (With them, every cancel opens the offer instead - see the special offer's
    /// tests below.)
    @Test("subscribeTapped → cancelled with no prices loaded: plain cancellation message, no delegate")
    func subscribeCancelledShowsMessage() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .launchGate)
        initial.selectedPlan = .monthly
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .failure(SubscriptionError.cancelled)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
            $0.errorMessage = .purchaseCancelled
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallSubscribeTapped,
                properties: [.plan: .string("monthly"), .entryPoint: .string("launch_gate"), .presentation: .string("standard")]
            )),
            .track(.init(
                id: .paywallPurchaseCancelled,
                properties: [.plan: .string("monthly"), .entryPoint: .string("launch_gate"), .presentation: .string("standard")]
            )),
        ])
    }

    @Test("subscribeTapped → generic failure: shows purchase-failed message")
    func subscribeFailureShowsErrorMessage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .failure(StubError.boom)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
            $0.errorMessage = .purchaseFailed
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallSubscribeTapped,
                properties: [.plan: .string("yearly"), .entryPoint: .string("launch_gate"), .presentation: .string("standard")]
            )),
            .track(.init(
                id: .paywallPurchaseFailed,
                properties: [
                    .plan:         .string("yearly"),
                    .entryPoint:   .string("launch_gate"),
                    .presentation: .string("standard"),
                    // A throw from outside our own error type, which is the bucket the code
                    // exists to keep finite: anything at all can reach a purchase path, and
                    // one unbounded column is what a `localizedDescription` would give.
                    .errorCode:    .string("unknown"),
                ]
            )),
        ])
    }

    /// The companion to the test above, and the one that proves `error_code` is DERIVED from
    /// the failure rather than pinned to a constant: an unrecognised throw and one of our own
    /// cases have to come out differently, or the property says nothing about which failure
    /// happened. The restore branch's own suite has the same shape.
    @Test("subscribeTapped → a known failure carries its own error_code, not the unknown bucket")
    func subscribeKnownFailureCarriesItsCode() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .failure(SubscriptionError.productNotFound)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.subscribeTapped)
        await store.receive(\.purchaseComplete.failure)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallSubscribeTapped,
                properties: [.plan: .string("yearly"), .entryPoint: .string("launch_gate"), .presentation: .string("standard")]
            )),
            .track(.init(
                id: .paywallPurchaseFailed,
                properties: [
                    .plan:         .string("yearly"),
                    .entryPoint:   .string("launch_gate"),
                    .presentation: .string("standard"),
                    .errorCode:    .string("product_not_found"),
                ]
            )),
        ])
    }

    @Test("subscribeTapped → pending (Ask to Buy / deferred): dismisses the paywall, tracks pending NOT failed, no subscribed delegate")
    func subscribePendingDismissesPaywall() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .failure(SubscriptionError.pending)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        // Deferred ≠ failed and isn't actionable on the paywall: the request
        // resolves later via the service's updates listener (premium granted
        // app-wide on approval), so we close the sheet rather than leaving the
        // user on it. No `errorMessage`, no `.subscribed` delegate.
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
        }
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallSubscribeTapped,
                properties: [.plan: .string("yearly"), .entryPoint: .string("launch_gate"), .presentation: .string("standard")]
            )),
            .track(.init(
                id: .paywallPurchasePending,
                properties: [.plan: .string("yearly"), .entryPoint: .string("launch_gate"), .presentation: .string("standard")]
            )),
        ])
    }

    @Test("subscribeTapped is a no-op while another request is in flight")
    func subscribeIgnoredWhileLoading() async {
        let recorder = RecordingAnalyticsProvider()
        var state = PaywallFeature.State(entryPoint: .launchGate)
        state.isLoading = true
        let store = TestStore(initialState: state) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped)

        await store.finish()
        let recorded = await recorder.commands
        // No-op'd taps are not tracked — guarded on pre-base isLoading/isRestoring.
        #expect(recorded == [])
    }

    // MARK: - Restore flow

    @Test("restoreTapped → premium entitlement: emits delegate(.subscribed)")
    func restoreWithActiveSubscription() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                restore: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        await store.receive(\.restoreComplete.success) {
            $0.isRestoring = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, .init(entitlement: Self.trialEntitlement))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRestoreTapped, properties: [.entryPoint: .string("launch_gate"), .presentation: .string("standard")])),
            .track(.init(id: .paywallRestoreSucceeded, properties: [.entryPoint: .string("launch_gate"), .presentation: .string("standard")])),
        ])
    }

    @Test("restoreTapped → non-premium: shows nothing-to-restore message")
    func restoreWithNothingShowsMessage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                restore: .success(.notSubscribed)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        await store.receive(\.restoreComplete.success) {
            $0.isRestoring = false
            $0.restoreMessage = .nothingToRestore
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRestoreTapped, properties: [.entryPoint: .string("launch_gate"), .presentation: .string("standard")])),
            .track(.init(id: .paywallRestoreEmpty, properties: [.entryPoint: .string("launch_gate"), .presentation: .string("standard")])),
        ])
    }

    @Test("restoreTapped → failure: shows restore-failed message")
    func restoreFailureShowsErrorMessage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                restore: .failure(StubError.boom)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        await store.receive(\.restoreComplete.failure) {
            $0.isRestoring = false
            $0.errorMessage = .restoreFailed
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRestoreTapped, properties: [.entryPoint: .string("launch_gate"), .presentation: .string("standard")])),
            .track(.init(
                id: .paywallRestoreFailed,
                properties: [
                    .entryPoint:   .string("launch_gate"),
                    .presentation: .string("standard"),
                    .errorCode:    .string("unknown"),
                ]
            )),
        ])
    }

    @Test("restoreTapped → cancelled: says nothing and tracks cancelled, not failed")
    func restoreCancelledSaysNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            // What a dismissed App Store sign-in sheet actually produces:
            // `AppStore.sync()` throws `StoreKitError.userCancelled`, which the
            // live service maps to `.cancelled`.
            $0.subscriptionService = StubSubscriptionService(
                restore: .failure(SubscriptionError.cancelled)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        // `errorMessage` stays nil, and exhaustive matching is what asserts it:
        // this used to set `.purchaseCancelled`, telling the user a purchase they
        // never started had been cancelled.
        await store.receive(\.restoreComplete.failure) {
            $0.isRestoring = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRestoreTapped, properties: [.entryPoint: .string("launch_gate"), .presentation: .string("standard")])),
            // No `error_code`: on a cancel it could only repeat the event id.
            .track(.init(id: .paywallRestoreCancelled, properties: [.entryPoint: .string("launch_gate"), .presentation: .string("standard")])),
        ])
    }

    // MARK: - Redeem a code

    @Test("redeemCodeTapped asks for Apple's sheet and clears stale messages; tracks the funnel, with no step on the standard sheet")
    func redeemCodeTappedPresentsSheet() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .launchGate)
        initial.errorMessage = .purchaseCancelled
        initial.restoreMessage = .nothingToRestore
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            // Opening the sheet reads nothing - the read waits for it to close.
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.redeemCodeTapped) {
            $0.isPresentingRedeemCode = true
            $0.errorMessage = nil
            $0.restoreMessage = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRedeemCodeTapped, properties: [
                .entryPoint:   .string("launch_gate"),
                .presentation: .string("standard"),
            ])),
        ])
    }

    /// The guided flow draws the link twice - under Continue on the carousel, and in the plans
    /// page's small print - and `step` is the only thing that says which was used.
    @Test(
        "redeemCodeTapped on the guided flow carries the page it was tapped on",
        arguments: [PaywallFeature.GuidedStep.value, .plans]
    )
    func redeemCodeTappedOnGuidedFlowCarriesStep(step: PaywallFeature.GuidedStep) async {
        let recorder = RecordingAnalyticsProvider()
        // The new-tank gate, the one flow that draws all three.
        var initial = PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)
        initial.step = step
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.redeemCodeTapped) {
            $0.isPresentingRedeemCode = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRedeemCodeTapped, properties: [
                .entryPoint:   .string("new_tank_gate"),
                .presentation: .string("guided"),
                .step:         .string(step.rawValue),
            ])),
        ])
    }

    @Test("redeemCodeTapped while a restore is in flight is a no-op and is not tracked")
    func redeemCodeTappedDuringRestoreIsNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .launchGate)
        initial.isRestoring = true
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Apple's redemption sheet over its sign-in sheet would be two StoreKit flows at once.
        await store.send(.redeemCodeTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("the sheet closing with a code redeemed: one read finds premium, the paywall closes as for a purchase; tracks succeeded")
    func redeemCodeDismissedPremiumClosesPaywall() async {
        let recorder = RecordingAnalyticsProvider()
        let service = SequencedEntitlementService(entitlements: [.lifetime])
        var initial = PaywallFeature.State(entryPoint: .launchGate)
        initial.isPresentingRedeemCode = true
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = service
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            // No clock: a premium first read must not wait for anything, and the
            // unimplemented default fails the test if it does.
        }

        await store.send(.redeemCodeDismissed) {
            $0.isPresentingRedeemCode = false
        }
        await store.receive(\.redeemCodeResolved, .lifetime) {
            $0.entitlement = .lifetime
        }
        await store.receive(\.delegate.subscribed, .init(entitlement: .lifetime))

        await store.finish()
        #expect(service.reads.value == 1)
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRedeemCodeSucceeded, properties: [
                .entryPoint:   .string("launch_gate"),
                .presentation: .string("standard"),
            ])),
        ])
    }

    /// The transaction reaches the listener rather than this sheet, so a first read can
    /// beat it. The second read is what keeps someone who just redeemed a code from being
    /// left on the prices.
    @Test("a first read that beats the transaction listener is caught by the second one")
    func redeemCodeDismissedPremiumOnSecondRead() async {
        let recorder = RecordingAnalyticsProvider()
        let service = SequencedEntitlementService(entitlements: [.notSubscribed, Self.trialEntitlement])
        var initial = PaywallFeature.State(entryPoint: .launchGate)
        initial.isPresentingRedeemCode = true
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = service
            $0.continuousClock = ImmediateClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.redeemCodeDismissed) {
            $0.isPresentingRedeemCode = false
        }
        await store.receive(\.redeemCodeResolved, Self.trialEntitlement) {
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, .init(entitlement: Self.trialEntitlement))

        await store.finish()
        #expect(service.reads.value == 2)
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRedeemCodeSucceeded, properties: [
                .entryPoint:   .string("launch_gate"),
                .presentation: .string("standard"),
            ])),
        ])
    }

    @Test("the sheet closing without a code: two reads, the paywall stays, nothing is tracked")
    func redeemCodeDismissedWithoutCodeKeepsPaywall() async {
        let recorder = RecordingAnalyticsProvider()
        let service = SequencedEntitlementService(entitlements: [.notSubscribed])
        var initial = PaywallFeature.State(entryPoint: .launchGate)
        initial.isPresentingRedeemCode = true
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = service
            $0.continuousClock = ImmediateClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.redeemCodeDismissed) {
            $0.isPresentingRedeemCode = false
        }
        // No delegate: the person is still free, and closing the sheet is theirs to do.
        await store.receive(\.redeemCodeResolved, .notSubscribed)

        await store.finish()
        // Exactly one re-read, never a poll.
        #expect(service.reads.value == 2)
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("redeemCodeDismissed with no sheet asked for is a no-op and reads nothing")
    func redeemCodeDismissedWithoutSheetIsNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.redeemCodeDismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Legal screens

    @Test("termsTapped pushes the in-app Terms web view; tracks tap")
    func termsTappedPushesTermsDocument() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.termsTapped) {
            $0.legalDocument = .terms
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .paywallTermsTapped))])
    }

    @Test("privacyTapped pushes the in-app Privacy web view; tracks tap")
    func privacyTappedPushesPrivacyDocument() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.privacyTapped) {
            $0.legalDocument = .privacy
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .paywallPrivacyTapped))])
    }

    /// The special offer is laid over the paywall's pages with a navigation stack of its own,
    /// so a Terms or Privacy tap made on it is pushed there, where it can be seen - never on the
    /// pages' stack under it, where it would be waiting once the offer closed. Closing the offer
    /// drops whatever was pushed on it.
    @Test("Terms and Privacy tapped over the special offer push on the offer's stack; closing it drops them")
    func legalLinksOverTheOfferPushOnItsOwnStack() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .launchGate)
        initial.showsSpecialOffer = true
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.termsTapped) { $0.offerLegalDocument = .terms }
        await store.send(.binding(.set(\.offerLegalDocument, nil))) { $0.offerLegalDocument = nil }
        await store.send(.privacyTapped) { $0.offerLegalDocument = .privacy }
        await store.send(.specialOfferCloseTapped) {
            $0.showsSpecialOffer = false
            $0.offerLegalDocument = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallTermsTapped)),
            .track(.init(id: .paywallPrivacyTapped)),
            .track(.init(id: .paywallSpecialOfferClosed, properties: [.entryPoint: Self.entryPoint, .presentation: Self.standard])),
            .screen(.paywall),
        ])
    }

    /// The line beside the prices page's purchase button says what the plan picked costs: the
    /// free trial and the year's price while the Apple ID can still start it, what the year
    /// renews at once it cannot, the month's price on the monthly plan - and nothing before
    /// StoreKit has priced the plan.
    @Test("renewalTerms follows the plan picked and the trial's eligibility; nil until priced")
    func renewalTermsFollowThePlanAndTheTrial() {
        var state = PaywallFeature.State(entryPoint: .launchGate)
        #expect(state.renewalTerms == nil)

        state.productInfos = [
            .yearly: SubscriptionProductInfo(plan: .yearly, displayPrice: "34,99 €", price: 34.99, currencyCode: "EUR", freeTrialDuration: .init(day: 14)),
            .monthly: SubscriptionProductInfo(plan: .monthly, displayPrice: "5,99 €", price: 5.99, currencyCode: "EUR"),
        ]
        #expect(state.renewalTerms == .yearlyTrial("34,99 €"))

        state.productInfos[.yearly] = state.productInfos[.yearly]?.withoutFreeTrial()
        #expect(state.renewalTerms == .yearly("34,99 €"))

        state.selectedPlan = .monthly
        #expect(state.renewalTerms == .monthly("5,99 €"))
    }

    @Test("system back from a legal screen clears legalDocument via binding; does not track")
    func legalDocumentBindingClears() async {
        let recorder = RecordingAnalyticsProvider()
        var state = PaywallFeature.State(entryPoint: .launchGate)
        state.legalDocument = .terms
        let store = TestStore(initialState: state) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.binding(.set(\.legalDocument, nil))) {
            $0.legalDocument = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Feedback hygiene — error/restore messages clear on a new attempt

    @Test("subscribeTapped clears prior error and restore messages")
    func subscribeClearsPriorMessages() async {
        let recorder = RecordingAnalyticsProvider()
        var state = PaywallFeature.State(entryPoint: .launchGate)
        // Any case will do — the point is that both are non-nil going in and
        // cleared on the new attempt, not which message was showing.
        state.errorMessage = .purchaseFailed
        state.restoreMessage = .nothingToRestore
        let store = TestStore(initialState: state) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(
                purchase: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
            $0.errorMessage = nil
            $0.restoreMessage = nil
        }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, .init(entitlement: Self.trialEntitlement))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallSubscribeTapped,
                properties: [.plan: .string("yearly"), .entryPoint: .string("launch_gate"), .presentation: .string("standard")]
            )),
            .track(.init(
                id: .paywallPurchaseSucceeded,
                properties: [.plan: .string("yearly"), .entryPoint: .string("launch_gate"), .presentation: .string("standard")]
            )),
        ])
    }
}

// MARK: - Stub services

// MARK: - Guided flow

extension PaywallFeatureTests {

    /// A guided presentation with its prices loaded. The launch gate by default, which opens on
    /// the showcase; the new-tank gate is the one that opens on the carousel.
    private static func guided(
        entryPoint: PaywallEntryPoint = .launchGate,
        trialAvailable: Bool = true
    ) -> PaywallFeature.State {
        var state = PaywallFeature.State(entryPoint: entryPoint, presentation: .guided)
        state.productInfos = SubscriptionProductInfo.mocksByPlan
        if !trialAvailable {
            state.productInfos[.yearly] = SubscriptionProductInfo.mocksByPlan[.yearly]?.withoutFreeTrial()
        }
        state.priceLoadState = .loaded
        return state
    }

    @Test("the standard presentation ignores the guided flow's actions")
    func standardIgnoresGuidedActions() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(store.state.presentation == .standard)
        let step = store.state.step

        await store.send(.nextTapped)
        await store.send(.backTapped)
        #expect(store.state.step == step)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// Continue is untracked on purpose: the arrival it causes reports through
    /// `stepAppeared`, the same as the back arrow's, so every arrival is one number. So is the
    /// showcase's "Try for $0.00", which moves on and buys nothing - the unimplemented
    /// subscription and notification services are what say it touches no purchase and queues
    /// no reminder.
    ///
    /// Run with and without a trial on offer, because the reminder page is drawn only while
    /// the trial can be started: with one, the showcase leads to it, and the flow's Continue
    /// stops there, since that page moves on by its own button; without one, the showcase leads
    /// straight to the prices. On the new-tank gate, whose flow is the longest: it opens on the
    /// carousel.
    @Test("guided: Continue walks the pages, then stops, with the reminder only while the trial is on offer", arguments: [true, false])
    func guidedContinueWalksThePages(trialAvailable: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.guided(entryPoint: .newTankGate, trialAvailable: trialAvailable)) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped) { $0.step = .showcase }
        if trialAvailable {
            await store.send(.nextTapped) {
                $0.step = .reminder
                $0.reminderTrialEnd = Self.reminderTrialEnd
                $0.reminderLead = .twoDays
            }
        } else {
            await store.send(.nextTapped) { $0.step = .plans }
        }
        await store.send(.nextTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// The carousel leads only on the new-tank gate, the showcase is on every guided flow, the
    /// reminder follows it while the free trial can be started - until StoreKit says otherwise,
    /// as the showcase's own promise of the trial is - and the prices end it, the standard
    /// sheet's only page. The walk page stood before the showcase until it was folded into it.
    @Test("the flow is the showcase, the reminder while the trial is on offer, and the prices, after the carousel on the new-tank gate")
    func guidedStepsAreTheShowcaseTheReminderAndThePrices() {
        var state = PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)
        // Nothing fetched yet.
        #expect(state.guidedSteps == [.value, .showcase, .reminder, .plans])

        state.productInfos = SubscriptionProductInfo.mocksByPlan
        #expect(state.guidedSteps == [.value, .showcase, .reminder, .plans])
        #expect(state.nextGuidedStep == .showcase, "the carousel's Continue leads to the showcase")
        state.step = .showcase
        #expect(state.nextGuidedStep == .reminder, "the showcase leads to the reminder")
        state.step = .reminder
        #expect(state.nextGuidedStep == .plans, "the reminder leads to the prices")
        state.step = .plans
        #expect(state.nextGuidedStep == nil, "the prices are the last page")

        state.step = .value
        state.productInfos[.yearly] = SubscriptionProductInfo.mocksByPlan[.yearly]?.withoutFreeTrial()
        #expect(state.guidedSteps == [.value, .showcase, .plans])
        // A reader already on the reminder when StoreKit says there is no trial left is not
        // stranded there: the page stays in the flow while it is in front.
        state.step = .reminder
        #expect(state.guidedSteps == [.value, .showcase, .reminder, .plans])
        #expect(state.nextGuidedStep == .plans)

        #expect(PaywallFeature.State(entryPoint: .launchGate, presentation: .guided).guidedSteps == [.showcase, .reminder, .plans])
        #expect(PaywallFeature.State(entryPoint: .launchGate).guidedSteps == [.plans])
    }

    /// StoreKit's answer changes nothing about the pages: a reader standing on the prices stays
    /// there.
    @Test("a used-up trial leaves the reader where they are")
    func usedTrialChangesThePricesWords() async throws {
        let jellyfish = try #require(CreatureCarouselRoster.species(id: "jellyfish"))
        var initial = PaywallFeature.State(
            entryPoint: .onboardingCompleted,
            presentation: .guided,
            companion: .init(species: jellyfish, journeyID: CreatureCarouselRoster.journeyID(of: "jellyfish"), name: "Pip")
        )
        #expect(initial.step == .showcase, "the tour's paywall opens on the reader's plan")
        initial.step = .plans

        let recorder = RecordingAnalyticsProvider()
        let usedTrial = SubscriptionProductInfo.mocks.map { $0.withoutFreeTrial() }
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.productsResponse(.success(usedTrial))) {
            $0.productInfos = Dictionary(usedTrial.map { ($0.plan, $0) }, uniquingKeysWith: { first, _ in first })
            $0.priceLoadState = .loaded
        }
        #expect(store.state.guidedSteps == [.showcase, .plans])
        #expect(store.state.step == .plans)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .paywallPricesLoaded, properties: [
                .entryPoint: .string("onboarding_completed"), .presentation: .string("guided"),
                .chosenSpeciesId: .string("jellyfish"),
                .productCount: .int(3),
            ])),
        ])
    }

    /// On the new-tank gate's carousel a used-up trial changes nothing the reader can see yet:
    /// the showcase still follows the carousel.
    @Test("a used-up trial reported while the reader is on the carousel leaves them there")
    func usedTrialOnTheCarouselLeavesTheReaderThere() async {
        let usedTrial = SubscriptionProductInfo.mocks.map { $0.withoutFreeTrial() }
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.productsResponse(.success(usedTrial))) {
            $0.productInfos = Dictionary(usedTrial.map { ($0.plan, $0) }, uniquingKeysWith: { first, _ in first })
            $0.priceLoadState = .loaded
        }
        #expect(store.state.step == .value)
        #expect(store.state.nextGuidedStep == .showcase)

        await store.finish()
    }

    /// The analytics `step` names are the enum's raw values, so they are frozen: the carousel
    /// keeps the `value` it reported under before it was a carousel, and the retired pages'
    /// names stay retired - the old trial timeline's `trial`, the free trial's offer and
    /// reminder, which sat before the prices in the 3.0.0 TestFlight builds, and the walk page's
    /// `walk`, folded into the showcase.
    @Test("the pages report under names of their own; the retired pages' names stay retired")
    func guidedStepNames() {
        #expect(PaywallFeature.GuidedStep.allCases.map(\.rawValue) == ["value", "showcase", "reminder", "plans"])
        for retired in ["trial", "trial_offer", "trial_reminder", "walk"] {
            #expect(PaywallFeature.GuidedStep(rawValue: retired) == nil, "\(retired)")
        }
    }

    @Test("stepAppeared reports the page with the entry point and changes nothing")
    func stepAppearedTracksArrival() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.guided()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepAppeared(.plans))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallStepViewed, properties: [
                .step:         .string("plans"),
                .direction:    .string("forward"),
                .entryPoint:   Self.entryPoint,
                // Constant on this event in practice - only the guided flow has steps - and
                // carried anyway: a reader should not need to know that to read it.
                .presentation: .string("guided"),
            ])),
        ])
    }

    /// The back arrow returns to the page before - every page but the first has one - and the arrival it causes says it came from ahead: a return to a page already
    /// counted is not a new stage of the funnel, and a drop-off curve reads the forward arrivals.
    /// The tap itself is untracked, as Continue is.
    @Test("back returns to the page before, and the arrival says which way the reader went")
    func backTappedReturnsToThePageBefore() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.guided(entryPoint: .newTankGate)
        initial.step = .showcase
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.backTapped) {
            $0.moveDirection = .back
            $0.step = .value
        }
        await store.send(.stepAppeared(.value))
        // Nothing behind the first page: the arrow is not drawn there, and a tap that got
        // through would change nothing.
        await store.send(.backTapped)
        await store.send(.nextTapped) {
            $0.moveDirection = .forward
            $0.step = .showcase
        }
        await store.send(.stepAppeared(.showcase))

        await store.finish()
        let arrival = { (step: String, direction: String) in
            AnalyticsCommand.track(.init(id: .paywallStepViewed, properties: [
                .step:         .string(step),
                .direction:    .string(direction),
                .entryPoint:   .string("new_tank_gate"),
                .presentation: .string("guided"),
            ]))
        }
        #expect(await recorder.commands == [arrival("value", "back"), arrival("showcase", "forward")])
    }

    /// The prices go back to the page before them: the showcase for an Apple ID with no free
    /// trial left, the reminder otherwise (below). The arrival says it came from ahead.
    @Test("without a trial on offer, the prices go back to the showcase")
    func pricesGoBackToTheShowcase() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.guided(entryPoint: .launchGate, trialAvailable: false)
        initial.step = .plans
        #expect(initial.previousGuidedStep == .showcase)
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.backTapped) {
            $0.moveDirection = .back
            $0.step = .showcase
        }
        await store.send(.stepAppeared(.showcase))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .paywallStepViewed, properties: [
                .step:         .string("showcase"),
                .direction:    .string("back"),
                .entryPoint:   .string("launch_gate"),
                .presentation: .string("guided"),
            ])),
        ])
    }

    /// Whichever page a flow opens on has nothing behind it - the showcase on the launch gate
    /// and on the tour's paywall, the carousel on the new-tank gate. Every later page has the
    /// page before it, the prices included.
    @Test("the first page has no page before it, and every later page has one")
    func firstPageHasNothingBehindIt() throws {
        let gate = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        #expect(gate.step == .showcase)
        #expect(gate.previousGuidedStep == nil)

        var newTank = PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)
        #expect(newTank.step == .value)
        #expect(newTank.previousGuidedStep == nil)
        newTank.step = .showcase
        #expect(newTank.previousGuidedStep == .value)
        newTank.step = .reminder
        #expect(newTank.previousGuidedStep == .showcase)
        newTank.step = .plans
        #expect(newTank.previousGuidedStep == .reminder)

        let jellyfish = try #require(CreatureCarouselRoster.species(id: "jellyfish"))
        var tour = PaywallFeature.State(
            entryPoint: .onboardingCompleted,
            presentation: .guided,
            companion: .init(species: jellyfish, journeyID: CreatureCarouselRoster.journeyID(of: "jellyfish"))
        )
        #expect(tour.step == .showcase)
        #expect(tour.previousGuidedStep == nil)
        tour.step = .plans
        #expect(tour.previousGuidedStep == .reminder)
    }
}

// MARK: - Choosing a creature

/// On the new-tank gate's carousel, the one paywall that opens on it: every other follows the
/// tour, which asked on its own companion page.
extension PaywallFeatureTests {

    /// Resolved from the bundled catalog rather than built by hand, so a choice's
    /// `position` is the place the carousel's loop really gives the creature: the
    /// jellyfish opens the loop and the betta follows it.
    private static let jellyfish = BundledSpeciesRepository().species(id: "jellyfish")!
    private static let betta = BundledSpeciesRepository().species(id: "betta")!

    /// The gate the carousel is drawn on, as every event from it reports it.
    private static let newTankEntryPoint = AnalyticsValue.string(PaywallEntryPoint.newTankGate.rawValue)

    @Test("tapping a tank chooses its creature, and reports it with its place in the loop")
    func creatureChosenRecordsTheChoice() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.guided(entryPoint: .newTankGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureChosen(Self.jellyfish)) {
            $0.chosenSpecies = Self.jellyfish
            // The water its tank is drawn in comes with it: the tank a purchase starts.
            $0.chosenJourneyID = CreatureCarouselRoster.journeyID(of: "jellyfish")
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallCreatureChosen, properties: [
                .chosenSpeciesId: .string("jellyfish"),
                // The first tank in the loop - on screen before anyone touches the row.
                .position:        .int(1),
                .entryPoint:      Self.newTankEntryPoint,
                .presentation:    .string("guided"),
            ])),
        ])
    }

    /// A change of mind is a choice, so it reports; the chosen tank tapped again is not, so
    /// it reports nothing and changes nothing. The second event carries the new creature,
    /// not the one the funnel still named when it was built.
    @Test("tapping the chosen tank again changes nothing; tapping another changes the choice")
    func choosingAgain() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.guided(entryPoint: .newTankGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureChosen(Self.jellyfish)) {
            $0.chosenSpecies = Self.jellyfish
            $0.chosenJourneyID = CreatureCarouselRoster.journeyID(of: "jellyfish")
        }
        await store.send(.creatureChosen(Self.jellyfish))
        await store.send(.creatureChosen(Self.betta)) {
            $0.chosenSpecies = Self.betta
            $0.chosenJourneyID = CreatureCarouselRoster.journeyID(of: "betta")
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallCreatureChosen, properties: [
                .chosenSpeciesId: .string("jellyfish"),
                .position:        .int(1),
                .entryPoint:      Self.newTankEntryPoint,
                .presentation:    .string("guided"),
            ])),
            .track(.init(id: .paywallCreatureChosen, properties: [
                .chosenSpeciesId: .string("betta"),
                .position:        .int(2),
                .entryPoint:      Self.newTankEntryPoint,
                .presentation:    .string("guided"),
            ])),
        ])
    }

    /// Only the new-tank gate draws the carousel, so a choice arriving anywhere else - the
    /// standard sheet, the launch gate, the tour's paywall - changes nothing and reports
    /// nothing.
    @Test("a choice arriving anywhere but the new-tank gate is ignored")
    func onlyTheNewTankGateTakesAChoice() async {
        let recorder = RecordingAnalyticsProvider()
        for initial in [
            PaywallFeature.State(entryPoint: .newTankGate),
            PaywallFeature.State(entryPoint: .launchGate, presentation: .guided),
            PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided),
        ] {
            let store = TestStore(initialState: initial) {
                PaywallFeature()
            } withDependencies: {
                $0.subscriptionService = UnimplementedSubscriptionService()
                $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            }

            await store.send(.creatureChosen(Self.jellyfish))
            await store.finish()
        }

        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// Whether people who choose convert more than people who do not is the question the
    /// choice exists to answer, and it is a rate: the choice has to be on the steps after
    /// it and on the purchase alike, and on the dismissal a presenter builds. And the
    /// purchase hands it back with the water its tank swam in, which is what the presenter
    /// starts that tank in.
    @Test("once chosen, the creature rides every later step, and a purchase hands it back")
    func chosenCreatureRidesTheFunnelAndTheOutcome() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.guided(entryPoint: .newTankGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                current: .notSubscribed,
                purchase: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureChosen(Self.jellyfish)) {
            $0.chosenSpecies = Self.jellyfish
            $0.chosenJourneyID = CreatureCarouselRoster.journeyID(of: "jellyfish")
        }
        await store.send(.stepAppeared(.plans))
        await store.send(.planSelected(.monthly)) { $0.selectedPlan = .monthly }
        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, .init(
            entitlement: Self.trialEntitlement,
            chosenSpecies: Self.jellyfish,
            chosenJourneyID: CreatureCarouselRoster.journeyID(of: "jellyfish")
        ))

        await store.finish()
        let chosen = AnalyticsValue.string("jellyfish")
        let recorded = await recorder.commands
        let tracked = recorded.compactMap { command -> AnalyticsEvent? in
            guard case let .track(event) = command else { return nil }
            return event
        }
        #expect(tracked.map(\.id) == [
            .paywallCreatureChosen, .paywallStepViewed, .paywallPlanSelected,
            .paywallSubscribeTapped, .paywallPurchaseSucceeded,
        ])
        for event in tracked {
            #expect(event.properties[.chosenSpeciesId] == chosen, "\(event.id.rawValue) should carry the choice")
        }
        #expect(PaywallFeature.dismissedCommand(state: store.state) == .track(.init(
            id: .paywallDismissed,
            properties: [
                .entryPoint:      Self.newTankEntryPoint,
                .presentation:    .string("guided"),
                .chosenSpeciesId: chosen,
            ]
        )))
    }

    /// A restore and a redeemed code end a presentation premium exactly as a purchase does,
    /// so a creature chosen before either still has its tank started.
    @Test("a restore after a choice hands the creature back too")
    func restoreHandsBackTheChoice() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.guided(entryPoint: .newTankGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(restore: .success(.lifetime))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureChosen(Self.betta)) {
            $0.chosenSpecies = Self.betta
            $0.chosenJourneyID = CreatureCarouselRoster.journeyID(of: "betta")
        }
        await store.send(.restoreTapped) { $0.isRestoring = true }
        await store.receive(\.restoreComplete.success) {
            $0.isRestoring = false
            $0.entitlement = .lifetime
        }
        await store.receive(\.delegate.subscribed, .init(
            entitlement: .lifetime,
            chosenSpecies: Self.betta,
            chosenJourneyID: CreatureCarouselRoster.journeyID(of: "betta")
        ))

        await store.finish()
        let funnel: [AnalyticsParameterId: AnalyticsValue] = [
            .entryPoint:      Self.newTankEntryPoint,
            .presentation:    .string("guided"),
            .chosenSpeciesId: .string("betta"),
        ]
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallCreatureChosen, properties: [
                .chosenSpeciesId: .string("betta"),
                .position:        .int(2),
                .entryPoint:      Self.newTankEntryPoint,
                .presentation:    .string("guided"),
            ])),
            .track(.init(id: .paywallRestoreTapped, properties: funnel)),
            .track(.init(id: .paywallRestoreSucceeded, properties: funnel)),
        ])
    }

    /// The choice is seated here with no water beside it, so the outcome takes the
    /// carousel's journey for that creature: a creature is never handed back without one.
    @Test("a redeemed code after a choice hands the creature back too")
    func redeemedCodeHandsBackTheChoice() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.guided(entryPoint: .newTankGate)
        initial.chosenSpecies = Self.jellyfish
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.redeemCodeResolved(.lifetime)) { $0.entitlement = .lifetime }
        await store.receive(\.delegate.subscribed, .init(
            entitlement: .lifetime,
            chosenSpecies: Self.jellyfish,
            chosenJourneyID: CreatureCarouselRoster.journeyID(of: "jellyfish")
        ))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRedeemCodeSucceeded, properties: [
                .entryPoint:      Self.newTankEntryPoint,
                .presentation:    .string("guided"),
                .chosenSpeciesId: .string("jellyfish"),
            ])),
        ])
    }
}

// MARK: - The companion the tour chose

/// The tour asks who the reader will walk with on its own page, so the paywall it opens, and
/// the launch gate until a tank has been started, open on the showcase with that creature
/// already chosen. Only the new-tank gate asks again, on its carousel: its reader has raised
/// the tour's creature already.
///
/// These write the tour's answers themselves, which is why none is parameterized: the
/// cases of one parameterized test share a store, and a companion one case wrote would
/// seed the paywalls the others build.
extension PaywallFeatureTests {

    /// What the companion page writes: the creature and the water its carousel tank is
    /// drawn in - and, once the naming page has been passed, the name it was given, and once
    /// the placement page has, where the reader wants it to live.
    private static func writeTourCompanion(
        _ speciesID: Species.ID?,
        journeyID: Journey.ID?,
        name: String? = nil,
        placements: Set<OnboardingProfile.Placement>? = nil
    ) {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock {
            $0.companionSpeciesID = speciesID
            $0.companionJourneyID = journeyID
            $0.companionName = name
            $0.placements = placements
        }
    }

    private static let jellyfishWater = CreatureCarouselRoster.journeyID(of: "jellyfish")

    @Test("after a tour that chose, the paywall the tour opens opens on the reader's plan, with the choice made")
    func tourCompanionSkipsTheCarousel() throws {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater)

        let state = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)

        #expect(state.guidedSteps == [.showcase, .reminder, .plans])
        #expect(state.step == .showcase)
        // The showcase leads to the reminder.
        #expect(state.nextGuidedStep == .reminder)
        let chosen = try #require(state.chosenSpecies)
        #expect(chosen.id == "jellyfish")
        #expect(state.chosenJourneyID == Self.jellyfishWater)
    }

    /// The tour names its companion before any price, so the paywall it opens has the name
    /// to say, and a purchase hands it back with the creature: the tank it starts carries the
    /// name the reader gave, not the species'.
    @Test("after a tour that named its companion, the paywall carries the name, and a purchase hands it back")
    func tourNameRidesToTheOutcome() async throws {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, name: "Pip")
        let jellyfish = try #require(CreatureCarouselRoster.species(id: "jellyfish"))

        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .onboardingCompleted,
            presentation: .guided
        )) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(
                current: .notSubscribed,
                purchase: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        #expect(store.state.chosenName == "Pip")

        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, .init(
            entitlement: Self.trialEntitlement,
            chosenSpecies: jellyfish,
            chosenJourneyID: Self.jellyfishWater,
            chosenName: "Pip"
        ))

        await store.finish()
    }

    /// A tour that chose and never reached its naming page leaves no name, and neither does
    /// one whose stored name is blank: the tank starts under the species' own name. A stored
    /// name is made into one a creature may carry, since the answers are a file.
    @Test("a tour with no name, or a blank one, carries none; a stored name past the cap is shortened")
    func tourNameIsMadeIntoAName() {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater)
        #expect(PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided).chosenName == nil)

        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, name: "   ")
        #expect(PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided).chosenName == nil)

        // Shortened first, then trimmed, as the naming page keeps a name: the leading space
        // takes one of the 32 characters and is then trimmed away.
        let atTheCap = String(repeating: "a", count: Tank.companionNameMaxLength)
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, name: " " + atTheCap + "overflow")
        #expect(PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided).chosenName
            == String(repeating: "a", count: Tank.companionNameMaxLength - 1))
    }

    /// The name belongs to the creature the tour gave it to: the launch gate carries it with
    /// that creature until a tank has been started, the new-tank gate never does, and a
    /// creature chosen on the new-tank gate's carousel is one nobody has named.
    @Test("the tour's name goes nowhere but its own creature")
    func tourNameStaysWithItsCreature() async throws {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, name: "Pip")
        #expect(PaywallFeature.State(entryPoint: .launchGate, presentation: .guided).chosenName == "Pip")
        #expect(PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided).chosenName == nil)

        let betta = try #require(CreatureCarouselRoster.species(id: "betta"))
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .newTankGate,
            presentation: .guided
        )) {
            PaywallFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        await store.send(.creatureChosen(betta)) {
            $0.chosenSpecies = betta
            $0.chosenJourneyID = CreatureCarouselRoster.journeyID(of: "betta")
        }
        #expect(store.state.outcome(.lifetime).chosenName == nil)

        await store.finish()
    }

    /// The tour's placement page promised to show the reader how to put their companion where
    /// they said, so a purchase hands the places back with the creature, and the tank the
    /// purchase starts opens the widget how-to for them once it shows.
    @Test("after a tour that asked where its companion should live, a purchase hands the places back")
    func tourPlacementsRideToTheOutcome() async throws {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, name: "Pip", placements: [.homeScreen, .watch])
        let jellyfish = try #require(CreatureCarouselRoster.species(id: "jellyfish"))

        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .onboardingCompleted,
            presentation: .guided
        )) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(
                current: .notSubscribed,
                purchase: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        #expect(store.state.tourPlacements == [.homeScreen, .watch])

        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, .init(
            entitlement: Self.trialEntitlement,
            chosenSpecies: jellyfish,
            chosenJourneyID: Self.jellyfishWater,
            chosenName: "Pip",
            placements: [.homeScreen, .watch]
        ))

        await store.finish()
    }

    /// The places are an answer about the reader, not about the creature, so they ride out with
    /// the tour's companion however the presentation ends: from the paywall the tour opens, and
    /// from a launch gate before any tank, which is the same reader come back. The new-tank gate
    /// meets a reader long after their tour, and the standard sheet is no tour's, so neither
    /// carries a how-to the reader asked for weeks ago.
    @Test("the tour's places ride out with the tour's companion, and with nothing else")
    func tourPlacementsStayWithTheTour() {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, placements: [.lockScreen])
        for entryPoint in [PaywallEntryPoint.onboardingCompleted, .launchGate] {
            let state = PaywallFeature.State(entryPoint: entryPoint, presentation: .guided)
            #expect(state.outcome(.lifetime).placements == [.lockScreen], "\(entryPoint)")
        }

        let others: [(PaywallEntryPoint, PaywallFeature.Presentation)] = [
            (.newTankGate, .guided),
            (.onboardingCompleted, .standard),
            (.launchGate, .standard),
        ]
        for (entryPoint, presentation) in others {
            let state = PaywallFeature.State(entryPoint: entryPoint, presentation: presentation)
            #expect(state.outcome(.lifetime).placements == nil, "\(entryPoint) \(presentation)")
        }
    }

    /// The showcase opens the tour's paywall, "Your days with {name}", and its button, "Try for
    /// $0.00", leads on to the reminder and buys nothing; the back arrow on the reminder returns
    /// to it.
    @Test("the tour's paywall opens on the showcase, and its button leads to the reminder")
    func showcaseLeadsToTheReminder() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
        #expect(initial.step == .showcase)
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped) {
            $0.step = .reminder
            $0.reminderTrialEnd = Self.reminderTrialEnd
            $0.reminderLead = .twoDays
        }
        await store.send(.stepAppeared(.reminder))
        await store.send(.backTapped) {
            $0.moveDirection = .back
            $0.step = .showcase
        }
        await store.send(.stepAppeared(.showcase))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .paywallStepViewed, properties: [
                .step:         .string("reminder"),
                .direction:    .string("forward"),
                .entryPoint:   .string("onboarding_completed"),
                .presentation: .string("guided"),
            ])),
            .track(.init(id: .paywallStepViewed, properties: [
                .step:         .string("showcase"),
                .direction:    .string("back"),
                .entryPoint:   .string("onboarding_completed"),
                .presentation: .string("guided"),
            ])),
        ])

        #expect(PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided).guidedSteps.contains(.showcase))
        #expect(PaywallFeature.State(entryPoint: .launchGate, presentation: .guided).guidedSteps.contains(.showcase))
        #expect(!PaywallFeature.State(entryPoint: .onboardingCompleted).guidedSteps.contains(.showcase))
    }

    /// Every scene of the showcase reports its start, with where it sits in the reader's run,
    /// which way they moved and what moved them, and the funnel every paywall step carries -
    /// and nothing of what the scene said, whose numbers are the reader's walking. It changes
    /// nothing.
    @Test("a showcase scene's start reports the scene, its place, the way and the trigger, with the funnel")
    func showcaseSceneArrivalIsReported() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.showcaseSceneAppeared(.init(scene: "daily_goal", position: 2, direction: .forward, trigger: .autoplay)))
        await store.send(.showcaseSceneAppeared(.init(scene: "grows_with_steps", position: 1, direction: .back, trigger: .tap)))

        await store.finish()
        let viewed = { (scene: String, position: Int, direction: String, trigger: String) in
            AnalyticsCommand.track(.init(id: .paywallShowcaseSceneViewed, properties: [
                .scene:        .string(scene),
                .position:     .int(position),
                .direction:    .string(direction),
                .trigger:      .string(trigger),
                .entryPoint:   .string("launch_gate"),
                .presentation: .string("guided"),
            ]))
        }
        #expect(await recorder.commands == [
            viewed("daily_goal", 2, "forward", "autoplay"),
            viewed("grows_with_steps", 1, "back", "tap"),
        ])
    }

    /// The showcase's growths and reactions play the tank's own sounds - the stage-up's
    /// flourish, the bubble burst's and the barrel roll's - and report nothing: a sound is not a
    /// step of the funnel.
    @Test("the showcase's sounds play the tank's stage-up and reaction files, and report nothing")
    func showcaseSoundsPlayTheTanksFiles() async {
        let recorder = RecordingAnalyticsProvider()
        let sounds = RecordingSoundEffectService()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.soundEffectService = sounds
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.showcaseSoundCued(.stageUp))
        await store.send(.showcaseSoundCued(.reaction(.fart)))
        await store.send(.showcaseSoundCued(.reaction(.flip)))
        await store.send(.showcaseSoundCued(.notification))
        await store.send(.showcaseSoundCued(.bubbleCurtain))

        await store.finish()
        #expect(await sounds.calls == [
            .play(name: "stage-up"), .play(name: "reaction-fart"), .play(name: "reaction-flip"),
            .play(name: "notification-alert"), .play(name: "bubble-curtain"),
        ])
        #expect(await recorder.commands == [])
    }

    /// "Try for $0.00" is zero in the yearly product's own currency once StoreKit has priced it,
    /// and the promise goes the moment StoreKit says this Apple ID has no free trial left.
    @Test("the showcase's button says zero in the yearly plan's currency, and drops the trial when there is none")
    func showcaseTrialWording() throws {
        var state = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
        #expect(state.showcaseOffersTrial, "nothing is charged on the showcase, so it keeps the promise until told")

        state.productInfos = SubscriptionProductInfo.mocksByPlan
        let yearly = try #require(state.productInfos[.yearly])
        #expect(state.trialStartPrice == Decimal.zero.formatted(yearly.priceFormatStyle))
        #expect(state.showcaseOffersTrial == yearly.isTrialAvailable)

        state.productInfos[.yearly] = yearly.withoutFreeTrial()
        #expect(!state.showcaseOffersTrial)
    }

    /// The showcase zooms into the steps panel, the sky and the widget, at each size it places it, on
    /// whichever device it draws, so all have to be on that device's screen and of a size worth filling the stage with.
    @Test("the showcase's zoom targets are on every device's screen", arguments: MockupDevice.allCases)
    func showcaseZoomTargetsAreOnScreen(device: MockupDevice) {
        let screen = CGRect(origin: .zero, size: device.screen)
        let widgets = [HomeScreenWidgetPicture.Size.medium, .large, .extraLarge].map {
            HomeScreenWidgetPicture.widgetFrame(on: device, size: $0)
        }
        let tank = [
            CompanionTankPhoneScreen.walkPanelFrame(on: device),
            CompanionTankPhoneScreen.skyFrame(on: device),
            CompanionTankPhoneScreen.notificationBannerFrame(on: device),
        ]
        for target in tank + widgets {
            #expect(screen.contains(target), "\(device) \(target)")
            #expect(target.width > 100 && target.height > 50, "\(device) \(target)")
        }
    }

    /// The loop shows the widget before the watch, unless the reader put the companion on their
    /// wrist and not on their Home Screen.
    @Test("the showcase leads with the place the reader chose for their companion")
    func showcaseSequenceFollowsThePlacement() {
        let homeFirst = PaywallShowcaseBeat.sequence(placements: [.homeScreen, .watch])
        #expect(homeFirst.firstIndex(of: .zoomWidget)! < homeFirst.firstIndex(of: .watch)!)
        let watchFirst = PaywallShowcaseBeat.sequence(placements: [.watch, .lockScreen])
        #expect(watchFirst.firstIndex(of: .watch)! < watchFirst.firstIndex(of: .zoomWidget)!)
        // The payoff first, then Day 1.
        #expect(Array(PaywallShowcaseBeat.sequence(placements: []).prefix(4)) == [.teaser, .teaserArriving, .teaserGrown, .arrive])
        #expect(!PaywallShowcaseBeat.sequence(placements: []).contains(.offstage))
    }

    /// The widgets run medium (on the Home Screen, the camera already in on it), large,
    /// extra-large, one after another, and the extra-large one is left out where the system has
    /// none.
    @Test("the showcase shows the medium, large and extra-large widgets in turn")
    func showcaseRunsTheWidgetSizes() {
        for placements: Set<OnboardingProfile.Placement> in [[.homeScreen], [.watch]] {
            let beats = PaywallShowcaseBeat.sequence(placements: placements)
            let start = beats.firstIndex(of: .zoomWidget)!
            #expect(Array(beats[start..<start + 3]) == [.zoomWidget, .widgetLarge, .widgetExtraLarge])
        }
        let withoutExtraLarge = PaywallShowcaseBeat.sequence(placements: [], hasExtraLargeWidget: false)
        #expect(withoutExtraLarge.contains(.widgetLarge))
        #expect(!withoutExtraLarge.contains(.widgetExtraLarge))
    }

    /// The push into the tank's sunny sky is the weather reader's answer, straight after the
    /// tank days later, and nobody else's.
    @Test("the showcase pushes into the sky only for a reader whose obstacle is the weather")
    func showcaseZoomsIntoTheSkyForTheWeather() {
        let weather = PaywallShowcaseBeat.sequence(placements: [], obstacle: .weather)
        let daysLater = weather.firstIndex(of: .daysLater)!
        #expect(weather[daysLater + 1] == .zoomSky)
        for obstacle: WalkObstacles.Obstacle? in [nil, .busy, .start, .forgetting, .scrolling, .effort, .other] {
            #expect(!PaywallShowcaseBeat.sequence(placements: [], obstacle: obstacle).contains(.zoomSky), "\(String(describing: obstacle))")
        }
    }

    /// The paywall follows the tour whatever the tour chose: one that chose nobody opens on
    /// the showcase with page one's betta in its tank, and the reader chooses on the theme
    /// step after buying.
    @Test("after a tour that chose nothing, the paywall the tour opens still opens on the showcase")
    func noTourCompanionOpensOnTheShowcase() {
        let state = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)

        #expect(state.guidedSteps == [.showcase, .reminder, .plans])
        #expect(state.step == .showcase)
        #expect(state.chosenSpecies == nil)
        #expect(state.chosenJourneyID == nil)
        #expect(state.drawnCompanion?.id == PaywallFeature.standInSpeciesID)
    }

    /// The launch gate meets two readers: one who finished the tour, closed the app on its
    /// paywall and came back, who has raised nothing and meets the creature they chose; and a
    /// lapsed subscriber, who has raised the tour's creature already and meets nobody, choosing
    /// on the theme step after buying. Started tanks are what tell them apart. Not
    /// parameterized: the counter is persisted, and the cases of one parameterized test share it.
    @Test("the launch gate opens on the tour's companion until a tank has been started")
    func launchGateFollowsTheTourUntilATank() {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, name: "Pip")

        let beforeATank = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        #expect(beforeATank.guidedSteps == [.showcase, .reminder, .plans])
        #expect(beforeATank.chosenSpecies?.id == "jellyfish")
        #expect(beforeATank.chosenJourneyID == Self.jellyfishWater)
        #expect(beforeATank.chosenName == "Pip")

        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        $lifetimeTanksStarted.withLock { $0 = 1 }
        let afterATank = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        #expect(afterATank.guidedSteps == [.showcase, .reminder, .plans])
        #expect(afterATank.chosenSpecies == nil)
        #expect(afterATank.chosenName == nil)
    }

    /// The new-tank gate's reader has raised the tour's creature already and chooses the next
    /// one on its carousel, so it opens there whatever the tour chose. The standard sheet draws
    /// no creature of the tour's at all.
    @Test("the new-tank gate asks again on its carousel, and the standard sheet ignores the tour")
    func newTankGateAndStandardIgnoreTheTourCompanion() {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, name: "Pip")

        let newTank = PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)
        #expect(newTank.guidedSteps == [.value, .showcase, .reminder, .plans])
        #expect(newTank.step == .value)
        #expect(newTank.chosenSpecies == nil)
        #expect(newTank.chosenName == nil)

        for entryPoint in PaywallEntryPoint.allCases {
            let standard = PaywallFeature.State(entryPoint: entryPoint, presentation: .standard)
            #expect(standard.chosenSpecies == nil, "\(entryPoint)")
            #expect(standard.chosenJourneyID == nil, "\(entryPoint)")
        }
    }

    /// Read through the carousel, so only a creature the reader could have tapped there
    /// comes back. One the catalog has since dropped is no choice, and the showcase draws
    /// page one's betta.
    @Test("a stored companion the carousel does not draw is no choice")
    func unknownTourCompanionIsNoChoice() {
        Self.writeTourCompanion("not-a-creature", journeyID: Self.jellyfishWater)

        let state = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)

        #expect(state.guidedSteps == [.showcase, .reminder, .plans])
        #expect(state.chosenSpecies == nil)
        #expect(state.chosenJourneyID == nil)
    }

    /// The companion page writes the water with the creature, so this only happens to a
    /// profile written some other way. The creature's carousel tank is where the tour
    /// would have swum, so that is the water it comes back with.
    @Test("a stored companion without water takes its carousel tank's")
    func tourCompanionWithoutWaterTakesItsCarouselTanks() {
        Self.writeTourCompanion("jellyfish", journeyID: nil)

        let state = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)

        #expect(state.chosenSpecies?.id == "jellyfish")
        #expect(state.chosenJourneyID == Self.jellyfishWater)
    }

    /// A reader who already pays when the tour ends is let straight through the gate, so the
    /// paywall the tour would have opened never does - and the tank of the companion it chose is
    /// started from what a purchase on it would have handed back instead. That has to be exactly
    /// the paywall's own outcome, or the tank a subscriber gets would differ from the one a
    /// purchase starts: the name made into a name, the water the tour swam in, the places asked.
    @Test("the hand-off a reader who already pays is owed is the one the tour's paywall would make")
    func tourHandOffIsTheToursPaywallOutcome() throws {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, name: " Pip ", placements: [.lockScreen])
        @Shared(.onboardingProfile) var profile: OnboardingProfile

        let handOff = try #require(PaywallFeature.tourHandOff(from: profile, entitlement: .lifetime))

        let tourPaywall = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
        #expect(handOff == tourPaywall.outcome(.lifetime))
        #expect(handOff.chosenSpecies?.id == "jellyfish")
        #expect(handOff.chosenJourneyID == Self.jellyfishWater)
        #expect(handOff.chosenName == "Pip", "made into a name, as the paywall makes it")
        #expect(handOff.placements == [.lockScreen])
    }

    /// Nothing to hand over where the paywall would have opened with nobody chosen: a tour that
    /// chose nobody - a returning subscriber who skipped the questions - or a stored creature
    /// the carousel no longer draws.
    @Test("a tour that chose nobody, or a creature the carousel no longer draws, is owed no hand-off")
    func noTourCompanionIsOwedNoHandOff() {
        #expect(PaywallFeature.tourHandOff(from: OnboardingProfile(), entitlement: .lifetime) == nil)
        #expect(PaywallFeature.tourHandOff(
            from: OnboardingProfile(companionSpeciesID: "not-a-creature", companionJourneyID: Self.jellyfishWater),
            entitlement: .lifetime
        ) == nil)
    }

    /// The choice was made on the tour and reported there (`onboarding_companion_chosen`),
    /// so the paywall reports no choice of its own - but it rides the funnel from the very
    /// first event, the impression included, and a purchase hands it back to start its
    /// tank in the water the tour swam in.
    @Test("a seeded choice rides the funnel from paywall_viewed, and a purchase hands it back")
    func seededChoiceRidesTheFunnelFromTheImpression() async throws {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater)
        let jellyfish = try #require(CreatureCarouselRoster.species(id: "jellyfish"))

        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .onboardingCompleted,
            presentation: .guided
        )) {
            PaywallFeature()
        } withDependencies: {
            // `.onLoad` reads the last week of steps first. None here, so no week to show.
            $0.healthKitService = StubStepHistory()
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(
                current: .notSubscribed,
                purchase: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.weekRead, nil) { $0.hasReadWeek = true }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = SubscriptionProductInfo.mocksByPlan
            $0.priceLoadState = .loaded
        }
        await store.receive(\.entitlementResolved, .notSubscribed)
        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, .init(
            entitlement: Self.trialEntitlement,
            chosenSpecies: jellyfish,
            chosenJourneyID: Self.jellyfishWater
        ))

        await store.finish()
        let recorded = await recorder.commands
        let tracked = recorded.compactMap { command -> AnalyticsEvent? in
            guard case let .track(event) = command else { return nil }
            return event
        }
        #expect(tracked.map(\.id) == [
            .paywallViewed, .paywallPricesLoaded, .paywallSubscribeTapped, .paywallPurchaseSucceeded,
        ])
        for event in tracked {
            #expect(event.properties[.chosenSpeciesId] == .string("jellyfish"),
                    "\(event.id.rawValue) should carry the tour's choice")
        }
    }
}

// MARK: - The special offer

extension PaywallFeatureTests {

    private static let entryPoint = AnalyticsValue.string(PaywallEntryPoint.launchGate.rawValue)
    /// The presentation every sheet in this extension is seated with. Named for the value
    /// rather than for the role, because the guided tests above share `entryPoint` and do not
    /// share this.
    private static let standard = AnalyticsValue.string("standard")

    /// The paywall with StoreKit's prices in hand, the special offer's among them: the state a
    /// cancel finds once `.onLoad` has fetched them, which is what the offer needs to go up.
    private static func pricedState(selectedPlan: SubscriptionPlan = .yearly) -> PaywallFeature.State {
        var state = PaywallFeature.State(entryPoint: .launchGate)
        state.productInfos = SubscriptionProductInfo.mocksByPlan
        state.priceLoadState = .loaded
        state.selectedPlan = selectedPlan
        return state
    }

    /// The special offer's 14 free days, from the suite's fixed moment.
    private static let specialOfferTrial = Entitlement(
        status: .trialActive(until: fixedNow.addingTimeInterval(14 * 24 * 60 * 60))
    )

    /// The repository, three levels above this file, which sits in `Tests/PaywallTests/`.
    private static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    /// A subscription's price as the StoreKit configuration in `App/` spells it, read with a
    /// decimal point whatever the region of the Mac running the test: read in a region that
    /// writes decimals with a comma, "22.99" is 22.
    private static func storeKitPrice(of plan: SubscriptionPlan) throws -> Decimal {
        let url = repositoryRoot.appending(path: "App/Pixfin.storekit")
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let groups = object?["subscriptionGroups"] as? [[String: Any]] ?? []
        let subscriptions = groups.flatMap { $0["subscriptions"] as? [[String: Any]] ?? [] }
        let price = subscriptions.first { $0["productID"] as? String == plan.productID }?["displayPrice"] as? String
        return try #require(price.flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) })
    }

    /// A cancel at Apple's sheet puts the gift up, from either plan, tracked beside the cancel
    /// rather than instead of it: the cancel happened on the prices, so it is reported before
    /// the screen moves to the gift, and the gift's impression after. The offer waits behind
    /// the gift, so nothing reports it yet.
    ///
    /// It replaced an offer of the monthly plan made from yearly alone. What this pins is the
    /// genuine, result-side cancel; `.storeKitCancelled`, the sheet that never opened, has its
    /// own test below.
    @Test("a cancel at Apple's sheet puts the gift up, from either plan",
          arguments: [SubscriptionPlan.yearly, .monthly])
    func cancelOpensTheGift(plan: SubscriptionPlan) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.pricedState(selectedPlan: plan)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(purchase: .failure(SubscriptionError.cancelled))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
            // No error line: the gift IS the response to the cancel.
            $0.showsGift = true
        }

        await store.finish()
        let planValue = AnalyticsValue.string(plan.rawValue)
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSubscribeTapped,   properties: [.plan: planValue, .entryPoint: Self.entryPoint, .presentation: Self.standard])),
            .track(.init(id: .paywallPurchaseCancelled, properties: [.plan: planValue, .entryPoint: Self.entryPoint, .presentation: Self.standard])),
            .screen(.paywallGift),
            .track(.init(id: .paywallGiftShown, properties: [.plan: planValue, .entryPoint: Self.entryPoint, .presentation: Self.standard])),
        ])
    }

    /// "Open my gift" swaps the gift for the offer, and is where the offer's impression is
    /// reported now, carrying the plan cancelled from - the picked card, which is unchanged.
    @Test("opening the gift opens the special offer", arguments: [SubscriptionPlan.yearly, .monthly])
    func openingTheGiftOpensTheOffer(plan: SubscriptionPlan) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.pricedState(selectedPlan: plan)
        initial.showsGift = true
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.giftOpenTapped) {
            $0.showsGift = false
            $0.showsSpecialOffer = true
        }

        await store.finish()
        let funnel: [AnalyticsParameterId: AnalyticsValue] = [.entryPoint: Self.entryPoint, .presentation: Self.standard]
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallGiftOpened, properties: funnel)),
            .screen(.paywallSpecialOffer),
            .track(.init(id: .paywallSpecialOfferShown, properties: funnel.merging([.plan: .string(plan.rawValue)]) { own, _ in own })),
        ])
    }

    /// The gift's close goes back to the prices, with no offer, and reports the reveal.
    @Test("closing the gift returns to the prices and reports the reveal")
    func closingTheGiftReturnsToThePrices() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.pricedState()
        initial.showsGift = true
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.giftCloseTapped) { $0.showsGift = false }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallGiftClosed, properties: [.entryPoint: Self.entryPoint, .presentation: Self.standard])),
            .screen(.paywall),
        ])
    }

    /// The gift's buttons only exist while it is up; a stale tap after it went must do nothing.
    @Test("the gift's buttons do nothing while it is down")
    func giftActionsOutsideTheGiftAreNoops() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.pricedState()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.giftOpenTapped)
        await store.send(.giftCloseTapped)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The offer is not a one-off: closed, it comes back - behind the gift - on the next
    /// cancel, which is why nothing on it says it goes away. Each showing is its own
    /// impression, and the close between them reports the prices again.
    @Test("every cancel opens the gift again, after the offer is closed")
    func everyCancelOpensTheOfferAgain() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.pricedState()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(purchase: .failure(SubscriptionError.cancelled))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
            $0.showsGift = true
        }
        await store.send(.giftOpenTapped) {
            $0.showsGift = false
            $0.showsSpecialOffer = true
        }
        await store.send(.specialOfferCloseTapped) { $0.showsSpecialOffer = false }
        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
            $0.showsGift = true
        }

        await store.finish()
        let funnel: [AnalyticsParameterId: AnalyticsValue] = [.entryPoint: Self.entryPoint, .presentation: Self.standard]
        let yearly = funnel.merging([.plan: .string("yearly")]) { own, _ in own }
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSubscribeTapped,   properties: yearly)),
            .track(.init(id: .paywallPurchaseCancelled, properties: yearly)),
            .screen(.paywallGift),
            .track(.init(id: .paywallGiftShown, properties: yearly)),
            .track(.init(id: .paywallGiftOpened, properties: funnel)),
            .screen(.paywallSpecialOffer),
            .track(.init(id: .paywallSpecialOfferShown, properties: yearly)),
            .track(.init(id: .paywallSpecialOfferClosed, properties: funnel)),
            .screen(.paywall),
            .track(.init(id: .paywallSubscribeTapped,   properties: yearly)),
            .track(.init(id: .paywallPurchaseCancelled, properties: yearly)),
            .screen(.paywallGift),
            .track(.init(id: .paywallGiftShown, properties: yearly)),
        ])
    }

    /// The counterpart to the tests above, and the whole reason the two error cases are
    /// separate. Same plan, same tap, prices in hand, and StoreKit reports a cancellation
    /// again - but thrown rather than returned, which means no sheet was ever put on screen. So
    /// it must not read as a cancel: no offer, because there is no price the buyer declined;
    /// the generic failure message rather than "Purchase canceled", which would be a lie; and a
    /// `paywall_purchase_failed` carrying a code that names it. Before the split this arrived
    /// as an ordinary user cancel, which is how a defect affecting every App Store purchase
    /// attempt read as healthy funnel drop-off.
    @Test("a StoreKit-side cancel is a failure: no special offer, no cancellation copy")
    func storeKitCancelIsNotAUserCancel() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.pricedState()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .failure(SubscriptionError.storeKitCancelled)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
            // Exhaustive matching is the assertion that matters here: `showsGift` stays
            // false, where a real cancel sets it.
            $0.errorMessage = .purchaseFailed
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSubscribeTapped, properties: [.plan: .string("yearly"), .entryPoint: Self.entryPoint, .presentation: Self.standard])),
            .track(.init(
                id: .paywallPurchaseFailed,
                properties: [
                    .plan:         .string("yearly"),
                    .entryPoint:   Self.entryPoint,
                    .presentation: Self.standard,
                    // Pinned literally, not derived from the enum: this string ships
                    // into event payloads, so a rename has to fail here rather than
                    // silently split the metric's history in two.
                    .errorCode:    .string("storekit_cancelled"),
                ]
            )),
        ])
    }

    /// The offer only goes up once StoreKit has priced it: without its price there is nothing
    /// honest to put on the card, so the cancel gets the plain message, as it did before the
    /// offer existed.
    @Test("a cancel with the offer unpriced gets the plain message")
    func cancelWithoutTheOffersPriceGetsThePlainMessage() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.pricedState()
        initial.productInfos[.yearlyDiscount] = nil
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(purchase: .failure(SubscriptionError.cancelled))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
            $0.errorMessage = .purchaseCancelled
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSubscribeTapped,   properties: [.plan: .string("yearly"), .entryPoint: Self.entryPoint, .presentation: Self.standard])),
            .track(.init(id: .paywallPurchaseCancelled, properties: [.plan: .string("yearly"), .entryPoint: Self.entryPoint, .presentation: Self.standard])),
        ])
    }

    /// Claiming the offer buys the discounted yearly plan through the same purchase every other
    /// tap goes through, and leaves the picked card as it was. The purchase reports
    /// the plan it bought and what it cost.
    @Test("claiming the offer buys the discounted yearly plan")
    func claimBuysTheDiscountedPlan() async throws {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.pricedState()
        initial.showsSpecialOffer = true
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(purchase: .success(Self.specialOfferTrial))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.specialOfferClaimTapped) {
            $0.isLoading = true
            $0.isPurchasingSpecialOffer = true
        }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.isPurchasingSpecialOffer = false
            $0.entitlement = Self.specialOfferTrial
        }
        await store.receive(\.delegate.subscribed, .init(entitlement: Self.specialOfferTrial))

        await store.finish()
        #expect(store.state.selectedPlan == .yearly, "the picked card is left as it was")
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSubscribeTapped, properties: [
                .plan:         .string("yearly_discount"),
                .entryPoint:   Self.entryPoint,
                .presentation: Self.standard,
            ])),
            .track(.init(id: .paywallPurchaseSucceeded, properties: [
                .plan:         .string("yearly_discount"),
                .entryPoint:   Self.entryPoint,
                .presentation: Self.standard,
                .revenue:      .decimal(22.99),
                .currency:     .string("USD"),
            ])),
        ])
    }

    /// Backing out of Apple's sheet over the offer's own purchase leaves the offer up, with the
    /// plain message where "Cancel anytime" was: it is already on screen, and opening it over
    /// itself would be no answer. The cancel reports the plan it was for.
    @Test("a cancel over the offer's own purchase leaves it up with the plain message")
    func cancelOverTheOfferLeavesItUp() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.pricedState()
        initial.showsSpecialOffer = true
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(purchase: .failure(SubscriptionError.cancelled))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.specialOfferClaimTapped) {
            $0.isLoading = true
            $0.isPurchasingSpecialOffer = true
        }
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
            $0.isPurchasingSpecialOffer = false
            $0.errorMessage = .purchaseCancelled
        }

        await store.finish()
        #expect(store.state.showsSpecialOffer)
        let discounted: [AnalyticsParameterId: AnalyticsValue] = [
            .plan: .string("yearly_discount"), .entryPoint: Self.entryPoint, .presentation: Self.standard,
        ]
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSubscribeTapped,   properties: discounted)),
            .track(.init(id: .paywallPurchaseCancelled, properties: discounted)),
        ])
    }

    /// The close goes back to the prices, taking the offer's own messages with it - a cancel's
    /// and a restore's - and reports both: the close, the outcome a shown offer is weighed
    /// against, and the screen it reveals.
    @Test("closing the offer returns to the prices and reports the reveal",
          arguments: [true, false])
    func closeReturnsToThePrices(afterRestore: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.pricedState()
        initial.showsSpecialOffer = true
        if afterRestore {
            initial.restoreMessage = .nothingToRestore
        } else {
            initial.errorMessage = .purchaseCancelled
        }
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.specialOfferCloseTapped) {
            $0.showsSpecialOffer = false
            $0.errorMessage = nil
            $0.restoreMessage = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSpecialOfferClosed, properties: [.entryPoint: Self.entryPoint, .presentation: Self.standard])),
            .screen(.paywall),
        ])
    }

    /// The offer's buttons only exist while it is up, and its close is disabled while its
    /// purchase is under way; an action that arrives anyway - a stale tap racing the close -
    /// must neither purchase nor report anything.
    @Test("the offer's buttons do nothing while it is down, and the close nothing mid-purchase")
    func offerActionsOutsideTheOfferAreNoops() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.pricedState()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.specialOfferClaimTapped)
        await store.send(.specialOfferCloseTapped)

        var purchasing = Self.pricedState()
        purchasing.showsSpecialOffer = true
        purchasing.isLoading = true
        purchasing.isPurchasingSpecialOffer = true
        let midPurchase = TestStore(initialState: purchasing) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await midPurchase.send(.specialOfferCloseTapped)
        await midPurchase.send(.specialOfferClaimTapped)

        await store.finish()
        await midPurchase.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: What the offer says

    /// The card says 80% whatever StoreKit's prices work out to. Worked out, they read 79% on a
    /// test phone whose prices arrived without their cents - $22 against $9 - and the offer
    /// still goes up there, saying 80.
    @Test("the card always says 80%, whatever StoreKit's prices work out to")
    func discountIsAlwaysEighty() {
        #expect(PaywallSpecialOffer.discount == Decimal(string: "0.8"))

        var state = Self.pricedState()
        state.productInfos[.yearlyDiscount] = SubscriptionProductInfo(
            plan: .yearlyDiscount, displayPrice: "$22.99", price: 22, currencyCode: "USD", freeTrialDuration: .init(day: 14)
        )
        state.productInfos[.monthly] = SubscriptionProductInfo(
            plan: .monthly, displayPrice: "$9.99", price: 9, currencyCode: "USD"
        )
        #expect(state.specialOffer != nil)
    }

    /// A fixed 80% is only honest while the prices make it true: the offer at most a fifth of
    /// twelve months of Monthly. The StoreKit configuration carries the US prices App Store
    /// Connect sells at, $22.99 against $9.99, which is 80.8% less. A price changed there that
    /// takes the saving under 80% fails here rather than shipping a card that overstates it.
    @Test("80% off is true at the prices the offer is sold at")
    func eightyPercentIsTrueAtTheConfiguredPrices() throws {
        let offer = try Self.storeKitPrice(of: .yearlyDiscount)
        let monthly = try Self.storeKitPrice(of: .monthly)
        let saving = 1 - offer / 12 / monthly
        #expect(saving >= PaywallSpecialOffer.discount)
    }

    /// The offer draws StoreKit's prices: the offer's price billed yearly, twelve months of the
    /// monthly plan struck - its price times twelve, composed by that product's own style, never
    /// parsed from its display string - and StoreKit's answer about the free days.
    @Test("the offer reads StoreKit's prices and needs both the offer's and Monthly's")
    func specialOfferReadsStoreKitsPrices() throws {
        var state = Self.pricedState()
        let offer = try #require(state.specialOffer)
        let discounted = try #require(SubscriptionProductInfo.mocksByPlan[.yearlyDiscount])
        let monthly = try #require(SubscriptionProductInfo.mocksByPlan[.monthly])
        #expect(offer.yearlyPrice == "$22.99")
        #expect(offer.monthlyForAYear == (monthly.price * 12).formatted(monthly.priceFormatStyle))
        #expect(offer.freeTrialDuration == DateComponents(day: 14))

        state.productInfos[.yearlyDiscount] = discounted.withoutFreeTrial()
        #expect(state.specialOffer?.freeTrialDuration == nil)

        state.productInfos[.monthly] = nil
        #expect(state.specialOffer == nil, "with no monthly price there is nothing to strike through")
        state.productInfos = SubscriptionProductInfo.mocksByPlan
        state.productInfos[.yearlyDiscount] = nil
        #expect(state.specialOffer == nil, "with no price of its own there is no offer")
    }
}

// MARK: - Trial eligibility

extension PaywallFeatureTests {

    /// The flag has to survive the real path in, not just direct assignment: a yearly row
    /// that arrives with the trial withheld must land in state as-is, and the paywall's
    /// impression analytics are unaffected by what it carries.
    @Test("a used-up trial reaches state through the products fetch")
    func usedTrialArrivesThroughProductsFetch() async {
        let recorder = RecordingAnalyticsProvider()
        let usedTrial = SubscriptionProductInfo.mocks.map { $0.withoutFreeTrial() }
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            // `.onLoad` reads the last week of steps first. None here, so no week to show.
            $0.healthKitService = StubStepHistory()
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed, productInfos: usedTrial)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.weekRead, nil) { $0.hasReadWeek = true }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = Dictionary(usedTrial.map { ($0.plan, $0) }, uniquingKeysWith: { first, _ in first })
            $0.priceLoadState = .loaded
        }
        await store.receive(\.entitlementResolved, .notSubscribed)
        #expect(store.state.productInfos[.yearly]?.isTrialAvailable == false)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:     .string("launch_gate"),
                .presentation:   .string("standard"),
            ])),
            .track(.init(id: .paywallPricesLoaded, properties: [
                .entryPoint:     .string("launch_gate"),
                .presentation:   .string("standard"),
                .productCount: .int(3),
            ])),
        ])
    }
}

// MARK: - The reader's week

/// The reader's week, read first on `.onLoad`: the showcase's plan starts from the goal it sets
/// (`PaywallShowcasePage`). The prices page said it again under its headline earlier in 3.0.0; the
/// read is the same.
extension PaywallFeatureTests {

    /// Six recorded days averaging 4,300 and one with nothing on it.
    fileprivate static let ordinaryWeek = stepWeek([4_200, 4_400, 0, 4_300, 4_250, 4_350, 4_300])

    /// The whole path: the week of steps first, projected onto the tank a purchase would start,
    /// then the prices and the entitlement. The one thing it
    /// must not do is report any of it - a step average is a HealthKit-derived measurement of
    /// the user.
    @Test("onLoad reads the week before today first and projects it onto the next tank, reporting none of it")
    func onLoadProjectsTheWeekOntoTheNextTank() async {
        let recorder = RecordingAnalyticsProvider()
        let history = StubStepHistory(result: .success(Self.ordinaryWeek))
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .onboardingCompleted,
            presentation: .guided
        )) {
            PaywallFeature()
        } withDependencies: {
            $0.healthKitService = history
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        // 25,800 steps over the six days that recorded any is 4,300 a day, which plans
        // 4,800; a first tank's 40,000 steps at that plan is about eight days. The days
        // themselves come along, the empty one included, as the week was read.
        let week = PaywallWeek(
            counts: [4_200, 4_400, 0, 4_300, 4_250, 4_350, 4_300],
            pace: StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        )
        await store.receive(\.weekRead, week) {
            $0.week = week
            $0.hasReadWeek = true
        }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = SubscriptionProductInfo.mocksByPlan
            $0.priceLoadState = .loaded
        }
        await store.receive(\.entitlementResolved, .notSubscribed)

        await store.finish()
        #expect(store.state.stepPace == week.pace)
        // The seven whole days before today: today is only partway through.
        let window = StepPace.window(endingBefore: Self.fixedNow, calendar: .current)
        #expect(history.requested.value.map { $0.from } == [window.from])
        #expect(history.requested.value.map { $0.to } == [window.to])
        #expect(await recorder.commands == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:   .string("onboarding_completed"),
                .presentation: .string("guided"),
            ])),
            .track(.init(id: .paywallPricesLoaded, properties: [
                .entryPoint:   .string("onboarding_completed"),
                .presentation: .string("guided"),
                .productCount: .int(3),
            ])),
        ])
    }

    /// Someone who has raised creatures before is about to start a later tank, and a
    /// later tank asks for more steps - so the days promised have to be that tank's,
    /// or the card would promise a first tank's pace to somebody on their fourth.
    ///
    /// One test walking the cases in turn rather than a parameterized one: the budget is
    /// read from a persisted counter, and the cases of a parameterized test share
    /// persisted references, so they would race each other for it.
    @Test("the projection uses the budget of the tank a purchase starts next")
    func projectionUsesTheNextTanksBudget() async {
        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        // 40,000, 50,000 and then 60,000 steps for every tank from the third on, at the
        // 4,800 a day that a 4,300 average plans.
        for (tanksStarted, days) in [(0, 8), (1, 10), (2, 13), (7, 13)] {
            $lifetimeTanksStarted.withLock { $0 = tanksStarted }
            let store = TestStore(initialState: PaywallFeature.State(entryPoint: .newTankGate)) {
                PaywallFeature()
            } withDependencies: {
                $0.healthKitService = StubStepHistory(result: .success(Self.ordinaryWeek))
                $0.date.now = Self.fixedNow
                $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
                $0.analyticsService = AnalyticsServiceImpl(providers: [])
            }
            store.exhaustivity = .off(showSkippedAssertions: false)

            await store.send(.onLoad)
            await store.receive(\.weekRead, PaywallWeek(
                counts: [4_200, 4_400, 0, 4_300, 4_250, 4_350, 4_300],
                pace: StepPace(dailyAverage: 4_300, daysToGrowUp: days)
            ))
            await store.finish()
        }
    }

    enum NothingToSay: String, CaseIterable, Sendable {
        /// Health returned no days at all - unavailable on this device.
        case noDays
        /// A declined read returns zeros rather than an error.
        case declined
        /// Two days of steps are not a week.
        case twoDays
        /// The store could not be opened.
        case failed

        var result: Result<[DayCount], StubError> {
            switch self {
            case .noDays:   .success([])
            case .declined: .success(stepWeek([0, 0, 0, 0, 0, 0, 0]))
            case .twoDays:  .success(stepWeek([0, 0, 0, 0, 0, 6_000, 7_000]))
            case .failed:   .failure(.boom)
            }
        }
    }

    /// Nothing at all rather than a shaky number: no week, and the showcase plans from the
    /// tour's answers instead, as the tour's own plan page does. The read still answers, so
    /// the page stops drawing its card as a placeholder.
    @Test("no week to speak of leaves the showcase planning from the tour's answers", arguments: NothingToSay.allCases)
    func nothingToSayPlansFromTheTour(history: NothingToSay) async {
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.healthKitService = StubStepHistory(result: history.result.mapError { $0 as any Error })
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.weekRead, nil) { $0.hasReadWeek = true }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = SubscriptionProductInfo.mocksByPlan
            $0.priceLoadState = .loaded
        }
        await store.receive(\.entitlementResolved, .notSubscribed)
        await store.finish()
        #expect(store.state.stepPace == nil)
        // The suite clears the tour's answers, so the start is the goal of a reader never asked.
        #expect(store.state.starterGoal == 5_000)
    }

    // The arithmetic behind the week - which days count, the rounding, the two-week
    // limit and the window - is `StepPace`'s own, and is tested beside it in
    // `ProgressionTests`, now that onboarding's plan page reads it too.
}

// MARK: - The prices page's companion

/// The companion the reader chose, as the prices page's wall and the showcase draw it - the
/// prices' headline names nobody: it is "Unlock Pixfin to reach your step goal" for every
/// reader - and the yearly card's price a month, composed from StoreKit's numbers.
///
/// Built on states handed their companion directly, so nothing here writes the tour's answers
/// and the cases cannot seed one another.
extension PaywallFeatureTests {

    /// The paywall a tour opens after choosing `speciesID` and naming it `name`.
    private static func tourPaywall(_ speciesID: Species.ID, name: String?) throws -> PaywallFeature.State {
        let species = try #require(CreatureCarouselRoster.species(id: speciesID))
        return PaywallFeature.State(
            entryPoint: .onboardingCompleted,
            presentation: .guided,
            companion: .init(species: species, journeyID: CreatureCarouselRoster.journeyID(of: speciesID), name: name)
        )
    }

    @Test("the tour's companion is the one the wall holds still and the showcase draws")
    func pagesDrawTheToursCompanion() throws {
        let state = try Self.tourPaywall("jellyfish", name: "Pip")
        #expect(state.chosenSpecies?.id == "jellyfish")
        #expect(state.drawnCompanion?.id == "jellyfish")
    }

    /// With nobody chosen the wall features nobody, while the showcase's tank holds page one's
    /// betta.
    @Test("with nobody chosen the wall features nobody, and the showcase draws page one's betta")
    func pagesWithoutAChoice() {
        let state = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided, companion: nil)
        #expect(state.chosenSpecies == nil)
        #expect(state.drawnCompanion?.id == PaywallFeature.standInSpeciesID)
    }

    /// A creature chosen on the new-tank gate's carousel is the one the wall features and the
    /// showcase draws.
    @Test("a creature chosen on the carousel is the one the pages draw")
    func pagesFollowTheCarouselsChoice() async throws {
        let octopus = try #require(CreatureCarouselRoster.species(id: "octopus"))
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .newTankGate,
            presentation: .guided,
            companion: nil
        )) {
            PaywallFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        #expect(store.state.drawnCompanion?.id == PaywallFeature.standInSpeciesID)

        await store.send(.creatureChosen(octopus)) {
            $0.chosenSpecies = octopus
            $0.chosenJourneyID = CreatureCarouselRoster.journeyID(of: "octopus")
        }
        #expect(store.state.drawnCompanion?.id == "octopus")

        await store.finish()
    }

    // MARK: The yearly card's price a month

    /// A US storefront's style, pinned so the figures do not follow the test machine's region.
    private static let usStyle = Decimal.FormatStyle.Currency(code: "USD", locale: Locale(identifier: "en_US"))

    /// A US-storefront product at `price`, formatted in `usStyle`.
    private static func product(_ plan: SubscriptionPlan, _ price: String) throws -> SubscriptionProductInfo {
        SubscriptionProductInfo(
            plan: plan,
            displayPrice: price,
            price: try #require(Decimal(string: price.filter { $0.isNumber || $0 == "." })),
            currencyCode: "USD",
            priceFormatStyle: usStyle
        )
    }

    /// $44.99 is $3.7492 a month, which the storefront's style rounds to the cent - up, here, so
    /// the figure never undersells what a month costs by more than half a cent.
    @Test("the yearly price a month is the year's price over twelve, rounded by the product's own style")
    func perMonthPriceIsTheYearOverTwelve() throws {
        let yearly = try Self.product(.yearly, "$44.99")
        #expect(PaywallFeature.monthlyEquivalent(of: yearly) == "$3.75")

        // Another storefront keeps its own conventions: the figure comes out in the same format
        // StoreKit gave the yearly price, whatever the device's region.
        let euro = Decimal.FormatStyle.Currency(code: "EUR", locale: Locale(identifier: "de_DE"))
        let euroYearly = SubscriptionProductInfo(
            plan: .yearly,
            displayPrice: "34,99 €",
            price: try #require(Decimal(string: "34.99")),
            currencyCode: "EUR",
            priceFormatStyle: euro
        )
        let expected = try #require(Decimal(string: "2.92")).formatted(euro)
        #expect(PaywallFeature.monthlyEquivalent(of: euroYearly) == expected)
    }

    /// Composed from the yearly product alone, and nothing until it has landed: never a made-up
    /// number while the prices load or after a fetch that failed, and never from the monthly
    /// product, whose card shows its own price.
    @Test("the price a month waits for the yearly product")
    func perMonthPriceWaitsForTheYearlyProduct() throws {
        var state = PaywallFeature.State(entryPoint: .launchGate)
        #expect(state.yearlyPerMonthPrice == nil)

        state.productInfos[.monthly] = try Self.product(.monthly, "$9.99")
        #expect(state.yearlyPerMonthPrice == nil)

        state.productInfos[.yearly] = try Self.product(.yearly, "$44.99")
        #expect(state.yearlyPerMonthPrice == "$3.75")
    }

    /// The yearly card's badge: the yearly plan against twelve months of the monthly one,
    /// rounded down so it never claims more than the prices give - $44.99 against $9.99 is
    /// 62.47%, so 62. Nothing until both are priced, and nothing where the yearly plan saves
    /// nothing.
    @Test("the yearly saving is rounded down and waits for both prices")
    func yearlySavingPercent() {
        var state = PaywallFeature.State(entryPoint: .launchGate)
        #expect(state.yearlySavingPercent == nil)

        state.productInfos[.yearly] = SubscriptionProductInfo(plan: .yearly, displayPrice: "$44.99", price: Decimal(string: "44.99")!, currencyCode: "USD")
        #expect(state.yearlySavingPercent == nil)

        state.productInfos[.monthly] = SubscriptionProductInfo(plan: .monthly, displayPrice: "$9.99", price: Decimal(string: "9.99")!, currencyCode: "USD")
        #expect(state.yearlySavingPercent == 62)

        state.productInfos[.yearly] = SubscriptionProductInfo(plan: .yearly, displayPrice: "$119.88", price: Decimal(string: "119.88")!, currencyCode: "USD")
        #expect(state.yearlySavingPercent == nil)
    }

    /// The badge and the line under the yearly plan's name promise the free trial only once
    /// StoreKit has said this Apple ID can still start it.
    @Test("the yearly trial is promised only on StoreKit's word")
    func yearlyTrialAvailability() {
        var state = PaywallFeature.State(entryPoint: .launchGate)
        #expect(!state.isYearlyTrialAvailable)

        state.productInfos[.yearly] = SubscriptionProductInfo(plan: .yearly, displayPrice: "$44.99", price: Decimal(string: "44.99")!, currencyCode: "USD")
        #expect(!state.isYearlyTrialAvailable)

        state.productInfos[.yearly] = SubscriptionProductInfo(plan: .yearly, displayPrice: "$44.99", price: Decimal(string: "44.99")!, currencyCode: "USD", freeTrialDuration: .init(day: 14))
        #expect(state.isYearlyTrialAvailable)
    }
}

/// A week of step counts, oldest first. Only the counts matter to the reducer; the days
/// are there because `DayCount` carries one. At file scope rather than on the suite so
/// the parameterized cases above, which are not main-actor isolated, can build one.
private func stepWeek(_ counts: [Int]) -> [DayCount] {
    let end = Date(timeIntervalSince1970: 1_789_000_000)
    return counts.enumerated().map { offset, count in
        let day = end.addingTimeInterval(Double(offset - counts.count) * 86_400)
        return DayCount(day: DayKey(day), count: count)
    }
}

/// Hands back a scripted week of steps and records each window it is asked for. The
/// only read the paywall makes is `dailySteps`; everything else answers inertly.
private struct StubStepHistory: HealthKitService {

    var result: Result<[DayCount], any Error> = .success([])
    let requested = LockIsolated<[(from: Date, to: Date)]>([])

    func requestAuthorization() async throws -> Bool { true }

    func cumulativeSteps(since startDate: Date) async throws -> Int { 0 }

    func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        requested.withValue { $0.append((from: from, to: to)) }
        return try result.get()
    }


    func stepUpdates(since startDate: Date) -> AsyncStream<Int> {
        AsyncStream { $0.finish() }
    }
}

private struct StubSubscriptionService: SubscriptionService {

    var current: Entitlement = .notSubscribed
    var refresh: Result<Entitlement, Error> = .success(.notSubscribed)
    var purchase: Result<Entitlement, Error> = .success(.notSubscribed)
    var restore: Result<Entitlement, Error> = .success(.notSubscribed)
    var productInfos: [SubscriptionProductInfo] = SubscriptionProductInfo.mocks
    var productsError: Error?

    func currentEntitlement() async -> Entitlement { current }

    func refreshEntitlements() async throws -> Entitlement {
        try refresh.get()
    }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try purchase.get()
    }

    func restorePurchases() async throws -> Entitlement {
        try restore.get()
    }

    func products() async throws -> [SubscriptionProductInfo] {
        if let productsError { throw productsError }
        return productInfos
    }
}

/// Hands back one scripted entitlement per read, repeating the last, and counts the reads.
/// What the redemption re-check needs: proof that it reads again when the first answer is
/// free, and that it does not keep reading after that.
private struct SequencedEntitlementService: SubscriptionService {

    let entitlements: [Entitlement]
    let reads = LockIsolated(0)

    func currentEntitlement() async -> Entitlement {
        let index = reads.withValue { count in
            defer { count += 1 }
            return count
        }
        return entitlements[min(index, entitlements.count - 1)]
    }

    func refreshEntitlements() async throws -> Entitlement { await currentEntitlement() }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement { .notSubscribed }

    func restorePurchases() async throws -> Entitlement { .notSubscribed }
}

// MARK: - The special offer on its own (the resubscribe banner)

extension PaywallFeatureTests {

    private static func specialOfferAlone() -> PaywallFeature.State {
        PaywallFeature.State(entryPoint: .resubscribeBanner, presentation: .specialOffer)
    }

    @Test("opened from the resubscribe banner, the special offer is up from the start, with nothing chosen")
    func specialOfferAloneOpensOnTheOffer() {
        let state = Self.specialOfferAlone()
        #expect(state.showsSpecialOffer)
        #expect(state.guidedSteps == [.plans])
        #expect(state.chosenSpecies == nil)
    }

    /// The offer draws no week, so Health is never asked - the unimplemented service fails the
    /// test if it is - and its impression names the offer's own screen.
    @Test("its load reads no week, prices the offer, and reports the offer's screen")
    func specialOfferAloneLoadsPricesOnly() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.specialOfferAlone()) {
            PaywallFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = SubscriptionProductInfo.mocksByPlan
            $0.priceLoadState = .loaded
        }
        await store.receive(\.entitlementResolved, .notSubscribed)

        await store.finish()
        #expect(await recorder.commands == [
            .screen(.paywallSpecialOffer),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:   .string("resubscribe_banner"),
                .presentation: .string("special_offer"),
            ])),
            .track(.init(id: .paywallPricesLoaded, properties: [
                .entryPoint:   .string("resubscribe_banner"),
                .presentation: .string("special_offer"),
                .productCount: .int(3),
            ])),
        ])
    }

    /// Prices that arrive without the offer, or without the monthly plan it strikes through,
    /// would leave the offer's screen empty; they are a failure, and draw the retry.
    @Test("prices that cannot draw the offer are a failure, and are reported as one")
    func specialOfferAloneNeedsItsTwoPrices() async {
        let recorder = RecordingAnalyticsProvider()
        let withoutTheOffer = SubscriptionProductInfo.mocks.filter { $0.plan != .yearlyDiscount }
        let store = TestStore(initialState: Self.specialOfferAlone()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.productsResponse(.success(withoutTheOffer))) {
            $0.productInfos = Dictionary(uniqueKeysWithValues: withoutTheOffer.map { ($0.plan, $0) })
            $0.priceLoadState = .failed
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .paywallPricesLoadFailed, properties: [
                .entryPoint:   .string("resubscribe_banner"),
                .presentation: .string("special_offer"),
                .failureReason: .string("missing_required_products"), .productCount: .int(2),
            ])),
        ])

        // The same prices are no failure behind the gate, which draws the plans first.
        #expect(!PaywallFeature.pricesFailed(withoutTheOffer, presentation: .guided))
        #expect(PaywallFeature.pricesFailed([], presentation: .guided))
    }

    /// There are no prices under the offer to go back to, so its close is the presentation's.
    /// The presenter announces the screen it closes onto, so the offer reports only the close.
    @Test("its close asks the presenter to take it down, and reports only the close")
    func specialOfferAloneCloseDismisses() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.specialOfferAlone()
        initial.productInfos = SubscriptionProductInfo.mocksByPlan
        initial.priceLoadState = .loaded
        initial.errorMessage = .purchaseCancelled
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.specialOfferCloseTapped) { $0.errorMessage = nil }
        await store.receive(\.delegate.dismissed)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .paywallSpecialOfferClosed, properties: [
                .entryPoint:   .string("resubscribe_banner"),
                .presentation: .string("special_offer"),
            ])),
        ])
    }

    /// The claim buys the discounted yearly plan, as it does over the prices, and a purchase
    /// that lands premium hands back to the presenter. The reader is premium already - they are
    /// still inside the period they cancelled - which is fine: the purchase is what switches
    /// renewal back on.
    @Test("its claim buys the discounted yearly plan and hands back to the presenter")
    func specialOfferAloneClaimSubscribes() async {
        let resubscribed = Entitlement(status: .subscribed(renewsOn: Self.fixedNow.addingTimeInterval(86_400)))
        var initial = Self.specialOfferAlone()
        initial.productInfos = SubscriptionProductInfo.mocksByPlan
        initial.priceLoadState = .loaded
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(purchase: .success(resubscribed))
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.specialOfferClaimTapped) {
            $0.isLoading = true
            $0.isPurchasingSpecialOffer = true
        }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.isPurchasingSpecialOffer = false
            $0.entitlement = resubscribed
        }
        await store.receive(\.delegate.subscribed)
    }
}

// MARK: - The reminder page

extension PaywallFeatureTests {

    /// A guided presentation standing on the reminder page, the trial on offer and its days
    /// drawn from `fixedNow`, with the pick the arrival preselects unless one is given.
    private static func onTheReminder(lead: TrialReminder.Lead = .twoDays) -> PaywallFeature.State {
        var state = guided()
        state.step = .reminder
        state.reminderTrialEnd = reminderTrialEnd
        state.reminderLead = lead
        return state
    }

    private static let guidedFunnel: [AnalyticsParameterId: AnalyticsValue] = [
        .entryPoint:   .string("launch_gate"),
        .presentation: .string("guided"),
    ]

    private static func funnel(_ own: [AnalyticsParameterId: AnalyticsValue]) -> [AnalyticsParameterId: AnalyticsValue] {
        own.merging(guidedFunnel) { mine, _ in mine }
    }

    /// Every pick is reported with the day it names, changes of mind included; the day already
    /// picked, tapped again - the preselected two days, here - is not a second pick.
    @Test("a day picked on the reminder page is kept and reported; re-picking it changes nothing")
    func reminderDayPicked() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.onTheReminder()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.reminderLeadSelected(.twoDays))
        await store.send(.reminderLeadSelected(.threeDays)) { $0.reminderLead = .threeDays }
        await store.send(.reminderLeadSelected(.twoDays)) { $0.reminderLead = .twoDays }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .paywallReminderDayChosen, properties: Self.funnel([.daysBefore: .int(3)]))),
            .track(.init(id: .paywallReminderDayChosen, properties: Self.funnel([.daysBefore: .int(2)]))),
        ])
    }

    /// "2 days before" is preselected the first time the page comes on screen, so its button
    /// moves on at once, as the prices page's does with Yearly. A pick the reader changed is
    /// kept when they come back to the page.
    @Test("arriving on the reminder page preselects two days; a changed pick is kept on a return")
    func reminderPreselectsTwoDays() async {
        var initial = Self.guided()
        initial.step = .showcase
        #expect(initial.reminderLead == nil, "nothing is picked before the page is seen")
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.nextTapped) {
            $0.step = .reminder
            $0.reminderTrialEnd = Self.reminderTrialEnd
            $0.reminderLead = .twoDays
        }
        await store.send(.reminderLeadSelected(.threeDays)) { $0.reminderLead = .threeDays }
        await store.send(.backTapped) {
            $0.moveDirection = .back
            $0.step = .showcase
        }
        await store.send(.nextTapped) {
            $0.moveDirection = .forward
            $0.step = .reminder
        }
        #expect(store.state.reminderLead == .threeDays)

        await store.finish()
    }

    /// Notifications already on: the button moves straight on to the prices, asking nothing.
    @Test("with notifications on, the button moves on to the prices")
    func reminderContinueWithNotificationsOn() async {
        let recorder = RecordingAnalyticsProvider()
        let notifications = StubNotifications(authorization: .authorized)
        let store = TestStore(initialState: Self.onTheReminder(lead: .twoDays)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.notificationsService = notifications
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.reminderContinueTapped) { $0.isCheckingNotifications = true }
        await store.receive(\.reminderAuthorizationRead, .authorized) {
            $0.isCheckingNotifications = false
            $0.step = .plans
        }

        await store.finish()
        #expect(notifications.prompts.value == 0)
        #expect(await recorder.commands == [
            .track(.init(id: .paywallReminderContinueTapped, properties: Self.funnel([.daysBefore: .int(2)]))),
        ])
    }

    /// Never asked: the button puts up the system prompt, and moves on to the prices whatever
    /// the reader answers - allowed, declined, or a prompt that could not be shown.
    @Test("never asked: the button asks, then moves on whatever the answer", arguments: [true, false, nil] as [Bool?])
    func reminderContinueAsksForNotifications(answer: Bool?) async {
        let recorder = RecordingAnalyticsProvider()
        let notifications = StubNotifications(authorization: .notDetermined, promptAnswer: answer)
        let store = TestStore(initialState: Self.onTheReminder(lead: .threeDays)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.notificationsService = notifications
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.reminderContinueTapped) { $0.isCheckingNotifications = true }
        await store.receive(\.reminderAuthorizationRead, .notDetermined)
        await store.receive(\.reminderPermissionAnswered, answer) {
            $0.isCheckingNotifications = false
            $0.step = .plans
        }

        await store.finish()
        #expect(notifications.prompts.value == 1)
        #expect(await recorder.commands == [
            .track(.init(id: .paywallReminderContinueTapped, properties: Self.funnel([.daysBefore: .int(3)]))),
            .track(.init(id: .paywallNotificationsAuthResolved, properties: Self.funnel([.granted: .bool(answer ?? false)]))),
        ])
    }

    /// Declined before, so iOS will not ask again: the button puts up the friendly word that
    /// the reminder needs notifications on. Open Settings opens Pixfin's notification settings
    /// and leaves the reader on the page, where the button reads the permission again.
    @Test("declined before: the word goes up, and Open Settings opens notification settings")
    func reminderContinueWithNotificationsOffOpensSettings() async {
        let recorder = RecordingAnalyticsProvider()
        let opened = LockIsolated<[URL]>([])
        let store = TestStore(initialState: Self.onTheReminder(lead: .twoDays)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.notificationsService = StubNotifications(authorization: .denied)
            $0.openURL = OpenURLEffect { url in
                opened.withValue { $0.append(url) }
                return true
            }
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.reminderContinueTapped) { $0.isCheckingNotifications = true }
        await store.receive(\.reminderAuthorizationRead, .denied) {
            $0.isCheckingNotifications = false
            $0.notificationsOffAlert = PaywallFeature.notificationsOffAlertState
        }
        await store.send(.notificationsOffAlert(.presented(.openSettings))) {
            $0.notificationsOffAlert = nil
        }

        await store.finish()
        #expect(store.state.step == .reminder, "the reader comes back to the page")
        #expect(opened.value == [PaywallFeature.notificationSettingsURL].compactMap { $0 })
        #expect(await recorder.commands == [
            .track(.init(id: .paywallReminderContinueTapped, properties: Self.funnel([.daysBefore: .int(2)]))),
            .track(.init(id: .paywallNotificationsOffShown, properties: Self.guidedFunnel)),
            .track(.init(id: .paywallNotificationsOpenSettingsTapped, properties: Self.guidedFunnel)),
        ])
    }

    /// Every way off the page leads forward: Not now moves on to the prices without
    /// notifications.
    @Test("declined before: Not now moves on to the prices")
    func reminderNotificationsOffNotNow() async {
        let store = TestStore(initialState: Self.onTheReminder(lead: .twoDays)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.notificationsService = StubNotifications(authorization: .denied)
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.reminderContinueTapped) { $0.isCheckingNotifications = true }
        await store.receive(\.reminderAuthorizationRead, .denied) {
            $0.isCheckingNotifications = false
            $0.notificationsOffAlert = PaywallFeature.notificationsOffAlertState
        }
        await store.send(.notificationsOffAlert(.presented(.notNow))) {
            $0.notificationsOffAlert = nil
            $0.step = .plans
        }

        await store.finish()
    }

    /// The prices go back to the reminder while the trial is on offer, with the reader's pick
    /// still there, and its days drawn again from now.
    @Test("with a trial on offer, the prices go back to the reminder, the pick kept")
    func pricesGoBackToTheReminder() async {
        var initial = Self.guided()
        initial.step = .plans
        initial.reminderLead = .threeDays
        #expect(initial.previousGuidedStep == .reminder)
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.backTapped) {
            $0.moveDirection = .back
            $0.step = .reminder
            $0.reminderTrialEnd = Self.reminderTrialEnd
        }
        #expect(store.state.reminderLead == .threeDays)

        await store.finish()
    }

    // MARK: Queued at the purchase

    /// The reminder a purchase of `trialEntitlement` queues at `fixedNow` for `lead`, worked out
    /// by the same rule with the calendar the reducer uses. The rule's own arithmetic is
    /// `TrialReminderTests`'; what these pin is that a purchase hands it the right trial, day,
    /// name and walk time.
    private static func expectedReminder(
        _ lead: TrialReminder.Lead,
        name: String? = nil,
        walkTime: OnboardingProfile.WalkTime? = nil
    ) throws -> QueuedTrialReminder {
        QueuedTrialReminder(try #require(TrialReminder(
            trialEnd: Date(timeIntervalSince1970: 1_800_000_000),
            lead: lead,
            walkTime: walkTime,
            name: name,
            now: fixedNow,
            calendar: .current
        )))
    }

    /// The yearly plan's purchase starts the free trial, so it queues the reminder for the day
    /// picked before it hands back: the presenter takes the sheet down on `.subscribed`, and a
    /// presentation's effects go with it. Queued whatever the permission; `authorized` says
    /// whether it will show.
    @Test("a yearly purchase that starts the trial queues the reminder for the day picked, then hands back",
          arguments: [NotificationAuthorization.authorized, .denied])
    func purchaseQueuesTheReminder(authorization: NotificationAuthorization) async throws {
        let recorder = RecordingAnalyticsProvider()
        let notifications = StubNotifications(authorization: authorization)
        var initial = Self.guided()
        initial.step = .plans
        initial.reminderLead = .threeDays
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.notificationsService = notifications
            $0.subscriptionService = StubSubscriptionService(purchase: .success(Self.trialEntitlement))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.trialReminderQueued)
        await store.receive(\.delegate.subscribed, .init(entitlement: Self.trialEntitlement))

        await store.finish()
        #expect(notifications.queued.value == [try Self.expectedReminder(.threeDays)])
        #expect(await recorder.commands.contains(.track(.init(
            id: .trialReminderQueued,
            properties: Self.funnel([
                .authorized: .bool(authorization == .authorized),
                .daysBefore: .int(3),
            ])
        ))))
    }

    /// The reminder speaks of the companion by the name the reader gave it, and comes at the
    /// walk time the tour asked for.
    @Test("the reminder names the tour's companion and comes at its walk time")
    func reminderUsesTheToursNameAndWalkTime() async throws {
        let walkTime = OnboardingProfile.WalkTime(option: .evening, hour: 19, minute: 30)
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, name: "Pip")
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0.walkTime = walkTime }

        let notifications = StubNotifications()
        var initial = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
        initial.productInfos = SubscriptionProductInfo.mocksByPlan
        initial.step = .plans
        initial.reminderLead = .twoDays
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.notificationsService = notifications
            $0.subscriptionService = StubSubscriptionService(purchase: .success(Self.trialEntitlement))
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        store.exhaustivity = .off

        await store.send(.subscribeTapped)
        await store.receive(\.delegate.subscribed)

        await store.finish()
        let expected = try Self.expectedReminder(.twoDays, name: "Pip", walkTime: walkTime)
        #expect(notifications.queued.value == [expected])
        #expect(expected.body.contains("Pip"))
    }

    /// A route that never drew the reminder page (no pick: the Home Screen gift opens on the
    /// prices), the monthly plan, or the special offer's own three days: nothing to remind of
    /// that the page asked about. None of them reaches the notification service - or the clock,
    /// which only the reminder's arithmetic reads. Neither is overridden here, so either one
    /// being reached fails the test.
    @Test("a purchase with the reminder page unseen, on Monthly, or of the special offer queues nothing",
          arguments: ["no pick", "monthly", "special offer"])
    func purchaseWithoutAPromisedReminderQueuesNothing(purchase: String) async {
        var initial = Self.guided()
        initial.step = .plans
        initial.reminderLead = purchase == "no pick" ? nil : .twoDays
        if purchase == "monthly" { initial.selectedPlan = .monthly }
        if purchase == "special offer" { initial.showsSpecialOffer = true }
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.subscriptionService = StubSubscriptionService(purchase: .success(Self.trialEntitlement))
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        store.exhaustivity = .off

        await store.send(purchase == "special offer" ? .specialOfferClaimTapped : .subscribeTapped)
        await store.receive(\.delegate.subscribed)

        await store.finish()
    }

    /// A reminder the system refuses holds nothing up: the reader has paid, and there is
    /// nothing they could do about it here. It reports nothing either.
    @Test("a reminder the system refuses still hands back, and reports nothing")
    func refusedReminderStillHandsBack() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.guided()
        initial.step = .plans
        initial.reminderLead = .twoDays
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.notificationsService = StubNotifications(scheduleError: StubError.boom)
            $0.subscriptionService = StubSubscriptionService(purchase: .success(Self.trialEntitlement))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, .init(entitlement: Self.trialEntitlement))

        await store.finish()
        #expect(await !recorder.commands.contains { command in
            if case let .track(event) = command { return event.id == .trialReminderQueued }
            return false
        })
    }
}

/// Answers the notification permission with `authorization` and the prompt with `promptAnswer`,
/// and records every trial reminder queued and every prompt put up. It never touches the walk
/// reminders, so those calls fail the test.
private struct StubNotifications: NotificationsService {

    var authorization: NotificationAuthorization = .authorized
    /// The prompt's answer: `nil` throws, as a prompt that could not be shown does.
    var promptAnswer: Bool? = true
    var scheduleError: (any Error)?
    let queued = LockIsolated<[QueuedTrialReminder]>([])
    let prompts = LockIsolated(0)

    func requestAuthorization() async throws -> Bool {
        prompts.withValue { $0 += 1 }
        guard let promptAnswer else { throw StubError.boom }
        return promptAnswer
    }

    func isAuthorized() async -> Bool { authorization == .authorized }

    func authorizationStatus() async -> NotificationAuthorization { authorization }

    func scheduleReminders(_ requests: [WalkReminderRequest]) async throws {
        Issue.record("The paywall never queues walk reminders")
    }

    func cancelAllReminders() async {
        Issue.record("The paywall never cancels walk reminders")
    }

    func scheduleTrialReminder(at date: Date, title: String, body: String) async throws {
        if let scheduleError { throw scheduleError }
        queued.withValue { $0.append(QueuedTrialReminder(date: date, title: title, body: body)) }
    }

    func hasPendingTrialReminder() async -> Bool { !queued.value.isEmpty }

    func cancelTrialReminder() async { queued.setValue([]) }
}

/// A trial reminder as it was handed to the notification service: when, and its words.
private struct QueuedTrialReminder: Equatable {
    let date: Date
    let title: String
    let body: String

    init(date: Date, title: String, body: String) {
        self.date = date
        self.title = title
        self.body = body
    }

    init(_ reminder: TrialReminder) {
        self.init(date: reminder.fireDate, title: reminder.title, body: reminder.body)
    }
}
