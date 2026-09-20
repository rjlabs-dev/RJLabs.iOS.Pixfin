import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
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
    fileprivate static let euroProducts = [
        SubscriptionProductInfo(plan: .monthly,  displayPrice: "5,99 €",  price: 5.99,  currencyCode: "EUR"),
        SubscriptionProductInfo(plan: .yearly,   displayPrice: "34,99 €", price: 34.99, currencyCode: "EUR"),
        SubscriptionProductInfo(plan: .lifetime, displayPrice: "89,99 €", price: 89.99, currencyCode: "EUR"),
    ]

    init() {
        uncheckedUseMainSerialExecutor = true
        // Two things the funnel reports are read from the tank and gallery
        // slices at event time rather than stored on State - `has_bought_morph`
        // and the tank context every step carries (see
        // `PaywallFeature.hasBoughtMorph` / `.tankContext`) - so those slices
        // are ambient here. Cleared once per test, Swift Testing making a fresh
        // instance for each, so neither the cohort flag every assertion below
        // expects to be `false` nor the absent-tank payloads they expect can be
        // moved by leftover state.
        @Shared(.currentTank) var currentTank: Tank?
        @Shared(.galleryRecords) var galleryRecords: [GalleryRecord]
        $currentTank.withLock { $0 = nil }
        $galleryRecords.withLock { $0 = [] }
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

    @Test("planSelected switches the highlighted plan across recurring + lifetime")
    func planSelectedUpdatesState() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.planSelected(.monthly))  { $0.selectedPlan = .monthly }
        await store.send(.planSelected(.lifetime)) { $0.selectedPlan = .lifetime }
        await store.send(.planSelected(.yearly))   { $0.selectedPlan = .yearly }

        await store.finish()
        // Entry point on every step of the funnel, this one included: it sits
        // between the impression and the subscribe tap, which both carry it. The
        // presentation rides for the same reason.
        let entryPoint = AnalyticsValue.string(PaywallEntryPoint.settingsSubscription.rawValue)
        let presentation = AnalyticsValue.string("standard")
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallPlanSelected,
                properties: [.plan: .string("monthly"), .entryPoint: entryPoint, .presentation: presentation]
            )),
            .track(.init(
                id: .paywallPlanSelected,
                properties: [.plan: .string("lifetime"), .entryPoint: entryPoint, .presentation: presentation]
            )),
            .track(.init(
                id: .paywallPlanSelected,
                properties: [.plan: .string("yearly"), .entryPoint: entryPoint, .presentation: presentation]
            )),
        ])
    }

    // MARK: - onLoad → products + entitlement resolution

    /// Also the absent-tank baseline for the funnel: the suite clears
    /// `currentTank`, so an exact payload match here - and on every other event
    /// this suite asserts - is what pins the tank context to
    /// absent-rather-than-blank when there is no tank, which is the state
    /// onboarding's own placement fires in. A zero ordinal would read as a tank
    /// that exists.
    @Test("onLoad loads prices and attributes the impression to its entry point",
          arguments: [PaywallEntryPoint.settingsSubscription, .onboardingCompleted, .tankCompleted])
    func onLoadLoadsPricesAndResolvesEntitlement(entryPoint: PaywallEntryPoint) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: entryPoint,
            presentation: entryPoint == .settingsSubscription ? .standard : .guided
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
                .presentation:   .string(entryPoint == .settingsSubscription ? "standard" : "guided"),
                .hasBoughtMorph: .bool(false),
            ])),
        ])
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
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .themeLocked)) {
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
                .entryPoint:     .string("theme_locked"),
                .presentation:   .string("standard"),
                .hasBoughtMorph: .bool(false),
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
    /// Deliberately only those two. `theme` and `species_id` are spent on the
    /// *gate* (see `lockedGateRidesTheFunnel`), so the tank's own copies would
    /// contradict them on the one event that has both; they are a join away on
    /// `tank_created`. No growth stage either: `Paywall` links no feature
    /// target, so it cannot reach `ProgressionBudgets`.
    @Test("the tank in hand rides the whole funnel")
    func tankRidesTheWholeFunnel() async {
        @Shared(.currentTank) var currentTank: Tank?
        $currentTank.withLock { $0 = Self.octopusTank }

        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .galleryFreeCap)) {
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
        await store.receive(\.delegate.subscribed, Self.trialEntitlement)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .tankId:         .string("00000000-0000-0000-0000-0000000000AB"),
                .tankOrdinal:    .int(3),
                .entryPoint:     .string("gallery_free_cap"),
                .presentation:   .string("standard"),
                .hasBoughtMorph: .bool(false),
            ])),
            .track(.init(id: .paywallPlanSelected, properties: [
                .plan:         .string("monthly"),
                .tankId:       .string("00000000-0000-0000-0000-0000000000AB"),
                .tankOrdinal:  .int(3),
                .entryPoint:   .string("gallery_free_cap"),
                .presentation: .string("standard"),
            ])),
            .track(.init(id: .paywallSubscribeTapped, properties: [
                .plan:         .string("monthly"),
                .tankId:       .string("00000000-0000-0000-0000-0000000000AB"),
                .tankOrdinal:  .int(3),
                .entryPoint:   .string("gallery_free_cap"),
                .presentation: .string("standard"),
            ])),
            .track(.init(id: .paywallPurchaseSucceeded, properties: [
                .plan:           .string("monthly"),
                .tankId:         .string("00000000-0000-0000-0000-0000000000AB"),
                .tankOrdinal:    .int(3),
                .entryPoint:     .string("gallery_free_cap"),
                .presentation:   .string("standard"),
                .hasBoughtMorph: .bool(false),
                .revenue:        .decimal(4.99),
                .currency:       .string("USD"),
            ])),
        ])
    }

    /// A dismissal is the outcome a purchase is weighed against, so a
    /// per-ordinal conversion rate needs the tank on it as much as on the
    /// purchase - otherwise it has sales to count and no abandonments to set
    /// against them.
    ///
    /// Both ways the sheet closes, and they have to agree. The ✕ reaches this
    /// feature; a swipe-down does not, and is reported by the presenter through
    /// `dismissedCommand(state:)`, so the assertion is that the builder the
    /// presenter calls produces exactly what the button recorded.
    @Test("a dismissal carries the tank, from the ✕ and from the swipe alike")
    func dismissalCarriesTheTank() async {
        @Shared(.currentTank) var currentTank: Tank?
        $currentTank.withLock { $0 = Self.octopusTank }

        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .galleryFreeCap)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let dismissed = AnalyticsCommand.track(.init(id: .paywallDismissed, properties: [
            .tankId:       .string("00000000-0000-0000-0000-0000000000AB"),
            .tankOrdinal:  .int(3),
            .entryPoint:   .string("gallery_free_cap"),
            .presentation: .string("standard"),
        ]))
        let recorded = await recorder.commands
        #expect(recorded == [dismissed])
        #expect(PaywallFeature.dismissedCommand(state: store.state) == dismissed)
    }

    /// Which shape the sheet took, on every step rather than the benefit rows alone. It rode
    /// `paywall_benefit_viewed` only at first, and a device log showed what that left: the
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
            entryPoint: .settingsSubscription,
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
            .paywallViewed, .paywallPlanSelected, .paywallSubscribeTapped, .paywallPurchaseSucceeded,
        ])
        for event in tracked {
            #expect(
                event.properties[.presentation] == expected,
                "\(event.id.rawValue) should carry the shape it was shown in"
            )
        }
        // And the swipe the sheet never sees, which presenters build from the same place.
        #expect(PaywallFeature.dismissedCommand(state: store.state) == .track(.init(
            id: .paywallDismissed,
            properties: [.entryPoint: .string("settings_subscription"), .presentation: expected]
        )))
    }

    /// The morph upsell names the variety AND the sheet that sold it, on every
    /// step of the funnel.
    ///
    /// The offer sheet opens from three surfaces, and the tank's morph button
    /// exists on the guess that a screen reachable on any day sells better than
    /// one opened once per tank. That guess covers the subscription this line
    /// sells as much as the morph itself, so without `morph_entry_point` here
    /// every `morph_offer` presentation was one count whichever sheet it came
    /// from - and `morph_upsell_tapped`, which names the sheet milliseconds
    /// earlier, cannot be stitched to this presentation.
    ///
    /// Taken as far as the dismissal, since that is the other outcome the sale
    /// is read against. No tank is seeded, so this also pins the refinements as
    /// carrying nothing of the tank's.
    @Test("the morph upsell carries its variety and its sheet on the whole funnel",
          arguments: [MorphOfferEntryPoint.creatureNaming, .tank, .encyclopedia])
    func morphUpsellRidesTheFunnel(sheet: MorphOfferEntryPoint) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .morphOffer,
            upsellVariantID: "shubunkin",
            upsellEntryPoint: sheet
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
        await store.send(.planSelected(.monthly)) { $0.selectedPlan = .monthly }
        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:      .string("morph_offer"),
                .variantId:       .string("shubunkin"),
                .morphEntryPoint: .string(sheet.rawValue),
                .presentation:    .string("standard"),
                .hasBoughtMorph:  .bool(false),
            ])),
            .track(.init(id: .paywallPlanSelected, properties: [
                .plan:            .string("monthly"),
                .entryPoint:      .string("morph_offer"),
                .variantId:       .string("shubunkin"),
                .morphEntryPoint: .string(sheet.rawValue),
                .presentation:    .string("standard"),
            ])),
            .track(.init(id: .paywallDismissed, properties: [
                .entryPoint:      .string("morph_offer"),
                .variantId:       .string("shubunkin"),
                .morphEntryPoint: .string(sheet.rawValue),
                .presentation:    .string("standard"),
            ])),
        ])
    }

    /// What gated the user, on every step of the funnel rather than the
    /// impression alone - a gate on the view gives a count of views per biome
    /// and no rate, and the locked-tap event that names the same biome and
    /// creature fires milliseconds earlier on a different event that nothing
    /// can stitch to this presentation, because analytics runs with person
    /// profiles off.
    ///
    /// Both halves, on the one entry point that has both: the locked-biome cell
    /// is gated by a creature, and its biome is read off that creature rather
    /// than passed beside it. A theme-only gate carries just the theme, a locked
    /// Stats card carries a `card` instead, the morph upsell its variety and the
    /// sheet that sold it (both below), and the rest carry none of them - every
    /// other test in this suite leaves all of them nil and asserts an exact
    /// payload, which is what pins that half.
    @Test("a gated entry point carries the gate on the whole funnel")
    func lockedGateRidesTheFunnel() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .galleryLockedBiome,
            lockedTheme: Self.octopus.theme,
            lockedSpecies: Self.octopus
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
        await store.send(.planSelected(.lifetime)) { $0.selectedPlan = .lifetime }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:     .string("gallery_locked_biome"),
                .theme:          .string("tropical-reef"),
                .speciesId:      .string("octopus"),
                .presentation:   .string("standard"),
                .hasBoughtMorph: .bool(false),
            ])),
            .track(.init(id: .paywallPlanSelected, properties: [
                .plan:         .string("lifetime"),
                .entryPoint:   .string("gallery_locked_biome"),
                .theme:        .string("tropical-reef"),
                .speciesId:    .string("octopus"),
                .presentation: .string("standard"),
            ])),
        ])
    }

    /// The one gate that is neither a biome nor a creature, on the one entry
    /// point that has it.
    ///
    /// `stats_unlock_tapped` names the same card milliseconds earlier, on a
    /// different event nothing can stitch to this presentation - analytics runs
    /// with person profiles off - so without the card here the paywall's Stats
    /// traffic is one undifferentiated count and which of the four locked cards
    /// actually sells the subscription cannot be asked at all.
    ///
    /// Driven the length of the funnel rather than to the impression, because
    /// the impression alone gives a count of views per card and no rate - the
    /// same reason the biome gate is asserted past its own. That covers all four
    /// events the paywall attributes itself; the fifth, `paywall_dismissed`, is
    /// emitted by the presenting parent on a swipe and is pinned with a card in
    /// `StatsFeatureTests.paywallDismissalRestoresScreenAttribution`.
    ///
    /// Both sides read the token out of `PaywallStatsCard`, which is what the
    /// tap event reads too, so the two ends of that join cannot drift in
    /// spelling. `revenue` and `currency` ride the purchase here because
    /// `onLoad` landed the prices first, which makes this also the one place the
    /// gate is asserted beside them.
    @Test("a locked Stats card rides the whole funnel")
    func lockedStatsCardRidesTheFunnel() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .statsCard,
            lockedStatsCard: .monthlyAverage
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
        await store.send(.planSelected(.monthly)) { $0.selectedPlan = .monthly }
        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, Self.trialEntitlement)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:     .string("stats_card"),
                .card:           .string("monthly_average"),
                .presentation:   .string("standard"),
                .hasBoughtMorph: .bool(false),
            ])),
            .track(.init(id: .paywallPlanSelected, properties: [
                .plan:         .string("monthly"),
                .entryPoint:   .string("stats_card"),
                .card:         .string("monthly_average"),
                .presentation: .string("standard"),
            ])),
            .track(.init(id: .paywallSubscribeTapped, properties: [
                .plan:         .string("monthly"),
                .entryPoint:   .string("stats_card"),
                .card:         .string("monthly_average"),
                .presentation: .string("standard"),
            ])),
            .track(.init(id: .paywallPurchaseSucceeded, properties: [
                .plan:           .string("monthly"),
                .entryPoint:     .string("stats_card"),
                .card:           .string("monthly_average"),
                .presentation:   .string("standard"),
                .hasBoughtMorph: .bool(false),
                .revenue:        .decimal(4.99),
                .currency:       .string("USD"),
            ])),
        ])
    }

    @Test("onLoad keys each plan's StoreKit-localized price into state (non-USD currency threads through verbatim)")
    func onLoadThreadsLocalizedCurrency() async {
        let euroPrices = Self.euroProducts
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed, productInfos: euroPrices)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = [
                .monthly:  euroPrices[0],
                .yearly:   euroPrices[1],
                .lifetime: euroPrices[2],
            ]
            $0.priceLoadState = .loaded
        }
        await store.receive(\.entitlementResolved, .notSubscribed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:     .string("settings_subscription"),
                .presentation:   .string("standard"),
                .hasBoughtMorph: .bool(false),
            ])),
        ])
    }

    @Test("onLoad with a products-load failure flags .failed (drives the retry control); entitlement still resolves")
    func onLoadProductsFailureFlagsFailed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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
                .entryPoint:     .string("settings_subscription"),
                .presentation:   .string("standard"),
                .hasBoughtMorph: .bool(false),
            ])),
            .track(.init(
                id: .paywallPricesLoadFailed,
                properties: [.entryPoint: .string("settings_subscription"), .presentation: .string("standard")]
            )),
        ])
    }

    @Test("an empty products result is treated as a soft failure (offers retry rather than stranding skeletons)")
    func emptyProductsResultFlagsFailed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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
                .entryPoint:     .string("settings_subscription"),
                .presentation:   .string("standard"),
                .hasBoughtMorph: .bool(false),
            ])),
            .track(.init(
                id: .paywallPricesLoadFailed,
                properties: [.entryPoint: .string("settings_subscription"), .presentation: .string("standard")]
            )),
        ])
    }

    @Test("benefitViewed tracks each row once, with its id and 1-based position")
    func benefitViewedTracksOncePerRow() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.benefitViewed(.species)) {
            $0.viewedBenefits = [.species]
        }
        // Scrolling the same row back into view is the same reader seeing the same
        // thing: silent, and the set is already what it would be set to.
        await store.send(.benefitViewed(.species))
        // The last row is as close to "read the whole sheet" as this screen can
        // report, and its position is what a depth curve is drawn against.
        await store.send(.benefitViewed(.stats)) {
            $0.viewedBenefits = [.species, .stats]
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallBenefitViewed,
                properties: [
                    .entryPoint:   .string("settings_subscription"),
                    .benefit:      .string("species"),
                    .position:     .int(1),
                    .presentation: .string("standard"),
                ]
            )),
            .track(.init(
                id: .paywallBenefitViewed,
                properties: [
                    .entryPoint:   .string("settings_subscription"),
                    .benefit:      .string("stats"),
                    .position:     .int(7),
                    .presentation: .string("standard"),
                ]
            )),
        ])
    }

    @Test("benefitViewed from the guided flow reports its own presentation")
    func benefitViewedCarriesGuidedPresentation() async {
        // The rows render on the guided flow's last page too, and a reader arrives
        // at them there having already been through the roster and trial pages - so
        // the depth curves are not comparable summed and the event has to say which
        // it came from.
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
        // The reader is ON the plans page - the rows only count as seen there, so seeding
        // the step is what makes this a report rather than a deferral.
        initial.step = .plans
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.benefitViewed(.morphs)) {
            $0.viewedBenefits = [.morphs]
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallBenefitViewed,
                properties: [
                    .entryPoint:   .string("onboarding_completed"),
                    .benefit:      .string("morphs"),
                    .position:     .int(4),
                    .presentation: .string("guided"),
                ]
            )),
        ])
    }

    /// A paged `TabView` lays its neighbouring pages out off-screen, and
    /// `onScrollVisibilityChange` measures against the scroll view's own bounds rather than
    /// the screen - so the top rows of the plans page report themselves while the reader is
    /// still on the value page. A device log caught it: two guided presentations fired
    /// `species` and `themes` before `paywall_step_viewed { trial }`.
    ///
    /// The row is held rather than dropped, because dropping it would trade "reported too
    /// early" for "never reported": the row is already visible when the page arrives, so it
    /// never transitions again and would never send a second time.
    @Test("a guided row that reports itself before the plans page is held, then flushed on arrival")
    func guidedBenefitsAreHeldUntilThePlansPageArrives() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
        ) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Both arrive while the reader is still on the value page, out of position order -
        // which is what the device log showed, and why the flush sorts.
        await store.send(.benefitViewed(.themes)) {
            $0.deferredBenefits = [.themes]
        }
        await store.send(.benefitViewed(.species)) {
            $0.deferredBenefits = [.themes, .species]
        }

        // Paging through the trial page reports the step and nothing else: the rows are
        // still not the page in front of the reader. Asserted by the ORDER of the final
        // list rather than by reading the recorder mid-test, which would race the
        // analytics effect and pass for the wrong reason.
        await store.send(.stepAppeared(.trial))

        await store.send(.stepAppeared(.plans)) {
            $0.viewedBenefits = [.species, .themes]
            $0.deferredBenefits = []
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .paywallStepViewed,
                properties: [
                    .entryPoint:   .string("onboarding_completed"),
                    .step:         .string("trial"),
                    .presentation: .string("guided"),
                ]
            )),
            // The step first, then the rows in POSITION order - a depth profile read against
            // the step arrivals has to find them after the arrival that revealed them, and a
            // set iterates arbitrarily.
            .track(.init(
                id: .paywallStepViewed,
                properties: [
                    .entryPoint:   .string("onboarding_completed"),
                    .step:         .string("plans"),
                    .presentation: .string("guided"),
                ]
            )),
            .track(.init(
                id: .paywallBenefitViewed,
                properties: [
                    .entryPoint:   .string("onboarding_completed"),
                    .benefit:      .string("species"),
                    .position:     .int(1),
                    .presentation: .string("guided"),
                ]
            )),
            .track(.init(
                id: .paywallBenefitViewed,
                properties: [
                    .entryPoint:   .string("onboarding_completed"),
                    .benefit:      .string("themes"),
                    .position:     .int(2),
                    .presentation: .string("guided"),
                ]
            )),
        ])
    }

    /// Paging back and forward does not re-report: a flushed row is a seen row, so the
    /// second arrival has nothing left to promote.
    @Test("returning to the plans page flushes nothing a second time")
    func flushingIsOncePerRow() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
        ) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.benefitViewed(.species)) {
            $0.deferredBenefits = [.species]
        }
        await store.send(.stepAppeared(.plans)) {
            $0.viewedBenefits = [.species]
            $0.deferredBenefits = []
        }
        await store.send(.stepAppeared(.value))
        await store.send(.stepAppeared(.plans))

        await store.finish()
        let benefitEvents = await recorder.commands.filter { command in
            if case let .track(event) = command { return event.id == .paywallBenefitViewed }
            return false
        }
        #expect(benefitEvents.count == 1)
    }

    /// The standard sheet has no pager, so its rows are always the page in front of the
    /// reader and nothing is ever held. Without this the deferral could quietly swallow
    /// every row on the presentation that carries most of the traffic.
    @Test("the standard sheet never defers a row")
    func standardSheetNeverDefers() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .tankPill)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.benefitViewed(.roster)) {
            $0.viewedBenefits = [.roster]
        }

        await store.finish()
        #expect(store.state.deferredBenefits.isEmpty)
        #expect(await recorder.commands.count == 1)
    }

    @Test("every benefit reports a distinct 1-based position in render order")
    func benefitPositionsMatchRenderOrder() {
        // The enum's case order IS the render order and the analytics position, so
        // this pins the contract the depth curve is read against - and fails if a
        // row is inserted without the README's ordering rule being revisited.
        #expect(PaywallBenefit.allCases.map(\.position) == Array(1...PaywallBenefit.allCases.count))
        #expect(PaywallBenefit.allCases.first == .species)
        #expect(PaywallBenefit.morphs.position == 4)
    }

    @Test("retryProductsTapped after a failure re-fetches and populates prices; tracks the retry")
    func retryReloadsPricesAfterFailure() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .settingsSubscription)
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
                properties: [.entryPoint: .string("settings_subscription"), .presentation: .string("standard")]
            )),
        ])
    }

    @Test("retryProductsTapped is a no-op unless prices are in the failed state")
    func retryIgnoredWhenNotFailed() async {
        let recorder = RecordingAnalyticsProvider()
        // Default state is .loading, not .failed — retry should do nothing.
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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

    @Test("subscribeTapped → success with premium entitlement: emits delegate(.subscribed)")
    func subscribeSuccessEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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
        await store.receive(\.delegate.subscribed, Self.trialEntitlement)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallSubscribeTapped,
                properties: [
                    .plan:         .string("yearly"),
                    .entryPoint:   .string("settings_subscription"),
                    .presentation: .string("standard"),
                ]
            )),
            .track(.init(
                id: .paywallPurchaseSucceeded,
                properties: [
                    .plan:           .string("yearly"),
                    .entryPoint:     .string("settings_subscription"),
                    .presentation:   .string("standard"),
                    .hasBoughtMorph: .bool(false),
                ]
            )),
        ])
    }

    @Test("a purchase with loaded prices reports revenue in the buyer's own currency")
    func subscribeSuccessReportsRevenue() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .settingsSubscription)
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
                .hasBoughtMorph: .bool(false),
                .entryPoint:     .string("settings_subscription"),
                .presentation:   .string("standard"),
                .revenue:        .decimal(34.99),
                .currency:       .string("EUR"),
            ]
        ))))
    }

    @Test("subscribeTapped → success with non-premium entitlement: no delegate fires")
    func subscribeSuccessNonPremiumDoesNotFireDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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
                properties: [.plan: .string("yearly"), .entryPoint: .string("settings_subscription"), .presentation: .string("standard")]
            )),
            .track(.init(
                id: .paywallPurchaseSucceeded,
                // No `is_premium`, and this test is exactly why it was dropped: it is
                // the one state in which the flag was not constant - a success whose
                // derived entitlement is not premium - and the signal that matters
                // there is the withheld `delegate(.subscribed)` asserted above, not a
                // flag on the event that fired anyway.
                properties: [.plan: .string("yearly"), .entryPoint: .string("settings_subscription"), .presentation: .string("standard"), .hasBoughtMorph: .bool(false)]
            )),
        ])
    }

    /// From monthly: there is no cheaper recurring plan to fall back to, so a cancel gets
    /// the plain message. (A cancel from yearly earns the recovery offer instead - see the
    /// transaction-abandonment tests below.)
    @Test("subscribeTapped → cancelled from monthly: plain cancellation message, no delegate")
    func subscribeCancelledShowsMessage() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .settingsSubscription)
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
                properties: [.plan: .string("monthly"), .entryPoint: .string("settings_subscription"), .presentation: .string("standard")]
            )),
            .track(.init(
                id: .paywallPurchaseCancelled,
                properties: [.plan: .string("monthly"), .entryPoint: .string("settings_subscription"), .presentation: .string("standard")]
            )),
        ])
    }

    @Test("subscribeTapped → generic failure: shows purchase-failed message")
    func subscribeFailureShowsErrorMessage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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
                properties: [.plan: .string("yearly"), .entryPoint: .string("settings_subscription"), .presentation: .string("standard")]
            )),
            .track(.init(
                id: .paywallPurchaseFailed,
                properties: [
                    .plan:         .string("yearly"),
                    .entryPoint:   .string("settings_subscription"),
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
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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
                properties: [.plan: .string("yearly"), .entryPoint: .string("settings_subscription"), .presentation: .string("standard")]
            )),
            .track(.init(
                id: .paywallPurchaseFailed,
                properties: [
                    .plan:         .string("yearly"),
                    .entryPoint:   .string("settings_subscription"),
                    .presentation: .string("standard"),
                    .errorCode:    .string("product_not_found"),
                ]
            )),
        ])
    }

    @Test("subscribeTapped → pending (Ask to Buy / deferred): dismisses the paywall, tracks pending NOT failed, no subscribed delegate")
    func subscribePendingDismissesPaywall() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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
                properties: [.plan: .string("yearly"), .entryPoint: .string("settings_subscription"), .presentation: .string("standard")]
            )),
            .track(.init(
                id: .paywallPurchasePending,
                properties: [.plan: .string("yearly"), .entryPoint: .string("settings_subscription"), .presentation: .string("standard")]
            )),
        ])
    }

    @Test("subscribeTapped is a no-op while another request is in flight")
    func subscribeIgnoredWhileLoading() async {
        let recorder = RecordingAnalyticsProvider()
        var state = PaywallFeature.State(entryPoint: .settingsSubscription)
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

    @Test("subscribeTapped with lifetime selected: purchases lifetime, emits subscribed delegate")
    func subscribeLifetimeSucceeds() async {
        let recorder = RecordingAnalyticsProvider()
        var state = PaywallFeature.State(entryPoint: .settingsSubscription)
        state.selectedPlan = .lifetime
        let store = TestStore(initialState: state) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .success(.lifetime)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = .lifetime
        }
        await store.receive(\.delegate.subscribed, .lifetime)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallSubscribeTapped,
                properties: [.plan: .string("lifetime"), .entryPoint: .string("settings_subscription"), .presentation: .string("standard")]
            )),
            .track(.init(
                id: .paywallPurchaseSucceeded,
                properties: [.plan: .string("lifetime"), .entryPoint: .string("settings_subscription"), .presentation: .string("standard"), .hasBoughtMorph: .bool(false)]
            )),
        ])
    }

    // MARK: - Restore flow

    @Test("restoreTapped → premium entitlement: emits delegate(.subscribed)")
    func restoreWithActiveSubscription() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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
        await store.receive(\.delegate.subscribed, Self.trialEntitlement)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRestoreTapped, properties: [.entryPoint: .string("settings_subscription"), .presentation: .string("standard")])),
            .track(.init(id: .paywallRestoreSucceeded, properties: [.entryPoint: .string("settings_subscription"), .presentation: .string("standard")])),
        ])
    }

    @Test("restoreTapped → non-premium: shows nothing-to-restore message")
    func restoreWithNothingShowsMessage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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
            .track(.init(id: .paywallRestoreTapped, properties: [.entryPoint: .string("settings_subscription"), .presentation: .string("standard")])),
            .track(.init(id: .paywallRestoreEmpty, properties: [.entryPoint: .string("settings_subscription"), .presentation: .string("standard")])),
        ])
    }

    @Test("restoreTapped → failure: shows restore-failed message")
    func restoreFailureShowsErrorMessage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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
            .track(.init(id: .paywallRestoreTapped, properties: [.entryPoint: .string("settings_subscription"), .presentation: .string("standard")])),
            .track(.init(
                id: .paywallRestoreFailed,
                properties: [
                    .entryPoint:   .string("settings_subscription"),
                    .presentation: .string("standard"),
                    .errorCode:    .string("unknown"),
                ]
            )),
        ])
    }

    @Test("restoreTapped → cancelled: says nothing and tracks cancelled, not failed")
    func restoreCancelledSaysNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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
            .track(.init(id: .paywallRestoreTapped, properties: [.entryPoint: .string("settings_subscription"), .presentation: .string("standard")])),
            // No `error_code`: on a cancel it could only repeat the event id.
            .track(.init(id: .paywallRestoreCancelled, properties: [.entryPoint: .string("settings_subscription"), .presentation: .string("standard")])),
        ])
    }

    // MARK: - Redeem a code

    @Test("redeemCodeTapped asks for Apple's sheet and clears stale messages; tracks the funnel, with no step on the standard sheet")
    func redeemCodeTappedPresentsSheet() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .settingsSubscription)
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
                .entryPoint:   .string("settings_subscription"),
                .presentation: .string("standard"),
            ])),
        ])
    }

    /// The guided flow draws the link twice - under Continue on its first page and under
    /// Restore on the plans page - and `step` is the only thing that says which was used.
    @Test(
        "redeemCodeTapped on the guided flow carries the page it was tapped on",
        arguments: [PaywallFeature.GuidedStep.value, .plans]
    )
    func redeemCodeTappedOnGuidedFlowCarriesStep(step: PaywallFeature.GuidedStep) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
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
                .entryPoint:   .string("onboarding_completed"),
                .presentation: .string("guided"),
                .step:         .string(step.rawValue),
            ])),
        ])
    }

    @Test("redeemCodeTapped while a restore is in flight is a no-op and is not tracked")
    func redeemCodeTappedDuringRestoreIsNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .settingsSubscription)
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
        var initial = PaywallFeature.State(entryPoint: .settingsSubscription)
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
        await store.receive(\.delegate.subscribed, .lifetime)

        await store.finish()
        #expect(service.reads.value == 1)
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRedeemCodeSucceeded, properties: [
                .entryPoint:   .string("settings_subscription"),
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
        var initial = PaywallFeature.State(entryPoint: .settingsSubscription)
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
        await store.receive(\.delegate.subscribed, Self.trialEntitlement)

        await store.finish()
        #expect(service.reads.value == 2)
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRedeemCodeSucceeded, properties: [
                .entryPoint:   .string("settings_subscription"),
                .presentation: .string("standard"),
            ])),
        ])
    }

    @Test("the sheet closing without a code: two reads, the paywall stays, nothing is tracked")
    func redeemCodeDismissedWithoutCodeKeepsPaywall() async {
        let recorder = RecordingAnalyticsProvider()
        let service = SequencedEntitlementService(entitlements: [.notSubscribed])
        var initial = PaywallFeature.State(entryPoint: .settingsSubscription)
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
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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

    // MARK: - Close

    @Test("closeTapped emits delegate(.dismissed)")
    func closeTappedEmitsDismissed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallDismissed, properties: [.entryPoint: .string("settings_subscription"), .presentation: .string("standard")])),
        ])
    }

    // MARK: - Legal screens

    @Test("termsTapped pushes the in-app Terms web view; tracks tap")
    func termsTappedPushesTermsDocument() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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

    @Test("system back from a legal screen clears legalDocument via binding; does not track")
    func legalDocumentBindingClears() async {
        let recorder = RecordingAnalyticsProvider()
        var state = PaywallFeature.State(entryPoint: .settingsSubscription)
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
        var state = PaywallFeature.State(entryPoint: .settingsSubscription)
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
        await store.receive(\.delegate.subscribed, Self.trialEntitlement)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallSubscribeTapped,
                properties: [.plan: .string("yearly"), .entryPoint: .string("settings_subscription"), .presentation: .string("standard")]
            )),
            .track(.init(
                id: .paywallPurchaseSucceeded,
                properties: [.plan: .string("yearly"), .entryPoint: .string("settings_subscription"), .presentation: .string("standard"), .hasBoughtMorph: .bool(false)]
            )),
        ])
    }

    // MARK: - Species count

    // The premium tier's feature list used to type its species count into the
    // copy, and said 28 for two species after the reef gained a mantis shrimp
    // and a shark. It reads the catalog now. Passing an explicit count is what
    // proves that: a hardcoded number would ignore the argument and stay at
    // the real catalog's size.
    @Test("the premium feature list's species count comes from the catalog, not a literal")
    func speciesCountReadsTheCatalog() {
        let initial = PaywallFeature.State(entryPoint: .settingsSubscription, speciesCount: 3)
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
        }
        #expect(store.state.speciesCount == 3)
    }

    @Test("the shipped catalog's size is what the paywall would render")
    func speciesCountMatchesTheBundledCatalog() {
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
        }
        #expect(store.state.speciesCount == BundledSpeciesRepository().allSpecies().count)
        #expect(store.state.speciesCount > 0)
    }

    // The theme counts derive from SpeciesTheme rather than from a catalog, so
    // there is nothing to stub — what these pin is that they track allCases,
    // which is what a sixth theme would move.
    @Test("premium theme and encyclopedia counts track SpeciesTheme, not a literal")
    func themeCountsTrackTheEnum() {
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
        }
        #expect(store.state.encyclopediaCount == SpeciesTheme.allCases.count)
        #expect(store.state.premiumThemeCount == SpeciesTheme.allCases.filter(\.isPremium).count)
        // Exactly one free theme, so the paid count is always one short of the total.
        #expect(store.state.premiumThemeCount == store.state.encyclopediaCount - 1)
        #expect(store.state.premiumThemeCount > 0)
    }
}

