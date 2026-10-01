import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import CreatureCarousel
import Foundation
import Models
import Progression
import Sharing
import SharedUI
import Testing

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
        SubscriptionProductInfo(plan: .lifetime, displayPrice: "89,99 €", price: 89.99, currencyCode: "EUR"),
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
        // The plan under the prices' headline projects onto the next tank's budget,
        // read from this counter; a new install's is zero.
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

    /// The reminder a purchase of `trialEntitlement` queues at `fixedNow`, worked out by the
    /// same rule with the calendar the reducer uses. The rule's own arithmetic is
    /// `TrialReminderTests`'; what these tests pin is that a purchase hands it the right week,
    /// name and walk time.
    private static func expectedReminder(
        name: String? = nil,
        walkTime: OnboardingProfile.WalkTime? = nil
    ) throws -> QueuedTrialReminder {
        QueuedTrialReminder(try #require(TrialReminder(
            trialEnd: Date(timeIntervalSince1970: 1_800_000_000),
            walkTime: walkTime,
            name: name,
            now: fixedNow,
            calendar: .current
        )))
    }

    // MARK: - Plan selection

    @Test("planSelected switches the highlighted plan across recurring + lifetime")
    func planSelectedUpdatesState() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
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
          arguments: PaywallEntryPoint.allCases)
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
            // And, on the guided flow, whether notifications are on, for the trial
            // reminder page.
            $0.notificationsService = StubNotifications()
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
        await store.receive(\.notificationAuthorizationResolved, .authorized) {
            $0.notificationAuthorization = .authorized
        }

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
            entryPoint: .launchGate,
            presentation: presentation
        )) {
            PaywallFeature()
        } withDependencies: {
            // `.onLoad` reads the last week of steps first. None here, so no week to show.
            $0.healthKitService = StubStepHistory()
            // Read on the guided flow's `.onLoad`, for the trial reminder page.
            $0.notificationsService = StubNotifications()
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
            .paywallViewed, .paywallPlanSelected, .paywallSubscribeTapped, .paywallPurchaseSucceeded,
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
            // Read on the guided flow's `.onLoad`, for the trial reminder page.
            $0.notificationsService = StubNotifications()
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
            .paywallViewed, .paywallPlanSelected, .paywallSubscribeTapped, .paywallPurchaseSucceeded,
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
    /// Stats card carries a `card` instead, and the rest carry none of them -
    /// every other test in this suite leaves all of them nil and asserts an
    /// exact payload, which is what pins that half.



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
                .entryPoint:     .string("launch_gate"),
                .presentation:   .string("standard"),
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
                properties: [.entryPoint: .string("launch_gate"), .presentation: .string("standard")]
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
                properties: [.entryPoint: .string("launch_gate"), .presentation: .string("standard")]
            )),
        ])
    }

    @Test("benefitViewed tracks each row once, with its id and 1-based position")
    func benefitViewedTracksOncePerRow() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.benefitViewed(.walking)) {
            $0.viewedBenefits = [.walking]
        }
        // Scrolling the same row back into view is the same reader seeing the same
        // thing: silent, and the set is already what it would be set to.
        await store.send(.benefitViewed(.walking))
        // The last row is as close to "read the whole sheet" as this screen can
        // report, and its position is what a depth curve is drawn against.
        await store.send(.benefitViewed(.indieDeveloper)) {
            $0.viewedBenefits = [.walking, .indieDeveloper]
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallBenefitViewed,
                properties: [
                    .entryPoint:   .string("launch_gate"),
                    .benefit:      .string("walking"),
                    .position:     .int(1),
                    .presentation: .string("standard"),
                ]
            )),
            .track(.init(
                id: .paywallBenefitViewed,
                properties: [
                    .entryPoint:   .string("launch_gate"),
                    .benefit:      .string("indie_developer"),
                    .position:     .int(7),
                    .presentation: .string("standard"),
                ]
            )),
        ])
    }

    @Test("benefitViewed from the guided flow reports its own presentation")
    func benefitViewedCarriesGuidedPresentation() async {
        // The rows render on the guided flow's last page too, and a reader arrives
        // at them there having already been past the pages before it - so
        // the depth curves are not comparable summed and the event has to say which
        // it came from.
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
        // The reader is on the plans page, the one page of the guided flow that draws the rows.
        initial.step = .plans
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.benefitViewed(.stats)) {
            $0.viewedBenefits = [.stats]
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallBenefitViewed,
                properties: [
                    .entryPoint:   .string("onboarding_completed"),
                    .benefit:      .string("stats"),
                    .position:     .int(6),
                    .presentation: .string("guided"),
                ]
            )),
        ])
    }

    /// The guided flow draws only the page in front of the reader, so a row can only report
    /// itself from the prices page the reader is on, and it counts the moment it does. It used
    /// to be held until that page arrived, because a paged `TabView` laid the prices out beside
    /// the page before them and their top rows reported themselves two pages early; the hold
    /// went with the pager. A reader who goes back and returns meets the same rows again, drawn
    /// afresh, and they report nothing the second time.
    @Test("a guided row counts the moment it is seen, and once")
    func guidedBenefitCountsWhenSeen() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.guided()
        initial.step = .plans
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.benefitViewed(.species)) {
            $0.viewedBenefits = [.species]
        }
        await store.send(.backTapped) {
            $0.moveDirection = .back
            $0.step = .trialReminder
        }
        await store.send(.nextTapped) {
            $0.moveDirection = .forward
            $0.step = .plans
        }
        await store.send(.benefitViewed(.species))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .paywallBenefitViewed,
                properties: [
                    .entryPoint:   Self.entryPoint,
                    .benefit:      .string("species"),
                    .position:     .int(2),
                    .presentation: .string("guided"),
                ]
            )),
        ])
    }

    @Test("every benefit reports a distinct 1-based position in render order")
    func benefitPositionsMatchRenderOrder() {
        // The enum's case order IS the render order and the analytics position, so
        // this pins the contract the depth curve is read against - and fails if a
        // row is inserted without the README's ordering rule being revisited.
        #expect(PaywallBenefit.allCases.map(\.position) == Array(1...PaywallBenefit.allCases.count))
        // What the reader is paying for leads, and the creature that makes it stick
        // follows it.
        #expect(PaywallBenefit.allCases.first == .walking)
        #expect(PaywallBenefit.allCases.dropFirst().first == .species)
        // The one row that is not something the subscription unlocks closes the
        // list, so nothing may be appended below it.
        #expect(PaywallBenefit.allCases.last == .indieDeveloper)
        // Snake case, like every other analytics value; the case name alone would
        // have sent "indieDeveloper".
        #expect(PaywallBenefit.indieDeveloper.rawValue == "indie_developer")
        #expect(PaywallBenefit.widgetAndWatch.rawValue == "widget_and_watch")
        // The journeys, colour-morph and unlimited-roster rows are retired, not
        // free: older depth profiles carry them at positions 3 to 5, so no later row
        // may report under any of those names.
        for retired in ["journeys", "morphs", "roster"] {
            #expect(PaywallBenefit(rawValue: retired) == nil, "\(retired)")
        }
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

    /// The yearly plan's purchase starts the free week, so it queues the reminder the trial
    /// reminder page promised before it hands back: the presenter takes the sheet down on
    /// `.subscribed`, and a presentation's effects go with it.
    @Test("subscribeTapped → success with premium entitlement: queues the free week's reminder, then emits delegate(.subscribed)")
    func subscribeSuccessEmitsDelegate() async throws {
        let recorder = RecordingAnalyticsProvider()
        let notifications = StubNotifications()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.notificationsService = notifications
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
        await store.receive(\.trialReminderScheduled, true)
        await store.receive(\.delegate.subscribed, .init(entitlement: Self.trialEntitlement))

        await store.finish()
        #expect(notifications.queued.value == [try Self.expectedReminder()])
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
            // Beside the purchase, with the funnel it carries, so how many free weeks the
            // reminder can reach splits by gate the way the purchases do.
            .track(.init(
                id: .trialReminderScheduled,
                properties: [
                    .authorized:   .bool(true),
                    .entryPoint:   .string("launch_gate"),
                    .presentation: .string("standard"),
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
            // A yearly purchase starts the free week, which queues its reminder.
            $0.date.now = Self.fixedNow
            $0.notificationsService = StubNotifications()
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

    /// From monthly: there is no cheaper recurring plan to fall back to, so a cancel gets
    /// the plain message. (A cancel from yearly earns the recovery offer instead - see the
    /// transaction-abandonment tests below.)
    @Test("subscribeTapped → cancelled from monthly: plain cancellation message, no delegate")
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

    @Test("subscribeTapped with lifetime selected: purchases lifetime, emits subscribed delegate")
    func subscribeLifetimeSucceeds() async {
        let recorder = RecordingAnalyticsProvider()
        var state = PaywallFeature.State(entryPoint: .launchGate)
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
        await store.receive(\.delegate.subscribed, .init(entitlement: .lifetime))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .paywallSubscribeTapped,
                properties: [.plan: .string("lifetime"), .entryPoint: .string("launch_gate"), .presentation: .string("standard")]
            )),
            .track(.init(
                id: .paywallPurchaseSucceeded,
                properties: [.plan: .string("lifetime"), .entryPoint: .string("launch_gate"), .presentation: .string("standard")]
            )),
        ])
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

    /// The guided flow draws the link three times - under Continue on the carousel and on the
    /// walk page, and under Restore on the plans page - and `step` is the only thing that says
    /// which was used.
    @Test(
        "redeemCodeTapped on the guided flow carries the page it was tapped on",
        arguments: [PaywallFeature.GuidedStep.value, .walk, .plans]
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
            // A yearly purchase starts the free week, which queues its reminder.
            $0.date.now = Self.fixedNow
            $0.notificationsService = StubNotifications()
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
        await store.receive(\.trialReminderScheduled, true)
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
            .track(.init(
                id: .trialReminderScheduled,
                properties: [.authorized: .bool(true), .entryPoint: .string("launch_gate"), .presentation: .string("standard")]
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
        let initial = PaywallFeature.State(entryPoint: .launchGate, speciesCount: 3)
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
        }
        #expect(store.state.speciesCount == 3)
    }

    @Test("the shipped catalog's size is what the paywall would render")
    func speciesCountMatchesTheBundledCatalog() {
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
        }
        #expect(store.state.speciesCount == BundledSpeciesRepository().allSpecies().count)
        #expect(store.state.speciesCount > 0)
    }
}

// MARK: - Stub services

// MARK: - Guided flow

extension PaywallFeatureTests {

    /// A guided presentation with its prices loaded. The launch gate by default, which opens on
    /// the walk page; the new-tank gate is the one that opens on the carousel.
    private static func guided(
        entryPoint: PaywallEntryPoint = .launchGate,
        trialAvailable: Bool = true
    ) -> PaywallFeature.State {
        var state = PaywallFeature.State(entryPoint: entryPoint, presentation: .guided)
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
    /// `stepAppeared`, the same as the back arrow's, so every arrival is one number. So are
    /// the walk page's Continue, the trial offer's "Try it free" and the trial reminder's
    /// "Continue for free", which move on and buy nothing - the unimplemented subscription and
    /// notification services are what say they touch no purchase and queue no reminder.
    ///
    /// Run with and without a trial on offer, because the pages depend on it: the two trial
    /// pages sit between the walk page and the prices only for an account that can still start
    /// the trial. On the new-tank gate, whose flow is the longest: it opens on the carousel.
    @Test("guided: Continue walks the pages this presentation shows, then stops", arguments: [true, false])
    func guidedContinueWalksThePages(trialAvailable: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.guided(entryPoint: .newTankGate, trialAvailable: trialAvailable)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped) { $0.step = .walk }
        if trialAvailable {
            await store.send(.nextTapped) { $0.step = .trialOffer }
            await store.send(.nextTapped) { $0.step = .trialReminder }
        }
        await store.send(.nextTapped) { $0.step = .plans }
        await store.send(.nextTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// Both trial pages follow `showsTrial` exactly, as the plan row, the relief line and the
    /// purchase button's label do: optimistic until StoreKit answers, then what it said. The
    /// walk page is always there, between the carousel and whatever follows it.
    @Test("the two trial pages sit between the walk page and the prices while the trial is on offer, and only then")
    func trialOfferFollowsShowsTrial() {
        // The new-tank gate's flow, the longest: the carousel first.
        var state = PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)
        // Nothing fetched yet: the trial is the shipped offer, so its pages are on the flow.
        #expect(state.guidedSteps == [.value, .walk, .trialOffer, .trialReminder, .plans])

        state.productInfos = SubscriptionProductInfo.mocksByPlan
        #expect(state.guidedSteps == [.value, .walk, .trialOffer, .trialReminder, .plans])

        #expect(state.nextGuidedStep == .walk, "the carousel's Continue leads to the walk page")
        state.step = .walk
        #expect(state.nextGuidedStep == .trialOffer, "the walk page leads to the free week")
        state.step = .trialOffer
        #expect(state.nextGuidedStep == .trialReminder, "Try it free leads to the reminder")
        state.step = .trialReminder
        #expect(state.nextGuidedStep == .plans, "Continue for free leads to the prices")

        state.step = .value
        state.productInfos[.yearly] = SubscriptionProductInfo.mocksByPlan[.yearly]?.withTrialAvailable(false)
        #expect(state.guidedSteps == [.value, .walk, .plans])
        #expect(state.nextGuidedStep == .walk)
        state.step = .walk
        #expect(state.nextGuidedStep == .plans, "with the week used, the walk page leads to the prices")
    }

    /// A reader quick enough to reach the trial offer before StoreKit answers can have the
    /// answer arrive with them standing on it. The move happens in the update that withdraws the
    /// page, since a flow left on a page it no longer has would draw nothing it can move on from;
    /// the arrival at the prices then reports through the view's `stepAppeared`, like any other.
    @Test("a used-up trial takes the trial offer away, and moves a reader standing on it to the prices")
    func usedTrialMovesTheReaderOffTheTrialOffer() async throws {
        let jellyfish = try #require(CreatureCarouselRoster.species(id: "jellyfish"))
        var initial = PaywallFeature.State(
            entryPoint: .onboardingCompleted,
            presentation: .guided,
            companion: .init(species: jellyfish, journeyID: CreatureCarouselRoster.journeyID(of: "jellyfish"))
        )
        #expect(initial.step == .walk, "the tour's paywall opens on the reader's walk")
        initial.step = .trialOffer

        let recorder = RecordingAnalyticsProvider()
        let usedTrial = SubscriptionProductInfo.mocks.map { $0.withTrialAvailable(false) }
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.productsResponse(.success(usedTrial))) {
            $0.productInfos = Dictionary(usedTrial.map { ($0.plan, $0) }, uniquingKeysWith: { first, _ in first })
            $0.priceLoadState = .loaded
            $0.step = .plans
        }
        #expect(store.state.guidedSteps == [.walk, .plans])
        #expect(store.state.nextGuidedStep == nil)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// On the new-tank gate's carousel the withdrawal goes unseen: the walk page still follows
    /// it, and the page after that simply becomes the prices.
    @Test("a used-up trial reported while the reader is on the carousel leaves them there")
    func usedTrialOnTheCarouselLeavesTheReaderThere() async {
        let usedTrial = SubscriptionProductInfo.mocks.map { $0.withTrialAvailable(false) }
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = InertAnalyticsService()
        }

        await store.send(.productsResponse(.success(usedTrial))) {
            $0.productInfos = Dictionary(usedTrial.map { ($0.plan, $0) }, uniquingKeysWith: { first, _ in first })
            $0.priceLoadState = .loaded
        }
        #expect(store.state.step == .value)
        #expect(store.state.nextGuidedStep == .walk)

        await store.finish()
    }

    /// A fetch that fails is no answer, not a no - the rule `showsTrial` keeps for every
    /// mention of the trial - so the page stays, and so does a reader standing on it.
    @Test("a failed product fetch keeps the trial offer, and the reader on it")
    func failedFetchKeepsTheTrialOffer() async throws {
        let jellyfish = try #require(CreatureCarouselRoster.species(id: "jellyfish"))
        var initial = PaywallFeature.State(
            entryPoint: .onboardingCompleted,
            presentation: .guided,
            companion: .init(species: jellyfish, journeyID: CreatureCarouselRoster.journeyID(of: "jellyfish"))
        )
        initial.step = .trialOffer
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = InertAnalyticsService()
        }

        await store.send(.productsResponse(.failure(StubError.boom))) {
            $0.priceLoadState = .failed
        }
        #expect(store.state.step == .trialOffer)
        #expect(store.state.guidedSteps == [.walk, .trialOffer, .trialReminder, .plans])

        await store.finish()
    }

    /// A reader quick enough to tap on to the reminder page before StoreKit answers is moved
    /// on from it the same way: the promise it makes is about a week they cannot start.
    @Test("a used-up trial reported while the reader is on the trial reminder moves them to the prices")
    func usedTrialMovesTheReaderOffTheTrialReminder() async throws {
        let jellyfish = try #require(CreatureCarouselRoster.species(id: "jellyfish"))
        var initial = PaywallFeature.State(
            entryPoint: .onboardingCompleted,
            presentation: .guided,
            companion: .init(species: jellyfish, journeyID: CreatureCarouselRoster.journeyID(of: "jellyfish"))
        )
        initial.step = .trialReminder

        let usedTrial = SubscriptionProductInfo.mocks.map { $0.withTrialAvailable(false) }
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = InertAnalyticsService()
        }

        await store.send(.productsResponse(.success(usedTrial))) {
            $0.productInfos = Dictionary(usedTrial.map { ($0.plan, $0) }, uniquingKeysWith: { first, _ in first })
            $0.priceLoadState = .loaded
            $0.step = .plans
        }
        #expect(store.state.guidedSteps == [.walk, .plans])

        await store.finish()
    }

    /// The trial offer's arrival is a step of the funnel like the prices', under a name of
    /// its own, and with the way the reader moved to reach it.
    @Test("arriving at the trial offer reports it, with the direction it was reached in")
    func stepAppearedTrialOfferTracksArrival() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.guided()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepAppeared(.trialOffer))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallStepViewed, properties: [
                .step:         .string("trial_offer"),
                .direction:    .string("forward"),
                .entryPoint:   Self.entryPoint,
                .presentation: .string("guided"),
            ])),
        ])
    }

    /// The analytics `step` names are the enum's raw values, so they are frozen: the walk
    /// page, the trial offer and the trial reminder have their own, the carousel keeps the
    /// `value` it reported under before it was a carousel, and the retired trial timeline's
    /// `trial` stays retired.
    @Test("the pages report under names of their own; the retired trial page's stays retired")
    func guidedStepNames() {
        #expect(PaywallFeature.GuidedStep.allCases.map(\.rawValue)
            == ["value", "walk", "trial_offer", "trial_reminder", "plans"])
        #expect(PaywallFeature.GuidedStep(rawValue: "trial") == nil)
    }

    /// The trial reminder's arrival is a step of the funnel like the trial offer's, reached
    /// by the trial offer's own button.
    @Test("arriving at the trial reminder reports it")
    func stepAppearedTrialReminderTracksArrival() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.guided()
        initial.step = .trialOffer
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped) { $0.step = .trialReminder }
        await store.send(.stepAppeared(.trialReminder))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallStepViewed, properties: [
                .step:         .string("trial_reminder"),
                .direction:    .string("forward"),
                .entryPoint:   Self.entryPoint,
                .presentation: .string("guided"),
            ])),
        ])
    }

    /// With no name to say, the trial offer's line says "your first tank" or "your next
    /// tank", and a reader stopped at a later gate has usually started one. Not parameterized:
    /// the counter is persisted, and the cases of one parameterized test share it.
    @Test("the trial offer knows a first tank from a next one by the tanks started on this install")
    func startsFirstTankReadsTheCounter() {
        #expect(PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided).startsFirstTank)

        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        $lifetimeTanksStarted.withLock { $0 = 2 }
        #expect(!PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided).startsFirstTank)
        #expect(!PaywallFeature.State(entryPoint: .launchGate, presentation: .guided).startsFirstTank)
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

    /// The back arrow returns to the page before, on any page but the first, and the arrival it
    /// causes says it came from ahead: a return to a page already counted is not a new stage of
    /// the funnel, and a drop-off curve reads the forward arrivals. The tap itself is untracked,
    /// as Continue is.
    @Test("back returns to the page before, and the arrival says which way the reader went")
    func backTappedReturnsToThePageBefore() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.guided(entryPoint: .newTankGate)
        initial.step = .trialOffer
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.backTapped) {
            $0.moveDirection = .back
            $0.step = .walk
        }
        await store.send(.stepAppeared(.walk))
        await store.send(.backTapped) { $0.step = .value }
        // Nothing behind the first page: the arrow is not drawn there, and a tap that got
        // through would change nothing.
        await store.send(.backTapped)
        await store.send(.nextTapped) {
            $0.moveDirection = .forward
            $0.step = .walk
        }
        await store.send(.stepAppeared(.walk))

        await store.finish()
        let arrival = { (direction: String) in
            AnalyticsCommand.track(.init(id: .paywallStepViewed, properties: [
                .step:         .string("walk"),
                .direction:    .string(direction),
                .entryPoint:   .string("new_tank_gate"),
                .presentation: .string("guided"),
            ]))
        }
        #expect(await recorder.commands == [arrival("back"), arrival("forward")])
    }

    /// Whichever page a flow opens on has nothing behind it - the walk page on the launch gate
    /// and on the tour's paywall, the carousel on the new-tank gate - and the prices always
    /// have a page before them.
    @Test("the first page has no page before it, whichever page that is")
    func firstPageHasNothingBehindIt() throws {
        let gate = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        #expect(gate.step == .walk)
        #expect(gate.previousGuidedStep == nil)

        var newTank = PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided)
        #expect(newTank.step == .value)
        #expect(newTank.previousGuidedStep == nil)
        newTank.step = .walk
        #expect(newTank.previousGuidedStep == .value)

        let jellyfish = try #require(CreatureCarouselRoster.species(id: "jellyfish"))
        var tour = PaywallFeature.State(
            entryPoint: .onboardingCompleted,
            presentation: .guided,
            companion: .init(species: jellyfish, journeyID: CreatureCarouselRoster.journeyID(of: "jellyfish"))
        )
        #expect(tour.step == .walk)
        #expect(tour.previousGuidedStep == nil)
        tour.step = .plans
        #expect(tour.previousGuidedStep == .trialReminder)
    }

    /// A reader who went back from the prices to the reminder and is then told the week is
    /// used is moved on to the prices again - forward, whichever way they last moved, so the
    /// prices slide in the way a Continue would bring them.
    @Test("a page taken away moves the reader forward, whichever way they last moved")
    func withdrawnPageMovesForward() async {
        var initial = Self.guided()
        initial.productInfos = [:]
        initial.priceLoadState = .loading
        initial.step = .plans
        let usedTrial = SubscriptionProductInfo.mocks.map { $0.withTrialAvailable(false) }
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = InertAnalyticsService()
        }

        await store.send(.backTapped) {
            $0.moveDirection = .back
            $0.step = .trialReminder
        }
        await store.send(.productsResponse(.success(usedTrial))) {
            $0.productInfos = Dictionary(usedTrial.map { ($0.plan, $0) }, uniquingKeysWith: { first, _ in first })
            $0.priceLoadState = .loaded
            $0.moveDirection = .forward
            $0.step = .plans
        }

        await store.finish()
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
/// the launch gate until a tank has been started, open on the walk page with that creature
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

    @Test("after a tour that chose, the paywall the tour opens opens on the reader's walk, with the choice made")
    func tourCompanionSkipsTheCarousel() throws {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater)

        let state = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)

        #expect(state.guidedSteps == [.walk, .trialOffer, .trialReminder, .plans])
        #expect(state.step == .walk)
        // The walk page leads to the free week.
        #expect(state.nextGuidedStep == .trialOffer)
        let chosen = try #require(state.chosenSpecies)
        #expect(chosen.id == "jellyfish")
        #expect(state.chosenJourneyID == Self.jellyfishWater)
    }

    /// The tour names its companion before any price, so the paywall it opens has the name
    /// to say, and a purchase hands it back with the creature: the tank it starts carries the
    /// name the reader gave, not the species'. The free week's reminder says it too.
    @Test("after a tour that named its companion, the paywall carries the name, and a purchase hands it back")
    func tourNameRidesToTheOutcome() async throws {
        Self.writeTourCompanion("jellyfish", journeyID: Self.jellyfishWater, name: "Pip")
        let jellyfish = try #require(CreatureCarouselRoster.species(id: "jellyfish"))

        let notifications = StubNotifications()
        let store = TestStore(initialState: PaywallFeature.State(
            entryPoint: .onboardingCompleted,
            presentation: .guided
        )) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.notificationsService = notifications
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
        await store.receive(\.trialReminderScheduled, true)
        await store.receive(\.delegate.subscribed, .init(
            entitlement: Self.trialEntitlement,
            chosenSpecies: jellyfish,
            chosenJourneyID: Self.jellyfishWater,
            chosenName: "Pip"
        ))

        await store.finish()
        #expect(notifications.queued.value == [try Self.expectedReminder(name: "Pip")])
        #expect(notifications.queued.value.first?.body.contains("Pip") == true)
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
            // A yearly purchase starts the free week, which queues its reminder.
            $0.date.now = Self.fixedNow
            $0.notificationsService = StubNotifications()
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
        await store.receive(\.trialReminderScheduled, true)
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

    /// The paywall follows the tour whatever the tour chose: one that chose nobody opens on
    /// the walk page with page one's betta in its tank, and the reader chooses on the theme
    /// step after buying.
    @Test("after a tour that chose nothing, the paywall the tour opens still opens on the walk page")
    func noTourCompanionOpensOnTheWalk() {
        let state = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)

        #expect(state.guidedSteps == [.walk, .trialOffer, .trialReminder, .plans])
        #expect(state.step == .walk)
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
        #expect(beforeATank.guidedSteps == [.walk, .trialOffer, .trialReminder, .plans])
        #expect(beforeATank.chosenSpecies?.id == "jellyfish")
        #expect(beforeATank.chosenJourneyID == Self.jellyfishWater)
        #expect(beforeATank.chosenName == "Pip")

        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        $lifetimeTanksStarted.withLock { $0 = 1 }
        let afterATank = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        #expect(afterATank.guidedSteps == [.walk, .trialOffer, .trialReminder, .plans])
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
        #expect(newTank.guidedSteps == [.value, .walk, .trialOffer, .trialReminder, .plans])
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
    /// comes back. One the catalog has since dropped is no choice, and the walk page draws
    /// page one's betta.
    @Test("a stored companion the carousel does not draw is no choice")
    func unknownTourCompanionIsNoChoice() {
        Self.writeTourCompanion("not-a-creature", journeyID: Self.jellyfishWater)

        let state = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)

        #expect(state.guidedSteps == [.walk, .trialOffer, .trialReminder, .plans])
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
            // And whether notifications are on; the purchase then queues the free week's
            // reminder.
            $0.notificationsService = StubNotifications()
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
        await store.receive(\.notificationAuthorizationResolved, .authorized) {
            $0.notificationAuthorization = .authorized
        }
        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.trialReminderScheduled, true)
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
            .paywallViewed, .paywallSubscribeTapped, .paywallPurchaseSucceeded, .trialReminderScheduled,
        ])
        for event in tracked {
            #expect(event.properties[.chosenSpeciesId] == .string("jellyfish"),
                    "\(event.id.rawValue) should carry the tour's choice")
        }
    }
}

