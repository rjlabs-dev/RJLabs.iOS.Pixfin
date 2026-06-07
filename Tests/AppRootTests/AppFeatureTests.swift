import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Testing

@testable import AppRoot

/// Covers AppFeature's app-global wiring: widget adoption + tap-through
/// analytics and the deep-link routing. These actions don't fan into the tab
/// subtrees, so the store only needs the analytics + widget-info dependencies.
@MainActor
struct AppFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static func makeStore(
        _ initialState: AppFeature.State = .init(),
        recorder: RecordingAnalyticsProvider
    ) -> TestStoreOf<AppFeature> {
        let store = TestStore(initialState: initialState) {
            AppFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            // The widget query only runs from `.onLoad`, which these tests don't
            // exercise — flag it loudly if a path reaches it unexpectedly.
            $0.widgetInfoService = UnimplementedWidgetInfoService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)
        return store
    }

    // MARK: - Adoption (#1)

    @Test("widgetConfigsLoaded with installed widgets tracks widget_active with count + sorted families")
    func widgetConfigsLoadedTracksAdoption() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        await store.send(.widgetConfigsLoaded([.systemMedium, .systemSmall]))
        await store.finish()

        #expect(await recorder.commands == [
            .track(.init(
                id: .widgetActive,
                properties: [
                    .widgetCount: .int(2),
                    .widgetFamilies: .string("system_medium,system_small"),
                ]
            )),
        ])
    }

    @Test("widgetConfigsLoaded with no widgets tracks nothing")
    func widgetConfigsLoadedEmptyTracksNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        await store.send(.widgetConfigsLoaded([]))
        await store.finish()

        #expect(await recorder.commands == [])
    }

    // MARK: - Tap-through (#2)

    @Test("widgetOpened surfaces the tank tab and tracks widget_opened with the family")
    func widgetOpenedSelectsTankAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = AppFeature.State()
        initial.selectedTab = .gallery   // start elsewhere to prove the switch
        let store = Self.makeStore(initial, recorder: recorder)

        await store.send(.widgetOpened(.systemSmall)) {
            $0.selectedTab = .tank
        }
        await store.finish()

        #expect(await recorder.commands == [
            .track(.init(
                id: .widgetOpened,
                properties: [.family: .string("system_small")]
            )),
        ])
    }

    @Test("openURL with a widget deep link routes to widgetOpened")
    func openURLForwardsWidgetLink() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        await store.send(.openURL(WidgetDeepLink.url(family: .systemLarge)))
        await store.receive(\.widgetOpened)   // tab-switch asserted in the test above
        await store.finish()
    }

    @Test("openURL with an unrelated URL is ignored")
    func openURLIgnoresUnknown() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(recorder: recorder)

        await store.send(.openURL(URL(string: "https://example.com")!))
        await store.finish()

        #expect(await recorder.commands == [])
    }
}