// MARK: - Stub services

// MARK: - Guided flow

extension PaywallFeatureTests {

    private static func guided(trialAvailable: Bool = true) -> PaywallFeature.State {
        var state = PaywallFeature.State(entryPoint: .settingsSubscription, presentation: .guided)
        state.productInfos = SubscriptionProductInfo.mocksByPlan
        if !trialAvailable {
            state.productInfos[.yearly] = SubscriptionProductInfo.mocksByPlan[.yearly]?.withTrialAvailable(false)
        }
        state.priceLoadState = .loaded
        return state
    }

    @Test("the standard presentation ignores the guided flow's actions")
    func standardIgnoresGuidedActions() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(store.state.presentation == .standard)

        await store.send(.nextTapped)
        #expect(store.state.step == .value)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// Continue is untracked on purpose: the arrival it causes reports through
    /// `stepAppeared`, the same as a swipe, so the two routes are one number.
    @Test("guided: Continue walks value → trial → plans, then stops")
    func guidedContinueWalksThePages() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.guided()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped) { $0.step = .trial }
        await store.send(.nextTapped) { $0.step = .plans }
        await store.send(.nextTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// A page explaining a free week the account cannot have would be a lie with a
    /// diagram, so an ineligible account goes straight from the pitch to the prices.
    @Test("guided with the trial used up: Continue skips the trial page")
    func guidedSkipsTrialWhenIneligible() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.guided(trialAvailable: false)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(store.state.guidedSteps == [.value, .plans])

        await store.send(.nextTapped) { $0.step = .plans }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// The flow opens optimistic, so a user can be reading the trial page when StoreKit
    /// answers that the trial is used up. The page then no longer exists, and a paged
    /// TabView cannot recover a selection that points at nothing.
    @Test("a fetch that withdraws the trial moves a user off the trial page")
    func productsFetchCollapsesTrialPage() async {
        let recorder = RecordingAnalyticsProvider()
        let usedTrial = SubscriptionProductInfo.mocks.map { $0.withTrialAvailable(false) }
        var initial = PaywallFeature.State(entryPoint: .settingsSubscription, presentation: .guided)
        initial.step = .trial
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed, productInfos: usedTrial)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = Dictionary(usedTrial.map { ($0.plan, $0) }, uniquingKeysWith: { first, _ in first })
            $0.priceLoadState = .loaded
            $0.step = .plans
        }
        await store.receive(\.entitlementResolved, .notSubscribed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:     Self.entryPoint,
                .presentation:   .string("guided"),
                .hasBoughtMorph: .bool(false),
            ])),
        ])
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

        await store.send(.stepAppeared(.trial))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallStepViewed, properties: [
                .step:         .string("trial"),
                .entryPoint:   Self.entryPoint,
                // Constant on this event in practice - only the guided flow has steps - and
                // carried anyway: a reader should not need to know that to read it.
                .presentation: .string("guided"),
            ])),
        ])
    }
}

