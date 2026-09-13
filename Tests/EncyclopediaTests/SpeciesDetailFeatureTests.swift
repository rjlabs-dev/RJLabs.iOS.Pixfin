import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import Encyclopedia

/// Covers the species detail's one action: offering to make this species the
/// companion of the user's next tank.
///
/// The screen reads the active tank live rather than taking a flag at push
/// time, so these tests seed `@Shared(.currentTank)` directly - which is also
/// the only way to prove the mid-tank guard is a rule rather than a style.
@MainActor
struct SpeciesDetailFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let goldfish = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
            GrowthStage(id: "mature", nameKey: "GrowthStage.Mature"),
        ],
        symbolPlaceholder: "fish.fill"
    )

    private static func tank(completedAt: Date?) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            companionName: "Goldie",
            completedAt: completedAt
        )
    }

    private static func record(index: Int) -> GalleryRecord {
        GalleryRecord(
            tankID: UUID(),
            tankOrdinal: index + 1,
            creatureName: "Creature \(index)",
            species: goldfish,
            theme: .freshwater,
            startedAt: Date(timeIntervalSince1970: 0),
            completedAt: Date(timeIntervalSince1970: TimeInterval(index + 1) * 86_400),
            daysToComplete: 5,
            totalSteps: 40_000,
            totalWaterLogs: 15,
            seed: 0
        )
    }

    /// Every store gets its own file and in-memory storage, so the tank and roster it
    /// seeds are ones no other test can see or overwrite.
    ///
    /// Without it both slices are shared by every case of a parameterized test, and the
    /// cases run in parallel. `onLoadAnnouncesScreenAndView` failed that way on every run:
    /// the between-tanks case read the running tank its sibling case had seeded.
    private static func makeStore(
        currentTank: Tank?,
        records: [GalleryRecord] = [],
        recorder: RecordingAnalyticsProvider? = nil
    ) -> TestStoreOf<SpeciesDetailFeature> {
        withDependencies {
            $0.defaultFileStorage = .inMemory
            $0.defaultInMemoryStorage = InMemoryStorage()
        } operation: {
            let initial = SpeciesDetailFeature.State(species: goldfish)
            initial.$currentTank.withLock { $0 = currentTank }
            initial.$galleryRecords.withLock { $0 = records }
            return TestStore(initialState: initial) {
                SpeciesDetailFeature()
            } withDependencies: {
                $0.analyticsService = AnalyticsServiceImpl(providers: recorder.map { [$0] } ?? [])
            }
        }
    }

    // MARK: - Screen attribution

    /// The entry is the Gallery's most-visited destination and announced no screen of its
    /// own until this shipped, so PostHog - which derives `$screen_name` from the most
    /// recent `$screen` event and stamps it onto everything after - read `gallery` (or
    /// `encyclopedia`) for the whole time someone spent reading one, and every event fired
    /// here was attributed to the list that pushed it.
    ///
    /// `can_raise_next` is asserted in both states because it is what makes
    /// `encyclopedia_raise_next_tapped` divisible. The CTA is REMOVED mid-tank rather than
    /// disabled, so a view without it could never have converted, and pooling those into the
    /// denominator would understate the conversion rate by however many people browse
    /// between tanks - which is most of them, since a tank runs 5 to 10 days.
    @Test("onLoad announces the screen and reports the view, carrying whether the CTA was offered",
          arguments: [true, false])
    func onLoadAnnouncesScreenAndView(betweenTanks: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: betweenTanks ? nil : Self.tank(completedAt: nil),
            records: [Self.record(index: 0), Self.record(index: 1)],
            recorder: recorder
        )

        await store.send(.onLoad)

        await store.finish()
        // Screen first: reversed, PostHog stamps the view event with the list that pushed
        // this screen rather than with the screen itself.
        #expect(await recorder.commands == [
            .screen(.speciesDetail),
            .track(.init(
                id: .speciesDetailViewed,
                properties: [
                    .speciesId:    .string("goldfish"),
                    .theme:        .string("freshwater"),
                    .raisedCount:  .int(2),
                    .canRaiseNext: .bool(betweenTanks),
                ]
            )),
        ])
    }

    /// Popping a colour-morph entry reveals this screen again, so it owes a fresh view
    /// report - without one, `species_detail_viewed` stops counting the same thing as
    /// `screen: species_detail`. A device log showed nine screens against five view events,
    /// the difference being four morph entries opened and backed out of.
    ///
    /// The track WITHOUT a screen is the assertion. The hosting stack announces that, being
    /// the only thing that can see what a pop revealed; announcing it here too would double
    /// every reveal.
    @Test("screenReappeared re-reports the view, and leaves the screen to the stack")
    func screenReappearedReportsTheViewNotTheScreen() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: nil,
            records: [Self.record(index: 0), Self.record(index: 1)],
            recorder: recorder
        )

        await store.send(.screenReappeared)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .speciesDetailViewed,
                properties: [
                    .speciesId:    .string("goldfish"),
                    .theme:        .string("freshwater"),
                    .raisedCount:  .int(2),
                    .canRaiseNext: .bool(true),
                ]
            )),
        ])
    }

    // MARK: - The CTA

    @Test("raiseNextTapped with no tank at all delegates the species upward and tracks it")
    func raiseNextWithNoTank() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: nil, recorder: recorder)

        await store.send(.raiseNextTapped)
        await store.receive(\.delegate.raiseNextRequested, Self.goldfish)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .encyclopediaRaiseNextTapped,
                properties: [
                    .speciesId: .string("goldfish"),
                    .theme:     .string("freshwater"),
                ]
            )),
        ])
    }

    @Test("raiseNextTapped with a completed tank awaiting its replacement still delegates")
    func raiseNextWithCompletedTank() async {
        let store = Self.makeStore(
            currentTank: Self.tank(completedAt: Date(timeIntervalSince1970: 86_400))
        )

        await store.send(.raiseNextTapped)
        await store.receive(\.delegate.raiseNextRequested, Self.goldfish)
    }

    @Test("raiseNextTapped with a tank in flight is a silent no-op, and reports nothing")
    func raiseNextWithActiveTankIsNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: Self.tank(completedAt: nil), recorder: recorder)

        // Mid-tank abandonment is forbidden. The view replaces the CTA in this
        // state, but a tank can be seated between render and tap, so the
        // reducer enforces the rule too - and a tap that did nothing must not
        // be counted as a conversion.
        await store.send(.raiseNextTapped)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: - The Varieties list

    /// The morph entry's denominator, and the only measure of whether the
    /// Varieties list - which sits below a life-stage list at the bottom of a
    /// long entry - is one anybody reaches.
    @Test("varietyTapped delegates the species and the variant upward, and tracks it")
    func varietyTappedDelegatesAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: nil, recorder: recorder)
        let shubunkin = CreatureVariant(id: "shubunkin", speciesID: "goldfish")

        await store.send(.varietyTapped(shubunkin))
        await store.receive(\.delegate.varietySelected)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .encyclopediaVarietyTapped,
                properties: [
                    .speciesId: .string("goldfish"),
                    .theme:     .string("freshwater"),
                    .variantId: .string("shubunkin"),
                ]
            )),
        ])
    }

    /// Unlike the raise CTA, this one is live in every tank state: reading about
    /// a variety is not raising anything, so the mid-tank rule has no bearing on
    /// it.
    @Test("varietyTapped still delegates while a tank is in flight",
          arguments: [Date?.none, Date(timeIntervalSince1970: 86_400)])
    func varietyTappedIgnoresTankState(completedAt: Date?) async {
        let store = Self.makeStore(currentTank: Self.tank(completedAt: completedAt))

        await store.send(.varietyTapped(CreatureVariant(id: "tancho", speciesID: "goldfish")))
        await store.receive(\.delegate.varietySelected)
    }

    // MARK: - Derived state

    @Test("canRaiseNext across the three tank states")
    func canRaiseNextTruthTable() {
        // One state, mutated in place: every `SpeciesDetailFeature.State` reads
        // the *same* shared slice, so three separately-seeded states would all
        // see the last write and the test would only pass by statement order.
        let state = SpeciesDetailFeature.State(species: Self.goldfish)

        state.$currentTank.withLock { $0 = nil }
        #expect(state.canRaiseNext)

        state.$currentTank.withLock { $0 = Self.tank(completedAt: nil) }
        #expect(state.canRaiseNext == false)

        state.$currentTank.withLock { $0 = Self.tank(completedAt: Date(timeIntervalSince1970: 1)) }
        #expect(state.canRaiseNext)
    }

    @Test("raisedCount counts only this species, so the status strip can't borrow another's total")
    func raisedCountFiltersBySpecies() {
        let otherSpecies = Species(
            id: "betta",
            theme: .freshwater,
            scientificName: "Betta splendens",
            conservationStatus: .vulnerable,
            growthStages: [],
            symbolPlaceholder: "fish.fill"
        )
        var mixed = (0..<2).map { Self.record(index: $0) }
        mixed.append(GalleryRecord(
            tankID: UUID(),
            tankOrdinal: 9,
            creatureName: "Finn",
            species: otherSpecies,
            theme: .freshwater,
            startedAt: Date(timeIntervalSince1970: 0),
            completedAt: Date(timeIntervalSince1970: 86_400),
            daysToComplete: 5,
            totalSteps: 1,
            totalWaterLogs: 1,
            seed: 0
        ))

        let state = SpeciesDetailFeature.State(species: Self.goldfish)
        state.$galleryRecords.withLock { $0 = mixed }
        #expect(state.raisedCount == 2)
    }

    @Test("the shared slices reach the hash, which `@Shared` blocks synthesis of")
    func hashCombinesSharedSlices() {
        let state = SpeciesDetailFeature.State(species: Self.goldfish)
        state.$currentTank.withLock { $0 = nil }
        state.$galleryRecords.withLock { $0 = [] }
        let betweenTanks = state.hashValue

        state.$currentTank.withLock { $0 = Self.tank(completedAt: nil) }
        #expect(state.hashValue != betweenTanks)

        state.$currentTank.withLock { $0 = nil }
        state.$galleryRecords.withLock { $0 = [Self.record(index: 0)] }
        #expect(state.hashValue != betweenTanks)
    }
}
