import Analytics
import AppDependencies
import ComposableArchitecture
import Feedback
import Foundation
import Models
import Onboarding
import Paywall
import SharedUI
import StoreKit
import SwiftUI
import WhatsNew
#if canImport(UIKit)
import UIKit
#endif

@Reducer
public struct SettingsFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        /// App-wide premium entitlement — written only by
        /// `SubscriptionService` implementations (purchase / restore /
        /// launch reconcile / renewal updates); Settings reads it for the
        /// plan row and the subscription-tap routing.
        @Shared(.iapEntitlements) var entitlement: Entitlement
        /// Whether the launch entitlement reconcile has produced a definitive
        /// answer this install (written by `SubscriptionService.reconcileAtLaunch`).
        /// While `false` and the user isn't premium, the subscription row shows a
        /// neutral "Checking…" rather than asserting "Free" — a fresh-install
        /// lifetime owner shouldn't be labelled Free during StoreKit's sync lag.
        @Shared(.entitlementResolved) var entitlementResolved: Bool
        /// Whether Pixfin can read steps from Health (the core input) — resolved
        /// via `stepsReadAccess()`, since Apple hides read-auth status for a
        /// read-only type. Drives the "Steps: Allowed / Not allowed" status line.
        ///
        /// `nil` until an answer is known, and a probe that found Health's store
        /// locked leaves it where it was. The row reads "Checking…" while it is
        /// `nil` rather than "Not connected": that would send someone to the Health
        /// app to fix a permission that may well be on. In practice HealthSync's
        /// launch probe pushes an answer in long before this row can be opened, so
        /// `nil` is what a locked device leaves behind, not a loading state anyone
        /// normally sees.
        var stepsAccessible: Bool?
        /// Whether dietaryWater *write* is authorized (the secondary mirror;
        /// water logs work locally regardless) — resolved via `isWaterWriteAuthorized()`.
        /// Drives the "Water: Allowed / Not allowed" status line.
        var waterWriteAuthorized: Bool
        var notificationsAuthorized: Bool
        /// Whether the ambient soundscape plays. Mirrors the in-scene tank
        /// speaker toggle through the shared `.soundEnabled` key — flipping it
        /// here updates the tank's toggle and vice versa.
        @Shared var soundEnabled: Bool
        /// The app-wide Light/Dark override. `.system` (the default) follows the
        /// device Appearance; `.light` / `.dark` force a scheme. Shared through
        /// the `.appearanceMode` key so the write here reaches `RootFeature`,
        /// which applies it via `.preferredColorScheme` at the window root.
        @Shared var appearanceMode: AppearanceMode
        var isRestoring: Bool
        var restoreMessage: RestoreMessage?
        @Presents var paywall: PaywallFeature.State?
        @Presents var onboarding: OnboardingFeature.State?
        /// The feedback sheet (bug report / idea → support email), or `nil`.
        @Presents var feedback: FeedbackFeature.State?
        var widgetGuidePresented: Bool
        /// Reducer-side intent flag for Apple's
        /// `.manageSubscriptionsSheet(isPresented:)`. Routed here for active
        /// Monthly/Yearly (and trial) subscribers tapping the subscription
        /// row, instead of the in-app paywall (paywall is for prospects,
        /// the system sheet is for managing what they already own).
        ///
        /// The view does NOT bind this directly to the StoreKit modifier —
        /// that modifier reads its `isPresented:` binding from a background
        /// task, which trips Perception's main-thread assertion when it
        /// touches the TCA store. Instead the view mirrors this flag into a
        /// local `@State` via `.onChange`, and signals dismissal back via
        /// `.manageSubscriptionsDismissed`.
        var isPresentingManageSubscriptions: Bool
        /// Apple's offer-code sheet has been asked for and has not closed yet. The same
        /// kind of intent flag as `isPresentingManageSubscriptions`, bridged into local
        /// view state by `offerCodeRedemptionSheet` for the same reason, and cleared by
        /// `redeemCodeDismissed`.
        var isPresentingRedeemCode: Bool
        /// The legal screen currently pushed on the Settings stack, or `nil`.
        /// Privacy Policy / Terms of Service render in an in-app `WebView`
        /// loading the unlisted rjlabs.app/pixfin pages. Set by `.privacyTapped`
        /// / `.termsTapped`; cleared by the system back chevron via the
        /// `navigationDestination(item:)` binding (no close button, no
        /// delegate — it's a pushed read-only leaf).
        var legalDocument: LegalDocument?
        /// Whether the landing-page web screen is pushed on the Settings stack.
        ///
        /// A flag rather than a value the way `legalDocument` is one, because
        /// there is only ever the single page and its URL is a pure function of
        /// the app's language - nothing varies at runtime for the state to
        /// carry. Cleared by the system back chevron through the
        /// `navigationDestination(isPresented:)` binding.
        var websitePresented: Bool
        /// Whether the changelog screen is pushed on the Settings stack.
        ///
        /// A flag rather than a value, for the same reason `websitePresented`
        /// is one: there is a single screen and it reads a bundled catalog, so
        /// nothing varies at runtime for the state to carry. Cleared by the
        /// system back chevron through the `navigationDestination(isPresented:)`
        /// binding.
        var whatsNewPresented: Bool
        /// The newest changelog version the reader has been shown. Drives the
        /// "New" badge on the What's New row.
        ///
        /// Seeded once at launch (`AppLaunch`) for a reader who has never had
        /// one, deliberately not here: `.onLoad` runs inside the reducer, and a
        /// write there would make every existing `.onLoad` test depend on
        /// whatever the ambient `UserDefaults` happened to hold.
        @Shared(.lastSeenChangelogVersion) var lastSeenChangelogVersion: String
        /// What `lastSeenChangelogVersion` was at the instant the row was
        /// tapped, handed to the screen so it can mark the releases above it.
        ///
        /// Snapshotted rather than read live because the tap *also* records the
        /// newest version - the badge has to clear, since the reader is on their
        /// way to the thing it points at - and a screen reading the shared value
        /// directly would therefore open with every marker already gone.
        var whatsNewSeenUpTo: String

        public init(
            soundEnabled: Shared<Bool> = Shared(wrappedValue: false, .soundEnabled),
            appearanceMode: Shared<AppearanceMode> = Shared(wrappedValue: .system, .appearanceMode)
        ) {
            self._soundEnabled = soundEnabled
            self._appearanceMode = appearanceMode
            self.stepsAccessible = nil
            self.waterWriteAuthorized = false
            self.notificationsAuthorized = false
            self.isRestoring = false
            self.restoreMessage = nil
            self.paywall = nil
            self.onboarding = nil
            self.feedback = nil
            self.widgetGuidePresented = false
            self.isPresentingManageSubscriptions = false
            self.isPresentingRedeemCode = false
            self.legalDocument = nil
            self.websitePresented = false
            self.whatsNewPresented = false
            self.whatsNewSeenUpTo = ""
        }

        /// Whether the changelog has a release the reader has not been shown.
        var hasUnseenChangelog: Bool {
            Changelog.hasUnseen(since: lastSeenChangelogVersion)
        }

        /// Public entry point for the parent to push steps-read access down from
        /// `HealthSyncFeature`.
        ///
        /// Settings still resolves both permissions itself on load - that is what
        /// populates the row on a cold open, and it covers water-write, which
        /// HealthSync's signal says nothing about. This keeps the Steps line
        /// honest *between* those loads: HealthSync re-probes every launch and on
        /// a return from the Health app, so a user who fixes the permission and
        /// comes back sees the row change without having to leave Settings and
        /// re-enter it.
        public mutating func reduce(stepsAccessible: Bool) {
            // Always a known answer: HealthSync reports nothing for a probe that found
            // Health's store locked, so this never writes an open question over a real one.
            self.stepsAccessible = stepsAccessible
        }
    }

    /// Outcome of a restore-purchases attempt, as a case rather than resolved
    /// copy. Keeping user-facing text out of `State` is what lets the view
    /// localize it through the environment — a `String` set here would be
    /// resolved in the process language at the moment the reducer ran. Tests
    /// also assert on the outcome rather than on English copy.
    public enum RestoreMessage: Equatable, Sendable {
        case restored
        case nothingToRestore
        case failed

        var textKey: LocalizedStringKey {
            switch self {
            case .restored:         return "Settings.Subscription.Restore.Success"
            case .nothingToRestore: return "Settings.Subscription.Restore.Empty"
            case .failed:           return "Settings.Subscription.Restore.Failed"
            }
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        /// The tab became visible again, so its view event re-fires alongside the screen.
        ///
        /// Without it `$screen` counts tab visits while this feature's `*_viewed` counts app
        /// launches, because `.onLoad` is `@State`-backed and a tab view is never destroyed.
        /// Two denominators for one tab is a trap; this makes them the same number.
        case tabReappeared
        /// Re-read the three permission rows. Sent by the parent on every return to
        /// the foreground: the Health row sends the user to the Health app and the
        /// Notifications row to iOS Settings, and both bring them straight back to
        /// rows whose `.onLoad` fired long before the trip and would otherwise keep
        /// the pre-trip answer. Also sent when the onboarding replay closes, which
        /// can grant both permissions without the app ever leaving the foreground -
        /// see `Delegate.onboardingReplayClosed`. Untracked - nothing new is on screen.
        case refreshStatus
        case statusResolved(stepsAccess: StepsReadAccess, waterWriteAuthorized: Bool, notifications: Bool)

        case subscriptionRowTapped
        case manageSubscriptionsDismissed
        case restoreTapped
        case restoreComplete(Result<Entitlement, Error>)
        /// "Redeem a code" under Restore.
        case redeemCodeTapped
        /// Apple's offer-code sheet closed, whether or not a code went through. Sent by
        /// the view's bridge, the only thing that sees the sheet go.
        case redeemCodeDismissed

        case healthKitRowTapped
        case notificationsRowTapped

        /// The screen behind a sheet is showing again, so it announces itself.
        ///
        /// Deferred to its own action rather than emitted on the dismissal directly. The
        /// analytics closure runs before the base reducer, so a parent announcing on a
        /// child's delegate emits *ahead* of the child's own event for that same delegate -
        /// which stamped `onboarding_completed` with `settings` instead of `onboarding`. A
        /// follow-up action always lands after the child is finished.
        case screenReappeared
        case widgetGuideRowTapped
        case replayOnboardingRowTapped
        case feedbackRowTapped

        case whatsNewRowTapped
        case websiteRowTapped
        case websiteShareTapped
        case privacyTapped
        case termsTapped
        case writeReviewRowTapped

        case soundToggled
        case appearanceModeSelected(AppearanceMode)
        case languageRowTapped

        case paywall(PresentationAction<PaywallFeature.Action>)
        case onboarding(PresentationAction<OnboardingFeature.Action>)
        case feedback(PresentationAction<FeedbackFeature.Action>)

        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// The onboarding replay sheet closed, by whichever route - run to the end, the
        /// close button, or a swipe down.
        ///
        /// It exists because the replay is the one place after launch where Apple's own
        /// permission sheets can appear. Health's Connect button requests authorization
        /// in-process whenever Pixfin has never asked, which is exactly the state of
        /// someone who swiped past that page on their first run, and the notifications
        /// prompt does the same. Both sheets are presented over the app, so a grant made
        /// in one never takes the scene to the background - and a return from the
        /// background is the only other moment anything re-reads permission state. So
        /// before this, a grant made here left the step observer unarmed, the tank's
        /// connect prompt up and this screen's rows reading the old answer until the app
        /// was next backgrounded.
        ///
        /// For that same person it is also the only route to the Health sheet at all. The
        /// tank's prompt, Stats and the Health row here all open the Health app, which
        /// has no Pixfin entry to toggle until the app has asked once.
        ///
        /// Reported on every close rather than only on a completed tour with a grant in
        /// it: the tour can be closed from the notifications page after granting Health,
        /// and a re-read that finds nothing new costs one read and changes nothing.
        case onboardingReplayClosed
    }

    @Dependency(\.subscriptionService)  var subscriptionService
    @Dependency(\.healthKitService)     var healthKitService
    @Dependency(\.notificationsService) var notificationsService
    @Dependency(\.openURL)              var openURL
    @Dependency(\.sharingService)       var sharingService

    /// What a closed onboarding replay owes, whichever route closed it.
    ///
    /// Concatenated, so the screen is announced before the parent hears of the close: the
    /// re-probe that follows can report a changed permission, and that event should be
    /// stamped `settings`, which is what is on screen, rather than `onboarding`.
    private static func onboardingReplayClosed() -> Effect<Action> {
        .concatenate(
            .send(.screenReappeared),
            .send(.delegate(.onboardingReplayClosed))
        )
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .manageSubscriptionsDismissed:
                // Apple's manage sheet dismissed — clear our intent flag
                // and re-read StoreKit so a cancellation or plan switch
                // immediately reflects in the row's status text, instead of
                // staying stale until the next view re-load. The view fires
                // this when its local `@State` flag flips false (see the
                // `.onChange` bridge in `SettingsView`).
                state.isPresentingManageSubscriptions = false
                return .run { [subscriptionService, healthKitService, notificationsService] send in
                    // A cancellation / plan switch in Apple's sheet changes
                    // the auto-renew preference without emitting a
                    // transaction, so re-derive + publish the shared
                    // entitlement explicitly; the slice updates this row in
                    // place. Permission rows re-read alongside.
                    _ = await subscriptionService.currentEntitlement()
                    async let steps = healthKitService.stepsReadAccess()
                    async let water = healthKitService.isWaterWriteAuthorized()
                    async let notifications = notificationsService.isAuthorized()
                    await send(.statusResolved(
                        stepsAccess: steps,
                        waterWriteAuthorized: water,
                        notifications: notifications
                    ))
                }

            case .onLoad, .refreshStatus:
                return .run { [healthKitService, notificationsService] send in
                    async let steps = healthKitService.stepsReadAccess()
                    async let water = healthKitService.isWaterWriteAuthorized()
                    async let notifications = notificationsService.isAuthorized()
                    await send(.statusResolved(
                        stepsAccess: steps,
                        waterWriteAuthorized: water,
                        notifications: notifications
                    ))
                }

            case let .statusResolved(stepsAccess, waterWriteAuthorized, notifications):
                switch stepsAccess {
                case .readable:    state.stepsAccessible = true
                case .notReadable: state.stepsAccessible = false
                // Health's store was locked, so the read said nothing about the
                // permission. The Steps line keeps what it last knew - "Checking…"
                // if that is nothing - rather than turning a locked device into "Not
                // connected". The other two rows are status reads, not reads of the
                // store, so they are right either way and still update.
                case .unknown:     break
                }
                state.waterWriteAuthorized = waterWriteAuthorized
                state.notificationsAuthorized = notifications
                return .none

            case .subscriptionRowTapped:
                // Tap routing by entitlement:
                //   - `.lifetime`:   no-op (non-consumable; nothing to manage
                //     or upgrade — the view layer also blocks the tap, this
                //     branch is defense-in-depth).
                //   - `.subscribed` / `.trialActive`: Apple's system sheet
                //     to cancel/renew/switch plans. The HIG-canonical flow;
                //     keeps subscription management at the StoreKit layer
                //     instead of duplicating it in-app.
                //   - `.notSubscribed`: the paywall (the only path that
                //     actually leads to a purchase).
                switch state.entitlement.status {
                case .lifetime:
                    return .none
                case .subscribed, .trialActive:
                    state.isPresentingManageSubscriptions = true
                    return .none
                case .notSubscribed:
                    state.paywall = PaywallFeature.State(
                        entryPoint: .settingsSubscription,
                        presentation: .guided
                    )
                    return .none
                }

            case .restoreTapped:
                guard !state.isRestoring else { return .none }
                state.isRestoring = true
                state.restoreMessage = nil
                return .run { [subscriptionService] send in
                    await send(.restoreComplete(Result {
                        try await subscriptionService.restorePurchases()
                    }))
                }

            case let .restoreComplete(.success(entitlement)):
                // The service already published the entitlement to the shared
                // slice; the payload only decides which inline message to show.
                // A premium result gets a positive confirmation — without it, a
                // restore that succeeds while the user is already premium (e.g.
                // after a reinstall where the launch reconcile already restored
                // them) shows no change and reads as "the button did nothing".
                state.isRestoring = false
                state.restoreMessage = entitlement.isPremium ? .restored : .nothingToRestore
                return .none

            case let .restoreComplete(.failure(error)):
                state.isRestoring = false
                // A cancel is not a failure. `.failed` reads "Couldn't reach the
                // App Store. Please try again." - a cause that didn't happen,
                // told to someone who dismissed the sign-in sheet themselves and
                // asked to retry the thing they just declined. Say nothing
                // instead; they know what they did.
                guard (error as? SubscriptionError) != .cancelled else {
                    state.restoreMessage = nil
                    return .none
                }
                // User-facing copy stays generic; the underlying error is tracked
                // in analytics (settings_restore_failed.error_code) instead.
                state.restoreMessage = .failed
                return .none

            case .redeemCodeTapped:
                // Anyone already premium - on a trial, a subscription or Lifetime - is not
                // offered a code: the ones Pixfin hands out unlock what they already have,
                // and a subscription code redeemed over Lifetime would start a subscription
                // they then pay for. The row is hidden for them; this is the reducer's half
                // of the same gate.
                guard !state.entitlement.isPremium else { return .none }
                // Not over a restore in flight: that one can have Apple's sign-in sheet up.
                guard !state.isRestoring, !state.isPresentingRedeemCode else { return .none }
                state.isPresentingRedeemCode = true
                // A restore result left on screen would describe the wrong action.
                state.restoreMessage = nil
                return .none

            case .redeemCodeDismissed:
                guard state.isPresentingRedeemCode else { return .none }
                state.isPresentingRedeemCode = false
                // The card reads the shared entitlement, which the service's transaction
                // listener publishes when a code goes through, so it would update on its
                // own. Re-read anyway, as the manage sheet's dismissal does: it costs one
                // read and does not depend on the listener having got there first.
                return .run { [subscriptionService] _ in
                    _ = await subscriptionService.currentEntitlement()
                }

            case .healthKitRowTapped:
                // Opens the Health app — the only sanctioned destination that
                // actually reaches the permission toggles (Health > Profile >
                // Apps > Pixfin). iOS exposes no deep link to that pane, and the
                // app's own iOS Settings page has no Health section, so the
                // row's guidance text spells out the in-Health path.
                return .run { [openURL] _ in
                    guard let url = URL(string: "x-apple-health://") else { return }
                    _ = await openURL(url)
                }

            case .notificationsRowTapped:
                return .run { [openURL] _ in
                    guard let url = URL(string: Self.systemSettingsURLString) else { return }
                    _ = await openURL(url)
                }

            case .languageRowTapped:
                // Language lives in the system per-app pane, not in-app. iOS
                // surfaces "Preferred Language" there automatically once a build
                // ships more than one localization, and it terminates the app on
                // change so every process — app, widget, watch — comes back up in
                // the new language together. An in-app switcher can't offer that:
                // the localized constants resolved once per process would stay in
                // the launch language, and the extensions wouldn't follow at all.
                return .run { [openURL] _ in
                    guard let url = URL(string: Self.systemSettingsURLString) else { return }
                    _ = await openURL(url)
                }

            case .widgetGuideRowTapped:
                state.widgetGuidePresented = true
                return .none

            case .replayOnboardingRowTapped:
                // Replayed from Settings → carries a close button so the user can bail; the
                // first-launch presentation (RootFeature) constructs it without one.
                state.onboarding = OnboardingFeature.State(showsCloseButton: true)
                return .none

            case .feedbackRowTapped:
                state.feedback = FeedbackFeature.State()
                return .none

            case .whatsNewRowTapped:
                // Snapshot *before* recording: the screen marks against what the
                // reader had seen a moment ago, while the badge behind them
                // clears. Doing it in the other order would open the screen with
                // nothing marked.
                state.whatsNewSeenUpTo = state.lastSeenChangelogVersion
                state.$lastSeenChangelogVersion.withLock { $0 = Changelog.latestVersion }
                state.whatsNewPresented = true
                return .none

            case .websiteRowTapped:
                // Pushed in-app, exactly like Privacy/Terms below - the app
                // never punts a page of its own out to Safari. The URL is
                // resolved in the view rather than carried here; see
                // `State.websitePresented`.
                state.websitePresented = true
                return .none

            case .websiteShareTapped:
                // The link, not a card: the landing page carries its own Open
                // Graph title/description/image, so what the receiving app
                // unfurls is already the pitch. Shares the same per-language URL
                // the screen is showing, so a German reader sends the German
                // page.
                return .run { [sharingService] _ in
                    await sharingService.shareURL(Self.websiteURL)
                }

            case .privacyTapped:
                state.legalDocument = .privacy
                return .none

            case .termsTapped:
                state.legalDocument = .terms
                return .none

            case .writeReviewRowTapped:
                // Deep-link straight to the App Store review composer (the
                // `?action=write-review` page from a deliberate tap), NOT the
                // in-app `SKStoreReviewController` prompt — that prompt is
                // rate-limited and may silently no-op, which is wrong for a
                // button the user explicitly tapped to leave a review.
                return .run { [openURL] _ in
                    guard let url = URL(string: Self.writeReviewURLString) else { return }
                    _ = await openURL(url)
                }

            case .soundToggled:
                state.$soundEnabled.withLock { $0.toggle() }
                return .none

            case let .appearanceModeSelected(mode):
                // Writing the shared slice is the whole effect — `RootFeature`
                // reads the same `.appearanceMode` key and re-applies
                // `.preferredColorScheme` at the window root, so the app-wide
                // scheme switches live with no further wiring here.
                state.$appearanceMode.withLock { $0 = mode }
                return .none

            case .paywall(.presented(.delegate(.subscribed))):
                // Entitlement already published to the shared slice by the
                // service — just dismiss the sheet.
                state.paywall = nil
                return .send(.screenReappeared)

            case .paywall(.presented(.delegate(.dismissed))):
                state.paywall = nil
                return .send(.screenReappeared)

            // The interactive swipe: `ifLet` has already nil'd the presentation, so there is
            // nothing to clear - only the announcement is owed.
            case .paywall(.dismiss), .feedback(.dismiss):
                return .send(.screenReappeared)

            // The replay's own swipe owes the announcement too, and the parent its close as
            // well: a permission granted inside the tour is just as live however the sheet went.
            case .onboarding(.dismiss):
                return Self.onboardingReplayClosed()

            case .screenReappeared, .tabReappeared:
                return .none

            case .paywall:
                return .none

            case .onboarding(.presented(.delegate(.completed))),
                 .onboarding(.presented(.delegate(.dismissed))):
                // Completed or closed early - either way the replay sheet is done. (Replay never
                // flips `hasSeenOnboarding`; that's RootFeature's first-launch concern.)
                state.onboarding = nil
                return Self.onboardingReplayClosed()

            case .onboarding:
                return .none

            case .feedback(.presented(.delegate(.dismissed))):
                state.feedback = nil
                return .send(.screenReappeared)

            case .feedback:
                return .none

            case .delegate:
                return .none
            }
        }
        .ifLet(\.$paywall, action: \.paywall) { PaywallFeature() }
        .ifLet(\.$onboarding, action: \.onboarding) { OnboardingFeature() }
        .ifLet(\.$feedback, action: \.feedback) { FeedbackFeature() }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [
                    .screen(.settings),
                    .track(.init(
                        id: .settingsViewed,
                        properties: [.isPremium: .bool(state.entitlement.isPremium)]
                    )),
                ]

            case .tabReappeared:
                // The track without the screen: the tab announces that itself, and this only
                // re-reports what is on it. Unguarded by anything, unlike the other two tabs:
                // Settings pushes only legal documents, which announce no screen of their
                // own, so `$screen_name` reads `settings` the whole time one is open and
                // reporting Settings agrees with it.
                return [.track(.init(
                    id: .settingsViewed,
                    properties: [.isPremium: .bool(state.entitlement.isPremium)]
                ))]

            case .subscriptionRowTapped:
                // Mirror the reducer's lifetime guard - the row is
                // non-interactive in that state, so the tap shouldn't
                // exist in analytics either. Keeps the `subscription_tapped`
                // funnel honest (taps that don't lead anywhere don't count).
                if case .lifetime = state.entitlement.status { return [] }
                // `is_premium` because this one row is two doors. A free user's tap opens
                // the paywall; a subscriber's or trialist's opens Apple's manage sheet,
                // which records nothing of its own. That second half is the only
                // cancel-intent signal the app has, and a bare event could not separate it
                // from the paywall traffic. With lifetime excluded above, the Bool maps onto
                // the two destinations exactly: `isPremium` is true for a trial as well.
                return [.track(.init(
                    id: .settingsSubscriptionTapped,
                    properties: [.isPremium: .bool(state.entitlement.isPremium)]
                ))]

            case .restoreTapped:
                guard !state.isRestoring else { return [] }
                return [.track(.init(id: .settingsRestoreTapped))]

            case let .restoreComplete(.success(entitlement)):
                return [.track(.init(
                    id: entitlement.isPremium ? .settingsRestoreSucceeded : .settingsRestoreEmpty
                ))]

            case let .restoreComplete(.failure(error)):
                // Mirrors the paywall's restore split: a dismissed App Store
                // sign-in sheet is a cancellation, and counting it as a failure
                // is what made this metric read 100% failure on six events that
                // were all cancels. `error_code` rides only the real failures.
                guard (error as? SubscriptionError) != .cancelled else {
                    return [.track(.init(id: .settingsRestoreCancelled))]
                }
                return [.track(.init(
                    id: .settingsRestoreFailed,
                    properties: [.errorCode: .string(SubscriptionError.analyticsCode(for: error))]
                ))]

            // Mirrors the reducer's gates, so a tap that opens nothing is not counted.
            // Whether a code then went through is `offer_code_redeemed`'s to say: it is
            // reported from the transaction, and Settings reads the result off the shared
            // entitlement without an action of its own to hang a success event on.
            //
            // No `is_premium`: only a free user has the row, so it could only ever say
            // `false`, and a property that never varies segments nothing.
            case .redeemCodeTapped:
                guard
                    !state.entitlement.isPremium,
                    !state.isRestoring,
                    !state.isPresentingRedeemCode
                else { return [] }
                return [.track(.init(id: .settingsRedeemCodeTapped))]

            case .healthKitRowTapped:
                // `granted` reports steps access — the core Health input. Water
                // write is the secondary mirror and isn't what this funnel
                // tracks. Absent rather than `false` while the answer is unknown:
                // the row said "Checking…", and reporting a denial nobody saw would
                // count a tap made over an open question as a tap to fix access.
                var properties: [AnalyticsParameterId: AnalyticsValue] = [:]
                if let granted = state.stepsAccessible {
                    properties[.granted] = .bool(granted)
                }
                return [.track(.init(id: .settingsHealthKitTapped, properties: properties))]

            case .notificationsRowTapped:
                return [.track(.init(
                    id: .settingsNotificationsTapped,
                    properties: [.granted: .bool(state.notificationsAuthorized)]
                ))]

            // The gesture path for the paywall. `.closeTapped` covers the ✕; a swipe-down
            // never reaches the paywall at all, so without this every swipe was an
            // impression with no dismissal. Read from pre-base state, where the sheet is
            // still present, and emitted on this action rather than on the follow-up so it
            // lands while `$screen_name` still reads `paywall`.
            case .paywall(.dismiss):
                guard let paywall = state.paywall else { return [] }
                return [PaywallFeature.dismissedCommand(state: paywall)]

            // The feedback sheet's outcome on the gesture path, for the same reason. The
            // third sheet this body presents, the onboarding replay, needs no twin: it has
            // no dismissal event at all.
            case .feedback(.dismiss):
                return [FeedbackFeature.dismissedCommand()]

            // A sheet closing reveals this screen again, so announce it again.
            //
            // PostHog derives `$screen_name` from the most recent `$screen` event and stamps
            // it onto everything that follows, so without this every event recorded after a
            // sheet closes is attributed to the sheet. That is not theoretical: three
            // `settings_*` events from the App Review session on 2026-08-30 arrived carrying
            // `screen: paywall`, minutes after the paywall had gone.
            //
            // The cases below mirror, exactly, the ones the reducer nils the presentation on,
            // plus `.dismiss` for the interactive swipe that `ifLet` handles on its behalf.
            // Keep the two lists in step: a route that closes a sheet without appearing here
            // silently resumes the bug, which is why each is covered by a test case.
            case .screenReappeared:
                // The view event rides with the screen. `settings_viewed` has to mean the
                // same thing however Settings came back - a tab switch or a sheet closing -
                // or its count can't be read against `$screen`, which fires on both. It
                // could not before: a single session that dismissed the onboarding replay
                // and the paywall logged four `screen: settings` against two
                // `settings_viewed`.
                return [
                    .screen(.settings),
                    .track(.init(
                        id: .settingsViewed,
                        properties: [.isPremium: .bool(state.entitlement.isPremium)]
                    )),
                ]

            case .widgetGuideRowTapped:
                return [.track(.init(id: .settingsWidgetGuideTapped))]

            case let .appearanceModeSelected(mode):
                return [.track(.init(
                    id: .settingsAppearanceChanged,
                    properties: [.mode: .string(mode.rawValue)]
                ))]

            case .languageRowTapped:
                return [.track(.init(id: .settingsLanguageTapped))]

            case .soundToggled:
                // `enabled` is the state the tap RESULTS in, so it's the
                // negation of what's read here: this closure runs ahead of the
                // reducer that flips the flag, so `state.soundEnabled` is still
                // the old value.
                return [.track(.init(
                    id: .settingsSoundToggled,
                    properties: [.enabled: .bool(!state.soundEnabled)]
                ))]

            case .replayOnboardingRowTapped:
                return [.track(.init(id: .settingsReplayOnboardingTapped))]

            case .feedbackRowTapped:
                return [.track(.init(id: .settingsFeedbackTapped))]

            case .whatsNewRowTapped:
                return [.track(.init(id: .settingsWhatsNewTapped))]

            case .websiteRowTapped:
                return [.track(.init(id: .settingsWebsiteTapped))]

            case .websiteShareTapped:
                return [.track(.init(id: .settingsWebsiteShareTapped))]

            case .privacyTapped:
                return [.track(.init(id: .settingsPrivacyTapped))]

            case .termsTapped:
                return [.track(.init(id: .settingsTermsTapped))]

            case .writeReviewRowTapped:
                return [.track(.init(id: .settingsWriteReviewTapped))]

            default:
                return []
            }
        }
    }
}

