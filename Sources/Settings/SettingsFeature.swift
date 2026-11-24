import Analytics
import AppDependencies
import ComposableArchitecture
import Feedback
import Foundation
import Models
import Onboarding
import SharedUI
import SwiftUI
import WalkReminders
import WhatsNew
import WidgetGuideUI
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
        /// launch reconcile / renewal updates). Read for analytics only, where
        /// `is_premium` means the standing tier: nothing on this screen shows
        /// or manages the subscription. The Premium card, Restore purchases and
        /// Redeem a code used to open it; the hard paywall is the one place the
        /// app sells or restores, and Apple's own subscription settings are
        /// where it is managed.
        @Shared(.iapEntitlements) var entitlement: Entitlement
        /// Whether Pixfin can read steps from Health — the one thing it asks Health
        /// for — resolved via `stepsReadAccess()`, since Apple hides read-auth status
        /// for a read-only type. Drives the row's "Connected / Not connected".
        /// Steps read is the whole answer: nothing is written to Health.
        ///
        /// `nil` until an answer is known, and a probe that found Health's store
        /// locked leaves it where it was. The row reads "Checking…" while it is
        /// `nil` rather than "Not connected": that would send someone to the Health
        /// app to fix a permission that may well be on. In practice HealthSync's
        /// launch probe pushes an answer in long before this row can be opened, so
        /// `nil` is what a locked device leaves behind, not a loading state anyone
        /// normally sees.
        var stepsAccessible: Bool?
        var locationAllowed = false
        #if DEBUG
        var debugWeather = DebugWeatherSettings.load()

        var debugWeatherEnabled: Bool { debugWeather.isEnabled ?? locationAllowed }
        #endif
        var notificationsAuthorized: Bool
        /// Whether the ambient soundscape plays: the shared `.soundEnabled` key,
        /// which the tank reads. This switch is the only place it is flipped.
        @Shared var soundEnabled: Bool
        /// Whether the diving buddy reads its lines aloud: the shared `.diverVoiceEnabled` key,
        /// which every place the buddy talks reads. Flipped here and by the buddy's own offer.
        @Shared var diverVoiceEnabled: Bool
        /// Whether the active tank draws the weather sky. Shared with the tank through the
        /// `.weatherEnabled` key, which gates its `showsSky` and stops it reading location.
        @Shared var weatherEnabled: Bool
        var isCheckingWeatherAuthorization = false
        var isCheckingNotificationAuthorization = false
        /// A tap on the Apple Health row is waiting on HealthKit: whether the sheet would
        /// show, then the sheet itself. Holds off a second tap meanwhile.
        var isCheckingHealthAuthorization = false
        @Presents var weatherLocationAlert: AlertState<Action.WeatherLocationAlert>?
        @Presents var weatherJourneyAlert: AlertState<Action.WeatherJourneyAlert>?
        /// The app-wide Light/Dark override. `.system` (the default) follows the
        /// device Appearance; `.light` / `.dark` force a scheme. Shared through
        /// the `.appearanceMode` key so the write here reaches `RootFeature`,
        /// which applies it via `.preferredColorScheme` at the window root.
        @Shared var appearanceMode: AppearanceMode
        /// What the home-screen widget draws, read for the widgets at the top of the screen
        /// (`SettingsWidgetsSection`): the running tank, its steps and today's walk. Read and
        /// never written here.
        ///
        /// The three slices `WatchSyncFeature` builds the widget's own snapshot from, so the
        /// widgets here and the one on the Home Screen cannot disagree. Observed, so a step
        /// delivery, a stage-up, a rename or a finished tank reaches them while Settings is on
        /// screen.
        @SharedReader(.currentTank) var currentTank: Tank?
        @SharedReader(.currentLifetimeSteps) var currentLifetimeSteps: Int
        @SharedReader(.dailyWalk) var dailyWalk: DailyWalk?
        @Presents var onboarding: OnboardingFeature.State?
        /// The feedback sheet (bug report / idea → support email), or `nil`.
        @Presents var feedback: FeedbackFeature.State?
        /// The walk-reminders schedule, opened from its row - the schedule's only door.
        @Presents var walkReminders: WalkRemindersFeature.State?
        /// The reminders schedule, read for the row's count. The App Group file the sheet
        /// writes, through a second `Shared` on the same key, so an edit in the sheet lands
        /// on the row without a delegate to carry it.
        @SharedReader var reminderSchedule: [WalkReminder]
        var widgetGuidePresented: Bool
        /// Whether the Health access guide (`HealthAccessGuideSheet`) is up: how to turn on
        /// Steps for Pixfin in iOS Settings, from the Apple Health row while steps cannot be
        /// read.
        var healthAccessGuidePresented = false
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
            diverVoiceEnabled: Shared<Bool> = Shared(wrappedValue: false, .diverVoiceEnabled),
            weatherEnabled: Shared<Bool> = Shared(wrappedValue: true, .weatherEnabled),
            appearanceMode: Shared<AppearanceMode> = Shared(wrappedValue: .system, .appearanceMode),
            reminderSchedule: SharedReader<[WalkReminder]> = SharedReader(
                wrappedValue: [],
                .fileStorage(URL.walkReminders)
            )
        ) {
            self._soundEnabled = soundEnabled
            self._diverVoiceEnabled = diverVoiceEnabled
            self._reminderSchedule = reminderSchedule
            self.walkReminders = nil
            self._weatherEnabled = weatherEnabled
            self._appearanceMode = appearanceMode
            self.stepsAccessible = nil
            self.notificationsAuthorized = false
            self.onboarding = nil
            self.feedback = nil
            self.widgetGuidePresented = false
            self.legalDocument = nil
            self.websitePresented = false
            self.whatsNewPresented = false
            self.whatsNewSeenUpTo = ""
        }

        /// Whether the running tank's journey brings its own weather, which keeps the
        /// weather switch off and answers a tap on it with an alert.
        var isWeatherBlockedByJourney: Bool {
            currentTank?.blocksWeather == true
        }

        /// What the weather switch draws. The flag can be on under a tank that blocks
        /// weather (one restored from iCloud, or carried over an update), and the sky
        /// stays off there, so the switch says what the tank is doing.
        var weatherSwitchIsOn: Bool {
            weatherEnabled && !isWeatherBlockedByJourney
        }

        /// Walk reminders that will actually fire - the row's count. Enabled rather than
        /// total: a switched-off reminder does not remind anybody.
        var enabledReminderCount: Int {
            reminderSchedule.lazy.filter(\.isEnabled).count
        }

        /// Whether the changelog has a release the reader has not been shown.
        var hasUnseenChangelog: Bool {
            Changelog.hasUnseen(since: lastSeenChangelogVersion)
        }

        /// Public entry point for the parent to push steps-read access down from
        /// `HealthSyncFeature`.
        ///
        /// Settings still resolves steps access itself on load - that is what
        /// populates the row on a cold open. This keeps the row honest *between*
        /// those loads: HealthSync re-probes every launch and on
        /// a return from the Health app, so a user who fixes the permission and
        /// comes back sees the row change without having to leave Settings and
        /// re-enter it.
        public mutating func reduce(stepsAccessible: Bool) {
            // Always a known answer: HealthSync reports nothing for a probe that found
            // Health's store locked, so this never writes an open question over a real one.
            self.stepsAccessible = stepsAccessible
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
        /// Re-read the permission rows. Sent by the parent on every return to
        /// the foreground: the Health row sends the user to the Health app and the
        /// Notifications row to iOS Settings, and both bring them straight back to
        /// rows whose `.onLoad` fired long before the trip and would otherwise keep
        /// the pre-trip answer. Also sent when the onboarding replay closes, which
        /// can grant both permissions without the app ever leaving the foreground -
        /// see `Delegate.onboardingReplayClosed`. Untracked - nothing new is on screen.
        case refreshStatus
        case locationRowTapped
        case locationRowAuthorizationResolved(LocationAuthorization)
        case statusResolved(stepsAccess: StepsReadAccess, notifications: Bool, location: LocationAuthorization = .denied)
        /// The hard gate shut while this tab was the one on screen. Sent by the parent, which
        /// brings the Tank tab forward because the paywall's cover goes up only over that tab.
        ///
        /// Closes whichever sheet is up, and announces nothing, unlike every other way these
        /// sheets close (`screenReappeared`): the cover is what comes up, so nothing behind the
        /// sheet is revealed. Left to SwiftUI, which closes a sheet itself to make room for the
        /// cover, the binding is written back only after the cover has appeared, and the
        /// announcement that write sets off would stamp `$screen_name` `settings` over the
        /// paywall. A replay closed this way still tells the parent, which re-reads permission
        /// state for every close of it (`Delegate.onboardingReplayClosed`).
        case hardGateShut

        case healthKitRowTapped
        /// Whether Apple's Health sheet would show for Pixfin, read on a row tap.
        case healthKitRowRequestStatusResolved(HealthAuthorizationRequestStatus)
        /// The Health sheet was answered, or could not be shown (`nil`); the steps read after it.
        case healthKitPromptAnswered(StepsReadAccess?)
        /// The guide's Go to Settings: takes it down and opens Pixfin's page in Settings.
        /// `refreshStatus` on the return re-reads the Apple Health row.
        case healthAccessGuideGoToSettingsTapped
        case notificationsRowTapped
        case notificationsRowAuthorizationResolved(NotificationAuthorization)
        /// The system prompt's answer, or `nil` when it could not be shown at all.
        case notificationsPromptAnswered(Bool?)

        /// The screen behind a sheet is showing again, so it announces itself.
        ///
        /// Deferred to its own action rather than emitted on the dismissal directly. The
        /// analytics closure runs before the base reducer, so a parent announcing on a
        /// child's delegate emits *ahead* of the child's own event for that same delegate -
        /// which stamped `onboarding_completed` with `settings` instead of `onboarding`. A
        /// follow-up action always lands after the child is finished.
        case screenReappeared
        /// "How to add" beside the Widgets header at the top of the screen, which opens the
        /// widget how-to.
        case widgetsHowToAddTapped
        /// One of the widgets at the top of the screen tapped. It opens the how-to too, since
        /// nothing inside an app can put a widget on the Home Screen.
        case widgetPreviewTapped(WidgetFamilyKind)
        case replayOnboardingRowTapped
        case feedbackRowTapped
        /// The Walk reminders row: presents the reminders schedule.
        case walkRemindersRowTapped

        case whatsNewRowTapped
        case websiteRowTapped
        case websiteShareTapped
        case privacyTapped
        case termsTapped
        case writeReviewRowTapped

        case soundToggled
        /// Pixfin's voice switch, in the Sound section.
        case voiceToggled
        case weatherToggled
        case weatherEnableAuthorizationResolved(LocationAuthorization)
        /// The system prompt's answer, or `nil` when it could not be shown at all.
        case weatherLocationPromptAnswered(LocationAuthorization?)
        case weatherLocationAlert(PresentationAction<WeatherLocationAlert>)
        case weatherJourneyAlert(PresentationAction<WeatherJourneyAlert>)
        case appearanceModeSelected(AppearanceMode)
        case languageRowTapped

        @CasePathable
        public enum WeatherJourneyAlert: Equatable, Sendable {
            case ok
        }

        @CasePathable
        public enum WeatherLocationAlert: Equatable, Sendable {
            case openSettings
            case cancel
        }

        case onboarding(PresentationAction<OnboardingFeature.Action>)
        case feedback(PresentationAction<FeedbackFeature.Action>)
        case walkReminders(PresentationAction<WalkRemindersFeature.Action>)

        #if DEBUG
        /// The DEBUG section's tank rows (`SettingsDebugSection`). Each is handed to the app
        /// root as a request, since the tank and its step count belong to features Settings
        /// cannot reach. Untracked: they exist only in development builds.
        case debugResetTankTapped
        case debugAddStepsTapped
        case debugFinishTankTapped
        case debugJourneySelected(String)
        case debugCreatureSelected(String)
        case debugWeatherEnabledChanged(Bool)
        case debugWeatherTimeSelected(TankForecast.Daylight)
        case debugWeatherConditionSelected(SkyCondition)
        /// Clears the Keychain's record that a tank was started (`firstTankStarted`), which
        /// outlives deleting the app. Tap it before deleting a development build, or the
        /// reinstall finds the free first tank spent.
        case debugForgetFirstTankTapped
        #endif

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
        /// For that same person the tank's prompt and the Progress tab's open the Health app,
        /// which has no Pixfin entry to toggle until the app has asked once; the replay and the
        /// Health row here are the two ways to Apple's sheet.
        ///
        /// Reported on every close rather than only on a completed tour with a grant in
        /// it: the tour can be closed from the notifications page after granting Health,
        /// and a re-read that finds nothing new costs one read and changes nothing.
        case onboardingReplayClosed

        /// The Apple Health row put up Apple's Health sheet, and it has been answered. Like
        /// the replay's, that sheet is presented over the app, so no return from the
        /// background follows to re-read access and arm the step observer: the parent does.
        case healthAccessRequested

        /// Weather was switched on, location allowed, so the tank fetches a forecast now
        /// rather than at the next return from the background.
        case weatherTurnedOn

        #if DEBUG
        /// Development builds only: put the running tank back to its first day - the same
        /// creature, with no steps and not complete.
        case debugResetTankRequested
        /// Development builds only: deliver this many more steps to the running tank, the
        /// way a HealthKit update would.
        case debugAddStepsRequested(Int)
        /// Development builds only: walk the running tank to the end of its step budget,
        /// which completes it.
        case debugFinishTankRequested
        /// Select any journey, replacing the creature when its biome changes.
        case debugJourneyRequested(String)
        /// Replace the creature and reset the tank to its first day and stage.
        case debugCreatureRequested(String)
        /// Refresh the active tank after changing a local weather preview choice.
        case debugWeatherChanged
        #endif
    }

    @Dependency(\.locationService)      var locationService
    @Dependency(\.healthKitService)     var healthKitService
    @Dependency(\.notificationsService) var notificationsService
    @Dependency(\.openURL)              var openURL
    @Dependency(\.sharingService)       var sharingService

    /// What a closed onboarding replay owes, whichever route closed it.
    ///
    /// Concatenated, so the screen is announced before the parent hears of the close: the
    /// re-probe that follows can report a changed permission, and that event should be
    /// stamped `settings`, which is what is on screen, rather than `onboarding`.
    /// Location is off in a way only iOS Settings can change: declined before, restricted, or
    /// Location Services off for the whole device.
    static var weatherLocationAlertState: AlertState<Action.WeatherLocationAlert> {
        AlertState {
            TextState("Settings.Weather.LocationAlert.Title", bundle: .module)
        } actions: {
            ButtonState(role: .cancel, action: .cancel) {
                TextState("Settings.Weather.LocationAlert.Cancel", bundle: .module)
            }
            ButtonState(action: .openSettings) {
                TextState("Settings.Weather.LocationAlert.Settings", bundle: .module)
            }
        } message: {
            TextState("Settings.Weather.LocationAlert.Message", bundle: .module)
        }
    }

    /// Weather was tapped on while River Storm runs. It names that journey rather than
    /// reading the running one because River Storm is the only journey that blocks weather.
    static var weatherJourneyAlertState: AlertState<Action.WeatherJourneyAlert> {
        AlertState {
            TextState("Settings.Weather.JourneyAlert.Title", bundle: .module)
        } actions: {
            ButtonState(role: .cancel, action: .ok) {
                ErrorAlert.okTitle
            }
        } message: {
            TextState("Settings.Weather.JourneyAlert.Message", bundle: .module)
        }
    }

    private func openSystemSettings() -> Effect<Action> {
        .run { [openURL] _ in
            guard let url = URL(string: Self.systemSettingsURLString) else { return }
            _ = await openURL(url)
        }
    }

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

            case .onLoad, .refreshStatus:
                #if DEBUG
                state.debugWeather = DebugWeatherSettings.load()
                #endif
                let status: Effect<Action> = .run { [healthKitService, notificationsService, locationService] send in
                    async let steps = healthKitService.stepsReadAccess()
                    async let notifications = notificationsService.isAuthorized()
                    async let location = locationService.authorizationStatus()
                    await send(.statusResolved(stepsAccess: steps, notifications: notifications, location: location))
                }
                // The reminders sheet's denied card sends the user to iOS Settings and back to a
                // sheet that loaded once, so a return re-reads its permission too. Guarded on
                // presence: a presented action sent to a nil child is a runtime warning.
                guard case .refreshStatus = action, state.walkReminders != nil else { return status }
                return .merge(status, .send(.walkReminders(.presented(.refreshAuthStatus))))

            case .locationRowTapped:
                guard !state.isCheckingWeatherAuthorization else { return .none }
                state.isCheckingWeatherAuthorization = true
                return .run { [locationService] send in
                    await send(.locationRowAuthorizationResolved(await locationService.authorizationStatus()))
                }

            case let .locationRowAuthorizationResolved(authorization):
                guard state.isCheckingWeatherAuthorization else { return .none }
                // Never asked, iOS lists no Location row for the app, so the prompt is the way in.
                // Its answer lands where the weather switch's does: location is only ever for
                // weather, and the switch was only off for want of it, so a grant turns it on.
                if authorization == .notDetermined {
                    return .run { [locationService] send in
                        let answer = try? await locationService.requestWhenInUseAuthorization()
                        await send(.weatherLocationPromptAnswered(answer))
                    }
                }
                state.isCheckingWeatherAuthorization = false
                return openSystemSettings()

            case .weatherLocationAlert(.presented(.openSettings)):
                state.weatherLocationAlert = nil
                return openSystemSettings()

            case let .statusResolved(stepsAccess, notifications, location):
                state.locationAllowed = location == .allowed
                if !state.locationAllowed {
                    state.$weatherEnabled.withLock { $0 = false }
                }
                switch stepsAccess {
                case .readable:    state.stepsAccessible = true
                case .notReadable: state.stepsAccessible = false
                // Health's store was locked, so the read said nothing about the
                // permission. The Health row keeps what it last knew - "Checking…"
                // if that is nothing - rather than turning a locked device into "Not
                // connected". The notifications row is a status read, not a read of
                // the store, so it is right either way and still updates.
                case .unknown:     break
                }
                state.notificationsAuthorized = notifications
                return .none

            case .healthKitRowTapped:
                guard !state.isCheckingHealthAuthorization else { return .none }
                state.isCheckingHealthAuthorization = true
                return .run { [healthKitService] send in
                    await send(.healthKitRowRequestStatusResolved(await healthKitService.requestStatusForAuthorization()))
                }

            case let .healthKitRowRequestStatusResolved(status):
                guard state.isCheckingHealthAuthorization else { return .none }
                // Never asked - somebody who swiped past the tour's Health page, or an install
                // from before it asked - Health lists no Pixfin entry to turn on and Settings
                // has no switch, so Apple's sheet is the only way in, as the Notifications and
                // Location rows put up theirs.
                if status == .shouldRequest {
                    return .run { [healthKitService] send in
                        guard (try? await healthKitService.requestAuthorization()) != nil else {
                            await send(.healthKitPromptAnswered(nil))
                            return
                        }
                        await send(.healthKitPromptAnswered(await healthKitService.stepsReadAccess()))
                    }
                }
                state.isCheckingHealthAuthorization = false
                // Already asked: with steps known to be unreadable, the Health access
                // guide - the switch is six taps into iOS Settings, and the guide shows
                // each one before sending the user there. Otherwise the Health app, as it
                // always has - where a connected user manages what Pixfin reads, and
                // where an unknown answer (a locked store) is best checked.
                if state.stepsAccessible == false {
                    state.healthAccessGuidePresented = true
                    return .none
                }
                return .run { [openURL] _ in
                    guard let url = URL(string: "x-apple-health://") else { return }
                    _ = await openURL(url)
                }

            case let .healthKitPromptAnswered(access):
                guard state.isCheckingHealthAuthorization else { return .none }
                state.isCheckingHealthAuthorization = false
                // A sheet that could not be shown leaves the row as it was: nothing was decided.
                guard let access else { return .none }
                switch access {
                case .readable:    state.stepsAccessible = true
                case .notReadable: state.stepsAccessible = false
                case .unknown:     break
                }
                return .send(.delegate(.healthAccessRequested))

            case .healthAccessGuideGoToSettingsTapped:
                state.healthAccessGuidePresented = false
                return .run { [openURL] _ in
                    guard let url = await HealthAccessGuideSheet.settingsURL else { return }
                    _ = await openURL(url)
                }

            case .notificationsRowTapped:
                guard !state.isCheckingNotificationAuthorization else { return .none }
                state.isCheckingNotificationAuthorization = true
                return .run { [notificationsService] send in
                    await send(.notificationsRowAuthorizationResolved(await notificationsService.authorizationStatus()))
                }

            case let .notificationsRowAuthorizationResolved(authorization):
                guard state.isCheckingNotificationAuthorization else { return .none }
                // Never asked, Pixfin's page in iOS Settings has no Notifications row to turn on,
                // so the prompt is the way in. Once asked, iOS will not show it again.
                if authorization == .notDetermined {
                    return .run { [notificationsService] send in
                        let granted = try? await notificationsService.requestAuthorization()
                        await send(.notificationsPromptAnswered(granted))
                    }
                }
                state.isCheckingNotificationAuthorization = false
                return openSystemSettings()

            case let .notificationsPromptAnswered(granted):
                guard state.isCheckingNotificationAuthorization else { return .none }
                state.isCheckingNotificationAuthorization = false
                state.notificationsAuthorized = granted == true
                // A prompt that could not be shown still owes the tap somewhere to go.
                return granted == nil ? openSystemSettings() : .none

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

            case .widgetsHowToAddTapped, .widgetPreviewTapped:
                // The one how-to, from either door: "How to add" or a widget.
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

            case .walkRemindersRowTapped:
                // Today's walk and the running tank's creature, read from the slices the tank
                // writes, so a reminder added here says what the tank's would. The schedule and
                // the goal are the sheet's own file-storage defaults, the same stores the tank
                // and the launch re-queue read.
                @Dependency(\.date.now) var now
                let walk = state.dailyWalk.flatMap { $0.day == DayKey(now) ? $0 : nil }
                state.walkReminders = WalkRemindersFeature.State(
                    dailyWalk: walk,
                    companion: WalkReminderCompanion(
                        tank: state.currentTank,
                        lifetimeSteps: state.currentLifetimeSteps
                    )
                )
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

            case .voiceToggled:
                state.$diverVoiceEnabled.withLock { $0.toggle() }
                return .none

            case .weatherToggled:
                if state.isWeatherBlockedByJourney {
                    state.weatherJourneyAlert = Self.weatherJourneyAlertState
                    return .none
                }
                if state.weatherEnabled {
                    state.$weatherEnabled.withLock { $0 = false }
                    return .none
                }
                guard !state.isCheckingWeatherAuthorization else { return .none }
                state.isCheckingWeatherAuthorization = true
                return .run { [locationService] send in
                    await send(.weatherEnableAuthorizationResolved(await locationService.authorizationStatus()))
                }

            case let .weatherEnableAuthorizationResolved(authorization):
                guard state.isCheckingWeatherAuthorization else { return .none }
                if authorization == .notDetermined {
                    // Never asked, which is everybody updating from before the tour had a
                    // weather page. iOS lists no Location row for an app that has never asked,
                    // so sending them to Settings would be a dead end: the system prompt is the
                    // only way in. The switch stays disabled until it is answered.
                    return .run { [locationService] send in
                        let answer = try? await locationService.requestWhenInUseAuthorization()
                        await send(.weatherLocationPromptAnswered(answer))
                    }
                }
                state.isCheckingWeatherAuthorization = false
                let allowed = authorization == .allowed
                state.locationAllowed = allowed
                state.$weatherEnabled.withLock { $0 = allowed }
                guard !state.locationAllowed else { return .send(.delegate(.weatherTurnedOn)) }
                state.weatherLocationAlert = Self.weatherLocationAlertState
                return .none

            case let .weatherLocationPromptAnswered(answer):
                guard state.isCheckingWeatherAuthorization else { return .none }
                state.isCheckingWeatherAuthorization = false
                let allowed = answer == .allowed
                state.locationAllowed = allowed
                // The Location row can ask while River Storm runs. The answer is still
                // location's, but it decides nothing about weather until that tank is done.
                if !state.isWeatherBlockedByJourney {
                    state.$weatherEnabled.withLock { $0 = allowed }
                    if allowed { return .send(.delegate(.weatherTurnedOn)) }
                }
                // Somebody who just tapped Don't Allow has answered, so the switch simply stays
                // off. The alert is for a prompt that could not be shown (Location Services off
                // for the whole device), where they have been told nothing yet.
                if answer == nil { state.weatherLocationAlert = Self.weatherLocationAlertState }
                return .none

            case .weatherLocationAlert:
                state.weatherLocationAlert = nil
                return .none

            case .weatherJourneyAlert:
                state.weatherJourneyAlert = nil
                return .none

            case let .appearanceModeSelected(mode):
                // Writing the shared slice is the whole effect — `RootFeature`
                // reads the same `.appearanceMode` key and re-applies
                // `.preferredColorScheme` at the window root, so the app-wide
                // scheme switches live with no further wiring here.
                state.$appearanceMode.withLock { $0 = mode }
                return .none

            // The interactive swipe: `ifLet` has already nil'd the presentation, so there is
            // nothing to clear - only the announcement is owed.
            case .feedback(.dismiss):
                return .send(.screenReappeared)

            case .walkReminders(.dismiss):
                return .send(.screenReappeared)

            // The replay's own swipe owes the announcement too, and the parent its close as
            // well: a permission granted inside the tour is just as live however the sheet went.
            case .onboarding(.dismiss):
                return Self.onboardingReplayClosed()

            // Every sheet down, and no announcement - see the action. Closed here, rather than
            // by the parent writing to this state, so the `ifLet`s below see the presentations
            // go and cancel whatever was running in them.
            case .hardGateShut:
                let closesReplay = state.onboarding != nil
                state.onboarding = nil
                state.feedback = nil
                state.walkReminders = nil
                state.widgetGuidePresented = false
                state.healthAccessGuidePresented = false
                state.weatherLocationAlert = nil
                state.weatherJourneyAlert = nil
                state.isCheckingWeatherAuthorization = false
                state.isCheckingNotificationAuthorization = false
                state.isCheckingHealthAuthorization = false
                return closesReplay ? .send(.delegate(.onboardingReplayClosed)) : .none

            case .screenReappeared, .tabReappeared:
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

            case .walkReminders(.presented(.delegate(.dismissed))):
                state.walkReminders = nil
                return .send(.screenReappeared)

            case .walkReminders:
                return .none

            #if DEBUG
            case .debugForgetFirstTankTapped:
                @Shared(.firstTankStarted) var firstTankStarted: Bool
                $firstTankStarted.withLock { $0 = false }
                return .none

            case .debugResetTankTapped:
                return .send(.delegate(.debugResetTankRequested))

            case .debugAddStepsTapped:
                return .send(.delegate(.debugAddStepsRequested(Self.debugStepsPerTap)))

            case .debugFinishTankTapped:
                return .send(.delegate(.debugFinishTankRequested))

            case let .debugJourneySelected(id):
                return .send(.delegate(.debugJourneyRequested(id)))

            case let .debugCreatureSelected(id):
                return .send(.delegate(.debugCreatureRequested(id)))

            case let .debugWeatherEnabledChanged(enabled):
                state.debugWeather.isEnabled = enabled
                state.debugWeather.save()
                return .send(.delegate(.debugWeatherChanged))

            case let .debugWeatherTimeSelected(daylight):
                state.debugWeather.daylight = daylight
                state.debugWeather.save()
                return .send(.delegate(.debugWeatherChanged))

            case let .debugWeatherConditionSelected(condition):
                state.debugWeather.condition = condition
                state.debugWeather.save()
                return .send(.delegate(.debugWeatherChanged))
            #endif

            case .delegate:
                return .none
            }
        }
        .ifLet(\.$onboarding, action: \.onboarding) { OnboardingFeature() }
        .ifLet(\.$feedback, action: \.feedback) { FeedbackFeature() }
        .ifLet(\.$walkReminders, action: \.walkReminders) { WalkRemindersFeature() }
        .ifLet(\.$weatherLocationAlert, action: \.weatherLocationAlert)
        .ifLet(\.$weatherJourneyAlert, action: \.weatherJourneyAlert)
        .analytics(Self.mapAnalytics)
    }

    /// What each action reports. A static function rather than an inline closure: the body's
    /// result-builder chain is type-checked as one expression, and with this switch inline it
    /// grew past what the compiler would check in reasonable time.
    static func mapAnalytics(state: State, action: Action) -> [AnalyticsCommand] {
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

        case .healthKitRowTapped:
            guard !state.isCheckingHealthAuthorization else { return [] }
            // `granted` reports steps access - the one thing Pixfin asks Health
            // for. Absent rather than `false` while the answer is unknown:
            // the row said "Checking…", and reporting a denial nobody saw would
            // count a tap made over an open question as a tap to fix access.
            var properties: [AnalyticsParameterId: AnalyticsValue] = [:]
            if let granted = state.stepsAccessible {
                properties[.granted] = .bool(granted)
            }
            return [.track(.init(id: .settingsHealthKitTapped, properties: properties))]

        case .healthAccessGuideGoToSettingsTapped:
            return [.track(.init(id: .settingsHealthGuideSettingsTapped))]

        case let .healthKitPromptAnswered(access):
            // Whether steps read after Apple's sheet: the only answer Health gives for a
            // read-only type. Nothing when the sheet could not be shown, or the store was
            // locked - neither says anything about the reader's choice.
            guard state.isCheckingHealthAuthorization, let access, access != .unknown else { return [] }
            return [.track(.init(
                id: .settingsHealthKitResolved,
                properties: [.granted: .bool(access == .readable)]
            ))]

        case .locationRowTapped:
            guard !state.isCheckingWeatherAuthorization else { return [] }
            return [.track(.init(id: .settingsLocationTapped, properties: [.granted: .bool(state.locationAllowed)]))]

        case .notificationsRowTapped:
            guard !state.isCheckingNotificationAuthorization else { return [] }
            return [.track(.init(
                id: .settingsNotificationsTapped,
                properties: [.granted: .bool(state.notificationsAuthorized)]
            ))]

        case let .notificationsPromptAnswered(granted):
            guard state.isCheckingNotificationAuthorization else { return [] }
            return [.track(.init(
                id: .settingsNotificationsResolved,
                properties: [.granted: .bool(granted == true)]
            ))]


        // The feedback sheet's outcome on the gesture path, for the same reason. The
        // third sheet this body presents, the onboarding replay, needs no twin: it has
        // no dismissal event at all.
        case .feedback(.dismiss):
            return [FeedbackFeature.dismissedCommand()]

        // The reminders sheet's swipe-down is absorbed by the `ifLet` and never reaches
        // its own reducer, so its dismissal event is reported from here; a close button
        // is reported by the sheet itself.
        case .walkReminders(.dismiss):
            guard let reminders = state.walkReminders else { return [] }
            return [WalkRemindersFeature.dismissedCommand(state: reminders)]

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

        case .widgetsHowToAddTapped:
            return [.track(.init(id: .settingsWidgetsHowToAddTapped))]

        case let .widgetPreviewTapped(family):
            return [.track(.init(
                id: .settingsWidgetPreviewTapped,
                properties: [.family: .string(family.rawValue)]
            ))]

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

        case .voiceToggled:
            // The state the tap results in, as for the sound switch.
            return [.track(.init(
                id: .settingsVoiceToggled,
                properties: [.enabled: .bool(!state.diverVoiceEnabled)]
            ))]

        case .weatherToggled:
            if let tank = state.currentTank, tank.blocksWeather {
                return [.track(.init(
                    id: .settingsWeatherBlockedByJourney,
                    properties: [.journeyId: .string(tank.journeyID)]
                ))]
            }
            // Turning on is reported only after the permission check succeeds.
            guard state.weatherEnabled else { return [] }
            return [.track(.init(
                id: .settingsWeatherToggled,
                properties: [.enabled: .bool(false)]
            ))]

        case .weatherEnableAuthorizationResolved(.allowed):
            guard state.isCheckingWeatherAuthorization else { return [] }
            return [.track(.init(
                id: .settingsWeatherToggled,
                properties: [.enabled: .bool(true)]
            ))]

        case let .weatherLocationPromptAnswered(answer):
            guard state.isCheckingWeatherAuthorization else { return [] }
            let granted = answer == .allowed
            var commands: [AnalyticsCommand] = [.track(.init(
                id: .settingsWeatherLocationResolved,
                properties: [.granted: .bool(granted)]
            ))]
            if granted, !state.isWeatherBlockedByJourney {
                commands.append(.track(.init(
                    id: .settingsWeatherToggled,
                    properties: [.enabled: .bool(true)]
                )))
            }
            return commands

        case .replayOnboardingRowTapped:
            return [.track(.init(id: .settingsReplayOnboardingTapped))]

        case .feedbackRowTapped:
            return [.track(.init(id: .settingsFeedbackTapped))]

        case .walkRemindersRowTapped:
            return [.track(.init(
                id: .settingsWalkRemindersTapped,
                properties: [.enabledCount: .int(state.enabledReminderCount)]
            ))]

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

#if DEBUG
extension SettingsFeature {

    /// How many steps the DEBUG section's add-steps row delivers per tap. Its label reads
    /// this too, so the two cannot disagree.
    static let debugStepsPerTap = 5_000
}
#endif

// MARK: - View

public struct SettingsView: View {

    @Bindable var store: StoreOf<SettingsFeature>

    public init(store: StoreOf<SettingsFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                #if DEBUG
                // The last section, and outside `SettingsScreenContent` on purpose: that view is
                // what the snapshot suites render, and every test builds in DEBUG, so inside it
                // this section would sit at the foot of every Settings baseline.
                VStack(spacing: 0) {
                    SettingsScreenContent(store: store)
                    // No top padding: the content above already ends on its own 24 pt, which
                    // is the gap between any two sections.
                    SettingsDebugSection(store: store)
                        .padding(.horizontal, SettingsScreenContent.horizontalMargin)
                        .padding(.bottom, 24)
                }
                #else
                SettingsScreenContent(store: store)
                #endif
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
        .alert($store.scope(\.weatherLocationAlert, action: \.weatherLocationAlert))
        .alert($store.scope(\.weatherJourneyAlert, action: \.weatherJourneyAlert))
        .sheet(item: $store.scope(\.onboarding, action: \.onboarding)) { childStore in
            OnboardingView(store: childStore)
        }
        // The tank presents the same sheet once after the purchase the onboarding tour led to,
        // on the places the reader picked there.
        .sheet(isPresented: $store.widgetGuidePresented) {
            WidgetGuideSheet(guide: widgetGuide)
        }
        .sheet(item: $store.scope(\.feedback, action: \.feedback)) { childStore in
            FeedbackView(store: childStore)
        }
        .sheet(item: $store.scope(\.walkReminders, action: \.walkReminders)) { childStore in
            WalkRemindersView(store: childStore)
        }
        // How to turn on Steps in iOS Settings, from the Apple Health row while steps
        // cannot be read.
        .sheet(isPresented: $store.healthAccessGuidePresented) {
            HealthAccessGuideSheet {
                store.send(.healthAccessGuideGoToSettingsTapped)
            }
        }
    }

    /// The how-to the Widgets section opens: both kinds of widget, the Home Screen's and the Lock
    /// Screen's, and on an iPhone the watch app as well. An iPad has no Watch app to install it
    /// from.
    private var widgetGuide: WidgetGuide {
        #if os(iOS)
        return UIDevice.current.userInterfaceIdiom == .pad ? .widgets : .everyPlace
        #else
        return .widgets
        #endif
    }
}

struct SettingsScreenContent: View {

    let store: StoreOf<SettingsFeature>
    /// The day the widgets at the top are drawn for. `nil` in the app, where they keep the
    /// clock; the snapshot tests pin it, so a baseline's day counter never depends on the day
    /// it was recorded.
    var widgetDate: Date? = nil

    /// Between the content and the screen's edges. The widgets at the top scroll out to the
    /// edges through it.
    static let horizontalMargin: CGFloat = 20

    var body: some View {
        // No subscription block. The screen used to open on a Pixfin Premium
        // card with Restore purchases and Redeem a code beneath it; the hard
        // paywall is the one place the app sells or restores, and a
        // subscription is managed in Apple's own settings.
        VStack(spacing: 24) {
            // First, so the reader's tank as their widget draws it is on screen the moment
            // the tab opens, the smallest iPhone's included.
            SettingsWidgetsSection(
                tank: store.currentTank,
                currentLifetimeSteps: store.currentLifetimeSteps,
                dailyWalk: store.dailyWalk,
                pinnedDate: widgetDate,
                onHowToAdd: { store.send(.widgetsHowToAddTapped) },
                onWidgetTapped: { store.send(.widgetPreviewTapped($0)) }
            )
            permissionsSection
            remindersSection
            appearanceSection
            soundSection
            helpSection
            aboutSection
        }
        .padding(.horizontal, Self.horizontalMargin)
        .padding(.vertical, 24)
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
                    if stepsAccessible {
                        Text("Settings.Permissions.HealthKit.Connected", bundle: .module)
                            .font(.subheadline)
                            .foregroundStyle(.green)
                    } else {
                        Text("Settings.Permissions.HealthKit.NotConnected", bundle: .module)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    // Steps access isn't known - Health's data couldn't be read when
                    // last asked. Neither answer is true yet, so say neither.
                    Text("Settings.Permissions.HealthKit.Checking", bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier(AccessibilityID.Settings.healthKitRow)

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

            SettingsRow(
                icon: "location.fill",
                titleKey: "Settings.Permissions.Location.Title",
                onTap: { store.send(.locationRowTapped) }
            ) {
                Text(store.locationAllowed ? "Settings.Permissions.Location.Allowed" : "Settings.Permissions.Location.NotAllowed", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(store.locationAllowed ? .green : .secondary)
            }
            .accessibilityIdentifier(AccessibilityID.Settings.locationRow)
        }
    }

    // MARK: Reminders

    /// The walk reminders' only door: the schedule, with the number switched on beside it,
    /// or "Off" with none.
    private var remindersSection: some View {
        SettingsSection(headerKey: "Settings.Section.Reminders") {
            SettingsRow(
                icon: "figure.walk",
                titleKey: "Settings.Reminders.Row.Title",
                onTap: { store.send(.walkRemindersRowTapped) }
            ) {
                Group {
                    if store.enabledReminderCount > 0 {
                        Text(store.enabledReminderCount.formatted())
                    } else {
                        Text("Settings.Reminders.Row.Off", bundle: .module)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            .accessibilityIdentifier(AccessibilityID.Settings.walkRemindersRow)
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

            SettingsToggleRow(
                icon: "cloud.sun.fill",
                titleKey: "Settings.Weather.Row.Title",
                isOn: store.weatherSwitchIsOn,
                onToggle: { store.send(.weatherToggled) }
            )
            .accessibilityIdentifier(AccessibilityID.Settings.weatherToggle)
            .disabled(store.isCheckingWeatherAuthorization)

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

            // Pixfin reading its lines aloud, beside the water's sound it plays with.
            SettingsToggleRow(
                icon: store.diverVoiceEnabled ? "waveform" : "waveform.slash",
                titleKey: "Settings.Voice.Row.Title",
                isOn: store.diverVoiceEnabled,
                onToggle: { store.send(.voiceToggled) }
            )
            .accessibilityIdentifier(AccessibilityID.Settings.voiceToggle)
        }
    }

    // MARK: Help

    private var helpSection: some View {
        // No "How to add a widget" row: the Widgets section at the top opens that how-to, from
        // "How to add" and from its widgets, and a row down here opened the same sheet again.
        SettingsSection(headerKey: "Settings.Section.Help") {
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

    let header: Text
    @ViewBuilder var content: () -> Content

    init(headerKey: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) {
        self.init(header: Text(headerKey, bundle: .module), content: content)
    }

    /// For a header that is not a catalog string: the DEBUG section's, which never ships and so
    /// is never translated.
    init(header: Text, @ViewBuilder content: @escaping () -> Content) {
        self.header = header
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsSectionHeader(text: header)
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

/// A section's header: small, uppercase and secondary, and a heading to VoiceOver. Its own view
/// for the Widgets section, whose header has "How to add" beside it and no card under it.
struct SettingsSectionHeader: View {

    let text: Text

    var body: some View {
        text
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .accessibilityAddTraits(.isHeader)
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
    /// against the ~202pt of text space a row has on an iPhone, on the
    /// subscription row this screen used to carry: of its five titles only
    /// German's "Pixfin-Abo" fit beside its own longest status, and on the
    /// Spanish row *no* sensible title survived "Suscripción activa" — not even
    /// "Plan Pixfin". Shortening the copy would have to be repeated per
    /// language and would still break on whichever status is longest.
    ///
    /// Wrapping costs row height in the long locales and loses no text.
    func settingsRowTitleWraps() -> some View {
        fixedSize(horizontal: false, vertical: true)
    }
}

struct SettingsRow<Trailing: View>: View {

    let icon: String
    let title: Text
    /// When `false`, the row drops its chevron and blocks taps so the
    /// content reads as a read-only status row, for a state with nothing to
    /// act on. Same visual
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
        self.init(
            icon: icon,
            title: Text(titleKey, bundle: .module),
            isInteractive: isInteractive,
            onTap: onTap,
            trailing: trailing
        )
    }

    /// For a title that is not a catalog string: the DEBUG section's, which never ships and so
    /// is never translated.
    init(
        icon: String,
        title: Text,
        isInteractive: Bool = true,
        onTap: @escaping () -> Void,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.icon = icon
        self.title = title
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
                title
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

    init(
        icon: String,
        title: Text,
        isInteractive: Bool = true,
        onTap: @escaping () -> Void
    ) {
        self.init(
            icon: icon,
            title: title,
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

#Preview("Settings") {
    SettingsView(
        store: Store(initialState: SettingsFeature.State()) {
            SettingsFeature()
        }
    )
}
