import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import Sharing
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The walk-reminder schedule: times of day at which Pixfin sends a push notification
/// reminding the user to take today's walk.
///
/// **These were water reminders**, and the sheet and its schedule file are the same ones -
/// what changed is what the notification says. Water stopped counting
/// toward anything when the tank became steps-only, which left the one habit prompt the app
/// sends nudging a habit the app no longer rewards. A walk reminder delivers the day's goal
/// at the moment the user can act on it.
///
/// **Each reminder speaks for the companion and states the day's goal, and its words are fixed
/// when it is queued.** "Time for a walk with Sunny" over "Today's goal is 4,800 steps. Sunny
/// reaches the next stage by Thursday.", with the creature's picture attached. They are queued as
/// a rolling window of dated reminders rather than one repeating each (`WalkReminderPlan`), so a
/// day's can say what is true that day and today's can be left out once its goal is met. The
/// tank re-queues them whenever a reading of the walk changes what they would say, and launch
/// lays the window out again every time.
///
/// **A scheduled notification is not the one the app removed.** The tank-completion push
/// could only fire from a process iOS had to relaunch in the background, and never reliably
/// did. These are queued ahead of time and owned by the notification daemon once `add()`
/// returns, so they fire whether or not the app is running.
@Reducer
public struct WalkRemindersFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        @Shared public var reminders: [WalkReminder]
        /// The day's walking goal the tank last worked out, `0` before it has one. Read
        /// only to put it in the text of the reminders this sheet queues.
        @Shared public var dailyWalkGoal: Int
        /// Today's walk and the creature the reminders speak for, as the tank had them when it
        /// opened the sheet - what the reminders this sheet queues say. `nil` when the sheet
        /// is opened with no running tank, or in a test that does not care.
        var dailyWalk: DailyWalk?
        var companion: WalkReminderCompanion?
        /// Three-valued because the card has two different jobs. `.notDetermined` can
        /// still be asked, so it offers "Allow". `.denied` cannot: once a user has
        /// declined, iOS silently no-ops `requestAuthorization()`, so an "Allow" there is
        /// a button that does nothing forever, and the card routes to iOS Settings
        /// instead - the only place the permission can be turned back on.
        var authorization: NotificationAuthorization
        var isCheckingAuth: Bool
        var isRequestingAuth: Bool
        var errorAlert: ErrorAlert.State

        /// Production callers omit `reminders` and get the App Group fileStorage
        /// backing automatically. Tests inject an in-memory `Shared(value:)` so
        /// each `TestStore` gets isolated state and TCA's expected-state diff
        /// captures the initial value correctly.
        public init(
            reminders: Shared<[WalkReminder]> = Shared(
                wrappedValue: [],
                .fileStorage(URL.walkReminders)
            ),
            dailyWalkGoal: Shared<Int> = Shared(wrappedValue: 0, .dailyWalkGoal),
            dailyWalk: DailyWalk? = nil,
            companion: WalkReminderCompanion? = nil,
            authorization: NotificationAuthorization = .notDetermined,
            isCheckingAuth: Bool = false,
            isRequestingAuth: Bool = false
        ) {
            self._reminders = reminders
            self._dailyWalkGoal = dailyWalkGoal
            self.dailyWalk = dailyWalk
            self.companion = companion
            self.authorization = authorization
            self.isCheckingAuth = isCheckingAuth
            self.isRequestingAuth = isRequestingAuth
            self.errorAlert = ErrorAlert.State()
        }

        var isAuthorized: Bool { authorization == .authorized }
        var enabledCount: Int { reminders.lazy.filter(\.isEnabled).count }
        var showsSoftCapWarning: Bool { reminders.count >= 30 }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case errorAlert(ErrorAlert.Action)
        case onLoad
        case authStatusLoaded(NotificationAuthorization)
        /// Re-read the permission after the app returns to the foreground. The sheet
        /// loads once, and its denied card sends the user to iOS Settings and straight
        /// back to it, so without this a permission switched on there would not show
        /// until the sheet was closed and opened again. Sent by the tank, which carries
        /// the foreground signal and owns the presentation.
        case refreshAuthStatus
        case authStatusRefreshed(NotificationAuthorization)
        case requestAuthTapped
        case authResponse(Result<Bool, Error>)
        /// The denied card's CTA. Opens Pixfin's notification settings, where a
        /// declined permission is turned back on.
        case openSettingsTapped
        case addReminderTapped
        case timeChanged(id: UUID, hour: Int, minute: Int)
        case toggleTapped(id: UUID)
        case deleteSwiped(id: UUID)
        case scheduleSucceeded
        case scheduleFailed
        case closeTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case dismissed
    }

    @Dependency(\.notificationsService) var notificationsService
    @Dependency(\.openURL) var openURL
    @Dependency(\.uuid) var uuid
    @Dependency(\.date.now) var now

    /// The schedule as it stands. Both halves are needed: on their own, a falling
    /// `reminder_count` cannot tell a user who deleted a reminder from one who kept it and
    /// switched it off, and those are opposite signals about whether reminders are working.
    static func scheduleProperties(state: State) -> [AnalyticsParameterId: AnalyticsValue] {
        scheduleProperties(count: state.reminders.count, enabled: state.enabledCount)
    }

    /// The same pair, spelled out - for the three events that *change* the schedule and so
    /// have to report the one they produce rather than the one they were taken against.
    ///
    /// **The analytics closure runs before the base reducer, so the naive read is the
    /// schedule as it was a moment before the action.** That was the shipped behaviour and
    /// it is the kind of correctness nobody can see: a first-ever add reported
    /// `reminder_count: 0`, the only value it could ever have, and deleting a lone reminder
    /// reported `1` - so an add-then-delete pair walked the count *up*, which is backwards
    /// from every reading a dashboard will put on it. It also made the two most common
    /// events the least informative, since post-state on an add is always pre + 1 and
    /// therefore never lost by reporting it.
    ///
    /// The rule that replaces it: **a mutating event reports the schedule it lands on; a
    /// non-mutating one reports the schedule it found.** So `viewed` and `dismissed` bracket
    /// the visit and `added` / `toggled` / `deleted` are the steps between, each stating
    /// where it left things. Nothing here needs a footnote about reducer ordering to read,
    /// which is the whole point - an event that needs a hidden mapping is one that rots.
    ///
    /// `toggled` keeps carrying `enabled` as the state the tap results in, which now agrees
    /// with its `enabled_count` instead of disagreeing with it by one.
    static func scheduleProperties(
        count: Int,
        enabled: Int
    ) -> [AnalyticsParameterId: AnalyticsValue] {
        [
            .reminderCount: .int(count),
            .enabledCount:  .int(enabled),
        ]
    }

    /// The screen's outcome, shared by the close button and the swipe-down so the two
    /// paths can never describe a visit differently. Both read it from pre-base state,
    /// where the sheet is still seated.
    ///
    /// `public` because the swipe-down is absorbed by the `.ifLet` that seats this
    /// screen, which lives in another module: Settings' Walk reminders row presents it
    /// from `SettingsFeature`, so that is where the swipe's event has to be emitted.
    public static func dismissedCommand(state: State) -> AnalyticsCommand {
        .track(.init(
            id: .walkRemindersDismissed,
            properties: scheduleProperties(state: state)
        ))
    }

    /// The denied card's impression, built in one place for the three routes that draw
    /// it. The schedule rides along, as it does on the tap, because the card meets two
    /// different people: one who declined before ever setting a reminder, and one who
    /// had a schedule running and switched notifications off in Settings - whose
    /// reminders have been silently failing since. A count above zero can only be the
    /// second, because Add stays disabled until notifications are allowed, so a
    /// schedule exists only if they once were.
    static func openSettingsViewedCommand(state: State) -> AnalyticsCommand {
        .track(.init(
            id: .walkRemindersOpenSettingsViewed,
            properties: scheduleProperties(state: state)
        ))
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .onLoad:
                state.isCheckingAuth = true
                return .run { [notificationsService] send in
                    await send(.authStatusLoaded(notificationsService.authorizationStatus()))
                }

            case .authStatusLoaded(let status):
                state.isCheckingAuth = false
                state.authorization = status
                return .none

            case .refreshAuthStatus:
                // Both guards stop a read racing an answer that is already on its way. The
                // load's own probe is newer than anything this could add. And the system
                // prompt takes the app inactive and back, so answering it is itself a
                // return to the foreground: its result arrives as `authResponse`, and a
                // read landing first would report the prompt's answer as a change made in
                // Settings.
                guard !state.isCheckingAuth, !state.isRequestingAuth else { return .none }
                return .run { [notificationsService] send in
                    await send(.authStatusRefreshed(notificationsService.authorizationStatus()))
                }

            case .authStatusRefreshed(let status):
                // An unchanged answer is the usual one - the user looked at Settings and
                // left it alone - and costs nothing.
                guard status != state.authorization else { return .none }
                state.authorization = status
                // Turned on in Settings: queue the schedule, exactly as a grant from the
                // prompt does, so the reminders the user already has start firing now
                // rather than on the next launch.
                if status == .authorized {
                    return scheduleEffect(state: state)
                }
                return .none

            case .requestAuthTapped:
                guard !state.isRequestingAuth else { return .none }
                state.isRequestingAuth = true
                return .run { [notificationsService] send in
                    await send(.authResponse(Result {
                        try await notificationsService.requestAuthorization()
                    }))
                }

            case .authResponse(.success(let granted)):
                state.isRequestingAuth = false
                // A decline is final as far as the prompt is concerned: iOS will not show it
                // again, so the card swaps to its Settings route straight away rather than
                // leaving an "Allow" that would now do nothing.
                state.authorization = granted ? .authorized : .denied
                if granted {
                    return scheduleEffect(state: state)
                }
                return .none

            case .authResponse(.failure):
                state.isRequestingAuth = false
                return .send(.errorAlert(.show(
                    title: WalkRemindersFeature.errorTitle,
                    message: WalkRemindersFeature.authFailedMessage
                )))

            case .openSettingsTapped:
                // Nothing to settle here: whatever the user does in Settings comes back
                // through `refreshAuthStatus` when they return to the app.
                return .run { [openURL] _ in
                    guard let url = WalkRemindersFeature.notificationSettingsURL else { return }
                    await openURL(url)
                }

            case .addReminderTapped:
                guard state.isAuthorized else { return .none }
                // Default a new reminder to the current time, not a fixed 09:00 — the user
                // adjusts from "now" far more often. `now` is the testable date dependency.
                let components = Calendar.current.dateComponents([.hour, .minute], from: now)
                let next = WalkReminder(
                    id: uuid(),
                    hour: components.hour ?? 9,
                    minute: components.minute ?? 0,
                    isEnabled: true
                )
                state.$reminders.withLock { $0.append(next) }
                return scheduleEffect(state: state)

            case .timeChanged(let id, let hour, let minute):
                state.$reminders.withLock { reminders in
                    guard let index = reminders.firstIndex(where: { $0.id == id }) else { return }
                    reminders[index].hour = hour
                    reminders[index].minute = minute
                }
                return scheduleEffect(state: state)

            case .toggleTapped(let id):
                state.$reminders.withLock { reminders in
                    guard let index = reminders.firstIndex(where: { $0.id == id }) else { return }
                    reminders[index].isEnabled.toggle()
                }
                return scheduleEffect(state: state)

            case .deleteSwiped(let id):
                state.$reminders.withLock { reminders in
                    reminders.removeAll { $0.id == id }
                }
                return scheduleEffect(state: state)

            case .scheduleSucceeded:
                return .none

            case .scheduleFailed:
                return .send(.errorAlert(.show(
                    title: WalkRemindersFeature.errorTitle,
                    message: WalkRemindersFeature.scheduleFailedMessage
                )))

            case .closeTapped:
                return .send(.delegate(.dismissed))

            case .errorAlert:
                return .none

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            // The impression, carrying the schedule the user arrived with, so this screen
            // stops being one of the few with a bare `$screen` and nothing to segment it by.
            // Paired with the dismissal it makes a visit's effect a subtraction; without it
            // the only way to tell a visit that changed something from one that looked and
            // left was to walk the change events in between, and only when there were any.
            //
            // Deliberately no authorization property: `onLoad` is what STARTS the status
            // probe, so anything read here would be the pre-probe default rather than the
            // answer. `walk_reminders_auth_resolved { granted }` is where that lives, on
            // the same reasoning that keeps steps access off `tank_viewed`.
            case .onLoad:
                return [
                    .screen(.walkReminders),
                    .track(.init(
                        id: .walkRemindersViewed,
                        properties: Self.scheduleProperties(state: state)
                    )),
                ]

            // The denied card's impression, from each of the three ways it comes to be drawn:
            // found on load, produced by declining the prompt, or found on a return from
            // Settings (`authStatusRefreshed` below). `walk_reminders_viewed` cannot count
            // it - that fires before the probe answers - so without this the tap below has
            // no denominator. Counted when the card newly APPEARS, never while it stays up:
            // a trip to Settings that changed nothing returns to the same card.
            case let .authStatusLoaded(status):
                guard status == .denied, state.authorization != .denied else { return [] }
                return [Self.openSettingsViewedCommand(state: state)]

            // Mirrors the reducer's guard exactly: an unchanged answer changes nothing and
            // reports nothing. `granted` is the state the return found, so a user who turned
            // notifications on in Settings reads `true` here and nowhere else - the prompt's
            // own answer is `walk_reminders_auth_resolved`, and the reducer refuses a read
            // that could race it.
            case let .authStatusRefreshed(status):
                guard status != state.authorization else { return [] }
                var properties = Self.scheduleProperties(state: state)
                properties[.granted] = .bool(status == .authorized)
                var commands: [AnalyticsCommand] = [.track(.init(
                    id: .walkRemindersAuthChanged,
                    properties: properties
                ))]
                if status == .denied {
                    commands.append(Self.openSettingsViewedCommand(state: state))
                }
                return commands

            case .requestAuthTapped:
                guard !state.isRequestingAuth else { return [] }
                return [.track(.init(id: .walkRemindersAuthRequested))]

            // A decline puts the denied card up in the same step, so its impression follows
            // the answer that produced it.
            case let .authResponse(.success(granted)):
                var commands: [AnalyticsCommand] = [.track(.init(
                    id: .walkRemindersAuthResolved,
                    properties: [.granted: .bool(granted)]
                ))]
                if !granted, state.authorization != .denied {
                    commands.append(Self.openSettingsViewedCommand(state: state))
                }
                return commands

            case .authResponse(.failure):
                return [.track(.init(id: .walkRemindersAuthFailed))]

            case .openSettingsTapped:
                return [.track(.init(
                    id: .walkRemindersOpenSettingsTapped,
                    properties: Self.scheduleProperties(state: state)
                ))]

            // The schedule the add LANDS ON - so a first-ever add reports 1, not the 0 it
            // reported while these counts were read pre-base. A new reminder is created
            // enabled, so both halves move together; mirroring the base reducer's own
            // `isEnabled: true` is what keeps them honest.
            case .addReminderTapped:
                guard state.isAuthorized else { return [] }
                return [.track(.init(
                    id: .walkRemindersAdded,
                    properties: Self.scheduleProperties(
                        count: state.reminders.count + 1,
                        enabled: state.enabledCount + 1
                    )
                ))]

            // The hour the reminder is being moved TO. What people actually pick is the only
            // evidence there is for what a new reminder should default to, and a bare count
            // of edits cannot carry it. Minute is deliberately left off: it is almost always
            // a rounding of the picker rather than a preference, and it would split one
            // readable distribution into sixty.
            case let .timeChanged(_, hour, _):
                return [.track(.init(
                    id: .walkRemindersTimeChanged,
                    properties: [.hour: .int(hour)]
                ))]

            // `enabled` is the state the tap RESULTS in, so it is the negation of what is
            // read here: this closure runs ahead of the reducer that flips the flag. Same
            // convention as `settings_sound_toggled`, and for the same reason - without it a
            // mute and an unmute are one undifferentiated count, which is exactly the
            // number you would want when asking whether reminders are being abandoned.
            case let .toggleTapped(id):
                guard let reminder = state.reminders.first(where: { $0.id == id }) else { return [] }
                // The schedule counts ride along here for the reason `scheduleProperties`
                // exists at all: they are there to tell a user who DELETED a reminder from one
                // who kept it and switched it off, and this is the event that does the
                // switching off. Carrying them on the other three and not on this one left the
                // pair unable to answer the question it was added for.
                //
                // `enabled_count` is the count the flip LANDS ON, so it agrees with `enabled`
                // rather than disagreeing with it by one. It used to be read pre-base, which
                // put the event's two halves a step out of phase with each other - the flag
                // describing the result and the count describing what came before it.
                // `reminder_count` is untouched by a toggle either way.
                var properties = Self.scheduleProperties(
                    count: state.reminders.count,
                    enabled: state.enabledCount + (reminder.isEnabled ? -1 : 1)
                )
                properties[.enabled] = .bool(!reminder.isEnabled)
                return [.track(.init(id: .walkRemindersToggled, properties: properties))]

            // The schedule the delete LEAVES, so deleting a lone reminder reports the empty
            // one it produces rather than the single one it removed. The guard matches
            // `toggleTapped`'s and is not defensive padding: the base reducer's `removeAll`
            // is a no-op for an id that isn't there, and a delete that removed nothing is
            // not a delete.
            case let .deleteSwiped(id):
                guard let reminder = state.reminders.first(where: { $0.id == id }) else { return [] }
                return [.track(.init(
                    id: .walkRemindersDeleted,
                    properties: Self.scheduleProperties(
                        count: state.reminders.count - 1,
                        enabled: state.enabledCount - (reminder.isEnabled ? 1 : 0)
                    )
                ))]

            // The count is the diagnosis. iOS caps pending notification requests, and this
            // screen warns about it from 30 reminders up - so a failure that arrives with a
            // large schedule behind it is a different bug from one that arrives with three.
            case .scheduleFailed:
                return [.track(.init(
                    id: .walkRemindersScheduleFailed,
                    properties: Self.scheduleProperties(state: state)
                ))]

            // The screen's outcome: what schedule the user leaves with. Read it against
            // `walk_reminders_viewed`, which reports the one they arrived with - the visit's
            // effect is the subtraction of the two.
            //
            // It cannot do that job alone, which an earlier version of this comment claimed
            // it could. A returning user dismisses a non-empty schedule whether or not they
            // touched anything, so on this event by itself only the very first visit of an
            // install was ever separable. A device log on 2026-09-05 has three visits in a
            // row leaving 4, 3 and 5 reminders, none of which reads differently from a visit
            // that changed nothing.
            case .closeTapped:
                return [Self.dismissedCommand(state: state)]

            default:
                return []
            }
        }
    }

    private func scheduleEffect(state: State) -> Effect<Action> {
        .run { [
            reminders = state.reminders,
            goal = state.dailyWalkGoal,
            walk = state.dailyWalk,
            companion = state.companion,
            now,
            notificationsService
        ] send in
            do {
                try await Self.schedule(
                    reminders,
                    goal: goal,
                    walk: walk,
                    companion: companion,
                    now: now,
                    using: notificationsService
                )
                await send(.scheduleSucceeded)
            } catch {
                await send(.scheduleFailed)
            }
        }
    }
}

