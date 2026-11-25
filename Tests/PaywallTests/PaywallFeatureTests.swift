import Analytics
import AppDependencies
import AppTesting
import AudioServices
import ComposableArchitecture
import CreatureCarousel
import CreatureSimulation
import Diver
import Foundation
import Models
import Sharing
import SharedUI
import Testing

@testable import Paywall

@MainActor
struct PaywallFeatureTests {

    /// Eurozone prices — deliberately non-USD, with a decimal COMMA in the
    /// display string, so any code that reconstructs a number by parsing the
    /// formatted price fails loudly instead of silently reading 34,99 as 3499.
    /// Any fixed moment.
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
        // The launch gate follows the tour while this counter is zero, as on a new
        // install.
        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        $lifetimeTanksStarted.withLock { $0 = 0 }
        // The paywall the tour opens reads the companion the tour chose from the
        // tour's answers (`PaywallFeature.tourCompanion`), so they are ambient too.
        // Cleared, so only a test that writes one meets a seeded paywall.
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0 = OnboardingProfile() }
        // A tank kept at the new-tank flow's door opens every gate that can start it, and
        // the Keychain's record of a started tank ends the launch gate's following of the
        // tour, so both are ambient too. Cleared, so only a test that writes one meets it.
        @Shared(.newTankDraft) var draft: NewTankDraft?
        @Shared(.firstTankStarted) var firstTankStarted: Bool
        $draft.withLock { $0 = nil }
        $firstTankStarted.withLock { $0 = false }
        // The recap's first day is the plan's start when that is earlier than the first tank,
        // so the plan's slice is ambient too.
        @Shared(.planStartedOn) var planStartedOn: DayKey?
        $planStartedOn.withLock { $0 = nil }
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
            $0.subscriptionService = service
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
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
            $0.subscriptionService = StubSubscriptionService(
                current: .notSubscribed,
                purchase: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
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
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed, productInfos: euroPrices)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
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
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed, productsError: StubError.boom)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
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
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed, productInfos: [])
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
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

    /// The guided flow reports the page the link was tapped on, which is the prices, its
    /// only page now.
    @Test("redeemCodeTapped on the guided flow carries the page it was tapped on")
    func redeemCodeTappedOnGuidedFlowCarriesStep() async {
        let recorder = RecordingAnalyticsProvider()
        let step = PaywallFeature.GuidedStep.plans
        let initial = PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)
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

    /// A guided presentation with its prices loaded. The launch gate by default.
    private static func guided(entryPoint: PaywallEntryPoint = .launchGate) -> PaywallFeature.State {
        var state = PaywallFeature.State(entryPoint: entryPoint, presentation: .guided)
        state.productInfos = SubscriptionProductInfo.mocksByPlan
        state.priceLoadState = .loaded
        return state
    }

    /// The prices are the whole flow on every presentation. The new-tank gate's carousel came
    /// before them until its gate moved to the new-tank flow's naming confirm, and the
    /// showcase and the reminder stood between them until the tour stopped ending on the
    /// paywall, whatever StoreKit said about the trial.
    @Test("every presentation is the prices alone")
    func guidedStepsAreThePrices() {
        for entryPoint in PaywallEntryPoint.allCases {
            for presentation in [PaywallFeature.Presentation.guided, .standard] {
                var state = PaywallFeature.State(entryPoint: entryPoint, presentation: presentation)
                #expect(state.guidedSteps == [.plans], "\(entryPoint) \(presentation)")
                #expect(state.step == .plans, "\(entryPoint) \(presentation)")
                state.productInfos[.yearly] = SubscriptionProductInfo.mocksByPlan[.yearly]?.withoutFreeTrial()
                #expect(state.guidedSteps == [.plans], "a used-up trial changes no page")
            }
        }
    }

    /// StoreKit's answer changes nothing about the pages: a reader standing on the prices stays
    /// there.
    @Test("a used-up trial leaves the reader where they are")
    func usedTrialChangesThePricesWords() async throws {
        let jellyfish = try #require(CreatureCarouselRoster.species(id: "jellyfish"))
        let initial = PaywallFeature.State(
            entryPoint: .onboardingCompleted,
            presentation: .guided,
            companion: .init(species: jellyfish, journeyID: CreatureCarouselRoster.journeyID(of: "jellyfish"), name: "Pip")
        )
        #expect(initial.step == .plans, "a paywall with the tour's choice opens on the prices")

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
        #expect(store.state.guidedSteps == [.plans])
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

    /// The analytics `step` names are the enum's raw values, so they are frozen, and the
    /// retired pages' names stay retired: the new-tank gate's carousel `value`, the old trial
    /// timeline's `trial`, the free trial's offer and reminder, which sat before the prices in
    /// the 3.0.0 TestFlight builds, the walk page's `walk`, folded into the showcase, and the
    /// showcase and the reminder page themselves.
    @Test("the prices report under their own name; the retired pages' names stay retired")
    func guidedStepNames() {
        #expect(PaywallFeature.GuidedStep.allCases.map(\.rawValue) == ["plans"])
        for retired in ["value", "trial", "trial_offer", "trial_reminder", "walk", "showcase", "reminder"] {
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
}

// MARK: - The tank kept at the door

/// The new-tank flow's naming confirm is the door: past the free first tank, a reader who
/// does not pay has the tank they just chose and named kept (`NewTankDraft`), and every
/// paywall that can start it opens on it.
extension PaywallFeatureTests {

    private static let jellyfish = BundledSpeciesRepository().species(id: "jellyfish")!
    private static let betta = BundledSpeciesRepository().species(id: "betta")!

    /// The gate the draft is kept at, as every event from it reports it.
    private static let newTankEntryPoint = AnalyticsValue.string(PaywallEntryPoint.newTankGate.rawValue)

    /// A scene other than the one the tour's carousel draws the betta in, so a test can tell
    /// the draft's water from a fallback.
    private static let bettaDraft = NewTankDraft(
        species: betta,
        journeyID: "freshwater-planted",
        name: "Ruby",
        variantID: "betta-koi"
    )

    private static func writeDraft(_ draft: NewTankDraft?) {
        @Shared(.newTankDraft) var stored: NewTankDraft?
        $stored.withLock { $0 = draft }
    }

    @Test("every gate that can start a tank opens on the kept tank: its creature, water, name and colouring")
    func gatesOpenOnTheDraft() {
        Self.writeDraft(Self.bettaDraft)

        for entryPoint in [PaywallEntryPoint.newTankGate, .launchGate, .homeScreenGift] {
            let state = PaywallFeature.State(entryPoint: entryPoint, presentation: .guided)
            #expect(state.chosenSpecies == Self.betta, "\(entryPoint)")
            #expect(state.chosenJourneyID == "freshwater-planted", "\(entryPoint)")
            #expect(state.chosenName == "Ruby", "\(entryPoint)")
            #expect(state.chosenVariantID == "betta-koi", "\(entryPoint)")
        }
        // The standard sheet carries no choice.
        #expect(PaywallFeature.State(entryPoint: .newTankGate, presentation: .standard).chosenSpecies == nil)
    }

    // MARK: Pixfin's recap

    private static func record(
        _ name: String,
        species: Species,
        completedAt: Date,
        days: Int = 12,
        steps: Int = 41_203,
        variantID: String? = nil
    ) -> GalleryRecord {
        GalleryRecord(
            tankID: UUID(),
            tankOrdinal: 1,
            creatureName: name,
            species: species,
            theme: species.theme,
            startedAt: completedAt.addingTimeInterval(-Double(days) * 86_400),
            completedAt: completedAt,
            daysToComplete: days,
            totalSteps: steps,
            seed: 1,
            variantID: variantID
        )
    }

    @Test("the recap is the creature matured last, its tank's days and steps, and the species the Gallery holds")
    func recapIsTheLastFinishedTank() {
        let records = [
            Self.record("Bubbles", species: Self.octopus, completedAt: Self.fixedNow, days: 9, steps: 52_000, variantID: "octopus-blue"),
            Self.record("Inky", species: Self.octopus, completedAt: Self.fixedNow.addingTimeInterval(-86_400 * 30)),
            Self.record("Ruby", species: Self.betta, completedAt: Self.fixedNow.addingTimeInterval(-86_400 * 60)),
        ]
        let catalog = [Self.octopus, Self.betta, Self.jellyfish]

        let recap = PaywallFeature.recap(records: records, catalog: catalog)

        #expect(recap == PaywallFeature.Recap(
            name: "Bubbles",
            species: Self.octopus,
            variantID: "octopus-blue",
            days: 9,
            steps: 52_000,
            speciesFound: 2,
            speciesTotal: 3,
            tankStartedAt: Self.fixedNow.addingTimeInterval(-86_400 * 9),
            tankCompletedAt: Self.fixedNow,
            // No plan: the first tank's start, Ruby's, is the day the reader met Pixfin.
            firstDay: DayKey(Self.fixedNow.addingTimeInterval(-86_400 * (60 + 12)))
        ))
        #expect(PaywallFeature.recap(records: [], catalog: catalog) == nil)
    }

    @Test("the recap counts the memories the finished creature's tank kept, and no other tank's")
    func recapCountsTheFinishedTanksMemories() {
        let bubbles = Self.record("Bubbles", species: Self.octopus, completedAt: Self.fixedNow)
        let inky = Self.record("Inky", species: Self.octopus, completedAt: Self.fixedNow.addingTimeInterval(-86_400 * 30))
        func memory(_ tankID: UUID, daysAgo: Double) -> TankMemory {
            TankMemory(
                id: UUID(), tankID: tankID, stageIndex: 0,
                createdAt: Self.fixedNow.addingTimeInterval(-86_400 * daysAgo), photoID: UUID()
            )
        }
        let memories = [
            memory(bubbles.tankID, daysAgo: 2),
            memory(inky.tankID, daysAgo: 31),
            memory(bubbles.tankID, daysAgo: 1),
        ]

        #expect(PaywallFeature.recap(records: [bubbles, inky], catalog: [Self.octopus], memories: memories)?.memories == 2)
        #expect(PaywallFeature.recap(records: [bubbles, inky], catalog: [Self.octopus])?.memories == 0)
    }

    @Test("the day the reader met Pixfin is the earlier of the plan's start and the first tank's")
    func recapFirstDayIsTheEarlierStart() {
        let records = [Self.record("Bubbles", species: Self.octopus, completedAt: Self.fixedNow, days: 9)]
        let tankDay = DayKey(Self.fixedNow.addingTimeInterval(-86_400 * 9))
        let earlier = tankDay.adding(days: -40, in: .current)!
        let later = tankDay.adding(days: 3, in: .current)!

        #expect(PaywallFeature.recap(records: records, catalog: [Self.octopus], planStartedOn: earlier)?.firstDay == earlier)
        // A reader from before the plan existed met Pixfin on their first tank, not on the plan's day.
        #expect(PaywallFeature.recap(records: records, catalog: [Self.octopus], planStartedOn: later)?.firstDay == tankDay)
    }

    // MARK: Pixfin's walking before and after

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private static func utcDate(_ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
        utc.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private static func counts(from start: DayKey, _ steps: [Int]) -> [DayCount] {
        steps.enumerated().map { DayCount(day: start.adding(days: $0.offset, in: utc)!, count: $0.element) }
    }

    /// Met on 1 September; the finished tank ran from that evening to noon on 8 September.
    private static let walkingRecap = PaywallFeature.Recap(
        name: "Bubbles", species: octopus, variantID: nil,
        days: 8, steps: 41_203, speciesFound: 3, speciesTotal: 32,
        tankStartedAt: utcDate(9, 1, 18),
        tankCompletedAt: utcDate(9, 8, 12),
        firstDay: DayKey(year: 2026, month: 9, day: 1)
    )

    @Test("the walking change is StepPace's average before and during, said only when it rose")
    func walkingChangeOnlyRises() throws {
        let day = DayKey(year: 2026, month: 9, day: 1)
        // 3,000 / 3,200 / 3,400 (and a day without steps, which does not count) against
        // 5,000 / 5,400 / 5,800: 3,200 a day before, 5,400 during.
        let change = try #require(PaywallFeature.WalkingChange(
            before: Self.counts(from: day, [3_000, 0, 3_200, 3_400]),
            during: Self.counts(from: day, [5_000, 5_400, 5_800])
        ))
        #expect(change.before == 3_200)
        #expect(change.during == 5_400)
        // 2,200 more on 3,200 is 68.75%, rounded down so the line never claims more.
        #expect(change.gain == Decimal(string: "0.68"))

        // A drop, no change, or fewer than three days with steps on either side says nothing.
        #expect(PaywallFeature.WalkingChange(before: 5_400, during: 3_200) == nil)
        #expect(PaywallFeature.WalkingChange(before: 5_400, during: 5_400) == nil)
        #expect(PaywallFeature.WalkingChange(
            before: Self.counts(from: day, [3_000, 3_200]),
            during: Self.counts(from: day, [5_000, 5_400, 5_800])
        ) == nil)
        #expect(PaywallFeature.WalkingChange(
            before: Self.counts(from: day, [3_000, 3_200, 3_400]),
            during: Self.counts(from: day, [5_000, 0, 0])
        ) == nil)
    }

    @Test("the walking change reads the week before the first day and the tank's whole days")
    func walkingWindows() throws {
        let windows = try #require(PaywallFeature.walkingWindows(
            for: Self.walkingRecap, now: Self.utcDate(9, 20, 10), calendar: Self.utc
        ))
        #expect(windows.before.from == Self.utcDate(8, 25))
        #expect(windows.before.to == Self.utcDate(9, 1))
        #expect(windows.during.from == Self.utcDate(9, 1))
        #expect(windows.during.to == Self.utcDate(9, 9))

        // Completed today: today is still going, so the tank's days stop at yesterday.
        let sameDay = try #require(PaywallFeature.walkingWindows(
            for: Self.walkingRecap, now: Self.utcDate(9, 8, 20), calendar: Self.utc
        ))
        #expect(sameDay.during.to == Self.utcDate(9, 8))

        // A tank that started today has no whole day yet; no first day reads nothing.
        #expect(PaywallFeature.walkingWindows(
            for: Self.walkingRecap, now: Self.utcDate(9, 1, 20), calendar: Self.utc
        ) == nil)
        var noFirstDay = Self.walkingRecap
        noFirstDay.firstDay = nil
        #expect(PaywallFeature.walkingWindows(
            for: noFirstDay, now: Self.utcDate(9, 20, 10), calendar: Self.utc
        ) == nil)
    }

    @Test("onLoad beside a recap reads both weeks from Health and keeps the change")
    func onLoadReadsTheWalkingChange() async {
        let recorder = RecordingAnalyticsProvider()
        let health = WalkingHealthKitService(byStart: [
            Self.utcDate(8, 25): Self.counts(from: DayKey(year: 2026, month: 8, day: 25), [3_000, 3_200, 3_400]),
            Self.utcDate(9, 1): Self.counts(from: DayKey(year: 2026, month: 9, day: 1), [5_000, 5_400, 5_800]),
        ])
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .newTankGate,
            presentation: .guided,
            companion: PaywallFeature.companion(from: Self.bettaDraft),
            recap: Self.walkingRecap
        )) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.healthKitService = health
            $0.date.now = Self.utcDate(9, 20, 10)
            $0.calendar = Self.utc
        }
        // The prices' effect runs beside the walking read; only the walking is this test's.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.receive(\.walkingChangeLoaded.success) {
            $0.walkingChange = PaywallFeature.WalkingChange(before: 3_200, during: 5_400)
        }
        await store.finish()

        #expect(health.windows.value == [
            DateInterval(start: Self.utcDate(8, 25), end: Self.utcDate(9, 1)),
            DateInterval(start: Self.utcDate(9, 1), end: Self.utcDate(9, 9)),
        ])
    }

    @Test("without a recap the paywall never reads Health")
    func noRecapNoWalkingRead() async {
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .newTankGate,
            presentation: .guided,
            companion: PaywallFeature.companion(from: Self.bettaDraft),
            recap: nil
        )) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = AnalyticsServiceImpl(providers: [RecordingAnalyticsProvider()])
            $0.healthKitService = UnimplementedHealthKitService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.finish()
        #expect(store.state.walkingChange == nil)
    }

    @Test("the walking read's answer lands on state, a failure leaves the Gallery line, and neither is reported")
    func walkingChangeLoaded() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .newTankGate,
            presentation: .guided,
            companion: PaywallFeature.companion(from: Self.bettaDraft),
            recap: Self.walkingRecap
        )) {
            PaywallFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        let change = PaywallFeature.WalkingChange(before: 3_200, during: 5_400)

        await store.send(.walkingChangeLoaded(.failure(StubError.boom)))
        await store.send(.walkingChangeLoaded(.success(nil)))
        await store.send(.walkingChangeLoaded(.success(change))) {
            $0.walkingChange = change
        }
        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("the gate reads the recap from the Gallery beside the kept tank, and drops it with nobody chosen")
    func gateReadsTheRecap() {
        @Shared(.galleryRecords) var galleryRecords: [GalleryRecord]
        $galleryRecords.withLock { $0 = [Self.record("Bubbles", species: Self.octopus, completedAt: Self.fixedNow)] }
        Self.writeDraft(Self.bettaDraft)

        let gate = PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)
        #expect(gate.recap?.name == "Bubbles")
        #expect(gate.recap?.days == 12)
        #expect(gate.recap?.steps == 41_203)
        #expect(gate.recap?.speciesFound == 1)
        #expect(gate.recap?.speciesTotal == BundledSpeciesRepository.catalogCount)

        // The standard sheet chooses nobody, so Pixfin has nobody to introduce.
        #expect(PaywallFeature.State(entryPoint: .newTankGate, presentation: .standard).recap == nil)
    }

    @Test("before any tank is finished there is no recap")
    func noRecapBeforeAFinishedTank() {
        Self.writeDraft(Self.bettaDraft)
        #expect(PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided).recap == nil)
    }

    @Test("Pixfin recaps the finished tank in four lines and ends on the chosen creature")
    func recapLines() {
        let recap = PaywallFeature.Recap(
            name: "Bubbles", species: Self.octopus, variantID: nil,
            days: 12, steps: 41_203, speciesFound: 3, speciesTotal: 32
        )
        #expect(PaywallDiverRecap.lines(companionName: "Ruby", recap: recap) == [
            .paywallGrewUp(name: "Bubbles"),
            .completionStats(days: 12, steps: 41_203),
            .paywallGallery(found: 3, total: 32),
            .paywallNextUp(name: "Ruby"),
        ])
        #expect(PaywallDiverRecap.lines(companionName: "Ruby", recap: nil) == [.growTogether(name: "Ruby")])
    }

    @Test("a tank that kept memories adds their count after its numbers, without the Gallery's count")
    func recapLinesWithMemories() {
        var recap = PaywallFeature.Recap(
            name: "Bubbles", species: Self.octopus, variantID: nil,
            days: 12, steps: 41_203, speciesFound: 3, speciesTotal: 32
        )
        recap.memories = 4
        #expect(PaywallDiverRecap.lines(companionName: "Ruby", recap: recap) == [
            .paywallGrewUp(name: "Bubbles"),
            .completionStats(days: 12, steps: 41_203),
            .paywallMemories(count: 4),
            .paywallNextUp(name: "Ruby"),
        ])
        let change = PaywallFeature.WalkingChange(before: 3_200, during: 5_400)
        #expect(PaywallDiverRecap.lines(companionName: "Ruby", recap: recap, walkingChange: change) == [
            .paywallGrewUp(name: "Bubbles"),
            .completionStats(days: 12, steps: 41_203),
            .paywallMemories(count: 4),
            .paywallWalkingChange(before: 3_200, during: 5_400, name: "Bubbles", gain: Decimal(string: "0.68")!),
            .paywallNextUp(name: "Ruby"),
        ])
    }

    @Test("once the chosen creature swims off, Pixfin beckons after it by name; nothing swims off without a recap")
    func comeOnLine() {
        let recap = PaywallFeature.Recap(
            name: "Bubbles", species: Self.octopus, variantID: nil,
            days: 12, steps: 41_203, speciesFound: 3, speciesTotal: 32
        )
        #expect(PaywallDiverRecap.comeOn(companionName: "Ruby", recap: recap) == .paywallComeOn(name: "Ruby"))
        #expect(PaywallDiverRecap.comeOn(companionName: "Ruby", recap: nil) == nil)
    }

    @Test("a rise in walking takes the Gallery line's place, before and during, named for the finished creature")
    func recapLinesWithWalking() {
        let recap = PaywallFeature.Recap(
            name: "Bubbles", species: Self.octopus, variantID: nil,
            days: 12, steps: 41_203, speciesFound: 3, speciesTotal: 32
        )
        let change = PaywallFeature.WalkingChange(before: 3_200, during: 5_400)
        #expect(PaywallDiverRecap.lines(companionName: "Ruby", recap: recap, walkingChange: change) == [
            .paywallGrewUp(name: "Bubbles"),
            .completionStats(days: 12, steps: 41_203),
            .paywallWalkingChange(before: 3_200, during: 5_400, name: "Bubbles", gain: Decimal(string: "0.68")!),
            .paywallNextUp(name: "Ruby"),
        ])
    }

    @Test("the kept tank wins over the tour's companion on the launch gate")
    func draftWinsOverTheTour() {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock {
            $0.companionSpeciesID = "jellyfish"
            $0.companionJourneyID = CreatureCarouselRoster.journeyID(of: "jellyfish")
            $0.companionName = "Pip"
        }
        Self.writeDraft(Self.bettaDraft)

        let state = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        #expect(state.chosenSpecies == Self.betta)
        #expect(state.chosenName == "Ruby")
    }

    @Test("with nothing kept, the new-tank gate and the gift open with nobody chosen")
    func noDraftOpensOnNobody() {
        for entryPoint in [PaywallEntryPoint.newTankGate, .homeScreenGift] {
            let state = PaywallFeature.State(entryPoint: entryPoint, presentation: .guided)
            #expect(state.chosenSpecies == nil, "\(entryPoint)")
            #expect(state.chosenVariantID == nil, "\(entryPoint)")
        }
    }

    /// Whether people who choose convert more than people who do not is a rate, so the
    /// choice is on every step and on the dismissal a presenter builds. And the purchase hands
    /// back the whole tank - creature, water, name and colouring - which the presenter starts.
    @Test("the kept tank rides every step, and a purchase hands it back whole")
    func draftRidesTheFunnelAndTheOutcome() async {
        Self.writeDraft(Self.bettaDraft)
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

        await store.send(.stepAppeared(.plans))
        await store.send(.planSelected(.monthly)) { $0.selectedPlan = .monthly }
        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, .init(
            entitlement: Self.trialEntitlement,
            chosenSpecies: Self.betta,
            chosenJourneyID: "freshwater-planted",
            chosenName: "Ruby",
            chosenVariantID: "betta-koi"
        ))

        await store.finish()
        let chosen = AnalyticsValue.string("betta")
        let recorded = await recorder.commands
        let tracked = recorded.compactMap { command -> AnalyticsEvent? in
            guard case let .track(event) = command else { return nil }
            return event
        }
        #expect(tracked.map(\.id) == [
            .paywallStepViewed, .paywallPlanSelected,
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
    /// so the kept tank still starts.
    @Test("a restore hands the kept tank back too")
    func restoreHandsBackTheDraft() async {
        Self.writeDraft(Self.bettaDraft)
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.guided(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(restore: .success(.lifetime))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) { $0.isRestoring = true }
        await store.receive(\.restoreComplete.success) {
            $0.isRestoring = false
            $0.entitlement = .lifetime
        }
        await store.receive(\.delegate.subscribed, .init(
            entitlement: .lifetime,
            chosenSpecies: Self.betta,
            chosenJourneyID: "freshwater-planted",
            chosenName: "Ruby",
            chosenVariantID: "betta-koi"
        ))

        await store.finish()
        let funnel: [AnalyticsParameterId: AnalyticsValue] = [
            .entryPoint:      Self.entryPoint,
            .presentation:    .string("guided"),
            .chosenSpeciesId: .string("betta"),
        ]
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRestoreTapped, properties: funnel)),
            .track(.init(id: .paywallRestoreSucceeded, properties: funnel)),
        ])
    }

    /// The choice is seated here with no water beside it, so the outcome takes the tour's
    /// carousel journey for that creature: a creature is never handed back without one.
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