extension SettingsFeature {

    static var systemSettingsURLString: String {
        #if canImport(UIKit)
        return UIApplication.openSettingsURLString
        #else
        return "app-settings:"
        #endif
    }

    /// Pixfin's numeric App Store (Apple) ID, assigned in App Store Connect.
    /// Used to build the "Write a Review" deep link. Update here if the app
    /// record's ID ever changes.
    static let appStoreID = "6778206531"

    /// Deep link that opens Pixfin's App Store page directly on the review
    /// composer (stars + Title/Review fields). `?action=write-review` is
    /// Apple's documented query for jumping straight to the review sheet
    /// rather than the listing's top.
    static var writeReviewURLString: String {
        "https://apps.apple.com/app/id\(appStoreID)?action=write-review"
    }

    /// Pixfin's public landing page on the studio site. Listed and indexed -
    /// the opposite of the `LegalDocument` pages, which are unlisted and
    /// `noindex`. Unversioned for the same reason: this is a page that is meant
    /// to keep changing, and every shipped build should get whatever is current.
    static let websiteBaseURL = URL(string: "https://rjlabs.app/apps/pixfin/")!

    /// The landing page in the language the app is running in.
    static var websiteURL: URL {
        // The app bundle's resolved localization, which is what the per-app
        // Preferred Language override in iOS Settings actually changes.
        websiteURL(forLocalization: Bundle.main.preferredLocalizations.first)
    }