// MARK: - Localized strings

extension WalkRemindersFeature {

    static let errorTitle = TextState("WalkReminders.Error.Title", bundle: .module)
    static let authFailedMessage = TextState("WalkReminders.Error.AuthFailed", bundle: .module)
    static let scheduleFailedMessage = TextState("WalkReminders.Error.ScheduleFailed", bundle: .module)
    /// Resolved here, in the app's language, and baked into the request.
    ///
    /// `NSString.localizedUserNotificationString(forKey:)` looks like the right
    /// tool — it defers lookup to delivery — but it is actively wrong here: the
    /// delivery-time lookup is performed by iOS's notification daemon against
    /// the **system** language, which ignores Pixfin's per-app Preferred
    /// Language override. Measured directly: scheduling resolved
    /// "水分をとりましょう" and the banner still arrived as "Time to hydrate".
    ///
    /// Resolving here gets the app's language right. Staleness is handled by
    /// rescheduling at launch (`AppLaunch`), which a language change always
    /// triggers because iOS restarts the app.
    public static var notificationTitle: String {
        String(localized: "WalkReminders.Notification.Title", bundle: .module)
    }

    /// The body, stating the day's goal when there is one.
    ///
    /// The number is formatted here, in the app's language, for the reason the title is
    /// resolved here: the text is baked into the request. Without a goal - before the tank
    /// has read a week of steps, or with no step access at all - it says what every step
    /// does instead, which is true whatever the numbers are.
    public static func notificationBody(goal: Int) -> String {
        guard goal > 0 else {
            return String(localized: "WalkReminders.Notification.Body", bundle: .module)
        }
        return String(
            localized: "WalkReminders.Notification.Body.Goal \(goal.formatted())",
            bundle: .module
        )
    }