// MARK: - Transaction abandonment

extension PaywallFeatureTests {

    private static let entryPoint = AnalyticsValue.string(PaywallEntryPoint.launchGate.rawValue)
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
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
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
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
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
        var initial = PaywallFeature.State(entryPoint: .launchGate)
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
        var initial = PaywallFeature.State(entryPoint: .launchGate)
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
        var initial = PaywallFeature.State(entryPoint: .launchGate)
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
        await store.receive(\.delegate.subscribed, .init(entitlement: monthly))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRecoveryAccepted,  properties: [.plan: .string("monthly"), .entryPoint: Self.entryPoint, .presentation: Self.standard])),
            .track(.init(id: .paywallSubscribeTapped,   properties: [.plan: .string("monthly"), .entryPoint: Self.entryPoint, .presentation: Self.standard])),
            .track(.init(id: .paywallPurchaseSucceeded, properties: [
                .plan: .string("monthly"),
                .entryPoint: Self.entryPoint,
                .presentation: Self.standard,
            ])),
        ])
    }

    @Test("picking any plan by hand dismisses the offer - the user has moved on")
    func planSelectedClearsRecovery() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .launchGate)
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
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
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
        var state = PaywallFeature.State(entryPoint: .launchGate)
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
        #expect(!store.state.showsTrial)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.paywall),
            .track(.init(id: .paywallViewed, properties: [
                .entryPoint:     .string("launch_gate"),
                .presentation:   .string("standard"),
            ])),
        ])
    }
}