/// The tour asks who the reader will walk with on its own page, so a paywall that follows it -
/// the launch gate until a tank has been started - opens on the prices with that creature
/// already chosen. The new-tank gate never follows the tour: its reader has raised the tour's
/// creature already and has just chosen the next one in the new-tank flow.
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

    @Test("after a tour that chose, a paywall following the tour opens on the prices, with the choice made")
    func tourCompanionSkipsTheCarousel() throws {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater)

        let state = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)

        #expect(state.guidedSteps == [.plans])
        #expect(state.step == .plans)
        #expect(state.nextGuidedStep == nil)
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
    /// that creature until a tank has been started, and the new-tank gate never does.
    @Test("the tour's name goes nowhere but its own creature")
    func tourNameStaysWithItsCreature() {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, name: "Pip")
        #expect(PaywallFeature.State(entryPoint: .launchGate, presentation: .guided).chosenName == "Pip")
        #expect(PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided).chosenName == nil)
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

    /// The creatures above the prices play the tank's own reaction and bubble sounds, and report
    /// nothing: a sound is not a step of the funnel.
    @Test("the scene's sounds play the tank's reaction and bubble files, and report nothing")
    func sceneSoundsPlayTheTanksFiles() async {
        let recorder = RecordingAnalyticsProvider()
        let sounds = RecordingSoundEffectService()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.soundEffectService = sounds
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.soundCued(.reaction(.fart)))
        await store.send(.soundCued(.reaction(.flip)))
        await store.send(.soundCued(.bubbleCurtain))

        await store.finish()
        #expect(await sounds.calls == [
            .play(name: "reaction-fart"), .play(name: "reaction-flip"), .play(name: "bubble-curtain"),
        ])
        #expect(await recorder.commands == [])
    }

    /// A tour that chose nobody hands the prices nobody, and the reader chooses on the theme
    /// step after buying.
    @Test("after a tour that chose nothing, the paywall opens on the prices with nobody chosen")
    func noTourCompanionOpensOnThePrices() {
        let state = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)

        #expect(state.guidedSteps == [.plans])
        #expect(state.step == .plans)
        #expect(state.chosenSpecies == nil)
        #expect(state.chosenJourneyID == nil)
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
        #expect(beforeATank.guidedSteps == [.plans])
        #expect(beforeATank.chosenSpecies?.id == "jellyfish")
        #expect(beforeATank.chosenJourneyID == Self.jellyfishWater)
        #expect(beforeATank.chosenName == "Pip")

        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        $lifetimeTanksStarted.withLock { $0 = 1 }
        let afterATank = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        #expect(afterATank.guidedSteps == [.plans])
        #expect(afterATank.chosenSpecies == nil)
        #expect(afterATank.chosenName == nil)
    }

    /// A reinstall reads a tank count of nought until the launch restore brings it back, and
    /// never without iCloud. The Keychain's record of a started tank survives the reinstall,
    /// so the launch gate does not follow the tour then either.
    @Test("the launch gate stops following the tour once the Keychain records a started tank")
    func launchGateStopsFollowingTheTourOnTheKeychainRecord() {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, name: "Pip")
        @Shared(.firstTankStarted) var firstTankStarted: Bool
        $firstTankStarted.withLock { $0 = true }

        let state = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        #expect(state.chosenSpecies == nil)
        #expect(state.chosenName == nil)
    }

    /// The new-tank gate's reader has raised the tour's creature already, so with no tank kept
    /// it opens on nobody whatever the tour chose. The standard sheet draws no creature of the
    /// tour's at all.
    @Test("the new-tank gate and the standard sheet ignore the tour")
    func newTankGateAndStandardIgnoreTheTourCompanion() {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, name: "Pip")

        let newTank = PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)
        #expect(newTank.guidedSteps == [.plans])
        #expect(newTank.step == .plans)
        #expect(newTank.chosenSpecies == nil)
        #expect(newTank.chosenName == nil)

        for entryPoint in PaywallEntryPoint.allCases {
            let standard = PaywallFeature.State(entryPoint: entryPoint, presentation: .standard)
            #expect(standard.chosenSpecies == nil, "\(entryPoint)")
            #expect(standard.chosenJourneyID == nil, "\(entryPoint)")
        }
    }

    /// Read through the carousel, so only a creature the reader could have tapped there
    /// comes back. One the catalog has since dropped is no choice.
    @Test("a stored companion the carousel does not draw is no choice")
    func unknownTourCompanionIsNoChoice() {
        Self.writeTourCompanion("not-a-creature", journeyID: Self.jellyfishWater)

        let state = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)

        #expect(state.guidedSteps == [.plans])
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

    /// The tour's reader is let straight through the gate, so no paywall opens - and the tank of
    /// the companion it chose is started from what a purchase on a paywall seeded by the tour
    /// would hand back. That has to be exactly the paywall's own outcome, or the tank the tour
    /// starts would differ from the one a purchase starts: the name made into a name, the water
    /// the tour swam in, the places asked. Whatever the entitlement: the first tank is free.
    @Test("the tour's hand-off is the outcome a paywall following the tour would make", arguments: [Entitlement.lifetime, .notSubscribed])
    func tourHandOffIsTheToursPaywallOutcome(entitlement: Entitlement) throws {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, name: " Pip ", placements: [.lockScreen])
        @Shared(.onboardingProfile) var profile: OnboardingProfile

        let handOff = try #require(PaywallFeature.tourHandOff(from: profile, entitlement: entitlement))

        let tourPaywall = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
        #expect(handOff == tourPaywall.outcome(entitlement))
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
            $0.subscriptionService = StubSubscriptionService(
                current: .notSubscribed,
                purchase: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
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
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed, productInfos: usedTrial)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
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