    /// The title as a `Text`, for a picture of a reminder rather than the reminder itself:
    /// onboarding's reminders page draws one as it lands on the Lock Screen. The same catalog
    /// entries `WalkReminderPlan.title(companion:)` resolves, so the picture cannot say something
    /// the reminder does not - but resolved through the environment's locale, as anything drawn
    /// is, where the reminder's own copy is resolved in-process to be baked into the request.
    @MainActor public static func notificationTitleText(name: String?) -> Text {
        guard let name else { return Text("WalkReminders.Notification.Title", bundle: .module) }
        return Text("WalkReminders.Notification.Title.Named \(name)", bundle: .module)
    }

    /// A reminder's body as a `Text`, for the same picture: "2,340 steps today. Next stage by
    /// Wednesday." The catalog entries `WalkReminderPlan.body` resolves for a reminder on a
    /// running tank, drawn through the environment's locale.
    @MainActor public static func notificationBodyText(steps: Int, nextStageBy date: Date) -> Text {
        let when = Text("WalkReminders.Notification.When.Weekday \(date, format: .dateTime.weekday(.wide))", bundle: .module)
        return Text("WalkReminders.Notification.Body.Steps.NextStage \(Text(steps, format: .number)) \(when)", bundle: .module)
    }

    /// Queues `reminders` as the rolling window of dated reminders `WalkReminderPlan` lays
    /// out: each naming `companion` and carrying its picture, today's stating what today's walk
    /// buys it, and none today once `walk` says today's goal is met.
    ///
    /// The one way a reminder is scheduled, so the places that do it - this sheet, the tank
    /// when what the reminders would say changes, launch, and onboarding's reminders page -
    /// cannot queue different text for the same schedule.
    public static func schedule(
        _ reminders: [WalkReminder],
        goal: Int,
        walk: DailyWalk? = nil,
        companion: WalkReminderCompanion? = nil,
        now: Date,
        allowed: Bool = remindersAllowed(),
        using notificationsService: any NotificationsService
    ) async throws {
        // No reminders for a reader past the free tanks who is not subscribed: they would
        // come back to the paywall (`PremiumGate.allowsWalkReminders`). The queue is emptied
        // rather than left, since it holds dated reminders weeks ahead; the schedule is kept, so
        // a purchase (whose new tank re-queues) or the next launch as a subscriber restores it.
        // Asked here, in the one function every reminder is queued through, so no caller can
        // queue one past the gate; a caller holding the slices itself (the tank) passes its answer.
        guard allowed else {
            await notificationsService.cancelAllReminders()
            return
        }
        let requests = WalkReminderPlan.requests(
            reminders: reminders,
            goal: goal,
            walk: walk,
            companion: companion,
            attachmentPNG: WalkReminderPlan.attachmentPNG(for: companion),
            now: now
        )
        try await notificationsService.scheduleReminders(requests)
    }

