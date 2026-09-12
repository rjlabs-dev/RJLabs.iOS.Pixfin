import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import Testing

@testable import Gallery

/// Covers the per-species roster - the screen reached when one grid cell holds
/// two or more creatures. Its whole reason to exist is that every row is the
/// same species, so the tests here are about which row goes where and which
/// rows the free cap has taken away, not about rendering.
@MainActor
struct SpeciesRosterFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static func species(_ id: String) -> Species {
        BundledSpeciesRepository().species(id: id)!
    }

    private static func record(
        species: Species,
        index: Int,
        journeyID: String = "freshwater-drift"
    ) -> GalleryRecord {
        GalleryRecord(
            id: UUID(uuidString: "EEEE0000-0000-0000-0000-\(String(format: "%012d", index))")!,
            tankID: UUID(uuidString: "EEEE1111-0000-0000-0000-\(String(format: "%012d", index))")!,
            tankOrdinal: index + 1,
            creatureName: "Creature \(index)",
            species: species,
            theme: species.theme,
            journeyID: journeyID,
            startedAt: Date(timeIntervalSince1970: 0),
            completedAt: Date(timeIntervalSince1970: TimeInterval(index + 1) * 86_400),
            daysToComplete: 5 + index,
            totalSteps: 40_000,
            totalWaterLogs: 15,
            seed: 0
        )
    }

    private static func makeStore(
        records: [GalleryRecord],
        lockedRecordIDs: Set<UUID> = [],
        journeyRepository: any JourneyRepository & Sendable = UnimplementedJourneyRepository(),
        sharingService: any SharingService & Sendable = InertSharingService(),
        recorder: RecordingAnalyticsProvider? = nil
    ) -> TestStoreOf<SpeciesRosterFeature> {
        TestStore(
            initialState: SpeciesRosterFeature.State(
                species: species("goldfish"),
                records: records,
                lockedRecordIDs: lockedRecordIDs
            )
        ) {
            SpeciesRosterFeature()
        } withDependencies: {
            $0.journeyRepository = journeyRepository
            $0.sharingService = sharingService
            $0.analyticsService = AnalyticsServiceImpl(providers: recorder.map { [$0] } ?? [])
        }
    }

    // MARK: - onLoad

    @Test("onLoad resolves each row's journey synchronously and tracks the screen")
    func onLoadResolvesJourneys() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.species("goldfish")
        let records = [
            Self.record(species: goldfish, index: 0, journeyID: "freshwater-drift"),
            Self.record(species: goldfish, index: 1, journeyID: "quiet-pond"),
            // A repeat of the first journey must not cost a second lookup.
            Self.record(species: goldfish, index: 2, journeyID: "freshwater-drift"),
        ]
        let store = Self.makeStore(
            records: records,
            journeyRepository: BundledJourneyRepository(),
            recorder: recorder
        )

        await store.send(.onLoad) {
            $0.journeysByID = [
                "freshwater-drift": BundledJourneyRepository().journey(id: "freshwater-drift")!,
                "quiet-pond": BundledJourneyRepository().journey(id: "quiet-pond")!,
            ]
        }

        await store.finish()
        #expect(await recorder.commands == [
            .screen(.gallerySpeciesRoster),
            .track(.init(
                id: .gallerySpeciesRosterViewed,
                properties: [
                    .speciesId:   .string("goldfish"),
                    .theme:       .string("freshwater"),
                    .raisedCount: .int(3),
                ]
            )),
        ])
    }

    /// Popping an archived entry above the roster, or dismissing a paywall opened from a
    /// capped row, reveals the roster again - and the view event has to follow the screen,
    /// or the two stop counting the same thing for this destination.
    ///
    /// The track WITHOUT a screen is the assertion. The hosting stack announces that, being
    /// the only thing that can see what a pop revealed; announcing it here too would double
    /// every reveal.
    @Test("screenReappeared re-reports the roster view, and leaves the screen to the stack")
    func screenReappearedReportsTheViewNotTheScreen() async {
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.species("goldfish")
        let store = Self.makeStore(
            records: (0..<3).map { Self.record(species: goldfish, index: $0) },
            recorder: recorder
        )

        await store.send(.screenReappeared)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .gallerySpeciesRosterViewed,
                properties: [
                    .speciesId:   .string("goldfish"),
                    .theme:       .string("freshwater"),
                    .raisedCount: .int(3),
                ]
            )),
        ])
    }

    @Test("a journey id the catalog no longer resolves drops its caption rather than blocking the row")
    func onLoadToleratesUnknownJourney() async {
        let goldfish = Self.species("goldfish")
        let record = Self.record(species: goldfish, index: 0, journeyID: "retired-journey")
        let store = Self.makeStore(
            records: [record],
            journeyRepository: BundledJourneyRepository()
        )

        await store.send(.onLoad)

        #expect(store.state.journeysByID.isEmpty)
        #expect(store.state.journey(for: record) == nil)
    }

    // MARK: - Row taps

    @Test("recordTapped opens that creature's entry and tracks it")
    func recordTappedOpensEntry() async {
        let recorder = RecordingAnalyticsProvider()
        let record = Self.record(species: Self.species("goldfish"), index: 0)
        let store = Self.makeStore(records: [record], recorder: recorder)

        await store.send(.recordTapped(record))
        await store.receive(\.delegate.openEntry, record)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .galleryRecordTapped,
                properties: [
                    .tankId:         .string(record.tankID.uuidString),
                    .speciesId:      .string("goldfish"),
                    .theme:          .string("freshwater"),
                    .tankOrdinal:    .int(1),
                    .journeyId:      .string("freshwater-drift"),
                    .daysToComplete: .int(5),
                ]
            )),
        ])
    }

    @Test("a capped row's tap opens the paywall instead of the entry, even via VoiceOver")
    func lockedRecordTappedRequestsPaywall() async {
        let recorder = RecordingAnalyticsProvider()
        let record = Self.record(species: Self.species("goldfish"), index: 0)
        let store = Self.makeStore(
            records: [record],
            lockedRecordIDs: [record.id],
            recorder: recorder
        )

        // The view routes a locked row through `lockedRowTapped`, but the guard
        // is repeated in `recordTapped` so an accessibility activation or a
        // stale view can't slip past it.
        await store.send(.recordTapped(record))
        await store.receive(\.delegate.requestPaywall, .galleryFreeCapRow)

        await store.finish()
        // A locked row was never a record view, so it must not report one.
        #expect(await recorder.commands == [])
    }

    /// The row's own entry point, not the grid banner's.
    ///
    /// Both surfaces enforce the same cap and both used to report
    /// `gallery_free_cap`, which left the paywall funnel counting the cap's traffic with
    /// no way to say which half converts - the tap events that name the surface cannot be
    /// stitched to the impression, because analytics carries no person profiles. The split
    /// is the same one `empty_tank_pill` makes against `tank_pill`: the gate is identical
    /// and the person is not.
    @Test("lockedRowTapped opens the free-cap paywall on the ROW's entry point")
    func lockedRowTapped() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(records: [], recorder: recorder)

        await store.send(.lockedRowTapped)
        await store.receive(\.delegate.requestPaywall, .galleryFreeCapRow)

        await store.finish()
        #expect(await recorder.commands == [.track(.init(id: .galleryFreeCapOverlayTapped))])
    }

    // MARK: - Share

    @Test("shareTapped shares the matured portrait of that one creature, and names the scene it was raised in")
    func shareTappedSharesMatureStage() async {
        let sharing = RecordingSharingService()
        let recorder = RecordingAnalyticsProvider()
        let goldfish = Self.species("goldfish")
        // A non-default journey, so the tracked id has to have been read off
        // this record rather than defaulted from the theme.
        let record = Self.record(species: goldfish, index: 0, journeyID: "quiet-pond")
        let store = Self.makeStore(
            records: [record],
            // Real, not `makeStore`'s Unimplemented default: sharing resolves the
            // record's journey to put the right water on the card, so this test
            // reaches the repository where it used to only read `record.journeyID`.
            journeyRepository: BundledJourneyRepository(),
            sharingService: sharing,
            recorder: recorder
        )

        await store.send(.shareTapped(record))
        await store.finish()

        let matureIndex = goldfish.growthStages.count - 1
        // The scene rides the record's own journey, not the theme default —
        // `quiet-pond` above is exactly the case that would pass vacuously if
        // the reducer fell back to `freshwater-drift`.
        let expectedScene = JourneyScene(
            journey: BundledJourneyRepository().journey(id: "quiet-pond")!,
            progress: 1
        )
        #expect(
            await sharing.shared
                == [.creaturePortrait(record, stageIndex: matureIndex, scene: expectedScene)]
        )
        // Same event id and payload shape as the entry screen's Share, so the
        // two surfaces aggregate as one share number.
        #expect(await recorder.commands == [
            .track(.init(
                id: .galleryShareTapped,
                properties: [
                    .tankId:      .string(record.tankID.uuidString),
                    .speciesId:   .string("goldfish"),
                    .theme:       .string("freshwater"),
                    .tankOrdinal: .int(1),
                    .journeyId:   .string("quiet-pond"),
                ]
            )),
        ])
    }

    // MARK: - State helpers

    @Test("isLocked reads the ids handed down by the gallery, not a rule of its own")
    func isLockedReadsHandedDownIDs() {
        let goldfish = Self.species("goldfish")
        let records = (0..<3).map { Self.record(species: goldfish, index: $0) }
        var state = SpeciesRosterFeature.State(
            species: goldfish,
            records: records,
            lockedRecordIDs: [records[2].id]
        )
        state.$entitlement.withLock { $0 = .notSubscribed }

        #expect(state.isLocked(records[0]) == false)
        #expect(state.isLocked(records[1]) == false)
        #expect(state.isLocked(records[2]))
    }

    /// The regression behind "the screen is not refreshed after the purchase".
    ///
    /// `lockedRecordIDs` is a snapshot taken when this screen was pushed, so a
    /// purchase made *from* a locked row - the tap that opens the paywall in the
    /// first place - left the rows that prompted it still veiled: the gallery
    /// grid underneath unlocked in place off the shared slice, and the roster
    /// the user was actually looking at did not.
    ///
    /// The state is deliberately left holding its stale set rather than being
    /// rebuilt, because that is exactly the shape the bug had: nothing pushes a
    /// fresh one down, so the entitlement has to be what decides.
    @Test("going premium releases every locked row without the handed-down set changing")
    func premiumReleasesLockedRowsWithoutANewSet() {
        let goldfish = Self.species("goldfish")
        let records = (0..<3).map { Self.record(species: goldfish, index: $0) }
        var state = SpeciesRosterFeature.State(
            species: goldfish,
            records: records,
            lockedRecordIDs: [records[1].id, records[2].id]
        )
        state.$entitlement.withLock { $0 = .notSubscribed }
        #expect(state.isLocked(records[1]))
        #expect(state.isLocked(records[2]))

        state.$entitlement.withLock { $0 = .lifetime }

        #expect(state.lockedRecordIDs == [records[1].id, records[2].id],
                "the handed-down snapshot is untouched - the entitlement is what releases the rows")
        #expect(state.isLocked(records[0]) == false)
        #expect(state.isLocked(records[1]) == false, "a purchase must release the row that prompted it")
        #expect(state.isLocked(records[2]) == false)
    }

    /// A trial is premium too. The free-tier mock the paywall's own UI test buys
    /// through returns `.trialActive` for either recurring plan, so gating on
    /// `.lifetime` alone would pass the test above and still leave every row
    /// veiled for the plan most people actually take.
    @Test("a trial releases the rows exactly as a paid entitlement does")
    func trialAlsoReleasesLockedRows() {
        let goldfish = Self.species("goldfish")
        let records = (0..<3).map { Self.record(species: goldfish, index: $0) }
        var state = SpeciesRosterFeature.State(
            species: goldfish,
            records: records,
            lockedRecordIDs: [records[2].id]
        )
        state.$entitlement.withLock {
            $0 = Entitlement(status: .trialActive(until: Date(timeIntervalSince1970: 4_102_444_800)))
        }

        #expect(state.isLocked(records[2]) == false)
    }
}
