import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import Gallery

@MainActor
struct GalleryEntryFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let record = MockGalleryRepository.seed[1] // Octavia / octopus

    @Test("onLoad → tracks screen + galleryEntryViewed with tank ordinal + species + theme")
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
        #expect(recorded == [
            .screen(.galleryEntry),
            .track(.init(
                id: .galleryEntryViewed,
                properties: [
                    .tankOrdinal: .int(Self.record.tankOrdinal),
                    .speciesId:   .string(Self.record.species.id),
                    .theme:       .string(Self.record.theme.analyticsName),
                ]
            )),
        ])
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
            .track(.init(id: .galleryEntryDismissed)),
        ])
    }
}