    /// The gate's answer for the reminders, from the persisted slices it is decided on as they
    /// stand now.
    public static func remindersAllowed() -> Bool {
        PremiumGate.allowsWalkReminders(
            currentTank: Shared<Tank?>(wrappedValue: nil, .currentTank).wrappedValue,
            entitlement: Shared(wrappedValue: .notSubscribed, .iapEntitlements).wrappedValue,
            tanksStarted: Shared(wrappedValue: 0, .lifetimeTanksStarted).wrappedValue,
            firstTankStarted: Shared(wrappedValue: false, .firstTankStarted).wrappedValue,
            secondTankStarted: Shared(wrappedValue: false, .secondTankStarted).wrappedValue
        )
    }
}

// MARK: - Settings route

extension WalkRemindersFeature {

    /// Pixfin's own notification settings, one level deeper than the app's page in
    /// iOS Settings that the Settings tab's notifications row opens. That row serves
    /// every state; this one is only ever offered on a denial, and a denial means the
    /// app has asked before, so the notifications page exists and the user lands on
    /// the switch itself rather than on a list with the switch one row down.
    /// Onboarding's reminders page offers it on the same denial.
    ///
    /// `os(iOS)` rather than `canImport(UIKit)`: watchOS imports UIKit and has no
    /// `UIApplication`.
    public static var notificationSettingsURL: URL? {
        #if os(iOS)
        URL(string: UIApplication.openNotificationSettingsURLString)
        #else
        nil
        #endif
    }
}