// MARK: - Transaction abandonment

extension PaywallFeatureTests {

    private static let entryPoint = AnalyticsValue.string(PaywallEntryPoint.settingsSubscription.rawValue)
    /// The presentation every sheet in this extension is seated with. Named for the value
    /// rather than for the role, because the guided tests above share `entryPoint` and do not
    /// share this.
    private static let standard = AnalyticsValue.string("standard")

    /// From the yearly plan a cancel earns one offer of the monthly plan, tracked beside
    /// the cancel rather than instead of it.
    ///
    /// This used to open by calling that cancel "the one conversion-shaped moment the live
    /// funnel has produced so far". It was not one: a timing audit found every App Store
    /// cancel arriving within 685 ms of the tap, faster than Apple's sheet can appear, and
    /// that is now `.storeKitCancelled` with its own test below. What this test pins is the
    /// genuine result-side cancel, which is the only thing that should reach this branch.
    @Test("cancelling the yearly plan at Apple's sheet offers monthly once, instead of a dead end")
    func yearlyCancelOffersRecovery() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(purchase: .failure(SubscriptionError.cancelled))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
            $0.showsRecovery = true
            $0.hasOfferedRecovery = true
            // No error line: the offer IS the response to the cancel.
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSubscribeTapped,    properties: [.plan: .string("yearly"), .entryPoint: Self.entryPoint, .presentation: Self.standard])),
            .track(.init(id: .paywallPurchaseCancelled,  properties: [.plan: .string("yearly"), .entryPoint: Self.entryPoint, .presentation: Self.standard])),
            .track(.init(id: .paywallRecoveryShown,      properties: [.plan: .string("yearly"), .entryPoint: Self.entryPoint, .presentation: Self.standard])),
        ])
    }

    /// The counterpart to the test above, and the whole reason the two error cases
    /// are separate. Same plan, same tap, and StoreKit reports a cancellation
    /// again - but thrown rather than returned, which means no sheet was ever put
    /// on screen. So it must not read as a cancel: no recovery offer, because there
    /// is no price the buyer declined; the generic failure message rather than
    /// "Purchase canceled", which would be a lie; and a `paywall_purchase_failed`
    /// carrying a code that names it. Before the split this arrived as an ordinary
    /// user cancel and took the recovery branch, which is how a defect affecting
    /// every App Store purchase attempt read as healthy funnel drop-off.
    @Test("a StoreKit-side cancel is a failure: no recovery offer, no cancellation copy")
    func storeKitCancelIsNotAUserCancel() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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
            // Exhaustive matching is the assertion that matters here: `showsRecovery`
            // and `hasOfferedRecovery` both stay false, where a real cancel from
            // yearly sets both.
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

    /// Retrying yearly with the offer up takes the offer down, and a second cancel gets
    /// the plain message: one offer is a recovery, two is a pursuit.
    @Test("a second cancel from yearly gets the plain message, never a second pitch")
    func secondYearlyCancelDoesNotReoffer() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .settingsSubscription)
        initial.showsRecovery = true
        initial.hasOfferedRecovery = true
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(purchase: .failure(SubscriptionError.cancelled))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
            $0.showsRecovery = false
        }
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

    /// Lifetime has no monthly to fall back to - a pitch for a subscription is the
    /// opposite of what a lifetime buyer came for.
    @Test("cancelling Lifetime is not answered with a monthly pitch")
    func lifetimeCancelShowsMessage() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .settingsSubscription)
        initial.selectedPlan = .lifetime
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
            .track(.init(id: .paywallSubscribeTapped,   properties: [.plan: .string("lifetime"), .entryPoint: Self.entryPoint, .presentation: Self.standard])),
            .track(.init(id: .paywallPurchaseCancelled, properties: [.plan: .string("lifetime"), .entryPoint: Self.entryPoint, .presentation: Self.standard])),
        ])
    }

    /// Accepting is one tap: the plan flips to monthly and the same `subscribeTapped` every
    /// other purchase goes through fires, so the guards, the loading state and the
    /// subscribe analytics are shared rather than duplicated. The acceptance event carries
    /// the plan being taken; the cancel a moment earlier already named the one left.
    @Test("accepting the offer switches to monthly and goes straight to Apple's sheet")
    func recoveryAcceptedPurchasesMonthly() async {
        let recorder = RecordingAnalyticsProvider()
        let monthly = Entitlement(status: .subscribed(renewsOn: Date(timeIntervalSince1970: 1_800_000_000)))
        var initial = PaywallFeature.State(entryPoint: .settingsSubscription)
        initial.showsRecovery = true
        initial.hasOfferedRecovery = true
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(purchase: .success(monthly))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.recoveryAccepted) {
            $0.showsRecovery = false
            $0.selectedPlan = .monthly
        }
        await store.receive(\.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = monthly
        }
        await store.receive(\.delegate.subscribed, monthly)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRecoveryAccepted,  properties: [.plan: .string("monthly"), .entryPoint: Self.entryPoint, .presentation: Self.standard])),
            .track(.init(id: .paywallSubscribeTapped,   properties: [.plan: .string("monthly"), .entryPoint: Self.entryPoint, .presentation: Self.standard])),
            .track(.init(id: .paywallPurchaseSucceeded, properties: [
                .plan: .string("monthly"),
                .entryPoint: Self.entryPoint,
                .presentation: Self.standard,
                .hasBoughtMorph: .bool(false),
            ])),
        ])
    }

    @Test("picking any plan by hand dismisses the offer - the user has moved on")
    func planSelectedClearsRecovery() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .settingsSubscription)
        initial.showsRecovery = true
        initial.hasOfferedRecovery = true
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.planSelected(.lifetime)) {
            $0.selectedPlan = .lifetime
            $0.showsRecovery = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallPlanSelected, properties: [.plan: .string("lifetime"), .entryPoint: Self.entryPoint, .presentation: Self.standard])),
        ])
    }

    /// The button only exists while the offer is up; an action that arrives anyway (a
    /// stale tap racing a plan change) must neither purchase nor count as an acceptance.
    @Test("recoveryAccepted without an offer on screen is a no-op and tracks nothing")
    func recoveryAcceptedWithoutOfferIsNoop() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.recoveryAccepted)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }
}