// MARK: - The trial reminder

extension PaywallFeatureTests {

    /// The line under the trial reminder page's headline is the one condition on its promise,
    /// so it shows only once the read has said the condition fails: never asked, or declined.
    /// Nothing before the read lands, when a line meant for a few readers would sit in front of
    /// everybody.
    @Test("the notifications-off line follows the read: nothing until it lands, then only while they are off")
    func notificationsOffCaptionFollowsTheRead() {
        var state = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)
        #expect(!state.showsNotificationsOffCaption)

        state.notificationAuthorization = .authorized
        #expect(!state.showsNotificationsOffCaption)

        state.notificationAuthorization = .denied
        #expect(state.showsNotificationsOffCaption)

        state.notificationAuthorization = .notDetermined
        #expect(state.showsNotificationsOffCaption)
    }

    /// Only the guided flow has the trial reminder page, so only its `.onLoad` asks - last, after
    /// the week of steps, the prices and the entitlement - and whatever it hears is what the
    /// caption follows.
    @Test("the guided flow's onLoad reads whether notifications are on",
          arguments: [NotificationAuthorization.notDetermined, .denied, .authorized])
    func guidedOnLoadReadsNotifications(authorization: NotificationAuthorization) async {
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)) {
            PaywallFeature()
        } withDependencies: {
            // `.onLoad` reads the last week of steps first. None here, so no week to show.
            $0.healthKitService = StubStepHistory()
            $0.notificationsService = StubNotifications(authorization: authorization)
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = InertAnalyticsService()
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.weekRead, nil) { $0.hasReadWeek = true }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = SubscriptionProductInfo.mocksByPlan
            $0.priceLoadState = .loaded
        }
        await store.receive(\.entitlementResolved, .notSubscribed)
        await store.receive(\.notificationAuthorizationResolved, authorization) {
            $0.notificationAuthorization = authorization
        }

        await store.finish()
        #expect(store.state.showsNotificationsOffCaption == (authorization != .authorized))
    }

    /// The standard sheet has no trial reminder page, so it has no question to ask: the
    /// unimplemented service fails the test if its `.onLoad` reaches for it.
    @Test("the standard sheet's onLoad never reads notifications")
    func standardOnLoadLeavesNotificationsAlone() async {
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            // `.onLoad` reads the last week of steps first. None here, so no week to show.
            $0.healthKitService = StubStepHistory()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = InertAnalyticsService()
        }

        await store.send(.onLoad) { $0.didLoad = true }
        await store.receive(\.weekRead, nil) { $0.hasReadWeek = true }
        await store.receive(\.productsResponse.success) {
            $0.productInfos = SubscriptionProductInfo.mocksByPlan
            $0.priceLoadState = .loaded
        }
        await store.receive(\.entitlementResolved, .notSubscribed)

        await store.finish()
        #expect(store.state.notificationAuthorization == nil)
    }

    /// Queued whatever the permission, as the walk reminders are: iOS shows it if notifications
    /// are on by the time it comes due. `authorized` says whether they were when it was queued,
    /// which is the share of free weeks the reminder can reach as things stand.
    @Test("a free week's reminder is queued with notifications off too, and reports that they were off",
          arguments: [NotificationAuthorization.notDetermined, .denied])
    func reminderQueuedWithNotificationsOff(authorization: NotificationAuthorization) async throws {
        let recorder = RecordingAnalyticsProvider()
        let notifications = StubNotifications(authorization: authorization)
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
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
        await store.receive(\.trialReminderScheduled, false)
        await store.receive(\.delegate.subscribed, .init(entitlement: Self.trialEntitlement))

        await store.finish()
        #expect(notifications.queued.value == [try Self.expectedReminder()])
        #expect(await recorder.commands.contains(.track(.init(
            id: .trialReminderScheduled,
            properties: [
                .authorized:   .bool(false),
                .entryPoint:   .string("launch_gate"),
                .presentation: .string("standard"),
            ]
        ))))
    }

    /// A purchase that starts no free week has nothing to remind anybody of: the monthly plan
    /// has no trial, Lifetime is no subscription, and a yearly plan bought by somebody whose
    /// free week is used up is charged today. None of them reaches the notification service -
    /// or the clock, which only the reminder's arithmetic reads. Neither is overridden here, so
    /// either one being reached fails the test.
    @Test("a purchase that starts no free week queues nothing", arguments: NoFreeWeek.allCases)
    func purchaseWithoutAFreeWeekQueuesNothing(purchase: NoFreeWeek) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = PaywallFeature.State(entryPoint: .launchGate)
        initial.selectedPlan = purchase.plan
        let store = TestStore(initialState: initial) {
            PaywallFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.subscriptionService = StubSubscriptionService(purchase: .success(purchase.entitlement))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = purchase.entitlement
        }
        await store.receive(\.delegate.subscribed, .init(entitlement: purchase.entitlement))

        await store.finish()
        let tracked = await recorder.commands.compactMap { command -> AnalyticsEventId? in
            guard case let .track(event) = command else { return nil }
            return event.id
        }
        #expect(tracked == [.paywallSubscribeTapped, .paywallPurchaseSucceeded])
    }

    enum NoFreeWeek: String, CaseIterable, Sendable {
        case monthly
        case lifetime
        /// The yearly plan for somebody whose Apple ID has had its free week.
        case yearlyWithTheWeekUsed

        var plan: SubscriptionPlan {
            switch self {
            case .monthly:               .monthly
            case .lifetime:              .lifetime
            case .yearlyWithTheWeekUsed: .yearly
            }
        }

        var entitlement: Entitlement {
            switch self {
            case .monthly:
                Entitlement(status: .subscribed(renewsOn: Date(timeIntervalSince1970: 1_791_600_000)))
            case .lifetime:
                .lifetime
            case .yearlyWithTheWeekUsed:
                Entitlement(status: .subscribed(renewsOn: Date(timeIntervalSince1970: 1_820_500_000)))
            }
        }
    }

    /// A restore or a redeemed code can land on a free week that is already running, and
    /// neither queues anything: the reminder is the promise the trial reminder page makes about
    /// the week a purchase starts. A week started on another device carries its reminder there.
    @Test("a restore that finds a free week running queues no reminder")
    func restoreQueuesNoReminder() async {
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate, presentation: .guided)) {
            PaywallFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.subscriptionService = StubSubscriptionService(restore: .success(Self.trialEntitlement))
            $0.analyticsService = InertAnalyticsService()
        }

        await store.send(.restoreTapped) { $0.isRestoring = true }
        await store.receive(\.restoreComplete.success) {
            $0.isRestoring = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, .init(entitlement: Self.trialEntitlement))

        await store.finish()
    }

    /// The reader has paid, and there is nothing they could do about a request iOS refused
    /// from inside a paywall that is about to close, so the purchase hands back as it would
    /// have anyway - and nothing claims a reminder was queued.
    @Test("a reminder the system refuses holds nothing up and reports nothing")
    func refusedReminderStillHandsBack() async {
        let recorder = RecordingAnalyticsProvider()
        let notifications = StubNotifications(scheduleError: StubError.boom)
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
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
        await store.receive(\.delegate.subscribed, .init(entitlement: Self.trialEntitlement))

        await store.finish()
        #expect(notifications.queued.value.isEmpty)
        let tracked = await recorder.commands.compactMap { command -> AnalyticsEventId? in
            guard case let .track(event) = command else { return nil }
            return event.id
        }
        #expect(!tracked.contains(.trialReminderScheduled))
    }

    /// A free week whose reminder moment has already passed - one StoreKit's sandbox, which
    /// runs a week in minutes, hands back - has no reminder that could still come true, so
    /// none is queued and the notification service is never reached.
    @Test("a free week too short for its reminder queues none")
    func freeWeekTooShortQueuesNothing() async {
        let shortWeek = Entitlement(status: .trialActive(until: Self.fixedNow.addingTimeInterval(3 * 60)))
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.notificationsService = UnimplementedNotificationsService()
            $0.subscriptionService = StubSubscriptionService(purchase: .success(shortWeek))
            $0.analyticsService = InertAnalyticsService()
        }

        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = shortWeek
        }
        await store.receive(\.delegate.subscribed, .init(entitlement: shortWeek))

        await store.finish()
    }

    /// The time of day is the one the reader gave the tour's walk-time page: the reminder
    /// arrives when they said they would be out walking anyway.
    @Test("the reminder comes at the walk time the reader gave the tour")
    func reminderUsesTheToursWalkTime() async throws {
        let walkTime = OnboardingProfile.WalkTime(option: .lunch, hour: 12, minute: 30)
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0.walkTime = walkTime }

        let notifications = StubNotifications()
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.date.now = Self.fixedNow
            $0.notificationsService = notifications
            $0.subscriptionService = StubSubscriptionService(purchase: .success(Self.trialEntitlement))
            $0.analyticsService = InertAnalyticsService()
        }

        await store.send(.subscribeTapped) { $0.isLoading = true }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.trialReminderScheduled, true)
        await store.receive(\.delegate.subscribed, .init(entitlement: Self.trialEntitlement))

        await store.finish()
        let expected = try Self.expectedReminder(walkTime: walkTime)
        #expect(notifications.queued.value == [expected])
        #expect(Calendar.current.dateComponents([.hour, .minute], from: expected.date)
            == DateComponents(hour: 12, minute: 30))
    }
}

