import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Sharing
import Testing

@testable import ThemePicker

@MainActor
struct ThemePickerFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - onLoad

    @Test("onLoad as free user → no effect; tracks screen + viewed with isPremium=false")
    func onLoadFreeUser() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: ThemePickerFeature.State()) {
            ThemePickerFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.themePicker),
            .track(.init(
                id: .themePickerViewed,
                properties: [.isPremium: .bool(false)]
            )),
        ])
    }

    @Test("onLoad as premium user (seeded shared slice) tracks viewed with isPremium=true")
    func onLoadPremiumUser() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = ThemePickerFeature.State()
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)

        await store.finish()
        let recorded = await recorder.commands
        // Entitlement gating reads the @Shared slice directly, so the viewed
        // event reflects premium immediately — no resolve round-trip.
        #expect(recorded == [
            .screen(.themePicker),
            .track(.init(
                id: .themePickerViewed,
                properties: [.isPremium: .bool(true)]
            )),
        ])
    }

    // MARK: - themeTapped: every theme selectable

    @Test("themeTapped(.freshwater) selects regardless of entitlement; tracks selected with isPremium=false")
    func themeTappedFreshwaterAsFreeUserSelects() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: ThemePickerFeature.State()) {
            ThemePickerFeature()
        } withDependencies: {            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.themeTapped(.freshwater)) {
            $0.selectedTheme = .freshwater
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerSelected,
                properties: [
                    .theme:     .string("freshwater"),
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    /// Four of the five themes used to be locked for a non-subscriber: the tap
    /// selected nothing and reported `theme_picker_locked`. The hard paywall is the
    /// only paywall now - starting a tank is what needs a subscription, and the gate
    /// decides that when the flow moves forward - so every card selects for anyone
    /// who can see the step, and `is_premium` still reports the tier they have.
    ///
    /// The entitlement is value-backed rather than written through, so the case
    /// cannot be decided by whatever another test left in the shared slice.
    @Test("a non-subscriber selects every theme that used to be locked; is_premium stays false")
    func everyThemeSelectsForANonSubscriber() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = ThemePickerFeature.State()
        initial.$entitlement = Shared<Entitlement>(value: .notSubscribed)
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let themes: [SpeciesTheme] = [.amazon, .tropicalReef, .satoyama, .deepSea]
        for theme in themes {
            await store.send(.themeTapped(theme)) {
                $0.selectedTheme = theme
            }
        }

        await store.finish()
        let recorded = await recorder.commands
        // The analytics value is the frozen kebab-case `analyticsName`, not the
        // raw value — a funnel comparing themes breaks if these ever diverge.
        #expect(recorded == themes.map { theme -> AnalyticsCommand in
            .track(.init(
                id: .themePickerSelected,
                properties: [
                    .theme:     .string(theme.analyticsName),
                    .isPremium: .bool(false),
                ]
            ))
        })
        #expect(themes.map(\.analyticsName) == ["amazon", "tropical-reef", "satoyama", "deep-sea"])
    }

    // MARK: - themeTapped: premium theme — unlocked for premium users

    @Test("themeTapped(.tropicalReef) when premium selects; tracks selected with isPremium=true")
    func themeTappedTropicalReefWhenPremiumSelects() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = ThemePickerFeature.State()
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.themeTapped(.tropicalReef)) {
            $0.selectedTheme = .tropicalReef
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerSelected,
                properties: [
                    .theme:     .string("tropical-reef"),
                    .isPremium: .bool(true),
                ]
            )),
        ])
    }

    @Test("themeTapped(.satoyama) when premium selects; tracks selected with isPremium=true")
    func themeTappedSatoyamaWhenPremiumSelects() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = ThemePickerFeature.State()
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.themeTapped(.satoyama)) {
            $0.selectedTheme = .satoyama
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerSelected,
                properties: [
                    .theme:     .string("satoyama"),
                    .isPremium: .bool(true),
                ]
            )),
        ])
    }

    @Test("themeTapped(.deepSea) when premium selects; tracks selected with isPremium=true")
    func themeTappedDeepSeaWhenPremiumSelects() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = ThemePickerFeature.State()
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.themeTapped(.deepSea)) {
            $0.selectedTheme = .deepSea
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerSelected,
                properties: [
                    .theme:     .string("deep-sea"),
                    .isPremium: .bool(true),
                ]
            )),
        ])
    }

    // MARK: - Re-tapping switches selection without delegate

    @Test("re-tapping a different free-eligible theme replaces selection; tracks selected each time")
    func reTappingSwitchesSelection() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ThemePickerFeature.State()
        initial.selectedTheme = .freshwater
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.themeTapped(.deepSea)) {
            $0.selectedTheme = .deepSea
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerSelected,
                properties: [
                    .theme:     .string("deep-sea"),
                    .isPremium: .bool(true),
                ]
            )),
        ])
    }

    // MARK: - continueTapped

    @Test("continueTapped with selection emits delegate(.themeSelected); tracks continued")
    func continueTappedWithSelectionEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ThemePickerFeature.State()
        initial.selectedTheme = .freshwater
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.receive(\.delegate.themeSelected, .freshwater)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerContinued,
                properties: [
                    .theme:     .string("freshwater"),
                    // Freshwater is picked from both tiers, so the theme cannot say
                    // which funnel this exit belongs to - the tier has to.
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    @Test("continueTapped by a subscriber reports is_premium=true on the same Freshwater exit")
    func continueTappedBySubscriberReportsPremium() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ThemePickerFeature.State()
        initial.selectedTheme = .freshwater
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.receive(\.delegate.themeSelected, .freshwater)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerContinued,
                properties: [
                    .theme:     .string("freshwater"),
                    .isPremium: .bool(true),
                ]
            )),
        ])
    }

    /// The step opens on no selection now, so this is the state every user
    /// starts in rather than one only a cleared seed could reach. It raises the
    /// validation line instead of advancing, and reports the refusal - the only
    /// measurement of what dropping the preselection costs.
    @Test(
        "continueTapped with no selection raises the validation line and reports the refusal",
        arguments: [false, true]
    )
    func continueTappedWithoutSelectionAsksForOne(isPremium: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let initial = ThemePickerFeature.State()
        // Value-backed rather than `$entitlement.withLock`, because this test is
        // parameterized: every argument case of one `@Test(arguments:)` shares the
        // Test.ID-scoped dependency cache, so the persisted `.iapEntitlements`
        // slice would be ONE reference across both cases and the first to write it
        // would decide the second.
        initial.$entitlement = Shared(value: isPremium ? .lifetime : .notSubscribed)
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.selectionMissing = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerContinueBlocked,
                properties: [.isPremium: .bool(isPremium)]
            )),
        ])
    }

    /// The message answers the thing it was raised about, so choosing clears it.
    @Test("choosing a theme clears the validation line")
    func choosingAThemeClearsTheValidationLine() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ThemePickerFeature.State()
        initial.selectionMissing = true
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.themeTapped(.freshwater)) {
            $0.selectedTheme = .freshwater
            $0.selectionMissing = false
        }

        await store.finish()
    }

    // MARK: - Bindings

    @Test("setting selectedTheme binding to nil clears it; does not track")
    func bindingClearsSelection() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ThemePickerFeature.State()
        initial.selectedTheme = .freshwater
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.binding(.set(\.selectedTheme, nil))) {
            $0.selectedTheme = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }
}