    /// Maps an app localization onto the site's page for it.
    ///
    /// The site ships one real URL per language rather than one page that
    /// switches at runtime, and it does no server-side language negotiation, so
    /// the bare base URL is always English. That makes the app the only thing
    /// that can route a German reader to the German page, so it does.
    ///
    /// Total by construction: anything unrecognized - a future localization the
    /// site hasn't published yet, or no resolved localization at all - falls
    /// back to the English page rather than building a URL that 404s. The
    /// segments are lowercase BCP-47 (`pt-br`, not the store's `pt-BR`), which
    /// is the shape the site's own directories and `hreflang` links use, and
    /// `.isDirectory` keeps the trailing slash so the page is fetched at its
    /// canonical URL instead of via a redirect.
    static func websiteURL(forLocalization localization: String?) -> URL {
        guard let localization else { return websiteBaseURL }
        let segment: String
        switch localization {
        case "de":      segment = "de"
        case "es":      segment = "es"
        case "fr":      segment = "fr"
        case "it":      segment = "it"
        case "ja":      segment = "ja"
        case "pt":      segment = "pt-br"
        case "zh-Hans": segment = "zh-hans"
        case "zh-Hant": segment = "zh-hant"
        // "en" (the base URL already is the English page), and any
        // localization the site has not published yet.
        default:        return websiteBaseURL
        }
        return websiteBaseURL.appending(path: segment, directoryHint: .isDirectory)
    }
}