// MARK: - The plan under the prices' headline

/// The reader's week, read first on `.onLoad`: drawn by the walk page beside the plan it sets
/// (`PaywallWalkPage`), and said by the prices page's hero as that plan and what it buys
/// (`PaywallPlansHero`). It was the walking card over the prices earlier in 3.0.0; the read is
/// the same.
extension PaywallFeatureTests {

    /// Six recorded days averaging 4,300 and one with nothing on it.
    fileprivate static let ordinaryWeek = stepWeek([4_200, 4_400, 0, 4_300, 4_250, 4_350, 4_300])

    /// The whole path: the week of steps first, projected onto the tank a purchase would start,
    /// then the prices, the entitlement and, on the guided flow, notifications. The one thing it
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
            // Read on the guided flow's `.onLoad` after the week, for the trial reminder page.
            $0.notificationsService = StubNotifications(authorization: .denied)
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) { $0.didLoad = true }
        // 25,800 steps over the six days that recorded any is 4,300 a day, which plans
        // 4,800; a first tank's 40,000 steps at that plan is about eight days. The days
        // themselves come along, the empty one included, for the walk page's bars.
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
        await store.receive(\.notificationAuthorizationResolved, .denied) {
            $0.notificationAuthorization = .denied
        }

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
                $0.analyticsService = InertAnalyticsService()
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

    /// Nothing at all rather than a shaky number: no week, and the walk page plans from the
    /// tour's answers instead, as the tour's own plan page does. The read still answers, so
    /// the page stops drawing its card as a placeholder.
    @Test("no week to speak of leaves the walk page planning from the tour's answers", arguments: NothingToSay.allCases)
    func nothingToSayPlansFromTheTour(history: NothingToSay) async {
        let store = TestStore(initialState: PaywallFeature.State(entryPoint: .launchGate)) {
            PaywallFeature()
        } withDependencies: {
            $0.healthKitService = StubStepHistory(result: history.result.mapError { $0 as any Error })
            $0.date.now = Self.fixedNow
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = InertAnalyticsService()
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
        #expect(store.state.walkComparison.start == .planned(goal: 5_000))
    }

    // The arithmetic behind the week - which days count, the rounding, the two-week
    // limit and the window - is `StepPace`'s own, and is tested beside it in
    // `ProgressionTests`, now that onboarding's plan page reads it too. What the walk
    // page makes of it is `PaywallWalkComparisonTests`'.
}

