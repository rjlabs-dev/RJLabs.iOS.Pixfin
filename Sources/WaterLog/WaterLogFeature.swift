import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

@Reducer
public struct WaterLogFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        var entryDate: Date
        var todaysEntries: [HydrationEntry]
        var isLoading: Bool
        var errorAlert: ErrorAlert.State
        /// When the most recent water log was made, for the ten-second
        /// `WaterLogCooldown`.
        ///
        /// Tracked here rather than read off `todaysEntries`, because a sheet
        /// log is persisted at `entryDate` - the moment the sheet was *opened* -
        /// so every entry made in one sitting carries the same timestamp and
        /// the elapsed time between two of them reads as zero. Seeded by the
        /// presenter with the last log it accepted, folded forward with today's
        /// entries on load - so a log made at the FAB moments before the sheet was
        /// opened still counts against the next tap here - and moved forward again
        /// by `loggedElsewhere` when a log lands elsewhere while the sheet is open.
        var lastLoggedAt: Date?
        @Presents var reminders: WaterRemindersFeature.State?

        /// - Parameter lastLoggedAt: When the presenter last accepted a water log,
        ///   from any surface. Needed because today's entries cannot say: a sheet
        ///   log carries the moment its own sheet opened, so a sheet reopened
        ///   straight after logging would read that log as long past.
        public init(entryDate: Date = Date(), lastLoggedAt: Date? = nil) {
            self.entryDate = entryDate
            self.todaysEntries = []
            self.isLoading = false
            self.errorAlert = ErrorAlert.State()
            self.lastLoggedAt = lastLoggedAt
            self.cooldownEndsAt = nil
        }

        var todaysCount: Int { todaysEntries.count }

        /// When the ten-second `WaterLogCooldown` runs out, or `nil` when the
        /// button is ready. Drives the countdown ring and the waiting fill.
        ///
        /// **Stored and cleared by the reducer, deliberately not derived.** It
        /// was computed from `lastLoggedAt` at first, with the ring's
        /// terminating `CooldownSchedule` expected to run it to zero and stop.
        /// On device it stopped a frame short: `remaining` froze a hair above
        /// zero, so the button stayed grey and inert for as long as the sheet
        /// was open. Anything a control's *state* depends on has to be cleared
        /// by something that definitely runs - a reducer effect - never by the
        /// last frame of an animation clock. The clock now supplies only the
        /// arc's progress, which can freeze harmlessly.
        var cooldownEndsAt: Date?
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case errorAlert(ErrorAlert.Action)
        case reminders(PresentationAction<WaterRemindersFeature.Action>)
        case onLoad
        case loadComplete(Result<[HydrationEntry], Error>)
        case logTapped
        case logComplete(Result<HydrationEntry, Error>)
        /// The ten-second window a log opened has closed: the button is live
        /// again and the congratulation is owed no longer.
        case cooldownFinished
        /// A log was accepted somewhere other than this sheet while it is open -
        /// in practice the wrist, since the sheet covers the FAB.
        ///
        /// Sent by the tank, the only reducer that sees both. Without it this
        /// sheet's guard knew the logs it made and the ones it loaded, and nothing
        /// else, so a tap here straight after a wrist log went through inside that
        /// log's window.
        case loggedElsewhere(at: Date)
        case deleteSwiped(UUID)
        case deleteComplete(Result<UUID, Error>)
        /// The screen behind a sheet is showing again, so it announces itself.
        ///
        /// Deferred to its own action rather than emitted on the dismissal directly. The
        /// analytics closure runs before the base reducer, so a parent announcing on the
        /// child's delegate emits *ahead* of the child's own event for that same delegate -
        /// which stamped `onboarding_completed` with `settings` instead of `onboarding`. A
        /// follow-up action always lands after the child is finished.
        case screenReappeared
        case remindersTapped
        case closeTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case logged(HydrationEntry)
        case deletedEntry(UUID)
        case dismissed
    }

    @Dependency(\.hydrationRepository) var hydrationRepository
    @Dependency(\.date.now) var now
    @Dependency(\.continuousClock) var clock

    /// Closes the cooldown window after `seconds`.
    ///
    /// `cancelInFlight` so a new window replaces a running one instead of racing
    /// it. A reload or a log reported from elsewhere re-adopts the window it
    /// finds, and after the wall clock jumps ahead of this timer's clock a log can
    /// land inside one, where the old timer would cut the new window short.
    private func cooldownTimer(seconds: TimeInterval) -> Effect<Action> {
        .run { [clock] send in
            try await clock.sleep(for: .seconds(seconds))
            await send(.cooldownFinished)
        }
        .cancellable(id: CancelID.cooldown, cancelInFlight: true)
    }

    /// Folds a log time into `lastLoggedAt` and shows whatever is left of that
    /// log's window, so the button waits for it rather than looking ready and then
    /// silently refusing the tap.
    ///
    /// Folded rather than assigned, so an older time can never reopen the gate.
    private func adoptCooldown(after loggedAt: Date?, state: inout State) -> Effect<Action> {
        state.lastLoggedAt = [state.lastLoggedAt, loggedAt].compactMap { $0 }.max()
        guard let remaining = WaterLogCooldown.remaining(
            after: state.lastLoggedAt,
            now: now
        ) else { return .none }
        state.cooldownEndsAt = now.addingTimeInterval(remaining)
        return cooldownTimer(seconds: remaining)
    }

    private enum CancelID: Hashable {
        case cooldown
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {

            case .binding:
                return .none

            case .onLoad:
                state.isLoading = true
                return .run { [hydrationRepository, entryDate = state.entryDate] send in
                    await send(.loadComplete(Result {
                        try await hydrationRepository.entries(on: entryDate)
                    }))
                }

            case .loadComplete(.success(let entries)):
                state.isLoading = false
                state.todaysEntries = entries
                // The latest entry, not the last element: the lifetime slice is
                // appended to by three surfaces and merged by CloudKit, so array
                // order is not a guarantee about time.
                //
                // Folded into whatever is already there rather than replacing
                // it, so a reload can only move the cooldown forward. The
                // delete-failure path re-dispatches `.onLoad` to revert its
                // optimistic remove, and a sheet entry carries `entryDate` -
                // older than a log made from this sheet moments ago - so a plain
                // assignment would let a failed swipe reopen the gate.
                //
                // A log made at the tank's FAB moments before this sheet opened
                // still has a window running, and the button has to show it.
                return adoptCooldown(after: entries.map(\.loggedAt).max(), state: &state)

            case .loadComplete(.failure):
                state.isLoading = false
                return .send(.errorAlert(.show(
                    title: WaterLogFeature.errorTitle,
                    message: WaterLogFeature.loadFailedMessage
                )))

            case .logTapped:
                guard !state.isLoading else { return .none }
                // Two drinks cannot be ten seconds apart, so this tap records
                // nothing - and does so silently, for the reason the tank's own
                // guard records: a refused tap that still paid out in some other
                // currency is the same slot machine with a different token.
                guard WaterLogCooldown.remaining(after: state.lastLoggedAt, now: now) == nil else {
                    return .none
                }
                state.isLoading = true
                return .run { [hydrationRepository, entryDate = state.entryDate] send in
                    await send(.logComplete(Result {
                        try await hydrationRepository.add(on: entryDate)
                    }))
                }

            case .logComplete(.success(let entry)):
                state.isLoading = false
                state.todaysEntries.append(entry)
                // The real clock, not `entry.loggedAt`: the entry carries
                // `entryDate`, which is when the sheet opened.
                state.lastLoggedAt = now
                state.cooldownEndsAt = now.addingTimeInterval(WaterLogCooldown.interval)
                return .merge(
                    .send(.delegate(.logged(entry))),
                    cooldownTimer(seconds: WaterLogCooldown.interval)
                )

            case let .loggedElsewhere(at: loggedAt):
                return adoptCooldown(after: loggedAt, state: &state)

            case .cooldownFinished:
                state.cooldownEndsAt = nil
                return .none

            case .logComplete(.failure):
                state.isLoading = false
                return .send(.errorAlert(.show(
                    title: WaterLogFeature.errorTitle,
                    message: WaterLogFeature.logFailedMessage
                )))

            case .deleteSwiped(let id):
                state.todaysEntries.removeAll { $0.id == id }
                return .run { [hydrationRepository] send in
                    do {
                        try await hydrationRepository.delete(id: id)
                        await send(.deleteComplete(.success(id)))
                    } catch {
                        await send(.deleteComplete(.failure(error)))
                    }
                }

            case .deleteComplete(.success(let id)):
                return .send(.delegate(.deletedEntry(id)))

            case .deleteComplete(.failure):
                return .merge(
                    .send(.errorAlert(.show(
                        title: WaterLogFeature.errorTitle,
                        message: WaterLogFeature.deleteFailedMessage
                    ))),
                    .send(.onLoad)
                )

            case .remindersTapped:
                state.reminders = WaterRemindersFeature.State()
                return .none

            case .reminders(.presented(.delegate(.dismissed))):
                state.reminders = nil
                return .send(.screenReappeared)

            // The interactive swipe: `ifLet` has already nil'd the presentation, so there is
            // nothing to clear - only the announcement is owed.
            case .reminders(.dismiss):
                return .send(.screenReappeared)

            case .screenReappeared:
                return .none

            case .reminders:
                return .none

            case .closeTapped:
                return .send(.delegate(.dismissed))

            case .errorAlert:
                return .none

            case .delegate:
                return .none
            }
        }
        .ifLet(\.$reminders, action: \.reminders) { WaterRemindersFeature() }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [.screen(.waterLog)]

            // Intent, not a log count. The success side is deliberately NOT
            // tracked here: a sheet log and a quick-add log are the same act,
            // so both are counted once, by `water_logged`, from the single
            // point they converge on in the parent — which is also the only
            // place that knows which tank the log belongs to. Pairing this tap
            // with that event still gives the sheet's own success rate.
            // `today_count` is the count the tap was made ON - this closure runs before the
            // reducer, so it is the day's total the user was looking at, not the one their
            // tap produces. That is the value the daily cap is read against: taps that keep
            // coming at four and above are the ones the cap is silently discarding, and
            // pairing them with `water_logged`'s own `today_count` shows where in a day the
            // sheet is used at all.
            case .logTapped:
                guard !state.isLoading else { return [] }
                return [.track(.init(
                    id: .waterLogLogTapped,
                    properties: [.todayCount: .int(state.todaysCount)]
                ))]

            case .logComplete(.failure):
                return [.track(.init(id: .waterLogLogFailed))]

            // Deleting the only log of the day and deleting the fifth are different acts -
            // one is a correction, the other is trimming a day that ran long - and without
            // the count they are one number.
            //
            // This is the INTENT. The deletion itself is counted once, by
            // `water_log_deleted`, from the same convergence point in the parent that owns
            // `water_logged` - which is also the only place that knows which tank the entry
            // belonged to. A sheet-side success event lived here until that one shipped and
            // was dropped as a duplicate: it fired on the identical act, one for one, and
            // carried nothing at all.
            //
            // The failure below stays, for the reason the success could go: a failure never
            // reaches the parent, so nothing else would record it.
            case .deleteSwiped:
                return [.track(.init(
                    id: .waterLogDeleteSwiped,
                    properties: [.todayCount: .int(state.todaysCount)]
                ))]

            case .deleteComplete(.failure):
                return [.track(.init(id: .waterLogDeleteFailed))]

            case .remindersTapped:
                return [.track(.init(id: .waterLogRemindersOpened))]

            // The reminders sheet's outcome on the gesture path. Its own `.closeTapped`
            // covers the close button, but a swipe-down is absorbed by the `.ifLet` above
            // and never reaches that reducer at all, so without this a swiped visit had no
            // outcome. Same hole the paywall carried, and the same fix.
            //
            // Emitted on this action rather than on the `screenReappeared` it triggers, so
            // it lands while `$screen_name` still reads `water_reminders`. Reading the
            // child is safe here because `.analytics` is the outermost element of this
            // body: it runs before the `.ifLet` nils the presentation.
            case .reminders(.dismiss):
                guard let reminders = state.reminders else { return [] }
                return [WaterRemindersFeature.dismissedCommand(state: reminders)]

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
                return [.screen(.waterLog)]

            // The sheet's outcome: what the user leaves with, which is the only way to
            // tell a sheet opened to log from one opened to check.
            //
            // Read it against `tank_view_logs_tapped`, NOT against this screen's own
            // `$screen` event - which is what an earlier version of this comment claimed.
            // `screen(.waterLog)` is re-announced every time the reminders sheet closes
            // back onto this one, so it counts appearances rather than visits: a single
            // visit in the 2026-09-04 device log emitted three of them against one
            // dismissal. The tap that opened the sheet is the only event that fires once
            // per visit, so it is the denominator this pairs with.
            case .closeTapped:
                return [Self.dismissedCommand(state: state)]

            default:
                return []
            }
        }
    }

    /// The sheet's outcome, shared by the close button here and the swipe-down that
    /// `TankFeature` intercepts on this feature's behalf, so the two can never describe a
    /// visit differently. Both read it from pre-base state, where the sheet is still
    /// seated and the count is the one the user was looking at as they left.
    public static func dismissedCommand(state: State) -> AnalyticsCommand {
        .track(.init(
            id: .waterLogDismissed,
            properties: [.todayCount: .int(state.todaysCount)]
        ))
    }
}

