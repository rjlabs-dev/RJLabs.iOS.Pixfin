import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import Testing

@testable import Gallery

@MainActor
struct GalleryEntryFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let record = MockGalleryRepository.seedRecord(speciesID: "octopus") // Octavia

    @Test("onLoad → tracks screen + galleryEntryViewed with ordinal + species + theme + journey + days")
    func onLoadTracksViewed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: GalleryEntryFeature.State(record: Self.record)) {
            GalleryEntryFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)

        await store.finish()
        let recorded = await recorder.commands
        // Journey + days are read off the record rather than restated as
        // literals, matching the species/theme lines above. Neither is vacuous:
        // the seed fixture carries the theme's real default journey and a real
        // completion length, so a dropped key fails the equality.
        #expect(recorded == [
            .screen(.galleryEntry),
            .track(.init(
                id: .galleryEntryViewed,
                properties: [
                    .tankId:         .string(Self.record.tankID.uuidString),
                    .tankOrdinal:    .int(Self.record.tankOrdinal),
                    .speciesId:      .string(Self.record.species.id),
                    .theme:          .string(Self.record.theme.analyticsName),
                    .journeyId:      .string(Self.record.journeyID),
                    .daysToComplete: .int(Self.record.daysToComplete),
                ]
            )),
        ])
    }

    @Test("init defaults stagePreviewIndex to the species's terminal (mature) stage")
    func initDefaultsStageIndexToMature() {
        let state = GalleryEntryFeature.State(record: Self.record)
        // Octavia / octopus → 3 stages (paralarva → juvenile → adult); mature index = 2.
        #expect(state.stagePreviewIndex == Self.record.species.growthStages.count - 1)
    }

    @Test("binding stagePreviewIndex → writes through; does not track")
    func stagePreviewBindingDoesNotTrack() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: GalleryEntryFeature.State(record: Self.record)) {
            GalleryEntryFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Scrub the slider down to the first stage (paralarva for the
        // octopus seed). The mutation flows through BindingReducer with no
        // reducer-side reactions; analytics stays silent — scrubs are
        // ergonomic, not analytics-grade events.
        await store.send(.binding(.set(\.stagePreviewIndex, 0))) {
            $0.stagePreviewIndex = 0
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("dismissTapped → emits delegate(.dismissed); tracks galleryEntryDismissed")
    func dismissTappedEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: GalleryEntryFeature.State(record: Self.record)) {
            GalleryEntryFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.dismissTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .galleryEntryDismissed,
                properties: [
                    .tankId:    .string(Self.record.tankID.uuidString),
                    .speciesId: .string(Self.record.species.id),
                ]
            )),
        ])
    }

    @Test("shareTapped → shares the scrubber's current stage; tracks galleryShareTapped with species + theme + ordinal + journey")
    func shareTappedSharesSelectedStageAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let sharer = RecordingSharingService()
        let store = TestStore(initialState: GalleryEntryFeature.State(record: Self.record)) {
            GalleryEntryFeature()
        } withDependencies: {
            // Sharing resolves the record's journey to put the right water on
            // the card, so this test reaches the repository. Stated rather than
            // left to the key's default, which is what every other dependency
            // here does.
            $0.journeyRepository = BundledJourneyRepository()
            $0.sharingService = sharer
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Scrub to the first stage, then share — the card should render the
        // selected stage (0), not the matured default.
        await store.send(.binding(.set(\.stagePreviewIndex, 0))) {
            $0.stagePreviewIndex = 0
        }
        await store.send(.shareTapped)

        await store.finish()
        // Stage and scene are independent axes: the scrubber picked stage 0, but
        // the water is still the journey's TERMINAL keyframe — the tank the
        // creature actually finished in.
        let expectedScene = JourneyScene(
            journey: BundledJourneyRepository().journey(id: Self.record.journeyID)!,
            progress: 1
        )
        #expect(
            await sharer.shared
                == [.creaturePortrait(Self.record, stageIndex: 0, scene: expectedScene)]
        )
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .galleryShareTapped,
                properties: [
                    .tankId:      .string(Self.record.tankID.uuidString),
                    .speciesId:   .string(Self.record.species.id),
                    .theme:       .string(Self.record.theme.analyticsName),
                    .tankOrdinal: .int(Self.record.tankOrdinal),
                    .journeyId:   .string(Self.record.journeyID),
                ]
            )),
        ])
    }
}
