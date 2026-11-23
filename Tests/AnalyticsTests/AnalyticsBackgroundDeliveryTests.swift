import AppDependencies
import AppTesting
import Testing

@testable import Analytics

/// The background delivery gate in `AnalyticsServiceImpl.flush()`.
///
/// iOS relaunches a terminated Pixfin on its own - a HealthKit step delivery, a
/// message from the watch - and the relaunch connects the scene and builds the
/// views, so a device nobody touched emitted a launch's worth of events. The gate
/// is default-deny while the app is backgrounded, with a narrow allowlist for the
/// things that genuinely happen out of sight.
struct AnalyticsBackgroundDeliveryTests {

    /// Reports a fixed foreground/background answer, unlike `AppTesting`'s inert
    /// stub, which never returns and would hang a flush.
    private struct StubApplicationStateService: ApplicationStateService {
        let background: Bool
        func isBackground() async -> Bool { background }
    }

    private func makeService(
        _ provider: RecordingAnalyticsProvider,
        background: Bool
    ) -> AnalyticsServiceImpl {
        AnalyticsServiceImpl(
            providers: [provider],
            applicationState: StubApplicationStateService(background: background)
        )
    }

    // MARK: The allowlist

    /// The exact membership, pinned. The property's `default` is `false`, so
    /// widening the set is a decision someone makes rather than one they fall into
    /// - this is what makes that decision visible in a diff.
    @Test("growth and redemption are deliverable in the background")
    func allowlistMembershipIsExact() {
        let permitted: Set<AnalyticsEventId> = [
            // Growth off a step delivery, and the completion it can land.
            .progressionCreatureAdvanced,
            .progressionTankCompleted,
            .tankArchivedToGallery,
            // A code redeemed while the app was closed, whose transaction a background
            // relaunch finishes - so it is never delivered again.
            .offerCodeRedeemed,
        ]

        for id in permitted {
            #expect(id.isDeliverableInBackground, "\(id.rawValue) should survive the gate")
        }
    }

    /// The events that prompted the gate: a HealthKit background relaunch resolves
    /// Health access and arms the observer, and both used to reach PostHog from a
    /// process no user opened.
    @Test(
        "launch and impression events are gated",
        arguments: [
            AnalyticsEventId.healthSyncAuthorizationChanged,
            .healthSyncObservationStarted,
            .tankViewed,
            .widgetActive,
            .galleryViewed,
            .paywallViewed,
            // A card on screen, which a process nobody opened has none of.
            .progressCardViewed,
            // The launch reconcile runs on every relaunch, opened or not.
            .subscriptionCheckStarted,
            .subscriptionCheckResolved,
            .subscriptionCheckDelivered,
            // Decided per instance - see the gate-decision test below.
            .paywallGateDecision,
            // The diving buddy visits only a tank on screen in the foreground.
            .diverVisitShown,
            .diverLineTapped,
            .diverWidgetGuideOpened,
            .diverWidgetGuideDeclined,
            .diverVoiceTurnedOn,
            .diverVoiceDeclined,
            .diverSoundTurnedOn,
            .diverSoundDeclined,
            .diverWeatherTurnedOn,
            .diverWeatherDeclined,
            .diverShareTapped,
            .diverShareDeclined,
            .diverReviewAccepted,
            .diverReviewDeclined,
        ]
    )
    func ambientEventsAreNotDeliverable(id: AnalyticsEventId) {
        #expect(!id.isDeliverableInBackground)
    }

    // MARK: The gate

    @Test("foreground delivers everything, allowlisted or not")
    func foregroundDeliversEverything() async {
        let provider = RecordingAnalyticsProvider()
        let service = makeService(provider, background: false)

        service.enqueue([
            .track(.init(id: .healthSyncObservationStarted)),
            .screen(.tank),
            .track(.init(id: .tankArchivedToGallery)),
        ])
        await service.flush()

        let recorded = await provider.commands
        #expect(recorded == [
            .track(.init(id: .healthSyncObservationStarted)),
            .screen(.tank),
            .track(.init(id: .tankArchivedToGallery)),
        ])
    }

    /// The whole point: the noise is dropped, the completion survives, and the
    /// order of what survives is untouched.
    @Test("background keeps only the allowlisted events, in order")
    func backgroundKeepsOnlyAllowlisted() async {
        let provider = RecordingAnalyticsProvider()
        let service = makeService(provider, background: true)

        service.enqueue([
            .track(.init(id: .healthSyncAuthorizationChanged, properties: [.granted: .bool(true)])),
            .track(.init(id: .healthSyncObservationStarted)),
            .track(.init(id: .progressionCreatureAdvanced)),
            .track(.init(id: .tankArchivedToGallery)),
            .track(.init(id: .progressionTankCompleted)),
        ])
        await service.flush()

        let recorded = await provider.commands
        #expect(recorded == [
            .track(.init(id: .progressionCreatureAdvanced)),
            .track(.init(id: .tankArchivedToGallery)),
            .track(.init(id: .progressionTankCompleted)),
        ])
    }

    /// The one gate diagnostic worth sending from a launch nobody opened is a
    /// paywall asked for, since that is the case the diagnostics exist to explain.
    @Test("background keeps a gate decision only when it requested a paywall")
    func backgroundKeepsOnlyRequestedGateDecisions() async {
        let provider = RecordingAnalyticsProvider()
        let service = makeService(provider, background: true)

        let requested = AnalyticsEvent(
            id: .paywallGateDecision,
            properties: [.gateDecision: .string("paywall_requested")]
        )
        service.enqueue([
            .track(.init(id: .paywallGateDecision, properties: [.gateDecision: .string("waiting")])),
            .track(.init(id: .paywallGateDecision, properties: [.gateDecision: .string("allowed")])),
            .track(requested),
            .track(.init(id: .paywallGateDecision)),
        ])
        await service.flush()

        let recorded = await provider.commands
        #expect(recorded == [.track(requested)])
    }

    /// A screen view is a claim that someone is looking at it, so there is no
    /// background case where one is honest.
    @Test("screen views are always gated in the background")
    func screenViewsAreGated() async {
        let provider = RecordingAnalyticsProvider()
        let service = makeService(provider, background: true)

        service.enqueue([.screen(.tank), .screen(.gallery)])
        await service.flush()

        let recorded = await provider.commands
        #expect(recorded.isEmpty)
    }

    /// Neither records activity and nothing in the app sends them, but withholding
    /// a `reset` would silently skip clearing the stored anonymous id rather than
    /// merely lose a datapoint.
    @Test("identify and reset are not activity, so they pass")
    func identifyAndResetPass() async {
        let provider = RecordingAnalyticsProvider()
        let service = makeService(provider, background: true)

        service.enqueue([.identify(userId: "u-1"), .reset])
        await service.flush()

        let recorded = await provider.commands
        #expect(recorded == [.identify(userId: "u-1"), .reset])
    }

    /// The default is what keeps every other suite in the repo recording the events
    /// it asserts on, so it is worth a test of its own rather than being implied.
    @Test("the default application state never gates")
    func defaultApplicationStateNeverGates() async {
        let provider = RecordingAnalyticsProvider()
        let service = AnalyticsServiceImpl(providers: [provider])

        service.enqueue([.track(.init(id: .healthSyncObservationStarted)), .screen(.tank)])
        await service.flush()

        let recorded = await provider.commands
        #expect(recorded == [.track(.init(id: .healthSyncObservationStarted)), .screen(.tank)])
    }
}