// MARK: - View

public struct SettingsView: View {

    @Bindable var store: StoreOf<SettingsFeature>

    /// Local presentation flag for Apple's `.manageSubscriptionsSheet`.
    /// We can't bind the modifier to `$store.isPresentingManageSubscriptions`
    /// directly — StoreKit reads its `isPresented:` binding from a
    /// background task and that triggers Perception's main-thread assertion
    /// when the binding reaches into the TCA store (crashes in
    /// `ScopedCore.state.getter` with EXC_BREAKPOINT). The local `@State` is
    /// safe because SwiftUI handles its own state's thread safety.
    /// `.onChange` bridges the two directions: reducer-driven open is
    /// mirrored in, user-driven dismissal is signalled back out via
    /// `.manageSubscriptionsDismissed`.
    @State private var showingManageSubscriptions = false

    public init(store: StoreOf<SettingsFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                SettingsScreenContent(store: store)
            }
            .background(.background)
            .accessibilityIdentifier(AccessibilityID.Settings.root)
            .navigationTitle(Text("Settings.Title", bundle: .module))
            // Privacy Policy / Terms of Service push an in-app WebView screen
            // loading the unlisted pages at rjlabs.app/pixfin. The system back
            // chevron clears `legalDocument` through this binding.
            .navigationDestination(item: $store.legalDocument) { document in
                LegalDocumentView(document: document)
            }
            // The changelog. A pushed read-only leaf like the legal screens, so
            // no close button and no delegate - the system back chevron clears
            // the binding.
            .navigationDestination(isPresented: $store.whatsNewPresented) {
                WhatsNewView(seenUpTo: store.whatsNewSeenUpTo)
            }
            // The Website row pushes the same in-app web screen the legal rows
            // do, over the public landing page instead of an unlisted one.
            .navigationDestination(isPresented: $store.websitePresented) {
                HostedWebPageView(
                    url: SettingsFeature.websiteURL,
                    // The brand name, not the row's "Website" label: a title
                    // names the place you have arrived at. It is the same word
                    // in all nine locales, so `verbatim` rather than a catalog
                    // entry nobody could translate.
                    title: Text(verbatim: "Pixfin"),
                    accessibilityIdentifier: AccessibilityID.Settings.websiteScreen
                )
                // Attached here rather than inside the shared view so the legal
                // screens don't inherit it - there is nothing to send someone
                // from an unlisted terms page.
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            store.send(.websiteShareTapped)
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel(Text("Settings.About.Website.Share", bundle: .module))
                        .accessibilityIdentifier(AccessibilityID.Settings.websiteShare)
                    }
                }
            }
        }
        .onLoad { store.send(.onLoad) }
        .sheet(item: $store.scope(\.paywall, action: \.paywall)) { childStore in
            PaywallView(store: childStore)
        }
        .sheet(item: $store.scope(\.onboarding, action: \.onboarding)) { childStore in
            OnboardingView(store: childStore)
        }
        .sheet(isPresented: $store.widgetGuidePresented) {
            WidgetGuideSheet()
        }
        .sheet(item: $store.scope(\.feedback, action: \.feedback)) { childStore in
            FeedbackView(store: childStore)
        }
        .manageSubscriptionsSheet(isPresented: $showingManageSubscriptions)
        // Reducer → local: when the store wants the sheet open, mirror that
        // into local `@State`. Triggered by `.subscriptionRowTapped` for
        // subscribed/trial entitlement.
        .onChange(of: store.isPresentingManageSubscriptions) { _, newValue in
            showingManageSubscriptions = newValue
        }
        // Local → reducer: when SwiftUI tears the sheet down (user
        // dismissal), tell the reducer so it can clear its intent flag and
        // re-read the entitlement. The `&& store.isPresenting...` guard
        // prevents an echo when this onChange itself fires from the
        // reducer-driven open (no-op for the open transition).
        .onChange(of: showingManageSubscriptions) { _, newValue in
            if !newValue, store.isPresentingManageSubscriptions {
                store.send(.manageSubscriptionsDismissed)
            }
        }
        // Apple's offer-code sheet. The same two-way bridge as the manage sheet above,
        // for the same reason, kept inside the modifier.
        .offerCodeRedemptionSheet(isRequested: store.isPresentingRedeemCode) {
            store.send(.redeemCodeDismissed)
        }
    }
}