// MARK: - Storage

extension URL {

    /// Shared App Group file backing the user's walk-reminder schedule.
    ///
    /// **The file keeps its water-reminders name, and must.** It holds the schedule people
    /// set up when these were water reminders, and keeping the name is what carries it
    /// over: the same times, now reminding them to walk, with nothing to migrate. Renaming
    /// it would quietly empty every existing schedule.
    public static let walkReminders: URL = AppGroup.containerURL
        .appending(component: "water-reminders.json")
}

// MARK: - View
//
// iOS-only. These SwiftUI views use iOS-only chrome (navigation-bar title
// display mode, top-bar toolbar placements, inset-grouped list style) that
// doesn't exist on watchOS.
#if os(iOS)

public struct WalkRemindersView: View {

    @Bindable var store: StoreOf<WalkRemindersFeature>

    public init(store: StoreOf<WalkRemindersFeature>) {
        self.store = store
    }

    public var body: some View {
        WalkRemindersContent(store: store)
            .onLoad { store.send(.onLoad) }
            // iPad: full-page card instead of the small default sheet (iPhone unaffected).
            .presentationSizing(.page)
    }
}

/// Inner content view — separated so snapshot tests can render it against any
/// pre-set State without `.onLoad` racing with the inert dependency
/// stub. `internal` so `@testable import WalkReminders` exposes it.
struct WalkRemindersContent: View {