// MARK: - The prices page's hero

/// The band over the prices: the companion the reader chose, in its tank, beside a headline in
/// its name - and, on the yearly row under it, the figures composed from StoreKit's numbers.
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

    /// StoreKit's answer for an Apple ID that has used the yearly plan's free week.
    private static let trialUsed: [SubscriptionPlan: SubscriptionProductInfo] = {
        var infos = SubscriptionProductInfo.mocksByPlan
        infos[.yearly] = infos[.yearly]?.withTrialAvailable(false)
        return infos
    }()

    @Test("a tour's companion leads the prices in its name, and the free week is what they offer")
    func heroNamesTheToursCompanion() throws {
        var state = try Self.tourPaywall("jellyfish", name: "Pip")
        state.productInfos = SubscriptionProductInfo.mocksByPlan
        #expect(state.plansHeadline == .freeWeek(name: "Pip"))
        #expect(state.drawnCompanion?.id == "jellyfish")
    }

    /// Every mention of the free week withdraws together, the headline with them: an Apple ID
    /// that has used its week is never invited to start one.
    @Test("an Apple ID that has used its free week is asked to walk with the companion instead")
    func heroWithoutTheTrialWalksWithTheCompanion() throws {
        var state = try Self.tourPaywall("jellyfish", name: "Pip")
        state.productInfos = Self.trialUsed
        #expect(state.plansHeadline == .walkWith(name: "Pip"))
    }

    /// Optimistic, as `showsTrial` is: nothing but StoreKit saying the week is used takes it
    /// away, so a fetch still out, or one that failed, keeps the offer.
    @Test("before StoreKit answers, and when it could not, the free week is still offered")
    func heroOffersTheWeekUntilToldOtherwise() throws {
        var state = try Self.tourPaywall("jellyfish", name: "Pip")
        #expect(state.plansHeadline == .freeWeek(name: "Pip"))
        state.priceLoadState = .failed
        #expect(state.plansHeadline == .freeWeek(name: "Pip"))
    }

    /// A species name would need an article agreeing with it in five languages, so a reader
    /// without a name the tour gave gets the headline without one - and one who chose nobody
    /// sees page one's betta in the tank, as on the trial offer.
    @Test("a gate's reader has no name to say, and with nobody chosen the tank holds page one's betta")
    func heroWithoutANameOrAChoice() {
        var state = PaywallFeature.State(entryPoint: .launchGate, presentation: .guided, companion: nil)
        #expect(state.plansHeadline == .freeWeek(name: nil))
        #expect(state.drawnCompanion?.id == PaywallFeature.standInSpeciesID)

        state.productInfos = Self.trialUsed
        #expect(state.plansHeadline == .walkWith(name: nil))
    }

    /// A creature chosen on the new-tank gate's carousel is the one the hero draws, with no name
    /// to say: nobody has named it yet.
    @Test("a creature chosen on the carousel is the one the hero draws, without a name")
    func heroFollowsTheCarouselsChoice() async throws {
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
        #expect(store.state.plansHeadline == .freeWeek(name: nil))

        await store.finish()
    }

    // MARK: The yearly row's composed prices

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

    /// $29.99 is $2.4992 a month, which the storefront's style rounds to the cent - up, here, so
    /// the figure never undersells what a month costs by more than half a cent.
    @Test("the yearly price a month is the year's price over twelve, rounded by the product's own style")
    func perMonthPriceIsTheYearOverTwelve() throws {
        let yearly = try Self.product(.yearly, "$29.99")
        #expect(PaywallFeature.monthlyEquivalent(of: yearly) == "$2.50")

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

    /// Each figure is composed from one product, and is nothing until that product has landed:
    /// never a made-up number while the prices load, or after a fetch that failed.
    @Test("the price a month waits for the yearly product, and the struck comparison for the monthly one")
    func composedPricesWaitForTheirProducts() throws {
        var state = PaywallFeature.State(entryPoint: .launchGate)
        #expect(state.yearlyPerMonthPrice == nil)
        #expect(state.yearlyComparisonPrice == nil)

        state.productInfos[.yearly] = try Self.product(.yearly, "$29.99")
        #expect(state.yearlyPerMonthPrice == "$2.50")
        #expect(state.yearlyComparisonPrice == nil)

        state.productInfos[.monthly] = try Self.product(.monthly, "$4.99")
        #expect(state.yearlyComparisonPrice == "$59.88")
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

/// Answers the notification permission with `authorization` and records every trial reminder
/// queued - the paywall's only two calls. It never asks for the permission or touches the walk
/// reminders, so those calls fail the test.
private struct StubNotifications: NotificationsService {

    var authorization: NotificationAuthorization = .authorized
    var scheduleError: (any Error)?
    let queued = LockIsolated<[QueuedTrialReminder]>([])

    func requestAuthorization() async throws -> Bool {
        Issue.record("The paywall never asks for notifications")
        return false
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
