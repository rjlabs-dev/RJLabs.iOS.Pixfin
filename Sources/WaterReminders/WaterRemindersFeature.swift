import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import Sharing
import SwiftUI

@Reducer
public struct WaterRemindersFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        @Shared public var reminders: [WaterReminder]
        var isAuthorized: Bool
        var isCheckingAuth: Bool
        var isRequestingAuth: Bool
        var errorAlert: ErrorAlert.State

        /// Production callers omit `reminders` and get the App Group fileStorage
        /// backing automatically. Tests inject an in-memory `Shared(value:)` so
        /// each `TestStore` gets isolated state and TCA's expected-state diff
        /// captures the initial value correctly.
        public init(
            reminders: Shared<[WaterReminder]> = Shared(
                wrappedValue: [],
                .fileStorage(URL.waterReminders)
            ),
            isAuthorized: Bool = false,
            isCheckingAuth: Bool = false,
            isRequestingAuth: Bool = false
        ) {
            self._reminders = reminders
            self.isAuthorized = isAuthorized
            self.isCheckingAuth = isCheckingAuth
            self.isRequestingAuth = isRequestingAuth
            self.errorAlert = ErrorAlert.State()
        }

        var enabledCount: Int { reminders.lazy.filter(\.isEnabled).count }
        var showsSoftCapWarning: Bool { reminders.count >= 30 }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case errorAlert(ErrorAlert.Action)
        case onLoad
        case authStatusLoaded(Bool)
        case requestAuthTapped
        case authResponse(Result<Bool, Error>)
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
    /// screen, which lives in another module: the tank's Reminders pill presents it
    /// from `TankFeature`, so that is where the swipe's event has to be emitted.
    public static func dismissedCommand(state: State) -> AnalyticsCommand {
        .track(.init(
            id: .waterRemindersDismissed,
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
                    let granted = await notificationsService.isAuthorized()
                    await send(.authStatusLoaded(granted))
                }

            case .authStatusLoaded(let granted):
                state.isCheckingAuth = false
                state.isAuthorized = granted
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
                state.isAuthorized = granted
                if granted {
                    return scheduleEffect(reminders: state.reminders)
                }
                return .none

            case .authResponse(.failure):
                state.isRequestingAuth = false
                return .send(.errorAlert(.show(
                    title: WaterRemindersFeature.errorTitle,
                    message: WaterRemindersFeature.authFailedMessage
                )))

            case .addReminderTapped:
                guard state.isAuthorized else { return .none }
                // Default a new reminder to the current time, not a fixed 09:00 — the user
                // adjusts from "now" far more often. `now` is the testable date dependency.
                let components = Calendar.current.dateComponents([.hour, .minute], from: now)
                let next = WaterReminder(
                    id: uuid(),
                    hour: components.hour ?? 9,
                    minute: components.minute ?? 0,
                    isEnabled: true
                )
                state.$reminders.withLock { $0.append(next) }
                return scheduleEffect(reminders: state.reminders)

            case .timeChanged(let id, let hour, let minute):
                state.$reminders.withLock { reminders in
                    guard let index = reminders.firstIndex(where: { $0.id == id }) else { return }
                    reminders[index].hour = hour
                    reminders[index].minute = minute
                }
                return scheduleEffect(reminders: state.reminders)

            case .toggleTapped(let id):
                state.$reminders.withLock { reminders in
                    guard let index = reminders.firstIndex(where: { $0.id == id }) else { return }
                    reminders[index].isEnabled.toggle()
                }
                return scheduleEffect(reminders: state.reminders)

            case .deleteSwiped(let id):
                state.$reminders.withLock { reminders in
                    reminders.removeAll { $0.id == id }
                }
                return scheduleEffect(reminders: state.reminders)

            case .scheduleSucceeded:
                return .none

            case .scheduleFailed:
                return .send(.errorAlert(.show(
                    title: WaterRemindersFeature.errorTitle,
                    message: WaterRemindersFeature.scheduleFailedMessage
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
            // answer. `water_reminders_auth_resolved { granted }` is where that lives, on
            // the same reasoning that keeps steps access off `tank_viewed`.
            case .onLoad:
                return [
                    .screen(.waterReminders),
                    .track(.init(
                        id: .waterRemindersViewed,
                        properties: Self.scheduleProperties(state: state)
                    )),
                ]

            case .requestAuthTapped:
                guard !state.isRequestingAuth else { return [] }
                return [.track(.init(id: .waterRemindersAuthRequested))]

            case let .authResponse(.success(granted)):
                return [.track(.init(
                    id: .waterRemindersAuthResolved,
                    properties: [.granted: .bool(granted)]
                ))]

            case .authResponse(.failure):
                return [.track(.init(id: .waterRemindersAuthFailed))]

            // The schedule the add LANDS ON - so a first-ever add reports 1, not the 0 it
            // reported while these counts were read pre-base. A new reminder is created
            // enabled, so both halves move together; mirroring the base reducer's own
            // `isEnabled: true` is what keeps them honest.
            case .addReminderTapped:
                guard state.isAuthorized else { return [] }
                return [.track(.init(
                    id: .waterRemindersAdded,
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
                    id: .waterRemindersTimeChanged,
                    properties: [.hour: .int(hour)]
                ))]

            // `enabled` is the state the tap RESULTS in, so it is the negation of what is
            // read here: this closure runs ahead of the reducer that flips the flag. Same
            // convention as `tank_sound_toggled`, and for the same reason - without it a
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
                return [.track(.init(id: .waterRemindersToggled, properties: properties))]

            // The schedule the delete LEAVES, so deleting a lone reminder reports the empty
            // one it produces rather than the single one it removed. The guard matches
            // `toggleTapped`'s and is not defensive padding: the base reducer's `removeAll`
            // is a no-op for an id that isn't there, and a delete that removed nothing is
            // not a delete.
            case let .deleteSwiped(id):
                guard let reminder = state.reminders.first(where: { $0.id == id }) else { return [] }
                return [.track(.init(
                    id: .waterRemindersDeleted,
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
                    id: .waterRemindersScheduleFailed,
                    properties: Self.scheduleProperties(state: state)
                ))]

            // The screen's outcome: what schedule the user leaves with. Read it against
            // `water_reminders_viewed`, which reports the one they arrived with - the visit's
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

    private func scheduleEffect(reminders: [WaterReminder]) -> Effect<Action> {
        .run { [notificationsService] send in
            do {
                try await notificationsService.scheduleReminders(
                    reminders,
                    title: WaterRemindersFeature.notificationTitle,
                    body: WaterRemindersFeature.notificationBody
                )
                await send(.scheduleSucceeded)
            } catch {
                await send(.scheduleFailed)
            }
        }
    }
}

// MARK: - Localized strings

extension WaterRemindersFeature {

    static let errorTitle = TextState("WaterReminders.Error.Title", bundle: .module)
    static let authFailedMessage = TextState("WaterReminders.Error.AuthFailed", bundle: .module)
    static let scheduleFailedMessage = TextState("WaterReminders.Error.ScheduleFailed", bundle: .module)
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
        String(localized: "WaterReminders.Notification.Title", bundle: .module)
    }
    public static var notificationBody: String {
        String(localized: "WaterReminders.Notification.Body", bundle: .module)
    }
}

// MARK: - Storage

extension URL {

    /// Shared App Group file backing the user's water-reminder schedule. Living
    /// in the App Group container lets the watch app read the same list without
    /// a migration step when it ships.
    public static let waterReminders: URL = AppGroup.containerURL
        .appending(component: "water-reminders.json")
}

// MARK: - View
//
// iOS-only. These SwiftUI views use iOS-only chrome (navigation-bar title
// display mode, top-bar toolbar placements, inset-grouped list style) that
// doesn't exist on watchOS.
#if os(iOS)

public struct WaterRemindersView: View {

    @Bindable var store: StoreOf<WaterRemindersFeature>

    public init(store: StoreOf<WaterRemindersFeature>) {
        self.store = store
    }

    public var body: some View {
        WaterRemindersContent(store: store)
            .onLoad { store.send(.onLoad) }
            // iPad: full-page card instead of the small default sheet (iPhone unaffected).
            .presentationSizing(.page)
    }
}

/// Inner content view — separated so snapshot tests can render it against any
/// pre-set State without `.onLoad` racing with the inert dependency
/// stub. `internal` so `@testable import WaterReminders` exposes it.
struct WaterRemindersContent: View {

    @Bindable var store: StoreOf<WaterRemindersFeature>

    var body: some View {
        NavigationStack {
            list
                .background(.background)
                .accessibilityIdentifier(AccessibilityID.WaterReminders.root)
                .navigationTitle(Text("WaterReminders.Title", bundle: .module))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .close) {
                            store.send(.closeTapped)
                        }
                        .accessibilityIdentifier(AccessibilityID.WaterReminders.close)
                    }
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            store.send(.addReminderTapped)
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel(Text("WaterReminders.Add", bundle: .module))
                        .accessibilityIdentifier(AccessibilityID.WaterReminders.add)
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
            // names neither the push notification nor the water it nudges - the one thing
            // a first-time visitor needs, and the one thing an empty schedule cannot
            // demonstrate for itself. It stays up once reminders exist rather than being
            // an empty state: the premise of a list belongs above it in both states, and a
            // description that comes and goes reads as a warning rather than as a caption.
            Section {
                Text("WaterReminders.Intro", bundle: .module)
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
                        Text("WaterReminders.Empty", bundle: .module)

                        // The + sits in the LEADING toolbar slot, where an add button is
                        // not conventionally looked for, so an empty schedule needs to say
                        // where it is. Only once that button can be tapped, though: it is
                        // disabled until notifications are granted, and pointing at a dead
                        // control is worse than pointing at nothing.
                        if store.isAuthorized {
                            Text("WaterReminders.Empty.Hint", bundle: .module)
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
                                    Text("WaterReminders.Delete", bundle: .module)
                                } icon: {
                                    Image(systemName: "trash")
                                }
                            }
                            .accessibilityIdentifier(AccessibilityID.WaterReminders.deleteReminder)
                        }
                    }
                }
            } header: {
                Text("WaterReminders.List.Heading", bundle: .module)
            } footer: {
                if store.showsSoftCapWarning {
                    Text("WaterReminders.SoftCap.Footer", bundle: .module)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private var authPrompt: some View {
        VStack(spacing: 16) {
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 48, weight: .regular))
                .foregroundStyle(.orange)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("WaterReminders.AuthRequired.Title", bundle: .module)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)

                Text("WaterReminders.AuthRequired.Subtitle", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button {
                store.send(.requestAuthTapped)
            } label: {
                // Keep the label present (hidden, not removed) while requesting, with the spinner
                // overlaid — a conditional ProgressView/Text label goes nameless for VoiceOver
                // mid-request.
                Text("WaterReminders.AuthRequired.CTA", bundle: .module)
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

    let reminder: WaterReminder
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
            .accessibilityLabel(Text("WaterReminders.Row.Time", bundle: .module))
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
            .accessibilityLabel(Text("WaterReminders.Row.Toggle", bundle: .module))
            .disabled(!isEnabled)
        }
    }
}

#endif