extension WaterLogFeature {

    static let errorTitle = TextState("WaterLog.Error.Title", bundle: .module)
    static let loadFailedMessage = TextState("WaterLog.Error.LoadFailed", bundle: .module)
    static let logFailedMessage = TextState("WaterLog.Error.LogFailed", bundle: .module)
    static let deleteFailedMessage = TextState("WaterLog.Error.DeleteFailed", bundle: .module)
}

// MARK: - View
//
// iOS-only. The watch drives `WaterLogFeature` (the reducer above) from its
// own watchOS-native views in the `WatchUI` target — these SwiftUI views use
// iOS-only chrome (navigation-bar title display mode, top-bar toolbar
// placements, inset-grouped list style) that doesn't exist on watchOS.
#if os(iOS)

public struct WaterLogView: View {

    @Bindable var store: StoreOf<WaterLogFeature>

    public init(store: StoreOf<WaterLogFeature>) {
        self.store = store
    }

    public var body: some View {
        WaterLogContent(store: store)
            .onLoad { store.send(.onLoad) }
            // iPad: full-page card instead of the small default sheet (iPhone unaffected).
            .presentationSizing(.page)
    }
}

/// Inner content view — no `.onLoad`, so snapshot tests can render
/// it against any pre-set State without the auto-load racing with the Inert
/// dependency stub. `internal` so `@testable import WaterLog` exposes it.
struct WaterLogContent: View {