struct SettingsScreenContent: View {

    let store: StoreOf<SettingsFeature>
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .title3) private var subscriptionIconSize = 50

    var body: some View {
        VStack(spacing: 24) {
            subscriptionSection
            permissionsSection
            appearanceSection
            soundSection
            helpSection
            aboutSection
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    // MARK: Subscription

    private var subscriptionSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            subscriptionCard

            Button {
                store.send(.restoreTapped)
            } label: {
                HStack(spacing: 8) {
                    Text("Settings.Subscription.Restore.Title", bundle: .module)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                    if store.isRestoring {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
                .foregroundStyle(.tint)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(store.isRestoring)
            .accessibilityIdentifier(AccessibilityID.Settings.restoreRow)

            if let restoreMessage = store.restoreMessage {
                Text(restoreMessage.textKey, bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier(AccessibilityID.Settings.restoreMessage)
            }

            // Only for a free user. Anyone already premium - on a trial, a subscription or
            // Lifetime - has nothing a code could add, and a subscription code redeemed
            // over Lifetime would start a subscription they then pay for. The one case it
            // leaves out, a subscriber sent a Lifetime code, redeems it through the code's
            // link instead.
            if !store.entitlement.isPremium {
                Button {
                    store.send(.redeemCodeTapped)
                } label: {
                    Text("Settings.Subscription.RedeemCode.Title", bundle: .module)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(.tint)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(store.isRestoring)
                .accessibilityIdentifier(AccessibilityID.Settings.redeemCodeRow)
            }
        }
    }

    @ViewBuilder
    private var subscriptionCard: some View {
        Group {
            // These states are informational, so keep their full contrast and
            // expose static content instead of a disabled purchase button.
            if isLifetime || isChecking {
                subscriptionCardContent
            } else {
                Button {
                    store.send(.subscriptionRowTapped)
                } label: {
                    subscriptionCardContent
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.Settings.subscriptionRow)
    }

    private var subscriptionCardContent: some View {
        HStack(spacing: 14) {
            Image(systemName: "crown.fill")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: subscriptionIconSize, height: subscriptionIconSize)
                .background(.blue.opacity(colorScheme == .dark ? 0.22 : 0.12),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text("Settings.Subscription.Row.Title", bundle: .module)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                HStack(spacing: 6) {
                    if isChecking {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text(subscriptionSubtitleKey, bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)

            if !isLifetime && !isChecking {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 20)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LinearGradient(
                    colors: [
                        .blue.opacity(colorScheme == .dark ? 0.22 : 0.13),
                        .cyan.opacity(colorScheme == .dark ? 0.12 : 0.07),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(.blue.opacity(colorScheme == .dark ? 0.45 : 0.28), lineWidth: 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var subscriptionSubtitleKey: LocalizedStringKey {
        // Until the launch reconcile confirms a definitive answer, a non-premium
        // slice might just be StoreKit's pre-sync empty read on a fresh install —
        // show a neutral "Checking…" rather than asserting "Free" to a possible
        // lifetime owner.
        if isChecking { return "Settings.Subscription.Status.Checking" }
        switch store.entitlement.status {
        case .notSubscribed:    return "Settings.Subscription.Card.Benefits"
        case .trialActive:      return "Settings.Subscription.Card.Trial"
        case .subscribed:       return "Settings.Subscription.Card.Subscribed"
        case .lifetime:         return "Settings.Subscription.Card.Lifetime"
        }
    }

    /// The launch reconcile hasn't confirmed the entitlement yet and the user
    /// isn't (yet) premium — the window where a fresh-install lifetime owner
    /// would otherwise be mislabelled Free. Premium short-circuits it, so a
    /// resolved (or already-premium) user never sees "Checking…".
    private var isChecking: Bool {
        !store.entitlementResolved && !store.entitlement.isPremium
    }

    /// True when the user owns the Lifetime non-consumable. Drives the
    /// subscription row's read-only treatment — Lifetime has no
    /// subscribe / upgrade / renew surface, so opening the paywall over
    /// it would be a dead end.
    private var isLifetime: Bool {
        if case .lifetime = store.entitlement.status { return true }
        return false
    }

    // MARK: Permissions

    private var permissionsSection: some View {
        SettingsSection(headerKey: "Settings.Section.Permissions") {
            SettingsRow(
                icon: "heart.fill",
                titleKey: "Settings.Permissions.HealthKit.Title",
                onTap: { store.send(.healthKitRowTapped) }
            ) {
                if let stepsAccessible = store.stepsAccessible {
                    if stepsAccessible && store.waterWriteAuthorized {
                        // Both granted - collapse to a single status.
                        Text("Settings.Permissions.HealthKit.Connected", bundle: .module)
                            .font(.subheadline)
                            .foregroundStyle(.green)
                    } else if !stepsAccessible && !store.waterWriteAuthorized {
                        // Neither granted - collapse to a single status.
                        Text("Settings.Permissions.HealthKit.NotConnected", bundle: .module)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        // Mixed - break it down so the user sees which is off.
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(
                                stepsAccessible
                                    ? "Settings.Permissions.Steps.Allowed"
                                    : "Settings.Permissions.Steps.NotAllowed",
                                bundle: .module
                            )
                            .foregroundStyle(stepsAccessible ? .green : .secondary)
                            Text(
                                store.waterWriteAuthorized
                                    ? "Settings.Permissions.Water.Allowed"
                                    : "Settings.Permissions.Water.NotAllowed",
                                bundle: .module
                            )
                            .foregroundStyle(store.waterWriteAuthorized ? .green : .secondary)
                        }
                        .font(.caption)
                        .multilineTextAlignment(.trailing)
                    }
                } else {
                    // Steps access isn't known - Health's data couldn't be read when
                    // last asked. Neither answer is true yet, so say neither, the way
                    // the subscription row does while StoreKit catches up.
                    Text("Settings.Permissions.HealthKit.Checking", bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier(AccessibilityID.Settings.healthKitRow)

            // Multi-step path guidance, hidden once both are allowed (the row
            // shows "Connected"), and while steps access is still unknown: it
            // tells the user to allow access, which is only advice once we know
            // something is off. iOS exposes no deep link to the Health pane.
            if let stepsAccessible = store.stepsAccessible,
               !(stepsAccessible && store.waterWriteAuthorized) {
                Text("Settings.Permissions.HealthKit.Guidance", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    // Fits one line in English but not in every language;
                    // without this it collapses to one and tail-truncates,
                    // cutting off the app name the path is there to give.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }

            SettingsRow(
                icon: "bell.fill",
                titleKey: "Settings.Permissions.Notifications.Title",
                onTap: { store.send(.notificationsRowTapped) }
            ) {
                Text(
                    store.notificationsAuthorized
                        ? "Settings.Permissions.Notifications.Enabled"
                        : "Settings.Permissions.Notifications.Disabled",
                    bundle: .module
                )
                .font(.subheadline)
                .foregroundStyle(store.notificationsAuthorized ? .green : .secondary)
            }
            .accessibilityIdentifier(AccessibilityID.Settings.notificationsRow)
        }
    }

    // MARK: Appearance

    private var appearanceSection: some View {
        SettingsSection(headerKey: "Settings.Section.Appearance") {
            SettingsSelectionRow(
                icon: "circle.lefthalf.filled",
                titleKey: "Settings.Appearance.System",
                isSelected: store.appearanceMode == .system,
                onSelect: { store.send(.appearanceModeSelected(.system)) }
            )
            .accessibilityIdentifier(AccessibilityID.Settings.appearanceSystem)
            SettingsSelectionRow(
                icon: "sun.max.fill",
                titleKey: "Settings.Appearance.Light",
                isSelected: store.appearanceMode == .light,
                onSelect: { store.send(.appearanceModeSelected(.light)) }
            )
            .accessibilityIdentifier(AccessibilityID.Settings.appearanceLight)
            SettingsSelectionRow(
                icon: "moon.fill",
                titleKey: "Settings.Appearance.Dark",
                isSelected: store.appearanceMode == .dark,
                onSelect: { store.send(.appearanceModeSelected(.dark)) }
            )
            .accessibilityIdentifier(AccessibilityID.Settings.appearanceDark)

            SettingsRow(
                icon: "globe",
                titleKey: "Settings.Language.Row",
                onTap: { store.send(.languageRowTapped) }
            )
            .accessibilityIdentifier(AccessibilityID.Settings.languageRow)

            // The restart is iOS's, not ours — say so up front so a user who
            // taps through isn't surprised when the app relaunches.
            Text("Settings.Language.Guidance", bundle: .module)
                .font(.footnote)
                .foregroundStyle(.secondary)
                // Wraps to two lines; without this it collapses to one and
                // tail-truncates when the height proposal is ambiguous.
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
    }

    // MARK: Sound

    private var soundSection: some View {
        SettingsSection(headerKey: "Settings.Section.Sound") {
            SettingsToggleRow(
                icon: store.soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                titleKey: "Settings.Sound.Row.Title",
                isOn: store.soundEnabled,
                onToggle: { store.send(.soundToggled) }
            )
            .accessibilityIdentifier(AccessibilityID.Settings.soundToggle)
        }
    }

    // MARK: Help

    private var helpSection: some View {
        SettingsSection(headerKey: "Settings.Section.Help") {
            SettingsRow(
                icon: "square.grid.2x2.fill",
                titleKey: "Settings.Help.WidgetGuide.Row",
                onTap: { store.send(.widgetGuideRowTapped) }
            )
            .accessibilityIdentifier(AccessibilityID.Settings.widgetGuideRow)
            SettingsRow(
                icon: "play.circle.fill",
                titleKey: "Settings.Help.Onboarding.Row",
                onTap: { store.send(.replayOnboardingRowTapped) }
            )
            .accessibilityIdentifier(AccessibilityID.Settings.replayOnboardingRow)
            SettingsRow(
                icon: "envelope.fill",
                titleKey: "Settings.Help.Feedback.Row",
                onTap: { store.send(.feedbackRowTapped) }
            )
            .accessibilityIdentifier(AccessibilityID.Settings.feedbackRow)
        }
    }

    // MARK: About

    private var aboutSection: some View {
        SettingsSection(headerKey: "Settings.Section.About") {
            SettingsRow(
                icon: "sparkles",
                titleKey: "Settings.About.WhatsNew",
                onTap: { store.send(.whatsNewRowTapped) }
            ) {
                // The same capsule the release headers carry, so the promise
                // here and its payoff on the next screen read as one thing.
                if store.hasUnseenChangelog {
                    NewBadge()
                }
            }
            .accessibilityIdentifier(AccessibilityID.Settings.whatsNewRow)
            // `sparkles` and `globe` are the two unfilled glyphs in a section
            // of filled ones: each is the canonical symbol for its row and
            // neither has a `.fill` variant.
            SettingsRow(
                icon: "globe",
                titleKey: "Settings.About.Website",
                onTap: { store.send(.websiteRowTapped) }
            )
            .accessibilityIdentifier(AccessibilityID.Settings.websiteRow)
            SettingsRow(
                icon: "hand.raised.fill",
                titleKey: "Settings.About.Privacy",
                onTap: { store.send(.privacyTapped) }
            )
            .accessibilityIdentifier(AccessibilityID.Settings.privacyRow)
            SettingsRow(
                icon: "doc.text.fill",
                titleKey: "Settings.About.Terms",
                onTap: { store.send(.termsTapped) }
            )
            .accessibilityIdentifier(AccessibilityID.Settings.termsRow)
            SettingsRow(
                icon: "star.fill",
                titleKey: "Settings.About.WriteReview",
                onTap: { store.send(.writeReviewRowTapped) }
            )
            .accessibilityIdentifier(AccessibilityID.Settings.writeReviewRow)
            HStack(spacing: 16) {
                Image(systemName: "info.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text("Settings.About.Version", bundle: .module)
                    .font(.body)
                    .foregroundStyle(.primary)
                Spacer()
                Text(verbatim: appVersion)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            // Read "Version, 1.2.3" as one element rather than two stops.
            .accessibilityElement(children: .combine)
        }
    }

    private var appVersion: String {
        Bundle.main.appVersion ?? "—"
    }
}

// MARK: - Section + Row primitives

struct SettingsSection<Content: View>: View {

    let headerKey: LocalizedStringKey
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(headerKey, bundle: .module)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 16)

            VStack(spacing: 0) {
                content()
            }
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.regularMaterial)
            }
        }
    }
}

private extension View {

    /// Lets a settings-row title take a second line instead of truncating.
    ///
    /// Every row here is `icon · title · Spacer · trailing`, and the title and
    /// the trailing element compete for one line with no priority between
    /// them, so the longer string is the one that gets cut. That is the title
    /// in almost every language, because English is the short one.
    ///
    /// It is a layout problem rather than a copy one, which is worth stating
    /// because the obvious fix is to shorten the offending string. Measured
    /// against the ~202pt of text space a row has on an iPhone: of the
    /// subscription row's five titles only German's "Pixfin-Abo" fits beside
    /// its own longest status, and on the Spanish row *no* sensible title
    /// survives "Suscripción activa" — not even "Plan Pixfin". Shortening the
    /// copy would have to be repeated per language and would still break on
    /// whichever status is longest.
    ///
    /// Wrapping costs row height in the long locales and loses no text.
    func settingsRowTitleWraps() -> some View {
        fixedSize(horizontal: false, vertical: true)
    }
}

struct SettingsRow<Trailing: View>: View {

    let icon: String
    let titleKey: LocalizedStringKey
    /// When `false`, the row drops its chevron and blocks taps so the
    /// content reads as a read-only status row (used for the Lifetime
    /// subscription state where there's nothing to manage). Same visual
    /// weight otherwise — no greyed-out treatment, since the row isn't
    /// "disabled" in the user's mental model, just informational.
    let isInteractive: Bool
    let onTap: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    init(
        icon: String,
        titleKey: LocalizedStringKey,
        isInteractive: Bool = true,
        onTap: @escaping () -> Void,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.icon = icon
        self.titleKey = titleKey
        self.isInteractive = isInteractive
        self.onTap = onTap
        self.trailing = trailing
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text(titleKey, bundle: .module)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .settingsRowTitleWraps()
                Spacer()
                trailing()
                if isInteractive {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // `.allowsHitTesting(false)` blocks the tap without applying the
        // `.disabled` greyed-out style — the row still reads as a normal
        // status row, just non-interactive.
        .allowsHitTesting(isInteractive)
    }
}

extension SettingsRow where Trailing == EmptyView {
    init(
        icon: String,
        titleKey: LocalizedStringKey,
        isInteractive: Bool = true,
        onTap: @escaping () -> Void
    ) {
        self.init(
            icon: icon,
            titleKey: titleKey,
            isInteractive: isInteractive,
            onTap: onTap
        ) { EmptyView() }
    }
}

/// A settings row with a leading icon, a title, and a trailing toggle switch.
/// The whole row is the tap target (`onToggle`); the `Toggle` is a read-only
/// reflection of `isOn` (`.allowsHitTesting(false)`), because the flag is
/// `@Shared` and mutates through the reducer, not a two-way SwiftUI binding.
struct SettingsToggleRow: View {

    let icon: String
    let titleKey: LocalizedStringKey
    let isOn: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text(titleKey, bundle: .module)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .settingsRowTitleWraps()
                Spacer()
                Toggle("", isOn: .constant(isOn))
                    .labelsHidden()
                    .allowsHitTesting(false)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A settings row that reads as one option in a single-select group: a leading
/// icon, a title, and a trailing checkmark shown only when it's the active
/// choice. The whole row is the tap target (`onSelect`); selection is announced
/// to VoiceOver via the `.isSelected` trait rather than the (decorative)
/// checkmark glyph. Used for the Appearance section's System / Light / Dark rows.
struct SettingsSelectionRow: View {

    let icon: String
    let titleKey: LocalizedStringKey
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text(titleKey, bundle: .module)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .settingsRowTitleWraps()
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Widget guide sheet

struct WidgetGuideSheet: View {

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    WidgetGuideStep(
                        number: 1,
                        icon: "hand.tap",
                        textKey: "Settings.WidgetGuide.Step1"
                    )
                    WidgetGuideStep(
                        number: 2,
                        icon: "pencil",
                        textKey: "Settings.WidgetGuide.Step2"
                    )
                    WidgetGuideStep(
                        number: 3,
                        icon: "plus.app",
                        textKey: "Settings.WidgetGuide.Step3"
                    )
                }
                .padding(20)
            }
            .background(.background)
            .accessibilityIdentifier(AccessibilityID.Settings.widgetGuideSheet)
            .navigationTitle(Text("Settings.WidgetGuide.Title", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        dismiss()
                    }
                    .accessibilityIdentifier(AccessibilityID.Settings.widgetGuideClose)
                }
            }
        }
    }
}

private struct WidgetGuideStep: View {

    let number: Int
    let icon: String
    let textKey: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            ZStack {
                Circle()
                    .fill(.tint.opacity(0.15))
                    .frame(width: 40, height: 40)
                Text(verbatim: "\(number)")
                    .font(.headline)
                    .foregroundStyle(.tint)
            }

            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .symbolRenderingMode(.hierarchical)
                    .accessibilityHidden(true)
                Text(textKey, bundle: .module)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // Read each step as one element ("1, <instruction>") rather than number + icon + text.
        .accessibilityElement(children: .combine)
    }
}

#Preview("Settings") {
    SettingsView(
        store: Store(initialState: SettingsFeature.State()) {
            SettingsFeature()
        }
    )
}