// MARK: - The prices page's companion

/// The companion the reader chose, as the prices page draws it - the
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

    @Test("the tour's companion is the one the prices page draws")
    func pagesDrawTheToursCompanion() throws {
        let state = try Self.tourPaywall("jellyfish", name: "Pip")
        #expect(state.chosenSpecies?.id == "jellyfish")
        #expect(state.chosenName == "Pip")
    }

    /// With nobody chosen the prices page draws its general headline instead of a companion.
    @Test("with nobody chosen the prices page draws nobody")
    func pagesWithoutAChoice() {
        let state = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided, companion: nil)
        #expect(state.chosenSpecies == nil)
    }

    /// A tank kept at the new-tank flow's door is the one the prices page draws.
    @Test("a kept tank is the one the pages draw")
    func pagesFollowTheKeptTank() throws {
        let octopus = try #require(CreatureCarouselRoster.species(id: "octopus"))
        let state = PaywallFeature.State(
            entryPoint: .newTankGate,
            presentation: .guided,
            companion: PaywallFeature.companion(from: NewTankDraft(
                species: octopus,
                journeyID: "tropical-reef-swim",
                name: "Inky",
                variantID: nil
            ))
        )
        #expect(state.chosenSpecies == octopus)
        #expect(state.chosenName == "Inky")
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

/// Answers each daily-steps read by the day its window starts on, and keeps every window asked for.
private struct WalkingHealthKitService: HealthKitService {
    let byStart: [Date: [DayCount]]
    let windows = LockIsolated<[DateInterval]>([])

    func requestStatusForAuthorization() async -> HealthAuthorizationRequestStatus { .unnecessary }
    func requestAuthorization() async throws -> Bool { true }
    func stepsReadAccess() async -> StepsReadAccess { .readable }
    func cumulativeSteps(since startDate: Date) async throws -> Int { 0 }
    func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        windows.withValue { $0.append(DateInterval(start: from, end: to)) }
        return byStart[from] ?? []
    }
    func dailySteps(since start: Date, to: Date) async throws -> [DayCount] { [] }
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { $0.finish() } }
}