    @Bindable var store: StoreOf<WalkRemindersFeature>

    var body: some View {
        NavigationStack {
            list
                .background(.background)
                .accessibilityIdentifier(AccessibilityID.WalkReminders.root)
                .navigationTitle(Text("WalkReminders.Title", bundle: .module))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .close) {
                            store.send(.closeTapped)
                        }
                        .accessibilityIdentifier(AccessibilityID.WalkReminders.close)
                    }
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            store.send(.addReminderTapped)
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel(Text("WalkReminders.Add", bundle: .module))
                        .accessibilityIdentifier(AccessibilityID.WalkReminders.add)
                        .disabled(!store.isAuthorized)
                    }
                }
                .alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))
        }
    }

    @ViewBuilder
    private var list: some View {
        List {
            // What the screen is for, said before anything else on it. Without this the
            // sheet opens on a heading over a "No reminders scheduled" placeholder, which
            // names neither the push notification nor the walk it nudges - the one thing
            // a first-time visitor needs, and the one thing an empty schedule cannot
            // demonstrate for itself. It stays up once reminders exist rather than being
            // an empty state: the premise of a list belongs above it in both states, and a
            // description that comes and goes reads as a warning rather than as a caption.
            Section {
                Text("WalkReminders.Intro", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    // Two lines in English and three in German; without this it collapses
                    // to one and truncates the half that names the notification.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Zeroed row insets plus an explicit 20 aligns the paragraph with the
                    // "Scheduled" header under it, rather than with a card's inner text.
                    .padding(.horizontal, 20)
                    .padding(.bottom, 4)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            if !store.isAuthorized {
                Section {
                    authPrompt
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }

            Section {
                if store.reminders.isEmpty {
                    VStack(spacing: 6) {
                        Text("WalkReminders.Empty", bundle: .module)

                        // The + sits in the LEADING toolbar slot, where an add button is
                        // not conventionally looked for, so an empty schedule needs to say
                        // where it is. Only once that button can be tapped, though: it is
                        // disabled until notifications are granted, and pointing at a dead
                        // control is worse than pointing at nothing.
                        if store.isAuthorized {
                            Text("WalkReminders.Empty.Hint", bundle: .module)
                                .font(.footnote)
                        }
                    }
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 16)
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(store.reminders) { reminder in
                        ReminderRow(
                            reminder: reminder,
                            isEnabled: store.isAuthorized
                        ) { hour, minute in
                            store.send(.timeChanged(id: reminder.id, hour: hour, minute: minute))
                        } onToggle: {
                            store.send(.toggleTapped(id: reminder.id))
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                store.send(.deleteSwiped(id: reminder.id))
                            } label: {
                                Label {
                                    Text("WalkReminders.Delete", bundle: .module)
                                } icon: {
                                    Image(systemName: "trash")
                                }
                            }
                            .accessibilityIdentifier(AccessibilityID.WalkReminders.deleteReminder)
                        }
                    }
                }
            } header: {
                Text("WalkReminders.List.Heading", bundle: .module)
            } footer: {
                if store.showsSoftCapWarning {
                    Text("WalkReminders.SoftCap.Footer", bundle: .module)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    /// A denial can no longer be prompted - iOS silently no-ops the request - so the card
    /// explains that and routes to Settings instead of offering an "Allow" that would do
    /// nothing. Same card and same title either way: the user wants the same thing, only
    /// the way to get it differs.
    private var isDenied: Bool { store.authorization == .denied }

    private var authPrompt: some View {
        VStack(spacing: 16) {
            // The slashed bell says "off" before a word is read, and tells somebody who has
            // met the "Allow" card before that this one asks something different of them.
            Image(systemName: isDenied ? "bell.slash.fill" : "bell.badge.fill")
                .font(.system(size: 48, weight: .regular))
                .foregroundStyle(.orange)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("WalkReminders.AuthRequired.Title", bundle: .module)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)

                Text(
                    isDenied ? "WalkReminders.AuthDenied.Subtitle" : "WalkReminders.AuthRequired.Subtitle",
                    bundle: .module
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            }

            if isDenied {
                Button {
                    store.send(.openSettingsTapped)
                } label: {
                    Text("WalkReminders.AuthDenied.CTA", bundle: .module)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                // As prominent as the "Allow" it replaces. The screen's reminders cannot
                // work without it and there is no second choice beside it to weigh it
                // against, which is what kept onboarding's recovery button quiet.
                .glassProminentButtonStyle()
                .controlSize(.large)
                .accessibilityIdentifier(AccessibilityID.WalkReminders.openSettings)
            } else {
                Button {
                    store.send(.requestAuthTapped)
                } label: {
                    // Keep the label present (hidden, not removed) while requesting, with the spinner
                    // overlaid - a conditional ProgressView/Text label goes nameless for VoiceOver
                    // mid-request.
                    Text("WalkReminders.AuthRequired.CTA", bundle: .module)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .opacity(store.isRequestingAuth ? 0 : 1)
                        .overlay {
                            if store.isRequestingAuth {
                                ProgressView()
                            }
                        }
                }
                // Prominent Liquid Glass CTA (iOS 26).
                .glassProminentButtonStyle()
                .controlSize(.large)
                .disabled(store.isRequestingAuth)
                .accessibilityIdentifier(AccessibilityID.WalkReminders.allowNotifications)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.regularMaterial)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

private struct ReminderRow: View {

    let reminder: WalkReminder
    let isEnabled: Bool
    let onTimeChange: (Int, Int) -> Void
    let onToggle: () -> Void

    private var date: Date {
        var components = DateComponents()
        components.hour = reminder.hour
        components.minute = reminder.minute
        return Calendar.current.date(from: components) ?? Date()
    }

    var body: some View {
        HStack(spacing: 12) {
            DatePicker(
                "",
                selection: Binding(
                    get: { date },
                    set: { newValue in
                        let comps = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                        if let h = comps.hour, let m = comps.minute {
                            onTimeChange(h, m)
                        }
                    }
                ),
                displayedComponents: .hourAndMinute
            )
            .labelsHidden()
            // .labelsHidden() strips the accessibility name too; restore one so VoiceOver
            // doesn't read a bare "Time Picker".
            .accessibilityLabel(Text("WalkReminders.Row.Time", bundle: .module))
            .disabled(!isEnabled || !reminder.isEnabled)

            Spacer()

            Toggle(
                "",
                isOn: Binding(
                    get: { reminder.isEnabled },
                    set: { _ in onToggle() }
                )
            )
            .labelsHidden()
            // Without a label the toggle is an unnamed switch to VoiceOver ("on"/"off" with no
            // context); name what it controls so its state reads as "Reminder enabled, on".
            .accessibilityLabel(Text("WalkReminders.Row.Toggle", bundle: .module))
            .disabled(!isEnabled)
        }
    }
}

#endif