// MARK: - Trial eligibility

extension PaywallFeatureTests {

    /// StoreKit consumes an introductory offer once per subscription group, so a lapsed
    /// subscriber gets the same product back - trial still configured on it - and is no
    /// longer eligible. The copy has to follow that answer, and only that answer.
    @Test("showsTrial: optimistic until StoreKit answers, then exactly what it said")
    func showsTrialReadsEligibility() {
        var state = PaywallFeature.State(entryPoint: .settingsSubscription)
        // Nothing fetched yet. The trial is the shipped offer, and the eligible majority
        // must not watch it blink in after the load.
        #expect(state.showsTrial)

        state.productInfos = SubscriptionProductInfo.mocksByPlan
        #expect(state.showsTrial)

        state.productInfos[.yearly] = SubscriptionProductInfo.mocksByPlan[.yearly]?.withTrialAvailable(false)
        #expect(!state.showsTrial)

        // A load that came back without the yearly row at all (product not yet approved in
        // App Store Connect) is no answer, not a no.
        state.productInfos[.yearly] = nil
        #expect(state.showsTrial)
    }

    /// The flag has to survive the real path in, not just direct assignment: a yearly row
    /// that arrives with the trial withheld must land in state as-is, and the paywall's
    /// impression analytics are unaffected by what it carries.
    @Test("a used-up trial reaches state through the products fetch")
    func usedTrialArrivesThroughProductsFetch() async {
        let recorder = RecordingAnalyticsProvider()
        let usedTrial = SubscriptionProductInfo.mocks.map { $0.withTrialAvailable(false) }
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .settingsSubscription)) {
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
        #expect(!store.state.showsTrial)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:     .string("settings_subscription"),
                .presentation:   .string("standard"),
                .hasBoughtMorph: .bool(false),
            ])),
        ])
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
