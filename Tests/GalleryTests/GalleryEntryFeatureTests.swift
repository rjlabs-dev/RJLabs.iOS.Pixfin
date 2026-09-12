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

    /// Popping a colour-morph entry reveals this screen again, so it owes a fresh view
    /// report - without one, `gallery_entry_viewed` stops counting the same thing as
    /// `screen: gallery_entry`. The morph entry is pushed from the Varieties list this
    /// screen and the species entry both draw, so the same defect applied to both and
    /// fixing one alone would have left half of it standing.
    ///
    /// The track WITHOUT a screen is the assertion. The hosting stack announces that, being
    /// the only thing that can see what a pop revealed; announcing it here too would double
    /// every reveal.
    @Test("screenReappeared re-reports the view, and leaves the screen to the stack")
    func screenReappearedReportsTheViewNotTheScreen() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: GalleryEntryFeature.State(record: Self.record)) {
            GalleryEntryFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.screenReappeared)

        await store.finish()
        #expect(await recorder.commands == [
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

    /// The same tap on the same row as the species entry's, so it fires the same
    /// id: the two screens draw one Varieties list and a breakdown of it should
    /// not have to union two events. `$screen_name` already separates them.
    ///
    /// The archived record's own species is what goes up, not the variant's
    /// `speciesID` string - the entry behind the row needs a `Species`, and this
    /// screen is the one holding it.
    @Test("varietyTapped → delegates the record's species with the variant, and tracks it")
    func varietyTappedDelegatesAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: GalleryEntryFeature.State(record: Self.record)) {
            GalleryEntryFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        let variant = CreatureVariant(id: "shubunkin", speciesID: "goldfish")

        await store.send(.varietyTapped(variant))
        await store.receive(\.delegate.varietySelected)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .encyclopediaVarietyTapped,
                properties: [
                    .speciesId: .string(Self.record.species.id),
                    .theme:     .string(Self.record.theme.analyticsName),
                    .variantId: .string("shubunkin"),
                ]
            )),
        ])
    }
}
