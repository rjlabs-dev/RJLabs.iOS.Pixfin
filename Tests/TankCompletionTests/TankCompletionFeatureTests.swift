import Analytics
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import TankCompletion

@MainActor
struct TankCompletionFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    @Test("onLoad → tracks screen + celebrationViewed with ordinal/species/theme/days")
    func onLoadTracksViewed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: TankCompletionFeature.State(record: Self.record)
        ) {
            TankCompletionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.tankCompletion),
            .track(.init(
                id: .tankCompletionCelebrationViewed,
                properties: [
                    .tankOrdinal:    .int(Self.record.tankOrdinal),
                    .speciesId:      .string(Self.record.species.id),
                    .theme:          .string(Self.record.theme.analyticsName),
                    .daysToComplete: .int(Self.record.daysToComplete),
                ]
            )),
        ])
    }

    @Test("startNewTankTapped → emits delegate(.startNewTankRequested); tracks startNew")
    func startNewTankEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: TankCompletionFeature.State(record: Self.record)
        ) {
            TankCompletionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.startNewTankTapped)
        await store.receive(\.delegate.startNewTankRequested)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .tankCompletionStartNewTapped)),
        ])
    }

    @Test("delegate action is not tracked (locks the not-tracked decision)")
    func delegateNotTracked() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: TankCompletionFeature.State(record: Self.record)
        ) {
            TankCompletionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.delegate(.startNewTankRequested))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }
}

// MARK: - Fixtures

extension TankCompletionFeatureTests {

    fileprivate static let octopus = Species(
        id: "octopus",
        theme: .tropicalReef,
        scientificName: "Enteroctopus dofleini",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "paralarva", nameKey: "GrowthStage.Paralarva"),
            GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "adult",     nameKey: "GrowthStage.Adult"),
        ],
        symbolPlaceholder: "circle.hexagongrid.fill",
        imageAssetName: "octopus"
    )

    fileprivate static let record = GalleryRecord(
        id: UUID(uuidString: "DD000000-0000-0000-0000-000000000001")!,
        tankID: UUID(uuidString: "11111111-0000-0000-0000-000000000002")!,
        tankOrdinal: 2,
        creatureName: "Octavia",
        species: octopus,
        theme: .tropicalReef,
        journeyID: "tropical_reef_swim",
        waterSegmentsPerBar: 2,
        stepsSegmentsPerBar: 5,
        startedAt: Date(timeIntervalSinceReferenceDate: 0),
        completedAt: Date(timeIntervalSinceReferenceDate: 86_400 * 8),
        daysToComplete: 8,
        totalSteps: 74_213,
        totalWaterLogs: 23,
        decorPlacements: [],
        seed: 42
    )
}