    @Bindable var store: StoreOf<WaterLogFeature>

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                heroSection
                historyList
            }
            .background(.background)
            .navigationTitle(Text("WaterLog.Title", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        store.send(.remindersTapped)
                    } label: {
                        Image(systemName: "bell")
                    }
                    .accessibilityLabel(Text("WaterLog.Reminders", bundle: .module))
                    .accessibilityIdentifier(AccessibilityID.WaterLog.reminders)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        store.send(.closeTapped)
                    }
                    .accessibilityIdentifier(AccessibilityID.WaterLog.close)
                }
            }
            .alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))
            .sheet(item: $store.scope(\.reminders, action: \.reminders)) { remindersStore in
                WaterRemindersView(store: remindersStore)
            }
        }
    }

    private var heroSection: some View {
        VStack(spacing: 20) {
            Image(systemName: "drop.fill")
                .font(.system(size: 64, weight: .regular))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)

            Text("WaterLog.TodayCount \(store.todaysCount)", bundle: .module)
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)

            // The same ten-second guard the tank's FAB carries, drawn the same
            // way. Without it this button simply stops working for ten seconds
            // with nothing on screen to say why, which is precisely the "looks
            // broken" the countdown exists to remove - and leaving it here would
            // just move the mashing to the sheet.
            CooldownTimeline(endsAt: store.cooldownEndsAt) { remaining in
                // From STATE, never from `remaining`. The animation clock can
                // stop a frame short of zero and freeze the flag on, which left
                // the button grey and inert for the life of the sheet; the
                // reducer's timer definitely clears this. `remaining` is only
                // ever the arc's progress, where a frozen frame is harmless.
                let isCoolingDown = store.cooldownEndsAt != nil
                VStack(spacing: 12) {
                    Button {
                        store.send(.logTapped)
                    } label: {
                        // Keep a stable Text label (hidden, not removed, while loading) with the
                        // spinner overlaid on top. A conditional ProgressView/Text label exposes no
                        // id-bearing button element to XCUITest and goes nameless for VoiceOver
                        // mid-load; an always-present label avoids both.
                        Text("WaterLog.LogButton", bundle: .module)
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .opacity(store.isLoading ? 0 : 1)
                            .overlay {
                                if store.isLoading {
                                    ProgressView()
                                }
                            }
                    }
                    // Prominent Liquid Glass CTA (iOS 26) — matches the Tank tab's
                    // "Log water" button; the glass equivalent of `.borderedProminent`,
                    // keeping the accent-blue fill while reading as glass.
                    .glassProminentButtonStyle()
                    .controlSize(.large)
                    // The style fills from the tint, so this IS the button's
                    // background: grey while it waits, accent when it is ready.
                    .tint(isCoolingDown ? Color.secondary : Color.accentColor)
                    .disabled(store.isLoading)
                    // A circle, not a trace of the capsule's edge. The edge
                    // version was tried and is barely legible: a 3pt arc spread
                    // around a 350pt outline moves a few points a second, which
                    // reads as a static hairline rather than as a countdown. A
                    // small circle covers the same ten seconds in 60pt of
                    // circumference, so the sweep is actually visible. White
                    // because it sits ON the fill and has to carry against both
                    // the accent and the grey.
                    .overlay(alignment: .leading) {
                        if isCoolingDown {
                            CooldownBorder(
                                progress: remaining / WaterLogCooldown.interval,
                                lineWidth: 3,
                                tint: .white
                            )
                            .frame(width: 22, height: 22)
                            .padding(.leading, 18)
                        }
                    }
                    // Deliberately NOT gated on `isCoolingDown`: `remaining` comes
                    // from an animation schedule, and one that stops a frame early
                    // leaves the control inert forever. The reducer's guard reads
                    // timestamps and cannot get stuck.
                    .accessibilityIdentifier(AccessibilityID.WaterLog.logButton)

                    if isCoolingDown {
                        WaterPraiseLine(position: store.todaysCount)
                    }
                }
                .padding(.horizontal, 24)
            }
        }
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.regularMaterial)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
    }

    private var historyList: some View {
        List {
            Section {
                if store.todaysEntries.isEmpty {
                    Text("WaterLog.History.Empty", bundle: .module)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 16)
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(store.todaysEntries) { entry in
                        HydrationEntryRow(entry: entry)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    store.send(.deleteSwiped(entry.id))
                                } label: {
                                    Label {
                                        Text("WaterLog.Delete", bundle: .module)
                                    } icon: {
                                        Image(systemName: "trash")
                                    }
                                }
                                .accessibilityIdentifier(AccessibilityID.WaterLog.deleteEntry)
                            }
                    }
                }
            } header: {
                Text("WaterLog.History.Heading", bundle: .module)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        // Root anchor goes on the List (a CollectionView element), NOT the content VStack: an
        // `.accessibilityIdentifier` on a non-element container propagates to and clobbers
        // descendant ids (the Log button, count text, hero icon all became "water-log"). The
        // List consumes the id without reaching into its cells.
        .accessibilityIdentifier(AccessibilityID.WaterLog.root)
    }
}

private struct HydrationEntryRow: View {

    let entry: HydrationEntry

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "drop")
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)

            Text(entry.loggedAt, format: .dateTime.hour().minute())
                .font(.body)

            Spacer()
        }
        // One combined element per row (reads the time) + a stable id so the e2e suite can count
        // and target rows: the id doesn't reach the List cell, and the section header is itself a
        // cell, so `app.cells` can't isolate entries.
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.WaterLog.entryRow)
    }
}

#endif
