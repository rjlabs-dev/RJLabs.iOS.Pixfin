import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Encyclopedia
import Foundation
import Models
import Paywall
import Testing

@testable import Gallery

@MainActor
struct GalleryListNavigationStackFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let record = MockGalleryRepository.seedRecord(speciesID: "jellyfish") // Bubbles

    private static let goldfish = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [],
        symbolPlaceholder: "fish.fill"
    )

    @Test("gallery .openEntry → path appends entryDetails(record)")
    func openEntryAppendsEntryDetails() async {
        let store = TestStore(initialState: GalleryListNavigationStackFeature.State()) {
            GalleryListNavigationStackFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.gallery(.delegate(.openEntry(Self.record)))) {
            $0.path.append(.entryDetails(GalleryEntryFeature.State(record: Self.record)))
        }
    }

    @Test("gallery .openEncyclopedia → path appends encyclopedia")
    func openEncyclopediaAppendsToPath() async {
        let store = TestStore(initialState: GalleryListNavigationStackFeature.State()) {
            GalleryListNavigationStackFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.gallery(.delegate(.openEncyclopedia))) {
            $0.path.append(.encyclopedia(EncyclopediaFeature.State()))
        }
    }

    @Test("path encyclopedia .subscribePromptTapped → presents paywall over the stack (encyclopedia stays)")
    func encyclopediaSubscribePromptPresentsPaywall() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.encyclopedia(EncyclopediaFeature.State()))
        let store = TestStore(initialState: initial) {
            GalleryListNavigationStackFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        let id = store.state.path.ids[0]
        await store.send(.path(.element(id: id, action: .encyclopedia(.delegate(.subscribePromptTapped(.tropicalReef)))))) {
            $0.paywall = PaywallFeature.State(entryPoint: .encyclopediaLocked)
        }
    }

    @Test("path encyclopedia .speciesSelected → pushes the species detail onto the stack")
    func encyclopediaSpeciesSelectedPushesDetail() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.path.append(.encyclopedia(EncyclopediaFeature.State()))
        let store = TestStore(initialState: initial) {
            GalleryListNavigationStackFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        let id = store.state.path.ids[0]
        await store.send(.path(.element(id: id, action: .encyclopedia(.delegate(.speciesSelected(Self.goldfish)))))) {
            $0.path.append(.speciesDetail(SpeciesDetailFeature.State(species: Self.goldfish)))
        }
    }

    @Test("gallery .requestPaywall → presents paywall sheet")
    func requestPaywallPresentsSheet() async {
        let store = TestStore(initialState: GalleryListNavigationStackFeature.State()) {
            GalleryListNavigationStackFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.gallery(.delegate(.requestPaywall))) {
            $0.paywall = PaywallFeature.State(entryPoint: .galleryFreeCap)
        }
    }

    @Test("paywall delegate(.subscribed(.lifetime)) → dismisses sheet (entitlement arrives via the shared slice)")
    func paywallSubscribedDismissesSheet() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.paywall = PaywallFeature.State(entryPoint: .galleryFreeCap)
        let store = TestStore(initialState: initial) {
            GalleryListNavigationStackFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.paywall(.presented(.delegate(.subscribed(.lifetime))))) {
            $0.paywall = nil
        }
    }

    @Test("paywall delegate(.dismissed) → clears sheet")
    func paywallDismissedClearsSheet() async {
        var initial = GalleryListNavigationStackFeature.State()
        initial.paywall = PaywallFeature.State(entryPoint: .galleryFreeCap)
        let store = TestStore(initialState: initial) {
            GalleryListNavigationStackFeature()
        } withDependencies: {
            $0.galleryRepository = UnimplementedGalleryRepository()
            $0.galleryStatsRepository = UnimplementedGalleryStatsRepository()
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.speciesRepository = UnimplementedSpeciesRepository()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.paywall(.presented(.delegate(.dismissed)))) {
            $0.paywall = nil
        }
    }
}
