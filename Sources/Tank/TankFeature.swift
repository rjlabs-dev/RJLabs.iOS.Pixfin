import Analytics
import AppDependencies
import AudioServices
import ComposableArchitecture
import CreatureSimulation
import Foundation
import Models
import MorphOffer
import Paywall
import Progression
import SharedUI
import Sharing
import Stats
import SwiftUI
import TankBackground
import WaterLog

/// Which surface a water log came from. Every path persists through this
/// feature, so this rides along purely so the one canonical `water_logged`
/// event can say where the log originated: `tankFab` is the in-app quick-add
/// button, `watch` a wrist log forwarded by `AppFeature` from
/// `WatchSyncFeature`, and `sheet` the water-log sheet's own Log button
/// (which reaches here as `WaterLogFeature`'s `logged` delegate).
public enum WaterLogSource: String, Sendable {
    case tankFab = "tank_fab"
    case sheet
    case watch
}

/// A persisted water log plus the surface it came from. The source is known at
/// the tap but the log only becomes real when the repository write returns, so
/// it travels with the result rather than being stashed on `State` — a
/// transient field read one action later is the kind of thing a second
/// in-flight log quietly corrupts.
public struct WaterLogOutcome: Equatable, Sendable {
    public let entry: HydrationEntry
    public let source: WaterLogSource

    public init(entry: HydrationEntry, source: WaterLogSource) {
        self.entry = entry
        self.source = source
    }
}

/// The Home tab's root feature — the thick aggregator that owns every
/// home-tab presentation surface and composes the progression math reducer.
///
/// Owns the @Shared persistence slices that drive the home tab and composes
/// `ProgressionFeature` for the metric → segment math plus
/// `CreatureSimulationFeature` for the SpriteKit scene's per-frame state.
/// The new-tank flow (`ThemePickerFeature` → `SpeciesPickerFeature` →
/// `CreatureNamingFeature`) is pushed onto the parent
/// `TankNavigationStackFeature`'s path as three separate destinations; this
/// feature emits `.delegate(.openNewTankFlow)` to request the first push and
/// exposes `confirmNewTank(theme:journey:species:name:)` so the parent can
/// commit the result of the final step. `WaterLogFeature` and `PaywallFeature`
/// are presented as sheets on this feature; the long-press
/// `CreatureDetailFeature` sheet is owned by the simulation feature so the
/// scene's interaction lifecycle stays self-contained.
///
/// View phases are derived from `currentTank`:
///  - `nil` → empty state, primary CTA opens the new-tank flow
///  - non-nil and `completedAt == nil` → active tank, scene + bars + actions
///  - non-nil and `completedAt != nil` → completion celebration, "start new"
@Reducer
public struct TankFeature {

    public init() {}

    // MARK: State

    @ObservableState
    public struct State: Equatable {

        @Shared public var currentTank: Tank?
        @Shared public var lifetimeSteps: Int
        @Shared public var lifetimeTanksStarted: Int
        @Shared public var galleryRecords: [GalleryRecord]
        @Shared public var daysActive: Set<DayKey>

        /// The user's water-reminder schedule, read only to put a count on the
        /// Reminders pill.
        ///
        /// The same App Group file `WaterRemindersFeature` writes, reached through a
        /// second `Shared` on the same key rather than by lifting the value out of the
        /// presented child - two `Shared`s on one file storage key resolve to one
        /// underlying store, so an edit made in the sheet lands on the pill without a
        /// delegate to carry it, and the count is still right when the sheet has never
        /// been opened at all.
        @Shared public var reminderSchedule: [HydrationReminder]

        /// Whether the in-scene ambient soundscape plays. Off by default; the
        /// speaker toggle on the tank scene flips it. Gates `updateAmbientAudio`
        /// alongside scene visibility + foreground.
        @Shared public var soundEnabled: Bool

        public var progression: ProgressionFeature.State
        public var simulation: CreatureSimulationFeature.State
        /// App-wide premium entitlement — written only by
        /// `SubscriptionService` implementations (purchase / restore /
        /// launch reconcile / renewal updates); Tank just reads it and owns
        /// the paywall sheet's presentation slot.
        @Shared public var entitlement: Entitlement
        public var errorAlert: ErrorAlert.State

        /// Latest reduce-motion env value observed by the view. Pushed down
        /// into the simulation reducer's swim-param math so the SpriteKit
        /// scene clamps to ambient drift when the user has Reduce Motion on.
        public var reduceMotion: Bool

        /// Whether Pixfin can read steps from Health, pushed down from
        /// `HealthSyncFeature` via the parent. Drives the connect prompt under
        /// the steps bar, and nothing else - the bar itself renders from the
        /// step delta, which is simply 0 when there is no access.
        ///
        /// Defaults **true** so the prompt never flashes during the launch probe.
        /// Being wrong for a moment in the optimistic direction costs nothing; the
        /// pessimistic default would show every user a warning before the answer
        /// is known.
        public var canReadSteps: Bool

        /// Whether the Home tab is the on-screen tab (set from the view's
        /// `onAppear` / `onDisappear`). Combined with `isForeground` and the
        /// active journey to gate ambient-audio playback — the loops sound
        /// only while the tank scene is actually visible and foregrounded.
        public var isSceneVisible: Bool

        /// Whether the app is in the foreground (`scenePhase == .active`).
        /// Backgrounding stops the ambient loops; returning resumes them.
        public var isForeground: Bool

        /// The clock the tank's **day-scoped** chrome renders from - the Water pill's
        /// count, the "today's water is in" notice, and the day counter.
        ///
        /// The fourth external input, threaded through `State` like reduce-motion,
        /// foreground and scene visibility, and for the same reason: a view that reads
        /// the world directly cannot be told when the world moved. `ActiveTankContent`
        /// read `@Dependency(\.date.now)` in its `body` and nothing ever re-ran it - a
        /// water log mutates `hydrationLog`, which neither that body nor `TankView`'s
        /// observes, so the bar's own subtree re-rendered around a frozen clock. Held
        /// open across midnight the screen kept yesterday's notice and yesterday's count
        /// over a bar that was crediting today's logs.
        ///
        /// Written from `.dayChanged` and whenever the tank comes back in front of
        /// someone (`isDayClockRunning`). `nil` before either, where the view's own read
        /// is the fresher of the two - SwiftUI built it moments ago - so the render site
        /// falls back to it.
        ///
        /// **Day resolution only.** It is deliberately pinned at the boundary rather than
        /// tracking real time, so it is correct for anything asking *which day* and wrong
        /// for anything asking *what time*. Nothing sub-day may read it; the cooldown
        /// ring, the one thing on this screen that needs sub-second accuracy, keeps its
        /// own `waterCooldownEndsAt`.
        public var chromeNow: Date?

        /// The tab loaded while the app was out of the foreground, so its launch report -
        /// `$screen: tank` and `tank_viewed` - waits for the first activation.
        ///
        /// A background relaunch builds this view with nobody looking, and a load that
        /// reported regardless counted an open that never happened. Held rather than
        /// dropped, because the relaunched process may still be opened, and that open is
        /// the one real view the launch has.
        ///
        /// Cleared by that activation whether or not it reports: a paywall seated over the
        /// tab in the meantime leaves the report to the reveal, on the same rule that stops
        /// a covered load reporting.
        var launchReportOwed: Bool

        /// The day's log position a congratulation is currently owed to, or
        /// `nil` when none is showing.
        ///
        /// Raised by a log that COUNTED and cleared a `WaterLogCooldown.interval`
        /// later, so the line is on screen for exactly as long as the button is
        /// inert. That pairing is the whole design: the user who taps again
        /// inside the cooldown lands on a message explaining why nothing
        /// happened, and the refused tap itself pays out nothing - it neither
        /// raises this nor extends it.
        ///
        /// Purely cosmetic. The cooldown's guard reads log timestamps rather
        /// than this, so a lost or cancelled clear effect costs a lingering line
        /// and never a wrong guard.
        public var waterPraise: Int?

        /// When the ten-second `WaterLogCooldown` raised by the last log runs
        /// out, or `nil` when a log may be made now. Drives the quick-add
        /// button's countdown ring and its disabled state.
        ///
        /// Display state, not the rule. The guard itself reads timestamps -
        /// see `waterLogCooldownRemaining(now:)` - so it is right across a
        /// relaunch and a restore, which this field would not have seen, and
        /// cannot get stuck on a lost clear effect. Raised on every log that
        /// PERSISTED, including one past the daily allowance, because the button
        /// is inert either way and must say so either way; `waterPraise` above
        /// is the half that defers to the cap notice.
        public var waterCooldownEndsAt: Date?

        /// When this tank last accepted a water log, from any surface - the FAB,
        /// the wrist or the sheet - for the ten-second `WaterLogCooldown`.
        ///
        /// Half of the quick-add guard, and what the sheet is seeded with when it
        /// opens. A sheet log is persisted at `entryDate`, the moment the sheet
        /// *opened*, so the hydration log's own timestamps cannot say when it was
        /// made - for the FAB's guard or for a sheet reopened straight after it.
        var lastWaterLoggedAt: Date?

        /// Whether the tank scene is actually on screen and drawing. Both halves
        /// are needed and neither implies the other: backgrounding the app does
        /// not fire the view's `onDisappear`, so `isSceneVisible` stays true with
        /// the phone in a pocket, while switching tabs leaves the app
        /// foregrounded. Pushed to the simulation, which uses it to hold a stage
        /// transformation until there is someone to watch it.
        public var canAnimateScene: Bool { isSceneVisible && isForeground }

        /// Whether there is a day boundary worth watching for: an active tank, in front
        /// of someone.
        ///
        /// Both halves are load-bearing. `canAnimateScene` because a midnight timer is
        /// pointless in the background - iOS suspends the process, and the return to the
        /// foreground re-reads the clock anyway - and pointless on another tab, where
        /// nothing day-scoped is drawn. `phase == .active` because the notice, the pill
        /// and the day counter only exist on a running tank; a completed one renders its
        /// frozen archived stats and an empty one renders none of it.
        var isDayClockRunning: Bool { canAnimateScene && phase == .active }

        /// Whether this scene's lightning should be sounding thunder.
        ///
        /// Every clause tracks something the *flash* already depends on, because
        /// the one thing worse than silent lightning is thunder with no
        /// lightning:
        ///
        /// - the ambient bed's own predicate (`soundEnabled` + visible +
        ///   foregrounded), so thunder starts and stops exactly when the rain
        ///   it belongs to does;
        /// - **`!reduceMotion`**, because the backdrop suppresses the whole
        ///   weather layer there (`TankBackgroundView.animatesWeather`) - under
        ///   Reduce Motion there is no flash to answer;
        /// - **a storm scene**, resolved through the *same*
        ///   `SurfaceShimmerView.depthFraction` the backdrop and the share cards
        ///   use, off the *same* keyframe the backdrop is rendering. That
        ///   function's own note says it lives there because a rule restated per
        ///   caller is a rule free to drift; this is the third caller and it
        ///   inherits that guarantee rather than re-deriving "is this a storm";
        /// - **not completed**, which is the one place picture and sound part
        ///   company on purpose. The flash keeps going on the finished-tank
        ///   screen (it shares the active tank's backdrop instance), but the
        ///   ambient bed has already switched to the celebration loop, and
        ///   thunder cracking over *"Tank complete!"* would trample the payoff.
        ///   Thunder belongs to the journey's soundscape, and on that screen the
        ///   soundscape has moved on.
        public var isThunderAudible: Bool {
            soundEnabled
                && isSceneVisible
                && isForeground
                && !reduceMotion
                && currentTank?.isCompleted == false
                && SurfaceShimmerView.depthFraction(
                    for: simulation.activeKeyframe?.particleConfig
                ) != nil
        }

        /// Loop id the ambient audio is currently playing — a journey id, or
        /// the celebration loop on a completed tank — or nil when stopped.
        /// Lets the reducer emit a play/stop effect only on a real
        /// transition (became visible, backgrounded, journey changed) rather
        /// than on every lifecycle tick. Bookkeeping only — the audio service
        /// is the source of truth for what is actually sounding.
        public var audioJourneyID: String?

        /// How many ambient decisions have been made, stamped onto each command
        /// so the audio service can tell a newer one from an older one.
        ///
        /// It exists because `audioJourneyID` above is *optimistic*: it records
        /// what was asked for and is never reconciled against what is actually
        /// sounding. Each command travels in its own unstructured task, and two
        /// of them - stop the journey loop, start the celebration loop when a
        /// tank completes while its bed is still starting - can reach the
        /// service in either order. Landing them backwards left the journey loop
        /// under the celebration screen with `audioJourneyID` already reading
        /// the celebration loop, so no later lifecycle tick re-issued anything
        /// and only a relaunch cleared it. The stamp is what lets the service
        /// refuse the stale one.
        ///
        /// Counted up only when a decision actually CHANGES the desired loop, so
        /// it moves in step with `audioJourneyID` and a repeated lifecycle tick
        /// that changes nothing does not burn a number.
        public var ambientAudioSequence: Int

        @Presents public var waterLog: WaterLogFeature.State?
        /// The water-reminders schedule, presented straight from the tank's
        /// Reminders pill.
        ///
        /// Seated here rather than reached through the water-log sheet, even though
        /// that sheet keeps its own bell: this is a second, independent entry point
        /// to the same screen, and routing it through the sheet would make it a
        /// sheet-over-sheet with a water-log screen the user never asked for
        /// underneath it.
        @Presents public var waterReminders: WaterRemindersFeature.State?
        @Presents public var paywall: PaywallFeature.State?

        /// The colour-morph sheet, opened from the new-tank flow's naming step.
        ///
        /// It lives here rather than on that step because it spends money and
        /// the step is a navigation-stack element: confirming a tank collapses
        /// the path and cancels the in-flight effects of everything removed, so
        /// a purchase owned there could be cancelled after StoreKit had charged.
        /// Tank outlives the stack, and the sheet overlays the pushed picker
        /// exactly as the paywall does.
        @Presents public var morphOffer: MorphOfferFeature.State?

        /// The unspent morph credit, read here so tank creation can stamp the
        /// transaction onto the tank it is spent on and then close it.
        @Shared public var pendingMorph: PendingMorph?

        /// Colour morphs the active tank's species offers, re-derived on load
        /// and on every new tank rather than stored, because the bundled
        /// catalog is the source of truth and the species can change.
        ///
        /// Gated on the art being on disk, which is what lets the catalog ship
        /// ahead of its sprites: nothing is ever offered that cannot be drawn.
        public var morphOffers: [CreatureVariant]
        @Presents public var stats: StatsFeature.State?

        public init(
            currentTank: Shared<Tank?> = Shared(wrappedValue: nil, .currentTank),
            lifetimeSteps: Shared<Int> = Shared(wrappedValue: 0, .currentLifetimeSteps),
            hydrationLog: Shared<[HydrationEntry]> = Shared(wrappedValue: [], .hydrationLog),
            lifetimeTanksStarted: Shared<Int> = Shared(wrappedValue: 0, .lifetimeTanksStarted),
            galleryRecords: Shared<[GalleryRecord]> = Shared(wrappedValue: [], .galleryRecords),
            daysActive: Shared<Set<DayKey>> = Shared(wrappedValue: [], .daysActive),
            // Not a named key in `SharedKeys.swift` like its neighbours - the schedule's
            // storage is declared where it is written, as `URL.waterReminders`, and this
            // is the second reader of it. Injectable so tests get an isolated schedule.
            reminderSchedule: Shared<[HydrationReminder]> = Shared(
                wrappedValue: [],
                .fileStorage(URL.waterReminders)
            ),
            soundEnabled: Shared<Bool> = Shared(wrappedValue: false, .soundEnabled),
            entitlement: Shared<Entitlement> = Shared(wrappedValue: .notSubscribed, .iapEntitlements),
            // Injectable like its neighbours so a test gets an isolated credit
            // rather than whatever the on-disk slice happens to hold.
            pendingMorph: Shared<PendingMorph?> = Shared(wrappedValue: nil, .pendingMorph)
        ) {
            self._currentTank = currentTank
            self._lifetimeSteps = lifetimeSteps
            self._lifetimeTanksStarted = lifetimeTanksStarted
            self._galleryRecords = galleryRecords
            self._daysActive = daysActive
            self._reminderSchedule = reminderSchedule
            self._soundEnabled = soundEnabled
            self._pendingMorph = pendingMorph
            // `hydrationLog` is the single source of truth for water logs; thread
            // it into Progression so the water bar / creature stage derive the
            // per-tank count from it. TankFeature reads that count back via
            // `progression.computedWaterLogCount`, so it needn't store the slice.
            self.progression = ProgressionFeature.State(
                tank: currentTank,
                lifetimeSteps: lifetimeSteps,
                hydrationLog: hydrationLog
            )
            self.simulation = CreatureSimulationFeature.State()
            self._entitlement = entitlement
            self.errorAlert = ErrorAlert.State()
            self.reduceMotion = false
            self.canReadSteps = true
            self.isSceneVisible = false
            self.isForeground = true
            self.chromeNow = nil
            self.launchReportOwed = false
            self.waterPraise = nil
            self.waterCooldownEndsAt = nil
            self.lastWaterLoggedAt = nil
            self.audioJourneyID = nil
            self.ambientAudioSequence = 0
            self.morphOffers = []
        }

        // Computed view-phase. View switches on this; reducer never reads it.
        public var phase: Phase {
            guard let tank = currentTank else { return .empty }
            return tank.isCompleted ? .completed : .active
        }

        /// Whether the Premium crown is on the top row's pill block.
        ///
        /// Free users only, and on every screen but the completed one. The first
        /// half is the whole feature; the second is a judgement:
        ///
        /// - **Not the completed screen.** It is a trophy, and it already fires the
        ///   guided paywall itself at ordinals 1, 3, 6, 9. A crown sitting there is
        ///   either a second ask seconds after a dismissed one, or a sale button on
        ///   a celebration - which is the same thing the morph button refuses to
        ///   carry a price tag for. The user is one tap from the active screen.
        /// - **The empty state does get it, reversing the first cut.** That
        ///   exclusion was "onboarding has just presented the guided paywall", which
        ///   is true for a few seconds and then stops being: a user who declined it
        ///   comes back to this screen on every launch until they start a tank. It
        ///   also contradicted the pill's own premise - it exists because there was
        ///   no route to the paywall from the screen the app opens on, and for a
        ///   user with no tank this *is* that screen.
        ///
        /// Reading `entitlement` here rather than at the call site is what keeps
        /// the pill and `tank_viewed`'s `is_premium` in agreement by
        /// construction: they are the same Bool, so the impression count can
        /// never describe a row the user was not shown.
        public var showsPremiumPill: Bool {
            phase != .completed && !entitlement.isPremium
        }

        /// Whether the morph button is on the bottom row.
        ///
        /// Active tanks only, per the rule that a morph is editable right up
        /// until the tank completes and frozen the moment it archives. Also
        /// hidden when the species has no drawable morph, which is every
        /// premium species in v1.
        public var showsMorphButton: Bool {
            phase == .active && !morphOffers.isEmpty
        }

        /// Re-derive `morphOffers` from the active tank's species.
        ///
        /// Called on load and on every new tank rather than cached, for the
        /// reason the naming step re-derives its own: the species changes, and
        /// the art gate's answer changes the day the sprites ship.
        public mutating func resolveMorphOffers(using repository: any VariantRepository) {
            guard let species = currentTank?.companionSpecies else {
                morphOffers = []
                return
            }
            morphOffers = repository
                .variants(forSpeciesID: species.id)
                .filter { species.resolvesEveryStage(variant: $0.id) }
        }

        /// Whether to show the "steps aren't reaching Pixfin" prompt under the
        /// steps bar.
        ///
        /// Shown for the whole life of a running tank rather than only once the
        /// water bar fills, because the tank is unfinishable from the moment it
        /// starts: completion is AND-gated on both bars, and with no step access
        /// the steps bar is pinned at 0. Waiting for the stuck state would tell
        /// the user only after they had spent a tank's worth of water logs on it.
        /// Suppressed on a completed tank, which has nothing left to gate.
        public var showsStepsConnectPrompt: Bool {
            phase == .active && !canReadSteps
        }

        /// Whether the connect prompt is on a tank screen someone is looking at, which is
        /// the condition its impression is counted on when an access answer turns it on.
        ///
        /// Every clause that declines has a later report of the tank that counts the prompt
        /// instead, which is what keeps it to one impression per appearance: the app in the
        /// foreground with no launch report owed (else the first activation's owed report),
        /// the tank tab on screen (else the switch back to it), and none of the five sheets
        /// this feature presents over the tank (else that sheet's close). The creature-detail
        /// sheet belongs to the simulation and its close re-reports nothing, so it does not
        /// hold the count back.
        ///
        /// One order would count twice, and is accepted: a probe landing after the tab has
        /// appeared but before its load has reported. The load reads the prompt as drawn and
        /// counts it again. Production has never seen the probe beat the load - `tank_viewed`
        /// led it by 4ms to 706ms in every session measured - and closing the gap would need
        /// a loaded flag on this state that every exhaustive load test would have to assert.
        var isStepsConnectPromptInFront: Bool {
            showsStepsConnectPrompt
                && isForeground
                && isSceneVisible
                && !launchReportOwed
                && waterLog == nil
                && waterReminders == nil
                && paywall == nil
                && morphOffer == nil
                && stats == nil
        }

        /// Whether the day's water allowance is spent, for a tank that has one.
        ///
        /// Three-valued on purpose. `nil` is "there is no allowance to speak
        /// of" - no tank, a completed one, or a tank started before the cap
        /// shipped - and is what keeps the analytics denominator honest: a
        /// `false` there would count opens that never had a cap toward the share
        /// of opens where it went unspent, and pre-cap tanks would drag that
        /// share down for as long as they stay in flight.
        ///
        /// `true` from the log that *reaches* the cap until midnight, so the
        /// notice lands as an achievement rather than as a correction after a
        /// log that went nowhere: the user is told where they stand before they
        /// tap a fifth time, not after. Because it only ever turns true once the
        /// cap is met, no unmet daily target is ever put on screen.
        public func dailyWaterCapReached(
            now: Date,
            calendar: Calendar = .current
        ) -> Bool? {
            guard phase == .active else { return nil }
            return progression.todayWaterCapState(now: now, calendar: calendar)?.isReached
        }

        /// Whether to show the "today's water is in" notice under the water bar.
        ///
        /// Reads the one derivation above rather than repeating its guards, so
        /// `dailyWaterCapReached == true` and "the notice is on screen" are the
        /// same statement by construction - which is what lets the analytics
        /// property double as the notice's impression count.
        public func showsDailyWaterCapNotice(
            now: Date,
            calendar: Calendar = .current
        ) -> Bool {
            dailyWaterCapReached(now: now, calendar: calendar) == true
        }

        /// The creature's current growth stage paired with its index in the
        /// species's ladder - `nil` when no tank is mounted.
        ///
        /// Both halves are derived from ONE water segment, so a caller cannot
        /// report a stage id and an index that describe different stages. That
        /// invariant is the reason this is a single property returning a pair
        /// rather than two.
        ///
        /// It backs `creatureContext`, the analytics payload four events share
        /// across two modules - so the derivation lives here rather than at each
        /// call site, and `AppRoot` (which composes `Tank` but does not link
        /// `Progression`) can report a stage without reaching
        /// `ProgressionBudgets` itself.
        public var creatureStage: (stage: GrowthStage, index: Int)? {
            guard let species = currentTank?.companionSpecies else { return nil }
            // The floored stage, not the raw segment: this is what every event carrying a
            // creature reports, and it has to be the stage on screen rather than the one the
            // bar would imply after a deletion.
            let index = progression.computedStageIndex
            return (
                ProgressionBudgets.growthStage(forWaterSegment: index, species: species),
                index
            )
        }

        /// The gallery record for the currently-completed tank, if any.
        /// Derived (not stored) so it survives relaunch with no extra
        /// persisted state: archiving is automatic at completion and the
        /// gallery is append-only, so the record for `currentTank` is always
        /// resolvable by its unique `tankID`. Drives the completed-scene
        /// "Celebrate" affordance and the celebration-screen payload.
        public var completedRecord: GalleryRecord? {
            guard let tank = currentTank, tank.isCompleted else { return nil }
            return galleryRecords.first { $0.tankID == tank.id }
        }

        /// The gallery record to Share for the completed tank: the archived
        /// record if it's resolvable in `galleryRecords`, otherwise one derived
        /// from `currentTank`. Mirrors `stats`' defensive fallback so Share
        /// works even when the archived record can't be found — e.g. DEBUG's
        /// in-memory gallery resets to its seed on relaunch while the completed
        /// tank persists, so `completedRecord` is nil while the completed scene
        /// (and its Share pill) are still on screen. The derived record is
        /// render-only, never persisted: `id`/`seed` key off the tank id and
        /// `dailyEffort` stays empty (the portrait card doesn't use it).
        /// Water logs recorded today (same calendar day as `now`) — the number
        /// on the water quick-stat pill and the "Today" line of the
        /// in-progress share card. Derived from the lifetime hydration log
        /// threaded through Progression; `now` is passed in so both callers
        /// stay deterministic under test and snapshot.
        public func todayWaterLogCount(now: Date, calendar: Calendar = .current) -> Int {
            progression.hydrationLog
                .filter { calendar.isDate($0.loggedAt, inSameDayAs: now) }
                .count
        }

        /// Seconds before quick-add may log again, or `nil` when it may log now.
        ///
        /// The later of two windows, because neither timestamp is right on its
        /// own. The hydration log's newest entry is right across a relaunch and a
        /// restore, but a sheet log is stamped with the moment the sheet opened:
        /// after a sheet that sat open for a minute the newest entry reads a
        /// minute old, and reading it alone let a FAB or wrist tap through inside
        /// the sheet log's window. `lastWaterLoggedAt` covers that, but it cannot
        /// see a log from before a relaunch, which is what the first half is for.
        ///
        /// Both halves err open the way `WaterLogCooldown` does, so a clock that
        /// went backwards cannot lock the button out.
        func waterLogCooldownRemaining(now: Date) -> TimeInterval? {
            [
                WaterLogCooldown.remaining(in: progression.hydrationLog, now: now),
                WaterLogCooldown.remaining(after: lastWaterLoggedAt, now: now),
            ]
            .compactMap { $0 }
            .max()
        }

        /// Water reminders that will actually fire - the number on the Reminders pill.
        ///
        /// Enabled rather than total, because a switched-off reminder does not remind
        /// you, and a pill reporting three while none of them fires is worse than no
        /// pill. Zero is a real answer here rather than an empty state: "you have none"
        /// is the thing this pill most needs to say, on a screen where the feature it
        /// opens went unfound for the whole of v1.
        public var enabledReminderCount: Int {
            reminderSchedule.lazy.filter(\.isEnabled).count
        }

        public var shareableRecord: GalleryRecord? {
            if let completedRecord { return completedRecord }
            guard let tank = currentTank, tank.isCompleted else { return nil }
            let completedAt = tank.completedAt ?? tank.startedAt
            return GalleryRecord(
                id: tank.id,
                tankID: tank.id,
                tankOrdinal: tank.tankOrdinal,
                creatureName: tank.companionName,
                species: tank.companionSpecies,
                theme: tank.companionSpecies.theme,
                journeyID: tank.journeyID,
                waterSegmentsPerBar: tank.waterSegmentsPerBar,
                stepsSegmentsPerBar: tank.stepsSegmentsPerBar,
                startedAt: tank.startedAt,
                completedAt: completedAt,
                daysToComplete: TankDayCounter.dayNumber(startedAt: tank.startedAt, now: completedAt),
                totalSteps: max(0, lifetimeSteps),
                // Raw, matching the archived record this stands in for: a
                // gallery record reports what the user did, not what the tank
                // credited.
                totalWaterLogs: progression.computedWaterLogCount,
                decorPlacements: tank.decorPlacements,
                seed: UInt64(truncatingIfNeeded: tank.id.uuidString.hashValue),
                variantID: tank.variantID,
                purchasedMorphs: tank.purchasedMorphs
            )
        }
    }

    @CasePathable
    public enum Phase: Hashable, Sendable {
        case empty
        case active
        case completed
    }

    // MARK: Action

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)

        // Lifecycle
        case onLoad
        /// The completed-tank scene became visible (initial completion, tab
        /// return, pop-back from the celebration screen, or relaunch onto a
        /// completed tank). Replays the in-scene bloom so the moment lands
        /// every time — completion detection is one-shot and never re-fires
        /// on load, so without this the scene is visually identical to an
        /// in-progress tank.
        case completedSceneAppeared

        // User-initiated
        case createFirstTankTapped
        case startNewTankTapped
        case quickAddWaterTapped(WaterLogSource)
        /// The screen behind a sheet is showing again, so it announces itself.
        ///
        /// Deferred to its own action rather than emitted on the dismissal directly. The
        /// analytics closure runs before the base reducer, so a parent announcing on a
        /// child's delegate emits *ahead* of the child's own event for that same delegate -
        /// which stamped `onboarding_completed` with `settings` instead of `onboarding`. A
        /// follow-up action always lands after the child is finished.
        case screenReappeared
        /// A CloudKit restore finished seating a tank that was absent at launch.
        ///
        /// Sent by the app root, which is where the restore lands, so the tank tab can
        /// re-report itself with the creature it now has.
        case cloudRestoreCompleted
        /// The tab became visible again, so its view event re-fires alongside the screen.
        ///
        /// Without it `$screen` counts tab visits while this feature's `*_viewed` counts app
        /// launches, because `.onLoad` is `@State`-backed and a tab view is never destroyed.
        /// Two denominators for one tab is a trap; this makes them the same number.
        case tabReappeared
        case viewWaterLogsTapped
        /// The Stats pill was tapped - presents the Stats sheet.
        ///
        /// Named for what the pill is rather than for the days-active count it
        /// used to carry; the shipped analytics id and accessibility id both
        /// still say "days" because those are wire contracts and this is not.
        case statsPillTapped
        /// The Reminders pill was tapped - presents the water-reminders schedule.
        ///
        /// The bell inside the water-log sheet stays where it is; this is an
        /// additional door to the same screen, added because across the whole
        /// install base the buried one was opened zero times.
        case remindersPillTapped
        /// The Premium crown pill was tapped - opens the standard paywall sheet.
        ///
        /// One action for both screens that draw the crown; the reducer reads the
        /// phase to decide whether the sheet reports `tank_pill` or
        /// `empty_tank_pill`.
        ///
        /// No analytics of its own: `paywall_viewed` fires on the sheet that this
        /// action seats, so a tap event would be 1:1 with it. The two count-pill
        /// taps carry events because they open something the paywall funnel
        /// cannot see.
        case premiumPillTapped
        /// The connect prompt under the steps bar was tapped. The reducer only
        /// records the event; opening the Health app is the view's job via
        /// `@Environment(\.openURL)`, matching how Stats and Settings do it.
        case connectAppleHealthTapped
        /// A steps-access answer turned the connect prompt on while the tank was in front of
        /// someone. Analytics only - sent by the effect `State.reduce(canReadSteps:)` returns,
        /// because the answer arrives as a push from the parent rather than as an action this
        /// feature's analytics could see.
        case stepsConnectPromptAppeared
        case shareCompletionTapped
        /// Share the ACTIVE tank as a day-N progress report (the Share pill on
        /// the in-progress screen). Distinct from `shareCompletionTapped`,
        /// which shares the finished creature's trophy portrait.
        case shareProgressTapped

        // SwiftUI environment changes propagated into the reducer
        case reduceMotionChanged(Bool)

        // Ambient-audio lifecycle (view → reducer → AmbientAudioService)
        /// The Home tab became / stopped being the on-screen tab (view
        /// `onAppear` / `onDisappear`). Gated against `isForeground`.
        case sceneVisibilityChanged(Bool)
        /// The app entered / left the foreground (`scenePhase == .active`). Besides
        /// the audio lifecycle, a return asks a presented stats sheet to re-probe
        /// steps access: its connect prompt sends the user to the Health app and
        /// they come straight back to a sheet that loaded once. The first activation
        /// also delivers a launch report the tab held back while it loaded out of sight.
        case foregroundChanged(Bool)
        /// The local calendar day rolled over under a tank that is on screen.
        ///
        /// Sent by the midnight effect `isDayClockRunning` arms, and the only thing that
        /// can tell this screen the day moved: nothing else arrives at midnight, and the
        /// signals that do arrive - a water log, a step delivery, a watch snapshot - all
        /// mutate slices no view in the chain observes, so they re-render the bar around
        /// a clock nobody re-read.
        ///
        /// Refreshes `chromeNow` and re-arms for the following day. Re-arming from here
        /// rather than looping inside the effect keeps one gate on the whole thing: the
        /// next tick goes back through `dayTick(state:)` and so answers to a tank that
        /// completed, a tab switch or a backgrounding in the same breath.
        case dayChanged
        /// Re-evaluate playback because the active journey changed (a new tank
        /// was confirmed) without a visibility/foreground transition. Sent from
        /// the view on `currentTank.journeyID` change.
        case ambientAudioReevaluate
        /// The in-scene speaker toggle was tapped — flips `soundEnabled` and
        /// starts/stops the soundscape accordingly.
        case soundToggled
        /// The morph button on the bottom row was tapped — opens the morph
        /// sheet on a running tank, which is the surface the naming step's row
        /// cannot be: that step opens once per tank, and a tank runs a fortnight.
        case morphButtonTapped

        // Effect results
        case waterLogResult(Result<WaterLogOutcome, Error>)
        /// The ten-second window a log opened has closed: the button is live
        /// again and the congratulation, if there was one, is owed no longer.
        case waterCooldownFinished
        case milestoneScheduleResult(Result<Void, Error>)
        /// Per-day breakdown for a just-archived tank, computed off the main
        /// thread (per-day steps need a HealthKit query). Patches the matching
        /// gallery record's `dailyEffort` by `tankID`.
        case dailyEffortComputed(tankID: UUID, Result<[DayEffort], Error>)

        // Parent-driven new-tank commit (dispatched from TankNavigationStack
        // when the naming step emits `.delegate(.confirmed(...))`).
        case newTankConfirmed(
            theme: SpeciesTheme,
            journey: Journey,
            species: Species,
            name: String,
            variantID: String?
        )

        // Child reducers / presentations
        case progression(ProgressionFeature.Action)
        case simulation(CreatureSimulationFeature.Action)
        case waterLog(PresentationAction<WaterLogFeature.Action>)
        case waterReminders(PresentationAction<WaterRemindersFeature.Action>)
        case paywall(PresentationAction<PaywallFeature.Action>)
        case morphOffer(PresentationAction<MorphOfferFeature.Action>)
        case stats(PresentationAction<StatsFeature.Action>)
        case errorAlert(ErrorAlert.Action)

        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// Forwarded by AppRoot to HealthSync's `.waterLogged(entry)` action so
        /// the entry mirrors to Apple Health (count-based — the HealthKit
        /// boundary writes a hidden canonical sample volume).
        case waterLogged(HydrationEntry)
        /// Tank-completion broadcast. AppRoot may invalidate other tabs (e.g.
        /// the gallery already auto-mirrors via @Shared but its on-screen
        /// list might want a refresh).
        case tankCompleted(Tank)
        /// Parent (TankNavigationStack) should push the new-tank flow
        /// (`ThemePickerFeature` → `SpeciesPickerFeature` → `CreatureNamingFeature`)
        /// onto its path, starting with the theme step. Emitted by both the
        /// empty-state "create first tank" CTA and the completed-scene
        /// "Start a new tank" CTA.
        case openNewTankFlow
        /// A fresh tank was just created (`newTankConfirmed`). AppRoot forwards
        /// this to HealthSync's `.reanchor` so the step observer re-anchors at
        /// the new tank's `startedAt` (per-tank step counting).
        case tankStarted
    }

    // MARK: Localized constants (exposed for tests per the bundle-resolution rule)

    public static let completionPushTitle = String(
        localized: "Tank.Completion.Push.Title",
        bundle: .module
    )
    public static let completionPushBody = String(
        localized: "Tank.Completion.Push.Body",
        bundle: .module
    )
    public static let saveErrorTitle = TextState("Tank.Error.SaveFailed.Title", bundle: .module)
    public static let saveErrorBody = TextState("Tank.Error.SaveFailed.Body", bundle: .module)

    // MARK: Dependencies

    @Dependency(\.hydrationRepository)   var hydrationRepository
    @Dependency(\.healthKitService)      var healthKitService
    @Dependency(\.notificationsService)  var notificationsService
    @Dependency(\.applicationStateService) var applicationStateService
    @Dependency(\.reviewPromptService)   var reviewPromptService
    @Dependency(\.hapticsService)        var hapticsService
    @Dependency(\.sharingService)        var sharingService
    @Dependency(\.morphPurchaseService)  var morphPurchaseService
    @Dependency(\.variantRepository)     var variantRepository
    @Dependency(\.journeyRepository)     var journeyRepository
    @Dependency(\.ambientAudioService)   var ambientAudioService
    @Dependency(\.soundEffectService)    var soundEffectService
    @Dependency(\.date.now)              var now
    // The generator, not the snapshot: the thunder scheduler is a long-running
    // loop and has to re-read the wall clock on every pass to stay drift-free.
    @Dependency(\.date)                  var date
    @Dependency(\.continuousClock)       var clock
    @Dependency(\.uuid)                  var uuid

    // MARK: Body

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.progression, action: \.progression) { ProgressionFeature() }
        Scope(\.simulation,  action: \.simulation)  { CreatureSimulationFeature() }
            // A reaction starting — a tap blip, a double-tap fart, or a periodic
            // celebration beat — flips `simulation.activeReaction` non-nil. Play
            // that reaction's one-shot SFX over the ambient bed. Gated on the
            // same predicate as the ambient loop (sound on + scene visible +
            // foregrounded) so an off-screen or backgrounded celebration beat
            // stays silent. CreatureSimulation owns the reaction lifecycle but is
            // kept free of audio/AppDependencies deps, so playback is
            // orchestrated here, where the sound service and the `soundEnabled`
            // flag already live.
            .onChange(of: \.simulation.activeReaction) { _, reaction in
                Reduce { state, _ in
                    guard
                        let reaction,
                        state.soundEnabled, state.isSceneVisible, state.isForeground
                    else { return .none }
                    return .run { [soundEffectService] _ in
                        await soundEffectService.play(reaction.soundEffectName)
                    }
                }
            }
            // A growth-stage advance — or the completion bloom, which reuses the
            // same transition — flips `simulation.activeStageTransition` non-nil.
            // Play the one-shot stage-up flourish, gated like the reaction cue.
            .onChange(of: \.simulation.activeStageTransition) { _, transition in
                Reduce { state, _ in
                    guard
                        transition != nil,
                        state.soundEnabled, state.isSceneVisible, state.isForeground
                    else { return .none }
                    return .run { [soundEffectService] _ in
                        await soundEffectService.play(SoundEffectID.stageUp)
                    }
                }
            }
        Scope(\.errorAlert,  action: \.errorAlert)  { ErrorAlert() }

        Reduce { state, action in
            // Run the action-specific handler first, then re-push the
            // simulation's rendering inputs so the SpriteKit scene reads the
            // latest derived targets on its next `update(_:)` tick. Push is
            // O(1) and idempotent — calling it on actions that don't move
            // any input is a no-op recomputation.
            let effect = self.core(state: &state, action: action)
            self.pushSimulationInputs(state: &state)
            return effect
        }
        .ifLet(\.$waterLog,       action: \.waterLog)       { WaterLogFeature() }
        .ifLet(\.$waterReminders, action: \.waterReminders) { WaterRemindersFeature() }
        .ifLet(\.$paywall,        action: \.paywall)        { PaywallFeature() }
        .ifLet(\.$morphOffer,     action: \.morphOffer)     { MorphOfferFeature() }
        .ifLet(\.$stats,          action: \.stats)          { StatsFeature() }
        // Thunder for the storm journey's lightning, scheduled against the
        // strike times the backdrop is drawing from (`WeatherClock` +
        // `StormFlashView.nextStrike`) rather than baked into the ambient loop.
        //
        // **A one-shot is the only thing that can actually line up.** The loop
        // is 28 s, the strike interval ~8 s, and the loop starts whenever
        // `play()` is called - three numbers that share no period and no phase,
        // so a thunder layer inside the bed could match the *rate* of the
        // flashes and never an individual one. It also stops the bed paying for
        // it: the loops are normalised to −29.3 LUFS integrated, so carrying one
        // big low-frequency event forced the rain down 2.91 dB to keep the file
        // at target. With the thunder out, the rain ships at spec and is 2.9 dB
        // louder than it was.
        //
        // Attached out here, after the `ifLet`s, so it also sees state a
        // presented child moved - a water log from the sheet completing the tank
        // has to stop the thunder just as surely as backgrounding does.
        .onChange(of: \.isThunderAudible) { _, audible in
            Reduce { _, _ in
                guard audible else { return .cancel(id: CancelID.thunder) }
                return .run { [soundEffectService, clock, date] _ in
                    // Walks the schedule rather than sleeping a fixed interval:
                    // `cursor` only ever moves forward, and every wait is
                    // recomputed against the live clock, so the loop cannot
                    // accumulate drift and cannot fire twice for one strike.
                    var cursor = WeatherClock.elapsed(at: date.now)
                    while !Task.isCancelled {
                        // Never chase strikes that are already past - a clock
                        // that jumped (a long sleep, a timezone edit) would
                        // otherwise replay every strike it missed in a burst.
                        cursor = max(cursor, WeatherClock.elapsed(at: date.now))
                        let strike = StormFlashView.nextStrike(after: cursor)
                        let wait = strike.time + ThunderCue.lag
                            - WeatherClock.elapsed(at: date.now)
                        if wait > 0 { try await clock.sleep(for: .seconds(wait)) }
                        await soundEffectService.play(strike.cue.soundEffectName)
                        cursor = strike.time
                    }
                }
                // `cancelInFlight` because a doubled scheduler is the loudest
                // way this can fail - two loops on the same schedule would fire
                // every cue twice, a beat apart. The false→true transitions are
                // already paired with a cancel, so this is insurance rather than
                // the mechanism.
                .cancellable(id: CancelID.thunder, cancelInFlight: true)
            }
        }
        // The midnight refresh for the day-scoped chrome: the Water pill's count, the
        // "today's water is in" notice and the day counter. Nothing else reaches this
        // screen at a day boundary, so without it a tank left open across midnight
        // renders yesterday's answers indefinitely - the state to be in at 1am, since
        // the only thing that clears it is a view lifecycle event the user has to cause.
        //
        // Declarative rather than armed by hand from `.onLoad` / `foregroundChanged` /
        // `sceneVisibilityChanged`: one predicate covers every way this screen arrives
        // and leaves, including the ones a child causes. `chromeNow` is refreshed on the
        // way in for the case the view cannot self-heal - a tab return does not
        // necessarily re-run `TankView.body`, where a scene-phase change does - and the
        // false edge cancels, so a sleeping tick never outlives the screen.
        //
        // Attached out here, after the `ifLet`s, for the same reason the thunder
        // scheduler is: a water log from the sheet completing the tank has to stop the
        // tick just as surely as backgrounding does.
        .onChange(of: \.isDayClockRunning) { _, running in
            Reduce { state, _ in
                guard running else { return .cancel(id: CancelID.dayTick) }
                state.chromeNow = self.now
                return self.dayTick(state: state)
            }
        }
        .analytics(Self.mapAnalytics)
    }
}

// MARK: - Core reduce

extension TankFeature {

    private func core(state: inout State, action: Action) -> Effect<Action> {
        switch action {

        case .binding:
            return .none

        case .onLoad:
            // The analytics map reports a load only while the app is in the foreground; one
            // out of sight leaves the report to the first activation, which this records.
            state.launchReportOwed = !state.isForeground
            state.resolveMorphOffers(using: variantRepository)
            if state.currentTank != nil {
                return .send(.progression(.start))
            }
            return .none

        case .completedSceneAppeared:
            #if DEBUG
            // Screenshot capture (03_Completed): skip the transient bloom replay so the still-
            // mounted creature settles into its frozen hero pose. The bloom sets
            // `activeStageTransition`, which blocks the pose freeze in `TankScene` — without this
            // the creature renders mid-animation. The sustained celebration aura (a SwiftUI
            // overlay, not this SKScene transition) is unaffected.
            if UITestLaunchArgument.screenshotPose.isEnabled { return .none }
            #endif
            // Re-fire the in-scene bloom on every appearance of the
            // completed scene. CreatureSimulation guards against stacking
            // (`activeStageTransition == nil`), so the bloom fired at the
            // completion instant isn't restarted, and a non-completed tank
            // (defensive) does nothing.
            guard state.currentTank?.isCompleted == true else { return .none }
            return .send(.simulation(.completionBloom))

        case .morphButtonTapped:
            // Re-read the guard rather than trusting the view: a step delivery
            // or a watch log can complete the tank between the render that drew
            // the button and the tap that reaches here.
            guard
                let tank = state.currentTank,
                !tank.isCompleted,
                !state.morphOffers.isEmpty
            else { return .none }
            state.morphOffer = MorphOfferFeature.State(
                species: tank.companionSpecies,
                variants: state.morphOffers,
                entryPoint: .tank,
                // What this tank has already bought. $0.99 buys one morph, so
                // a different variety is a second purchase and re-selecting an
                // owned one is free - and the sheet is the only thing that can
                // tell the two apart, because a free user's credit is spent and
                // gone by the time they come back to change their mind.
                ownedVariantIDs: Set(tank.purchasedMorphs.keys),
                // Open on the creature that is actually in the tank. Otherwise
                // the sheet describes a fish the user is not looking at, and
                // its CTA re-applies the wrong one.
                selecting: tank.variantID
            )
            return .none

        // MARK: New-tank flow entry points

        case .createFirstTankTapped, .startNewTankTapped:
            // Parent (TankNavigationStack) intercepts this delegate and
            // pushes the ThemePicker (newTank mode) onto its stack path.
            // Both the empty-state CTA and the completed-scene "Start a new
            // tank" CTA funnel through the same new-tank flow.
            return .send(.delegate(.openNewTankFlow))

        case let .newTankConfirmed(_, journey, species, name, variantID):
            // Journey is now explicit — picked by the user in the
            // JourneyPickerFeature step between theme and species. The
            // repository default is still the seed for the picker's
            // initial selection; render paths fall back to it if a tank's
            // journey id ever fails to resolve at render time.
            state.beginNewTank(
                species: species,
                name: name,
                journeyID: journey.id,
                // n growth stages → n-1 water segments. The creature starts
                // at stage 0 and each segment crossing is one of the n-1
                // transitions to the terminal stage, so the bar fills exactly
                // when the creature matures (no dead final segment). `max(1,)`
                // floors a hypothetical 1-stage species at a usable bar.
                waterSegmentsPerBar: max(1, species.stageCount - 1),
                stepsSegmentsPerBar: journey.segmentsPerBar,
                now: now,
                tankID: uuid(),
                variantID: variantID,
                // A subscriber's morph costs nothing and spends no credit, so
                // there is no transaction to record and nothing to commit below.
                // If they happen to be holding an unspent credit from before
                // they subscribed it survives untouched - they did not use it,
                // and it is waiting if they ever lapse.
                purchasedMorphs: Self.purchase(
                    of: variantID,
                    payingWith: state.entitlement.isPremium ? nil : state.pendingMorph
                )
            )
            // The species just changed, so the button's offers have to be
            // re-derived before the tank screen draws one for the wrong fish.
            state.resolveMorphOffers(using: variantRepository)
            if let newTank = state.currentTank {
                var effects: [Effect<Action>] = [
                    .send(.progression(.tankStarted(newTank))),
                    // Re-anchor HealthSync's step observer at this tank's
                    // startedAt so steps count per-tank.
                    .send(.delegate(.tankStarted)),
                ]
                // Finish the morph transaction only now, and only from inside
                // this guard. The credit is deliberately held open until the
                // tank that spends it exists, so a user who pays and then loses
                // the app before starting the tank still gets their morph from
                // the replay. Running this outside the guard would burn the
                // credit with no tank to show for it.
                //
                // `beginNewTank` is synchronous and its `$currentTank.withLock`
                // has already landed by the time any returned effect starts, so
                // the tank really is on disk before the transaction is closed.
                if let transactionID = newTank.purchasedMorphs.values.first {
                    effects.append(.run { [morphPurchaseService] _ in
                        await morphPurchaseService.commitSpentMorph(transactionID: transactionID)
                    })
                }
                return .merge(effects)
            }
            return .none

        // MARK: Quick-add water

        case let .quickAddWaterTapped(source):
            guard
                let tank = state.currentTank,
                !tank.isCompleted
            else { return .none }
            // Two drinks cannot be ten seconds apart, so this tap records
            // nothing. Deliberately silent: no log, no haptic, no number moving,
            // no message. A rejected tap that still paid out in some other
            // currency would be the same slot machine with a different token,
            // and the payout is what trained the burst tapping in the first
            // place. The praise line raised by the log that *did* count is
            // already on screen for exactly this window, so the user is not left
            // with an unexplained dead button.
            guard state.waterLogCooldownRemaining(now: now) == nil else {
                return .none
            }
            return .run { [hydrationRepository, now] send in
                await send(.waterLogResult(
                    Result { WaterLogOutcome(
                        entry: try await hydrationRepository.add(on: now),
                        source: source
                    ) }
                ))
            }

        case let .waterLogResult(.success(outcome)):
            state.recordActivityToday(now: now)
            // A wrist log can land while the sheet is open, and the sheet's guard
            // knows only the logs it made or loaded - so pass this one in, or a
            // sheet tap straight after it logs again inside its window. Guarded on
            // presence, because a presented action sent to a nil child is a runtime
            // warning, and read before the merge below takes `&state`.
            let sheetCooldown: Effect<Action> = state.waterLog != nil
                ? .send(.waterLog(.presented(.loggedElsewhere(at: now))))
                : .none
            return .merge(
                .send(.progression(.waterLogged(outcome.entry))),
                .send(.delegate(.waterLogged(outcome.entry))),
                waterLogHaptic(source: outcome.source),
                beginWaterCooldown(&state),
                sheetCooldown
            )

        case .waterCooldownFinished:
            state.waterPraise = nil
            state.waterCooldownEndsAt = nil
            // "You can log again." The only cue in the app that reports a state
            // change the user did not just cause, which is exactly why it is
            // gated: the ring it closes is on the tank screen, so a buzz owed
            // to it is only meaningful while that screen is actually in front
            // of someone. `canAnimateScene` is the composite that already means
            // that (visible tab + foregrounded app), and reusing it keeps the
            // answer in one place. Ungated this fires in a pocket ten seconds
            // after a wrist log, or on the Gallery tab, for a button nobody is
            // looking at.
            //
            // A sheet covering the tank does NOT fire the presenter's
            // `onDisappear`, so the flag stays true with the water-log sheet up
            // - correct, since that sheet's own CTA is waiting on this same
            // window.
            guard state.canAnimateScene else { return .none }
            return .run { [hapticsService] _ in await hapticsService.cooldownFinished() }

        case .waterLogResult(.failure):
            return .send(.errorAlert(.show(
                title: TankFeature.saveErrorTitle,
                message: TankFeature.saveErrorBody
            )))

        // MARK: WaterLog sheet

        case .viewWaterLogsTapped:
            // Pass the dependency-controlled `now` rather than letting
            // `WaterLogFeature.State.init`'s default `Date()` fire — the
            // default reads the real wall clock, which makes test diffs
            // flake by milliseconds (the test's expected closure and the
            // reducer call `Date()` at slightly different moments).
            //
            // Seeded with the last log this tank accepted, because the sheet's own
            // entries cannot tell it: a sheet log carries the moment its sheet
            // opened, so a sheet reopened straight after logging would otherwise
            // read that log as long past and let the next tap through.
            state.waterLog = WaterLogFeature.State(
                entryDate: now,
                lastLoggedAt: state.lastWaterLoggedAt
            )
            return .none

        case let .waterLog(.presented(.delegate(.logged(entry)))):
            state.recordActivityToday(now: now)
            return .merge(
                .send(.progression(.waterLogged(entry))),
                .send(.delegate(.waterLogged(entry))),
                // The sheet's Log button gets the same tap the FAB does. Unlike
                // the praise line below, this one is actually felt at the moment
                // it is earned - a haptic belongs to the device, not to whichever
                // view happens to be covering the tank.
                waterLogHaptic(source: .sheet),
                // Raised for a sheet log too. The line renders under the water
                // bar, which the sheet covers, so it is not seen until the sheet
                // is dismissed - by which time it may already have expired. That
                // is the right way round: the praise belongs to the tank screen,
                // and re-raising it on dismissal would congratulate a log made
                // minutes ago.
                beginWaterCooldown(&state)
            )

        case .waterLog(.presented(.delegate(.dismissed))):
            state.waterLog = nil
            return .send(.screenReappeared)

        // The interactive swipe: `ifLet` has already nil'd the presentation, so there is
        // nothing to clear - only the announcement is owed.
        case .waterLog(.dismiss), .waterReminders(.dismiss), .stats(.dismiss):
            return .send(.screenReappeared)

        case .screenReappeared, .cloudRestoreCompleted, .tabReappeared:
            return .none

        case let .waterLog(.presented(.delegate(.deletedEntry(id)))):
            return .send(.progression(.waterLogRemoved(id)))

        case .waterLog:
            return .none

        // MARK: WaterReminders sheet

        case .remindersPillTapped:
            // Handed this feature's own `Shared` rather than letting the child build one
            // from the same file key. Both resolve to one store in production either
            // way, so this changes no behaviour there - what it buys is that the link is
            // stated instead of coincidental, and that it holds in a test, where an
            // injected schedule would otherwise reach the pill and not the sheet.
            state.waterReminders = WaterRemindersFeature.State(
                reminders: state.$reminderSchedule
            )
            return .none

        case .waterReminders(.presented(.delegate(.dismissed))):
            state.waterReminders = nil
            return .send(.screenReappeared)

        case .waterReminders:
            return .none

        // MARK: Stats

        case .stats(.presented(.delegate(.dismissed))):
            state.stats = nil
            return .send(.screenReappeared)

        case .stats:
            return .none

        // MARK: Reduce motion (env → reducer → simulation push)

        case let .reduceMotionChanged(value):
            state.reduceMotion = value
            return .none

        // MARK: Ambient audio (view lifecycle → reducer → audio service)

        case let .sceneVisibilityChanged(visible):
            state.isSceneVisible = visible
            // Sequenced rather than inlined into `.merge(...)`: passing `&state`
            // to one argument while reading it for another is overlapping access.
            let visibilityAudio = updateAmbientAudio(state: &state)
            return .merge(visibilityAudio, resumeParkedTransformation(state: &state))

        case let .foregroundChanged(foreground):
            state.isForeground = foreground
            // The first activation settles an owed launch report: the analytics map has
            // already delivered it off the pre-base flag, or left it to the reveal when a
            // paywall covers the tab. Either way nothing is owed after it.
            if foreground { state.launchReportOwed = false }
            let foregroundAudio = updateAmbientAudio(state: &state)
            // Routed through here rather than observed by the sheet's own view:
            // this reducer already carries the signal and owns the presentation,
            // which keeps the edge where a test can see it. Guarded on presence,
            // because a presented action sent to a nil child is a runtime warning.
            let statsRefresh: Effect<Action> = foreground && state.stats != nil
                ? .send(.stats(.presented(.refreshStepsAccess)))
                : .none
            return .merge(
                foregroundAudio,
                resumeParkedTransformation(state: &state),
                statsRefresh
            )

        // The one place the chrome's clock moves without a view lifecycle event behind
        // it. Re-armed rather than looped - see the action's note.
        case .dayChanged:
            state.chromeNow = now
            return dayTick(state: state)

        case .ambientAudioReevaluate:
            return updateAmbientAudio(state: &state)

        case .soundToggled:
            state.$soundEnabled.withLock { $0.toggle() }
            return updateAmbientAudio(state: &state)

        // MARK: Simulation child (no internal handling — pushSimulationInputs
        // already ran via the body wrapper, and the simulation reducer
        // handles its own actions through the Scope composition above).

        case .simulation:
            return .none

        // MARK: Pill taps

        case .statsPillTapped:
            state.stats = StatsFeature.State()
            return .none

        case .premiumPillTapped:
            // The standard sheet (the default), not the guided pager, and this
            // reverses the first cut. The rule looked like "did the user hit a
            // gate" - locked things open the sheet, volunteered taps open the
            // pager - and on that reading a crown belonged with Settings and
            // onboarding. The rule underneath it is really *what is the user
            // asking*: the pager answers "what is this", the sheet answers "what
            // does it cost", and somebody who reaches for a crown has already
            // decided to look at the price.
            //
            // The re-tappability is what settles it. Onboarding and the Settings
            // card are met once; this pill is on the screen the app is opened on,
            // so the same person can tap it on any day of a fortnight-long tank -
            // and making them page through a pitch they have already seen, every
            // time, to reach the prices is the wrong trade for a standing control.
            //
            // Re-checks the view's own gate. The button cannot be on screen for
            // a subscriber, but a tap can land in the same turn as a purchase
            // landing in the shared slice, and a paywall opening on somebody who
            // has just paid is the worst version of this control.
            guard state.showsPremiumPill else { return .none }
            // Which screen drew the crown, derived from the phase rather than
            // passed in by the view. The control is identical on both and the
            // person is not - one is mid-tank, the other has not started - so
            // summing them would hide whichever surface is the weaker. Deriving
            // it means a view cannot report the wrong one, and the guard above
            // has already ruled out the third phase.
            state.presentPaywall(
                entryPoint: state.phase == .empty ? .emptyTankPill : .tankPill
            )
            return .none

        case .stepsConnectPromptAppeared:
            // Reported, not acted on - see the analytics map.
            return .none

        case .connectAppleHealthTapped:
            // State-free: the view opens the Health app via `openURL` and the
            // analytics closure records the tap. Nothing here can grant access -
            // iOS offers no in-app route once it is decided, which is the whole
            // reason the prompt sends the user to Health.
            return .none

        // MARK: Completion celebration

        case .shareCompletionTapped:
            // Share the matured creature portrait of the just-completed tank.
            // Fire-and-forget — no follow-up action; analytics is tracked in
            // `mapAnalytics`. `shareableRecord` (archived record, or a
            // tank-derived fallback) means Share works even when the archived
            // record isn't resolvable — see its doc comment.
            guard let record = state.shareableRecord else { return .none }
            // The scene is resolved here rather than in the card: a completed
            // tank's water is its journey's TERMINAL keyframe, and only this
            // side of the boundary can reach the journey catalog.
            let completionScene = journeyRepository.scene(
                journeyID: record.journeyID,
                theme: record.theme,
                progress: 1
            )
            return .run { [sharingService, completionScene] _ in
                let matureIndex = max(0, record.species.growthStages.count - 1)
                await sharingService.share(
                    .creaturePortrait(record, stageIndex: matureIndex, scene: completionScene)
                )
            }

        case .shareProgressTapped:
            // Share the ACTIVE tank as a day-N progress report. Unlike the
            // completion share this is postable on any day of the tank, which
            // is the point: a trophy fires once per finished tank, a progress
            // report fires whenever the user feels like it.
            //
            // The payload is packed from the same values the Home tab's bars
            // render from (the progression counts and the tank's snapshotted
            // per-tank segment counts), so the card can't disagree with the
            // screen the user is looking at.
            guard let tank = state.currentTank, !tank.isCompleted else { return .none }
            // Credited, because the card reports the bar and the bar is capped.
            // A raw count here would post a number the user cannot find on
            // their own screen.
            let waterLogCount = state.progression.computedCreditedWaterLogCount
            // Credited on both metrics, for the same reason: the card reports
            // the two bars, and neither bar can read past full.
            let stepDelta = state.progression.creditedStepDelta
            let todayWaterLogs = state.todayWaterLogCount(now: now)
            let dayNumber = TankDayCounter.dayNumber(startedAt: tank.startedAt, now: now)
            let stageIndex = state.progression.computedStageIndex
            // The water the card is drawn on: this tank's journey at the steps
            // fraction its own bar is showing, so the card and the screen carry
            // the same keyframe — the same palette, the same particles, the same
            // rays. Resolved here because the card can't reach the catalog.
            let stepBudget = ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal)
            let scene = journeyRepository.scene(
                journeyID: tank.journeyID,
                theme: tank.companionSpecies.theme,
                progress: stepBudget > 0 ? Double(stepDelta) / Double(stepBudget) : 0
            )
            return .run { [healthKitService, sharingService, now, scene] _ in
                // Today's steps is the one value the reducer doesn't already
                // hold (the tank tracks steps since it started, not since
                // midnight). A denied or failing read yields nil, and the card
                // then shows the water half alone rather than a false zero.
                let startOfToday = Calendar.current.startOfDay(for: now)
                let todaySteps = try? await healthKitService.cumulativeSteps(since: startOfToday)
                await sharingService.share(.tankProgress(TankProgressShareData(
                    creatureName: tank.companionName,
                    species: tank.companionSpecies,
                    theme: tank.companionSpecies.theme,
                    stageIndex: stageIndex,
                    dayNumber: dayNumber,
                    waterLogCount: waterLogCount,
                    waterBudget: ProgressionBudgets.waterLogsBudget(forTankOrdinal: tank.tankOrdinal),
                    waterSegmentsPerBar: tank.waterSegmentsPerBar,
                    stepDelta: stepDelta,
                    stepBudget: stepBudget,
                    stepsSegmentsPerBar: tank.stepsSegmentsPerBar,
                    todayWaterLogs: todayWaterLogs,
                    todaySteps: todaySteps,
                    scene: scene,
                    variantID: tank.variantID
                )))
            }

        // MARK: Morph offer

        // A morph confirmed on a RUNNING tank - the mid-tank apply, which is
        // what the morph button opens.
        //
        // The creation flow reaches this same delegate and never gets past the
        // guard: a tank cannot be started while one is running, so through the
        // whole of that flow `currentTank` is either nil or a completed tank.
        // There the pick belongs to the naming step, which has no tank to write
        // to yet, and the navigation stack hands it down instead.
        case let .morphOffer(.presented(.delegate(.applied(variantID)))):
            // Read the sheet's species BEFORE closing it. The guard below asks
            // which creature was on offer, and a nil sheet would answer that
            // with whatever makes the check pass.
            let offeredSpeciesID = state.morphOffer?.species.id
            state.morphOffer = nil
            guard
                let tank = state.currentTank,
                !tank.isCompleted,
                // Defensive: the sheet is presented for one species, and writing
                // another species' morph id onto this tank resolves to no art
                // at all - `uiImage` falls back to the canonical sprite, so it
                // would look like the purchase silently did nothing.
                offeredSpeciesID == tank.companionSpecies.id
            else { return .none }

            // $0.99 buys ONE morph. Coming back to a variety this tank has
            // already bought is free - charging twice for the same thing is not
            // something an undo may cost - but a different one is a second
            // purchase. A subscriber records nothing at all: premium is free on
            // its own account, so an unspent credit they happen to be holding
            // from before they subscribed survives untouched, waiting if they
            // ever lapse.
            //
            // A nil id is the way back to the species' own colouring, which is
            // never a sale: nothing is charged, no credit is spent, and the
            // record of what this tank bought is deliberately left standing
            // below - so the morph they paid for stays free to put back on.
            let purchase: [String: UInt64] =
                if let variantID, tank.purchasedMorphs[variantID] == nil {
                    Self.purchase(
                        of: variantID,
                        payingWith: state.entitlement.isPremium ? nil : state.pendingMorph
                    )
                } else {
                    [:]
                }

            state.$currentTank.withLock { live in
                // id-equality guards the window where a new tank was started
                // from another surface while this sheet was still mounted -
                // the same guard the rename in the creature-detail sheet uses.
                guard live?.id == tank.id else { return }
                live?.variantID = variantID
                live?.purchasedMorphs.merge(purchase) { _, new in new }
            }

            // Close the StoreKit transaction only when this apply is what spent
            // it, and only now that the tank carrying it is on disk: the write
            // above is synchronous, so it has landed before this effect starts.
            // Burning the credit any earlier would leave a payer with nothing.
            guard let variantID, let spent = purchase[variantID] else { return .none }
            return .run { [morphPurchaseService] _ in
                await morphPurchaseService.commitSpentMorph(transactionID: spent)
            }

        // Declining. Nothing to fan out: what the sheet decided travels in
        // `@Shared(.pendingMorph)` and in the delegate above, so a second
        // channel here could only disagree with them.
        case .morphOffer(.presented(.delegate(.dismissed))):
            state.morphOffer = nil
            return .none

        case .morphOffer:
            return .none

        // MARK: Paywall

        // The service already published the fresh entitlement to the shared
        // slice every gating read observes — Tank's only job is dismissing
        // the sheet.
        case .paywall(.presented(.delegate(.subscribed))):
            state.paywall = nil
            return .none

        case .paywall(.presented(.delegate(.dismissed))):
            state.paywall = nil
            return .none

        case .paywall:
            return .none

        // MARK: Progression delegates

        case .progression(.delegate(.tankCompleted)):
            // Live completion — a water log or a (foreground or background)
            // step delivery just landed the second bar. Archive and, when the
            // app isn't on-screen, fire the milestone push.
            return archiveCompletedTank(state: &state, notify: true)

        case .progression(.delegate(.tankCompletedOnLaunch)):
            // Reconciled at launch: the tank was already both-bars-full but had
            // never been archived. Archive + show the completed scene, but never
            // push — the user is opening the app to it, not being notified.
            return archiveCompletedTank(state: &state, notify: false)

        case let .progression(.delegate(.creatureAdvanced(advance))):
            // Forward the authoritative stage-advance into the simulation
            // so the scene plays the stage-transition flourish (glow ring +
            // bubble burst, then a sprite cross-fade at constant size).
            // pushSimulationInputs runs after this and only recomputes
            // derived render targets — it never touches activeStageTransition
            // — so the flag set here survives the subsequent input push.
            return .merge(
                .send(.simulation(.stageAdvanced(
                    stage: advance.stage,
                    index: advance.index
                ))),
                // The milestone buzz, paired with that flourish. The phone had
                // none until now: `stageAdvanced()` existed but fired only from
                // `WatchAppFeature`, so the wrist buzzed for a growth the phone
                // it was synced to did not.
                //
                // Fired off the *authoritative* advance rather than off the
                // scene's animation, so it lands with the glow ring whether or
                // not a scene is mounted to draw one - a stage crossed while the
                // Gallery tab is up still buzzes, and the flourish is held for
                // the tank's return on its own (it is parked, not spent).
                .run { [hapticsService] _ in await hapticsService.stageAdvanced() }
            )

        case .progression(.delegate(.stepsBarFilled)):
            return .none

        case .progression:
            return .none

        // MARK: Effect results

        case .milestoneScheduleResult(.success):
            return .none

        case .milestoneScheduleResult(.failure):
            return .none

        case let .dailyEffortComputed(tankID, .success(effort)):
            // Patch the just-archived record by id (it was inserted synchronously
            // with an empty `dailyEffort`). A no-op if the record isn't found.
            state.$galleryRecords.withLock { records in
                if let index = records.firstIndex(where: { $0.tankID == tankID }) {
                    records[index].dailyEffort = effort
                }
            }
            return .none

        case .dailyEffortComputed(_, .failure):
            // Leave `dailyEffort` empty; the gallery breakdown stays hidden for
            // this tank. Totals are unaffected.
            return .none

        // MARK: Error alert

        case .errorAlert:
            return .none

        // MARK: Delegate (no internal handling)

        case .delegate:
            return .none
        }
    }
}

// MARK: - Simulation push

extension TankFeature {

    /// Pushes whether the scene can be watched down to the simulation, and when
    /// the tank comes back holding a transformation raised while nothing could
    /// play it, asks for the window that was withheld.
    ///
    /// Driven from the two view lifecycle actions rather than from
    /// `pushSimulationInputs`, so it only writes when the answer can actually
    /// have changed. A background relaunch usually builds the tank view anyway,
    /// and that view delivers its visibility and its (inactive) phase like any
    /// other, so an advance raised then is parked and played on the first
    /// activation. The one path this does not cover is a relaunch that connects
    /// no scene, where no view lifecycle runs at all - but stage advances are
    /// water-driven, a HealthKit relaunch is step-driven, and a completion
    /// arriving that way still replays its bloom through `completedSceneAppeared`
    /// when the user opens the tank.
    ///
    /// Returns `.none` in the ordinary case. Foreground and tab changes are
    /// frequent and almost never have a parked advance waiting, so the action is
    /// sent only when it would do something.
    private func resumeParkedTransformation(state: inout State) -> Effect<Action> {
        // Bound before the mutating call: `canAnimateScene` is computed, so
        // reading it is an access to the whole of `state` and would overlap the
        // mutating access to `state.simulation` if passed inline.
        let watchable = state.canAnimateScene
        state.simulation.reduce(visible: watchable)
        guard watchable, state.simulation.hasParkedStageTransition else { return .none }
        return .send(.simulation(.stageTransitionResumed))
    }

    /// Resolves the active tank's journey from the bundled catalog and pushes
    /// the latest rendering inputs into `state.simulation`. Called after
    /// every action via the body's `Reduce` wrapper so the SpriteKit scene
    /// always sees the freshest derived targets on its next render tick.
    /// O(1) — safe to call on actions that didn't move any input.
    fileprivate func pushSimulationInputs(state: inout State) {
        let resolvedJourney: Journey? = state.currentTank.flatMap { tank in
            journeyRepository.journey(id: tank.journeyID)
                ?? journeyRepository.defaultJourney(for: tank.companionSpecies.theme)
        }
        state.simulation.reduce(
            tank: state.currentTank,
            waterSegment: state.progression.computedWaterSegment,
            stepsSegment: state.progression.computedStepsSegment,
            journey: resolvedJourney,
            reduceMotion: state.reduceMotion
        )
    }

    /// Decides whether the active journey's ambient loops should be playing and
    /// emits the matching play/stop effect — but only when the decision
    /// actually changes (tracked via `state.audioJourneyID`), so repeated
    /// lifecycle ticks don't re-issue commands. Loops sound only while the tank
    /// scene is visible AND the app is foregrounded AND a tank exists; the
    /// journey id selects which loops (a journey shipping no audio resolves to
    /// silence inside the service).
    fileprivate func updateAmbientAudio(state: inout State) -> Effect<Action> {
        #if DEBUG
        // UI-test / screenshot runs never emit ambient audio: the on-screen speaker toggle still
        // reflects `soundEnabled` (the App Store hero frames seed it on), but automated capture
        // stays silent. TestStore unit tests don't set `uiTestRun`, so their audio effects are
        // unaffected — this only trips on a real XCUIApplication launch.
        if UITestLaunchArgument.uiTestRun.isEnabled { return .none }
        #endif
        let desired: String? = (state.soundEnabled && state.isSceneVisible && state.isForeground)
            ? state.currentTank.map { $0.isCompleted ? AmbientAudioID.tankComplete : $0.journeyID }
            : nil
        guard desired != state.audioJourneyID else { return .none }
        state.audioJourneyID = desired
        // Stamp the command with the decision it came from. Two commands can be
        // in flight at once and nothing orders the tasks that carry them, so
        // this is what lets the service drop one that is already superseded
        // rather than obey whichever happens to arrive last.
        state.ambientAudioSequence += 1
        let sequence = state.ambientAudioSequence
        return .run { [ambientAudioService] _ in
            if let journeyID = desired {
                await ambientAudioService.play(journeyID: journeyID, sequence: sequence)
            } else {
                await ambientAudioService.stop(sequence: sequence)
            }
        }
    }

    /// Archives the active tank to the gallery and fires the completion payoff
    /// (review prompt, haptic, celebration audio, in-scene bloom, daily-effort
    /// freeze, parent broadcast). Shared by the live completion path and the
    /// launch-reconcile path; `notify` is the only difference between them.
    ///
    /// When `notify` is true (live completion) the milestone push is scheduled
    /// *only if the app is backgrounded* — read live via `applicationStateService`
    /// rather than the view-driven `isForeground` flag. That flag defaults to `true`
    /// and only the tank view sets it: a background relaunch usually connects the
    /// scene and builds the view, which then delivers its phase, but a launch that
    /// connects no scene never does, and a step delivery can complete the tank
    /// before the view has delivered anything. When `notify` is false (launch
    /// reconcile) the push never fires: the user is opening the app to the
    /// completed scene, so the in-scene celebration is the payoff.
    private func archiveCompletedTank(state: inout State, notify: Bool) -> Effect<Action> {
        guard let tank = state.currentTank, !tank.isCompleted else { return .none }
        let completionDate = now
        let daysToComplete = TankDayCounter.dayNumber(
            startedAt: tank.startedAt,
            now: completionDate
        )

        state.$currentTank.withLock { $0?.completedAt = completionDate }

        let archived = state.currentTank ?? tank

        let record = GalleryRecord(
            id: uuid(),
            tankID: archived.id,
            tankOrdinal: archived.tankOrdinal,
            creatureName: archived.companionName,
            species: archived.companionSpecies,
            theme: archived.companionSpecies.theme,
            journeyID: archived.journeyID,
            waterSegmentsPerBar: archived.waterSegmentsPerBar,
            stepsSegmentsPerBar: archived.stepsSegmentsPerBar,
            startedAt: archived.startedAt,
            completedAt: completionDate,
            daysToComplete: daysToComplete,
            totalSteps: max(0, state.lifetimeSteps),
            // Raw, not the credited count the bar rendered. The frozen record
            // is a report of the user's own behaviour over the tank's life, and
            // capping it there would under-report a habit the app is trying to
            // measure. The two numbers disagree for anyone who ever logged a
            // fifth glass in a day, and that is intended.
            totalWaterLogs: state.progression.computedWaterLogCount,
            decorPlacements: archived.decorPlacements,
            seed: UInt64(truncatingIfNeeded: archived.id.uuidString.hashValue),
            // Frozen from the tank, like everything else here. This is also
            // what exempts the record from the free-tier gallery cap: veiling a
            // creature the user paid for is the one withholding this app
            // does not do.
            variantID: archived.variantID,
            purchasedMorphs: archived.purchasedMorphs
        )
        state.$galleryRecords.withLock { $0.insert(record, at: 0) }

        // Present once at archival, including a completion reconciled at launch.
        // Replaying the celebration on a tab return must not repeat the offer.
        if Self.presentsTankCompletedPaywall(ordinal: archived.tankOrdinal, entitlement: state.entitlement) {
            state.presentPaywall(entryPoint: .tankCompleted, presentation: .guided)
        }

        let isFirstTank = state.lifetimeTanksStarted == 1
        let hasEnoughActiveDays = state.daysActive.count >= 3

        // Milestone push — only for a live completion the user didn't witness,
        // and only while the app is genuinely backgrounded (`.inactive`, the
        // launch transition, reads not-background so opening the app to a
        // just-completed tank stays silent). The launch-reconcile path
        // (`notify == false`) never schedules it.
        let pushEffect: Effect<Action> = notify
            ? .run { [notificationsService, applicationStateService] send in
                guard await applicationStateService.isBackground() else { return }
                await send(.milestoneScheduleResult(
                    Result {
                        try await notificationsService.scheduleMilestone(
                            title: TankFeature.completionPushTitle,
                            body: TankFeature.completionPushBody,
                            after: 1
                        )
                    }
                ))
            }
            : .none

        // The guided modal takes this presentation slot for free users. Avoid
        // asking for an App Store review on top of the purchase decision.
        let reviewEffect: Effect<Action> = (isFirstTank && hasEnoughActiveDays && state.paywall == nil)
            ? .run { [reviewPromptService] _ in
                await reviewPromptService.requestReview()
            }
            : .none

        // Celebratory payoff buzz at the completion moment. Fired here (not on
        // every `.completedSceneAppeared`) so a tab-return / pop-back / relaunch
        // replays the visual arrival burst without re-buzzing.
        let hapticEffect: Effect<Action> = .run { [hapticsService] _ in
            await hapticsService.celebrate()
        }

        let completedTank = state.currentTank ?? archived
        // Switch ambient audio from the journey loop to the celebration loop now
        // that the tank reads as completed. A no-op when sound is off or the
        // scene isn't visible.
        let audioEffect = updateAmbientAudio(state: &state)

        // Freeze the per-tank breakdown (peak day + daily-effort chart). Runs off
        // the completion path because per-day steps need a HealthKit query; the
        // record is already inserted, so this patches its `dailyEffort` by
        // `tankID` when it lands. A failure leaves `dailyEffort` empty and the
        // breakdown simply hidden.
        let dailyEffortEffect: Effect<Action> = .run {
            [healthKitService, hydrationRepository,
             start = archived.startedAt, end = completionDate, tankID = archived.id] send in
            await send(.dailyEffortComputed(tankID: tankID, Result {
                let (from, to) = Self.dailyEffortWindow(start: start, end: end)
                async let steps = healthKitService.dailySteps(from: from, to: to)
                async let water = hydrationRepository.dailyCounts(from: from, to: to)
                return Self.assembleDailyEffort(steps: try await steps, water: try await water)
            }))
        }

        return .merge(
            pushEffect,
            reviewEffect,
            hapticEffect,
            audioEffect,
            dailyEffortEffect,
            // In-scene bloom. Covers the steps-bar-lands-second case (creature
            // already mature, no fresh stage advance fires here); the
            // water-bar-lands-second case already played the final stage
            // transition and the simulation guards against double-firing.
            .send(.simulation(.completionBloom)),
            .send(.delegate(.tankCompleted(completedTank)))
        )
    }

    /// Day-bucketed query window for a tank's lifecycle: from the start of the
    /// start day through the end of the completion day (exclusive `to` at the
    /// following midnight), so every active day — including the completion day —
    /// is covered. `dailySteps` / `dailyCounts` walk days from a
    /// `startOfDay`-aligned `from`.
    static func dailyEffortWindow(start: Date, end: Date, calendar: Calendar = .current) -> (from: Date, to: Date) {
        let from = calendar.startOfDay(for: start)
        let endDay = calendar.startOfDay(for: end)
        let to = calendar.date(byAdding: .day, value: 1, to: endDay) ?? endDay
        return (from, to)
    }

    /// Pairs the per-day steps + water series (both zero-filled over the same
    /// window, so the same days) into one `[DayEffort]`, day 1 → day N. Joined
    /// by `DayKey`, not by index, so a length mismatch can't misalign them.
    static func assembleDailyEffort(steps: [DayCount], water: [DayCount]) -> [DayEffort] {
        let waterByDay = Dictionary(
            water.map { ($0.day, $0.count) },
            uniquingKeysWith: { first, _ in first }
        )
        return steps.map { DayEffort(steps: $0.count, waterLogs: waterByDay[$0.day] ?? 0) }
    }
}

// MARK: - Analytics mapping

extension TankFeature.State {

    /// The creature payload shared by every event that reports what is on
    /// screen right now - the tank view, the progress share, and (via
    /// `AppRoot`) the widget and push tap-throughs.
    ///
    /// One definition rather than one per call site, because these events are
    /// only useful when they can be read against each other: a widget tap and a
    /// tank view describing the same creature differently cannot be joined.
    ///
    /// The stage is reported as both the id and the index, matching
    /// `progression_creature_advanced` so the stage columns join. Neither half
    /// reads alone - ladders run 3-7 stages, so `adult` is index 2 for an
    /// octopus and index 4 for a goldfish - and both come from the same water
    /// segment via `creatureStage`, so they cannot disagree.
    ///
    /// Empty (not blank strings) when no tank is mounted: the empty state
    /// genuinely has no creature, no stage and no scene, and a blank id would
    /// show up as its own species in a breakdown while a zero index would read
    /// as a tank full of hatchlings.
    public var creatureContext: [AnalyticsParameterId: AnalyticsValue] {
        guard let tank = currentTank, let stage = creatureStage else { return [:] }
        return [
            .tankId:             .string(tank.id.uuidString),
            .speciesId:          .string(tank.companionSpecies.id),
            .journeyId:          .string(tank.journeyID),
            .creatureStage:      .string(stage.stage.id),
            .creatureStageIndex: .int(stage.index),
        ]
    }
}

extension TankFeature {

    /// The one record a morph purchase leaves on a tank: the variety bought,
    /// against the transaction that paid for it.
    ///
    /// Empty for a canonical creature and for a subscriber alike - premium is
    /// free on its own account rather than through a credit, so there is
    /// nothing to record and nothing to close.
    static func purchase(
        of variantID: String?,
        payingWith credit: PendingMorph?
    ) -> [String: UInt64] {
        guard let variantID, let credit else { return [:] }
        return [variantID: credit.transactionID]
    }

    /// `morph_applied`'s payload, shared by the two surfaces that can apply
    /// one so they cannot describe the same event differently. `entry_point` is
    /// the only thing that separates them, and it is the whole reason the tank
    /// button can be judged against the naming step at all.
    ///
    /// `morph_reverted` carries the same shape, so the two are readable against
    /// each other - there the `variantID` is the morph that came off.
    ///
    /// `is_premium` is the tier of whoever made the change, and it is what tells
    /// the three routes to an apply apart. A free user reaches it through a $0.99
    /// purchase or by putting back a morph this tank already bought; a subscriber
    /// reaches it free. All three used to arrive as one payload - a device log
    /// held two bought morphs and two subscriber freebies that nothing could
    /// separate - while the funnel heads above already split by tier, so an
    /// apply rate could be taken per tier on its denominator and not on its
    /// numerator. It is not the tautology the paywall's purchase event was: an
    /// apply is not a purchase, and it genuinely varies. Read off the caller's
    /// pre-base state, which is the tier that decided whether this one was free;
    /// someone who subscribed from the sheet's own upsell line reads premium,
    /// correctly, since the subscription is what paid for it.
    static func morphAppliedProperties(
        tank: Tank,
        variantID: String?,
        entryPoint: MorphOfferEntryPoint,
        isPremium: Bool
    ) -> [AnalyticsParameterId: AnalyticsValue] {
        var properties: [AnalyticsParameterId: AnalyticsValue] = [
            .tankId:          .string(tank.id.uuidString),
            .speciesId:       .string(tank.companionSpecies.id),
            .tankOrdinal:     .int(tank.tankOrdinal),
            .morphEntryPoint: .string(entryPoint.rawValue),
            .isPremium:       .bool(isPremium),
        ]
        // Absent rather than blank, the same rule the creature context follows:
        // an empty string would read as its own variety in a breakdown. Only a
        // revert can arrive here without one, and only on a tank that somehow
        // wore nothing to begin with.
        if let variantID {
            properties[.variantId] = .string(variantID)
        }
        return properties
    }

    /// `tank_viewed`'s payload, shared by the launch report and the post-restore one so the
    /// two can never describe the same screen differently.
    static func tankViewedProperties(state: State) -> [AnalyticsParameterId: AnalyticsValue] {
        @Dependency(\.date.now) var now
        var properties = state.creatureContext
        properties[.soundEnabled] = .bool(state.soundEnabled)
        properties[.isPremium] = .bool(state.entitlement.isPremium)
        if state.phase == .active {
            properties[.waterSegment] = .int(state.progression.computedWaterSegment)
            properties[.stepsSegment] = .int(state.progression.computedStepsSegment)
        }
        if let capReached = state.dailyWaterCapReached(now: now) {
            properties[.waterCapReached] = .bool(capReached)
        }
        return properties
    }

    /// Every report of the tank screen: `tank_viewed`, followed by the connect prompt's
    /// impression whenever the prompt is part of what is being reported.
    ///
    /// Routed through one place so the prompt's impression follows `tank_viewed` to every
    /// report site - a sheet closing, a tab switch, a pop, an owed launch report, a new tank -
    /// and cannot fall behind when a report site is added.
    /// Before a probe has answered, `canReadSteps` holds its optimistic default and the
    /// prompt is not drawn, so a report made then carries no impression. That is honest
    /// rather than stale: the prompt is not on screen yet, and the answer that puts it
    /// there reports it through `State.reduce(canReadSteps:)`.
    static func tankViewedCommands(state: State) -> [AnalyticsCommand] {
        var commands: [AnalyticsCommand] = [
            .track(.init(id: .tankViewed, properties: tankViewedProperties(state: state))),
        ]
        if state.showsStepsConnectPrompt {
            commands.append(.track(.init(
                id: .tankConnectHealthViewed,
                properties: stepsConnectPromptProperties(state: state)
            )))
        }
        return commands
    }

    /// The connect prompt's payload, shared by its impression and its tap so the two split
    /// the same way. `water_segment` because the prompt stays up for a tank's whole life, and
    /// the question worth asking is whether a tap gets likelier as the water bar fills: a full
    /// water bar beside a steps bar pinned at 0 is a tank that can never finish.
    static func stepsConnectPromptProperties(state: State) -> [AnalyticsParameterId: AnalyticsValue] {
        guard let tank = state.currentTank else { return [:] }
        return [
            .tankId:       .string(tank.id.uuidString),
            .tankOrdinal:  .int(tank.tankOrdinal),
            .waterSegment: .int(state.progression.computedWaterSegment),
        ]
    }

    static func mapAnalytics(state: State, action: Action) -> [AnalyticsCommand] {
        switch action {

        case .onLoad:
            // Nothing at all while a paywall covers the tab, and the onboarding
            // paywall is why. Finishing onboarding seats the guided paywall on
            // this feature before the tab has mounted, so this load happens
            // under a sheet: reporting it put a `$screen: tank` on record for a
            // screen nobody could see, and a `tank_viewed` that the stack's
            // reveal then reported again when the sheet closed. A device log
            // counted a fresh install's empty state twice that way - which is
            // also two impressions of the Premium crown for the one the user
            // actually saw. The reveal on dismissal, subscription and swipe is
            // what reports the tab once it is in front of someone, so a load
            // that arrives covered owes nothing of its own.
            //
            // A paywall presented AFTER the load is a different case and is
            // untouched: this closure runs ahead of the reducer, so a
            // completion detected at launch still reports the tank it found,
            // which really was on screen before its paywall slid over it -
            // provided the load happened in the foreground (below).
            guard state.paywall == nil else { return [] }

            // Nor while the app is out of the foreground, and a background
            // relaunch is why. A HealthKit step delivery or a message from the
            // watch relaunches a terminated app with nobody looking, and the
            // scene connects and builds this tab anyway - so the load reported
            // itself on launches no user opened. PostHog on 2026-09-13 put 423
            // of the previous fortnight's 622 `tank_viewed` in sessions that
            // never reached the foreground, inflating `$screen` counts, active
            // days and retention along with them.
            //
            // Owed rather than dropped: the reducer marks the report and the
            // first activation delivers it (`foregroundChanged(true)` below), so
            // a relaunch the user then opens is still counted once. Reading
            // `isForeground` here is sound because the view's
            // `onChange(of: scenePhase, initial: true)` hands over the phase as
            // it appears, while `.onLoad` runs from a `.task` that cannot start
            // until that appearance is done. A launch that never builds the view
            // never loads the tab either, so the flag's `true` default is never
            // what this reads.
            //
            // An ordinary launch can take the owed path too, when the tab loads a
            // moment before the scene finishes activating - in production this
            // report and PostHog's `Application Opened` land within a few
            // milliseconds of each other. The report then follows the activation,
            // reads the same, and is still made once. The one difference is the
            // case above: a completion reconciled at launch has seated its paywall
            // by the activation, so the reveal carries the report instead.
            guard state.isForeground else { return [] }

            // This is the denominator every other tank-tab number is divided
            // by, so it carries the full creature context: without it "opens
            // per day" cannot be split by creature, by how grown that creature
            // is, or by which scene it is swimming through - and those are the
            // three things that change what the tab looks like between one open
            // and the next. Reading the stage here is safe despite the closure
            // running ahead of the reducer: it derives from the shared tank +
            // hydration log, and `.onLoad` only arms progression's crossing
            // memory, which moves neither.
            //
            // Sound rides along for a reason the toggle events cannot cover:
            // the soundscape is opt-in and off by default, so
            // `tank_sound_toggled` counts *flips* while this counts the
            // standing state - which is what says whether anyone is actually
            // listening, rather than how often the pill gets pressed. It is
            // carried even with no tank: unlike the creature properties it
            // always has a value, and a property that is sometimes absent is
            // harder to aggregate than one that is always there.
            //
            // The cap rides along for the same reason and answers the same
            // shape of question: `counted_toward_tank` counts logs that fell
            // PAST the allowance, so a user who logs exactly four - the intended
            // case, and the one the notice is written for - emits nothing at all
            // and is invisible. This counts the standing state, which is both
            // the reach rate and the notice's impression count (the two are the
            // same statement, per `dailyWaterCapReached`).
            //
            // Unlike sound it is absent rather than `false` when there is no
            // allowance: a preference always has a value, an allowance does not,
            // and a `false` from a tankless or pre-cap open would land in the
            // denominator of a rate it was never part of.
            //
            // Both bar segments ride along because nothing else on any event
            // reports either bar's position, and their absence made one whole
            // failure mode invisible: completion is AND-gated, so a tank whose
            // owner has step access but isn't walking is unfinishable and looks
            // identical to a healthy one. `progression_steps_bar_filled` reports
            // only success and `tank_archived_to_gallery` only completion, so
            // being stuck emitted nothing. Together they locate the tank on both
            // bars, so "water full, steps partial" is a query rather than an
            // inference.
            //
            // `water_segment` is carried explicitly rather than read off
            // `creature_stage_index`, which is what an earlier version of this
            // did. The two were 1:1 until the creature's stage became monotonic;
            // now a deletion moves the bar and leaves the creature, so the stage
            // index answers where the CREATURE is and nothing else answered
            // where the bar is. A device log on 2026-09-05 has the gap: eight
            // deletions took the water bar to zero and `tank_viewed` still read
            // stage index 1, which anyone would take as four credited logs.
            //
            // A segment index rather than a delta or a fraction, deliberately: a
            // count of the user's steps is HealthKit-derived data and must not
            // reach a third party, while which of five segments the bar is
            // drawing is a fact about the screen.
            //
            // Active-only, like `water_cap_reached` and for the same reason: a
            // completed tank's steps bar is full by the AND-gate, so a terminal
            // 5 would be indistinguishable from a stuck one in the same column.
            //
            // `is_premium` rides along because this is the one event that can
            // give the Premium crown pill a denominator. Every other paywall
            // entry point is a gate, so its tap count is its own intent signal
            // and nobody needs an impression count; this one is a button that is
            // simply there, and "does a standing upsell get tapped" is
            // unanswerable without knowing how often it was on screen. It is the
            // same Bool the pill is gated on, read off the same slice, so the
            // two cannot disagree - a `tank_viewed` with `is_premium: false` on
            // anything but a completed tank IS one impression of the crown, the
            // empty state included.
            //
            // It is carried on every tank view rather than only the active ones,
            // like `sound_enabled` and unlike the two bar segments: an
            // entitlement always has a value, and having it everywhere also
            // splits every other tank-tab number by tier, which person profiles
            // being off would otherwise make impossible.
            //
            // The stale-read window is a fresh install whose CloudKit restore
            // has not landed: the slice is persisted, so a normal launch reads
            // last-known-good before the StoreKit reconcile confirms it. Same
            // caveat `morph_button_tapped`'s copy of this property carries.
            //
            // Note what is deliberately NOT here: whether steps are readable at
            // all. That answer comes from an async HealthKit probe that resolves
            // after this event fires - in production, every single time, by 4ms
            // to 706ms - so the property could only ever report the optimistic
            // pre-probe default. `health_sync_authorization_changed { granted }`
            // is where the access question is answered, and the connect prompt it
            // can put on screen reports itself: beside this event when a report is
            // made with the prompt already drawn, and from the answer's own arrival
            // otherwise (`tankViewedCommands`).
            return [.screen(.tank)] + Self.tankViewedCommands(state: state)

        // The launch report a load held back while the app was out of the foreground,
        // delivered by the first activation - so a background relaunch the user then opens
        // reports the tab exactly once, and one nobody opens reports nothing at all.
        //
        // The flag is read pre-base, which is what lets one action do this: the reducer
        // clears it on this same activation, after this closure has seen it set. The payload
        // is read now rather than at the load, so it describes the tank the user actually
        // opens onto, including any steps a background delivery added in between.
        //
        // A paywall seated since the load takes the report with it, on the `.onLoad` rule:
        // the sheet was up before the tab was ever in front of anyone, so the reveal on
        // dismissal is the tab's first appearance and reports it then. Two routes get there,
        // a completion reconciled at launch and a background step delivery that completes
        // the tank, and reporting here as well would count that tank twice. The flag clears
        // either way, so no later return reports it.
        case .foregroundChanged(true):
            guard state.launchReportOwed, state.paywall == nil else { return [] }
            return [.screen(.tank)] + Self.tankViewedCommands(state: state)

        case .cloudRestoreCompleted, .tabReappeared:
            // A CloudKit restore seated a tank that did not exist when the tab loaded, so
            // the launch `tank_viewed` reported no creature at all. Re-report it now that
            // the tank and its hydration log are both in place.
            //
            // The track without the screen: the tab never changed, only what is on it, and
            // `screen(.tank)` was already emitted at launch. Same reasoning as the
            // `progression(.start)` forwarding this rides alongside.
            //
            // A restore that lands on a visible tab therefore contributes two `tank_viewed`
            // rows. The first is not wrong - the app genuinely had no tank at that instant -
            // but it is the one that would otherwise put a returning user in the
            // never-created-a-tank cohort, which is the whole reason this exists.
            //
            // A restore that lands under a paywall reports nothing, on the `.onLoad` rule
            // above, and a reinstall is exactly where that happens: onboarding runs again,
            // its paywall is seated before the tab mounts, and the restore that launch kicks
            // off races the sheet. Reporting here too would put the restored creature on
            // record twice, once now and once from the stack's reveal on dismissal - and
            // the reveal reads the tank as it is by then, so waiting for it loses nothing.
            //
            // `tabReappeared` shares this branch because it wants the same thing: the tab is
            // on screen again and owes a current report of what is on it. Only the trigger
            // differs, so only the trigger is documented apart. It cannot arrive under a
            // sheet, which blocks the tab bar while it is up, so the guard costs it nothing.
            //
            // Nothing either while the launch report is still owed. A restore can land on a
            // relaunch nobody has opened yet, and the report that open delivers reads the
            // tank as it is by then, so correcting a report that was never made would put the
            // restored creature on record twice. A tab switch needs the app in the
            // foreground, whose first activation has already settled the owed report, so
            // this costs `tabReappeared` nothing either.
            guard state.paywall == nil, !state.launchReportOwed else { return [] }
            return Self.tankViewedCommands(state: state)

        // The two doors into the new-tank flow, carrying the tier like every step of the flow
        // behind them. Their denominator is `tank_viewed`, which splits by it, so a bare tap
        // left the first step of a per-tier funnel with a split denominator and a merged
        // numerator - and the flow's own first event cannot stand in, since both doors lead
        // there. Pre-base is the right read: a tap changes nothing about who is tapping.
        case .createFirstTankTapped:
            return [.track(.init(
                id: .tankCreateFirstTapped,
                properties: [.isPremium: .bool(state.entitlement.isPremium)]
            ))]

        case .startNewTankTapped:
            return [.track(.init(
                id: .tankStartNewTapped,
                properties: [.isPremium: .bool(state.entitlement.isPremium)]
            ))]

        // The two branches below are the only places a water log becomes real,
        // and they emit the same event so the habit has ONE number. The tap
        // that requested it isn't tracked: a tap that fails to persist is not
        // a log, and the quick-add path can fail.
        case let .waterLogResult(.success(outcome)):
            return waterLoggedCommands(state: state, source: outcome.source)

        // The tap the cooldown refused. It reads the same predicate the
        // reducer's own guard does, against the same state: this closure runs
        // ahead of the base reducer, so the log and the last-log time it sees are
        // the ones the guard saw, and the two can only ever agree.
        case let .quickAddWaterTapped(source):
            return waterLogThrottledCommands(state: state, source: source)

        case .waterLog(.presented(.delegate(.logged))):
            return waterLoggedCommands(state: state, source: .sheet)

        // The other half of the ledger, and it belongs here for the same reason the two
        // above do: this is the only place that knows which tank the entry came from. The
        // sheet can only report the swipe and its failures, so before this a tank showing
        // fifteen `water_logged` rows might have been sitting at fifteen credited logs or at
        // nine, and the budgets those rows are used to tune were read from additions alone.
        //
        // The counts line up by construction: the repository removes the entry before this
        // delegate is dispatched, so the pre-base read in the helper is post-delete, exactly
        // as the logged event's is post-persist.
        case .waterLog(.presented(.delegate(.deletedEntry))):
            return waterLogDeletedCommands(state: state)

        // The count the Water pill was showing when it was tapped, on the same
        // rule as the Reminders pill beside it: without it the event says a door
        // was opened and nothing about who opened it.
        //
        // It is also the denominator `water_log_dismissed` is meant to be read
        // against. That sheet re-announces its own `$screen` every time the
        // reminders sheet closes back onto it, so its screen counts appearances
        // rather than visits and this tap is the only event firing once per
        // visit - which left the pair with an exit count and no entry count to
        // subtract from, exactly the gap `water_reminders_viewed` was added to
        // close on the sibling screen.
        //
        // Pre-base, like every other read here, and that is the right one: it is
        // the number on the pill at the moment of the tap, and opening a sheet
        // changes no count.
        case .viewWaterLogsTapped:
            // `mapAnalytics` is static, so it can't see the reducer's instance
            // `@Dependency(\.date.now)`. Resolving it locally reads the same
            // overridden clock a test installs via `withDependencies`, so the
            // count stays deterministic.
            @Dependency(\.date.now) var now
            return [.track(.init(
                id: .tankViewLogsTapped,
                properties: [.todayCount: .int(state.todayWaterLogCount(now: now))]
            ))]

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
            // Three absences here are deliberate.
            //
            // `.waterLog(...(.logged))` leaves the sheet open, so the screen has not
            // changed and announcing one would report a transition that never happened.
            //
            // The paywall's SCREEN is missing for a different reason: it is not this
            // feature's to announce. Both of its presentation sites live in the navigation stack and
            // neither pops first, so it is only ever shown *over a pushed picker* -
            // dismissing it reveals that picker, not the tank. Only the stack can see
            // which, so it owns that case. The three sheets above - water log, water
            // reminders, stats - are reachable only from the tank screen itself, which
            // exists only when nothing is pushed, so `.tank` is unambiguous for them.
            //
            // The MORPH SHEET is absent on the paywall's reasoning exactly, and it is the
            // one this comment's own keep-the-lists-in-step rule failed to catch. It is
            // seated here but opened from two places: the tank's morph button, where closing
            // it reveals the tank, and the creature-naming step, where the sheet sits over a
            // pushed picker and closing it reveals that picker. Only the stack can tell
            // those apart, so `TankNavigationStackFeature` owns the case - and adding it
            // here as well would announce two screens for one reveal.
            //
            // The view event rides with the screen. `tank_viewed` has to mean the same
            // thing however the tank came back - a tab switch, a sheet closing, a pop - or
            // its count can't be read against `$screen`, which fires on every one of them.
            // Pre-base state is the right state to read here: closing a sheet changes what
            // is on screen, never what the tank is.
            return [.screen(.tank)] + Self.tankViewedCommands(state: state)

        // The paywall's dismissal event, as opposed to its screen. The screen belongs to
        // the navigation stack, which is the only thing that can see which pushed picker a
        // dismissal reveals - but the *event* needs none of that, only the entry point, and
        // this is the one map that can still read it.
        //
        // It has to be here rather than up there. This feature is scoped into the stack as
        // an earlier builder element, so by the time the stack's own map runs, this
        // reducer - including the `.ifLet` that nils the presentation on a swipe - has
        // already finished. A read of `state.tank.paywall` from the stack is always nil,
        // which is exactly how the first attempt at this shipped as dead code.
        //
        // `.closeTapped` covers the ✕ from inside `PaywallFeature`; a swipe-down never
        // reaches the paywall at all, so this is the only place that route is counted.
        case .paywall(.dismiss):
            guard let paywall = state.paywall else { return [] }
            return [PaywallFeature.dismissedCommand(state: paywall)]

        // The water-log sheet's outcome on the gesture path, for the same reason and by
        // the same route as the paywall above: `WaterLogFeature.closeTapped` covers its
        // close button, but a swipe-down is absorbed by the `.ifLet` in this body and
        // never reaches that child's reducer, so this is the only place it can be counted.
        // `.analytics` is the outermost element here, so the sheet is still seated in
        // pre-base state and its count reads as the one the user left on.
        //
        // The stats sheet's twin is deliberately absent: it has no dismissal event, only
        // the `stats_viewed` impression that `screenReappeared` re-reports.
        case .waterLog(.dismiss):
            guard let waterLog = state.waterLog else { return [] }
            return [WaterLogFeature.dismissedCommand(state: waterLog)]

        // The tier, because this tap is the Stats screen's visit count: `stats_viewed` fires
        // again every time a locked card's paywall closes back over that screen, so it counts
        // appearances rather than visits. A bare tap left the visit count merged across tiers
        // while `tank_viewed`, which it is read against, splits by them. The tier rather than
        // anything the pill shows, because the pill shows nothing, and the tier decides whether
        // the screen it opens is one free card over five locks or six live ones. Pre-base is the
        // right read - a tap changes nothing about who is tapping.
        case .statsPillTapped:
            return [.track(.init(
                id: .tankPillStatsTapped,
                properties: [.isPremium: .bool(state.entitlement.isPremium)]
            ))]

        case .remindersPillTapped:
            // The count the pill was showing when it was tapped. Without it the event
            // says the door was opened and nothing about who opened it, and the whole
            // question behind this pill is whether it reaches the users who have NO
            // reminders set - the ones the buried entry never converted. `enabled_count`
            // rather than the total, because that is the number on the pill.
            return [.track(.init(
                id: .tankPillRemindersTapped,
                properties: [.enabledCount: .int(state.enabledReminderCount)]
            ))]

        // The reminders sheet's outcome on the gesture path, for the same reason and by
        // the same route as the two above: the child's `.closeTapped` covers its close
        // button, but a swipe-down is absorbed by the `.ifLet` in this body and never
        // reaches that reducer, so this is the only place that route is counted. The
        // sheet is still seated in pre-base state, so the schedule reads as the one the
        // user left on.
        case .waterReminders(.dismiss):
            guard let reminders = state.waterReminders else { return [] }
            return [WaterRemindersFeature.dismissedCommand(state: reminders)]

        case .connectAppleHealthTapped:
            return [.track(.init(
                id: .tankConnectHealthTapped,
                properties: Self.stepsConnectPromptProperties(state: state)
            ))]

        // The impression the answer's own arrival owes, which `tankViewedCommands` cannot
        // carry: the answer lands after the tank was reported. Re-checked here because the
        // send is a hop behind the push that raised it, and a prompt gone by then was never
        // seen.
        case .stepsConnectPromptAppeared:
            guard state.showsStepsConnectPrompt else { return [] }
            return [.track(.init(
                id: .tankConnectHealthViewed,
                properties: Self.stepsConnectPromptProperties(state: state)
            ))]

        case .morphButtonTapped:
            // Re-checks the reducer's own guard so a tap that opens nothing
            // reports nothing - otherwise the button's tap-through rate would
            // be measured against opens that never happened. Mirrors that
            // guard's own three conditions rather than standing in a fourth
            // that happens to imply them.
            guard
                let tank = state.currentTank,
                !tank.isCompleted,
                !state.morphOffers.isEmpty
            else { return [] }
            // Deliberately not carrying "is this a switch": a repeat
            // `morph_applied` on the same `tank_id` already says that, and
            // `has_bought_morph` means something else on the paywall events -
            // property names are global, so reusing one would mix two
            // vocabularies in a single breakdown.
            //
            // `morph_entry_point` is constant here - nothing else emits this
            // event - and it rides along for the reason every other step of the
            // funnel carries it: this is the *denominator* the tank surface's
            // `morph_offer_opened` is read against, and a rate whose numerator
            // names its surface while its denominator does not can only be
            // computed by someone who already knows which feature file emits
            // which event. An event that needs a hidden mapping to be read is
            // one that rots.
            // The tank rides along because this is the one funnel head that is
            // emitted from a target holding one. Every lever the morph is
            // priced against is keyed to the ordinal - $0.99 buys a single
            // tank, and a tank runs about a fortnight - so without it the tank
            // surface has a terminal step that splits by ordinal
            // (`morph_applied`) and a denominator that does not, which is
            // exactly the comparison the button was built to settle. The naming
            // step's own head already carries it, from the ordinal of the tank
            // it is about to create.
            //
            // The rest of the funnel sits between the two and carries neither,
            // and that is a different thing rather than the same omission:
            // `morph_offer_opened` and its siblings come from `MorphOffer`, a
            // leaf that knows a species and an entry point and deliberately
            // nothing about tanks. This event had one in hand and dropped it.
            var properties: [AnalyticsParameterId: AnalyticsValue] = [
                .morphEntryPoint:  .string(MorphOfferEntryPoint.tank.rawValue),
                .tankId:           .string(tank.id.uuidString),
                .tankOrdinal:      .int(tank.tankOrdinal),
                .speciesId:        .string(tank.companionSpecies.id),
                .morphChoiceCount: .int(state.morphOffers.count),
                .isPremium:        .bool(state.entitlement.isPremium),
                .hasCredit:        .bool(state.pendingMorph != nil),
            ]
            // The morph the creature is WEARING, absent when it is canonical.
            // The same value `selecting:` hands the sheet - which is NOT the
            // same as what the sheet opens on, so this and the
            // `morph_offer_opened` a beat later answer different questions and
            // part company on one shape of tank. One that has never owned a
            // morph has no way back on its strip, so the sheet opens on its
            // first variety while this reports nothing; a device log showed it
            // on a fresh tank's first tap. They agree whenever a morph is worn,
            // and after a revert, where the sheet opens on the species' own
            // colouring and both are absent.
            //
            // It is also exactly what the button draws, so the event names the
            // art with no lookup. That agreement is new. The button's art used
            // to be the *alternative* to the fish on screen - the worn morph,
            // else the first entry on offer - and this event once reported that
            // read, which made one property name carry two meanings: a device
            // log recorded `shubunkin` for a creature wearing shubunkin and
            // `shubunkin` again, five taps later, for one wearing nothing, with
            // nothing on either event to separate them. Since the fallback was
            // always the catalog's first entry, every canonical tap in the app
            // piled onto whichever variety happens to lead its species - which
            // is exactly the breakdown the property exists to support.
            //
            // Absent is the signal, on the rule `morph_applied` already keeps:
            // a blank string would read as its own variety. It is also what the
            // button now draws on a canonical tank - the species' own hero - so
            // neither the art nor the property ever names a variety the
            // creature is not wearing. `morph_offer_opened` is still not where
            // to recover the art, for the reason above: on a tank that has never
            // owned a morph it opens on a variety the button is not drawing.
            if let variantID = tank.variantID {
                properties[.variantId] = .string(variantID)
            }
            return [.track(.init(id: .morphButtonTapped, properties: properties))]

        // The mid-tank apply. This closure runs before the reducer, so the tank
        // here still carries whatever morph it had - which is exactly why the
        // variant comes off the action rather than off `currentTank`.
        case let .morphOffer(.presented(.delegate(.applied(variantID)))):
            guard
                let tank = state.currentTank,
                !tank.isCompleted,
                let offer = state.morphOffer,
                offer.species.id == tank.companionSpecies.id
            else { return [] }
            // Taking a morph off gets its own id rather than a `morph_applied`
            // carrying no morph. One is the purchase funnel's terminal step and
            // the other is how often the way back is used, so folding them
            // together would put a completion in that funnel that no purchase
            // produced - and would quietly inflate it every time somebody
            // changed their mind. `variant_id` still names a morph on both, the
            // one now worn or the one just taken off, which stays readable
            // because the event id says which.
            return [.track(.init(
                id: variantID == nil ? .morphReverted : .morphApplied,
                properties: Self.morphAppliedProperties(
                    tank: tank,
                    // The OUTGOING morph on a revert, which this closure is the
                    // one place that can still see: it runs ahead of the
                    // reducer, so the tank here is the one still wearing it.
                    variantID: variantID ?? tank.variantID,
                    // Read off the sheet, not hardcoded: a mid-tank apply can
                    // now start on the tank's own morph button OR on a variety's
                    // encyclopedia entry, and the whole point of a third entry
                    // point is that the two are separable in the funnel.
                    entryPoint: offer.entryPoint,
                    isPremium: state.entitlement.isPremium
                )
            ))]

        case .soundToggled:
            // `enabled` is the state the tap RESULTS in, so it's the negation of
            // what's read here: this closure runs ahead of the reducer that
            // flips the flag, so `state.soundEnabled` is still the old value.
            return [.track(.init(
                id: .tankSoundToggled,
                properties: [.enabled: .bool(!state.soundEnabled)]
            ))]

        // Tracked on the delegate rather than on `.newTankConfirmed`, which is
        // where it used to live. This closure runs BEFORE the reducer, so on
        // `.newTankConfirmed` the tank does not exist yet — and the id can't be
        // borrowed from the `uuid` dependency either, because drawing one here
        // would consume the very value `beginNewTank` is about to take. The
        // delegate is emitted immediately after creation and re-enters the
        // reducer chain, so by the time it is observed the tank is real and
        // every property reads off it.
        //
        // The same delegate carries the view event, for the same reason and to the same
        // schedule: the new-tank flow collapses onto the tank, so `$screen` announces
        // `tank` - which the navigation stack does on the confirm, since a screen event
        // has no payload and cannot read the wrong tank. The `tank_viewed` that pairs with
        // it can't be emitted there, because at that moment the new tank does not exist
        // and it would describe the previous creature or none at all.
        case .delegate(.tankStarted):
            guard let tank = state.currentTank else { return [] }
            var createdProperties: [AnalyticsParameterId: AnalyticsValue] = [
                .tankId:      .string(tank.id.uuidString),
                .theme:       .string(tank.companionSpecies.theme.analyticsName),
                .speciesId:   .string(tank.companionSpecies.id),
                .journeyId:   .string(tank.journeyID),
                .tankOrdinal: .int(tank.tankOrdinal),
                // The tier the tank was started on, closing the new-tank funnel the way
                // every one of its steps now reports it. Not the tautology it is on a
                // purchase: a free user starts Freshwater tanks and a subscriber any tank,
                // so the value genuinely varies - and without it "what share of tank starts
                // come from free users" had only `theme` to go on, which Freshwater blurs.
                .isPremium:   .bool(state.entitlement.isPremium),
            ]
            // Absent rather than empty on a canonical creature - a blank string
            // reads as its own variant in a breakdown.
            if let variantID = tank.variantID {
                createdProperties[.variantId] = .string(variantID)
            }
            // A new tank started without step access is where the connect prompt first
            // appears for most people - the probe answered long before, on an empty tank that
            // could not show it - so this report carries the prompt's impression with it.
            var commands: [AnalyticsCommand] = [
                .track(.init(id: .tankCreated, properties: createdProperties)),
            ] + Self.tankViewedCommands(state: state)
            // The only event that says a tank actually carries a morph.
            // Everything before it in the morph funnel is intent. Whether that
            // morph was paid for is `is_premium`: a free user's was bought with
            // the credit this creation spends, a subscriber's came free.
            if let variantID = tank.variantID {
                commands.append(.track(.init(
                    id: .morphApplied,
                    properties: Self.morphAppliedProperties(
                        tank: tank,
                        variantID: variantID,
                        entryPoint: .creatureNaming,
                        isPremium: state.entitlement.isPremium
                    )
                )))
            }
            return commands

        // THE canonical completion step. `progression_tank_completed` fires at
        // the same instant from the child reducer, so a funnel that used both
        // would double-count; this is the one to build on, because it is the
        // one that says what the finished tank actually WAS.
        case .progression(.delegate(.tankCompleted)),
             .progression(.delegate(.tankCompletedOnLaunch)):
            guard let tank = state.currentTank else { return [] }
            @Dependency(\.date.now) var now
            var archivedProperties: [AnalyticsParameterId: AnalyticsValue] = [
                .tankId:         .string(tank.id.uuidString),
                .tankOrdinal:    .int(tank.tankOrdinal),
                .theme:          .string(tank.companionSpecies.theme.analyticsName),
                .speciesId:      .string(tank.companionSpecies.id),
                .journeyId:      .string(tank.journeyID),
                // Raw for the same reason the archived record is: this
                // says what the user did over the tank, not what the water
                // bar credited them for.
                .waterLogCount:  .int(state.progression.computedWaterLogCount),
                // Recomputed rather than read off the archived record: this
                // closure runs BEFORE the reducer stamps `completedAt` and
                // appends the record, so there is nothing to read yet. Same
                // `now` and same call `archiveCompletedTank` uses a moment
                // later, so the two agree by construction.
                .daysToComplete: .int(
                    TankDayCounter.dayNumber(startedAt: tank.startedAt, now: now)
                ),
            ]
            // Absent rather than empty on a canonical creature, so a breakdown
            // does not grow a blank variant of its own.
            if let variantID = tank.variantID {
                archivedProperties[.variantId] = .string(variantID)
            }
            return [.track(.init(id: .tankArchivedToGallery, properties: archivedProperties))]

        case .milestoneScheduleResult(.success):
            return [.track(.init(id: .tankCompletionPushScheduled))]

        case .milestoneScheduleResult(.failure):
            return [.track(.init(id: .tankCompletionPushFailed))]

        case .shareCompletionTapped:
            guard let record = state.shareableRecord else { return [] }
            // Journey and days-to-complete come off the archived record because
            // they are what the trophy is OF: the scene it was raised in and how
            // long it took. Without them "do people share the fast tanks?" and
            // "which scenes produce postable tanks?" have no column to group by.
            // No stage - an archived creature is terminal by definition, so a
            // stage here would be a constant.
            return [.track(.init(
                id: .tankCompletionShareTapped,
                properties: [
                    .tankId:         .string(record.tankID.uuidString),
                    .speciesId:      .string(record.species.id),
                    .theme:          .string(record.theme.analyticsName),
                    .tankOrdinal:    .int(record.tankOrdinal),
                    .journeyId:      .string(record.journeyID),
                    .daysToComplete: .int(record.daysToComplete),
                ]
            ))]

        case .shareProgressTapped:
            guard let tank = state.currentTank, !tank.isCompleted else { return [] }
            // `mapAnalytics` is static, so it can't see the reducer's instance
            // `@Dependency(\.date.now)`. Resolving it locally reads the same
            // overridden clock a test installs via `withDependencies`, so the
            // day number stays deterministic.
            @Dependency(\.date.now) var now
            // Day number + water count ride along so the share loop can be read
            // as a curve: which day of a tank people actually post from.
            //
            // The rest is `creatureContext` - the same creature, stage and
            // scene the card DRAWS, reported the same way the tank view event
            // reports them, so "what gets posted" and "what gets looked at" are
            // comparable rather than two differently-shaped payloads.
            var properties = state.creatureContext
            properties[.theme] = .string(tank.companionSpecies.theme.analyticsName)
            properties[.tankOrdinal] = .int(tank.tankOrdinal)
            properties[.dayNumber] = .int(TankDayCounter.dayNumber(startedAt: tank.startedAt, now: now))
            // Raw everywhere `water_log_count` appears, so the property means
            // one thing across every event. The card itself draws the credited
            // count; this reports the behaviour behind it.
            properties[.waterLogCount] = .int(state.progression.computedWaterLogCount)
            return [.track(.init(id: .tankProgressShareTapped, properties: properties))]

        default:
            return []
        }
    }

    /// The canonical `water_logged` payload, shared by the quick-add and sheet
    /// branches so the two can't drift into describing the same act
    /// differently. Carries the tank the log belongs to and the day of that
    /// tank it landed on — without those a log is just a timestamp, and the
    /// shape of the habit inside a tank (front-loaded? steady? tapering?) is
    /// exactly what the difficulty ramp is tuned against.
    ///
    /// Returns nothing when no tank is active: the reducer guards quick-add on
    /// an active, incomplete tank, so a log with no tank isn't a real log.
    private static func waterLoggedCommands(
        state: State,
        source: WaterLogSource
    ) -> [AnalyticsCommand] {
        guard let tank = state.currentTank else { return [] }
        @Dependency(\.date.now) var now
        return [.track(.init(
            id: .waterLogged,
            properties: [
                .source:      .string(source.rawValue),
                .tankId:      .string(tank.id.uuidString),
                .tankOrdinal: .int(tank.tankOrdinal),
                .speciesId:   .string(tank.companionSpecies.id),
                .dayNumber:   .int(TankDayCounter.dayNumber(startedAt: tank.startedAt, now: now)),
                // Already includes this log: the repository persisted it into
                // the shared hydration slice before dispatching the result this
                // closure is observing.
                .todayCount:  .int(state.todayWaterLogCount(now: now)),
                // Whether this log moved the water bar, or landed past the
                // day's cap. Reads off the same persisted slice as the count
                // above, so it describes this log rather than the one before
                // it. An uncapped tank credits everything, so it reports true.
                .countedTowardTank: .bool(
                    state.progression.todayWaterCapState(now: now)?.countedTowardTank ?? true
                ),
            ]
        ))]
    }

    /// The light tap that confirms a water log landed.
    ///
    /// **On the landed log, never the tap.** A tap refused by the ten-second
    /// cooldown pays out in no currency at all - no log, no number moving, and
    /// no haptic - because a payout is exactly what trained the burst tapping
    /// the cooldown exists to stop. Hanging this off the persisted result makes
    /// that true by construction rather than by a second guard: a refused FAB
    /// tap returns before this is reached, and a refused *sheet* tap is stopped
    /// by `WaterLogFeature`'s own guard and so never emits the delegate.
    ///
    /// **Both surfaces are fired from here**, one file, for the same reason the
    /// cooldown window is: the FAB and the sheet are two doors onto one event,
    /// and a rule stated twice is a rule free to drift. It is deliberately not
    /// in `WaterLogFeature`, whose log is already routed through this reducer.
    ///
    /// **A log that completes the tank buzzes twice**, and that is accepted
    /// rather than suppressed. The completion cascade is synchronous, so
    /// `celebrate()` lands milliseconds behind this tap and is perceived as a
    /// slightly stronger first beat of the success pattern rather than as two
    /// events. Suppressing it would mean predicting the AND-gate here, before
    /// `ProgressionFeature` has run - a second copy of the completion rule, in
    /// the reducer least able to keep it honest.
    ///
    /// **The wrist is excluded**, and the source is taken rather than assumed so
    /// that exclusion sits in one place. A watch log routes through this
    /// reducer's own `quickAddWaterTapped`, but the device being touched is the
    /// wrist and the phone is in a pocket - a buzz there answers an interaction
    /// that did not happen on it. (The watch's own feedback is milestone-driven,
    /// off the synced snapshot, in `WatchAppFeature`.)
    private func waterLogHaptic(source: WaterLogSource) -> Effect<Action> {
        guard source != .watch else { return .none }
        return .run { [hapticsService] _ in await hapticsService.waterLogged() }
    }

    /// Opens the ten-second window a persisted log raises, and returns the
    /// effect that closes it.
    ///
    /// Two things happen here and they are gated differently, which is the whole
    /// point of doing them together.
    ///
    /// **The cooldown is unconditional.** Any log that persisted makes the
    /// button inert for ten seconds, so the button must say so for ten seconds -
    /// including a log past the daily allowance, which is exactly when a burst
    /// tapper is hammering it. A ring that appeared only below the cap would go
    /// silent in the one state it is most needed.
    ///
    /// **So is the congratulation**, and that took a correction. It was raised
    /// only below the daily allowance at first, so that the standing cap notice
    /// - which shares its slot - kept the sentence past four. On a device that
    /// meant a tester who had already met the allowance never saw a
    /// congratulation at all, and it is the wrong rule besides: the cap is about
    /// the **tank**, so a log past it still grew no creature but was still a
    /// glass of water the person drank. This app never tells anyone how much to
    /// drink, so it does not withhold the acknowledgement either.
    ///
    /// The two share one slot and the praise takes it for its ten seconds, after
    /// which the cap notice comes back. The copy is what keeps that honest: past
    /// the allowance the position lands on the variant that praises the habit
    /// and claims no tank progress, so nothing on screen ever suggests a log
    /// grew a creature it did not grow.
    ///
    /// Position is today's raw count, which is also what the "Today" pill shows,
    /// so the line agrees with the number the user is looking at. Below the
    /// allowance raw and credited are the same number anyway.
    ///
    /// `cancelInFlight` so a log landing inside a running window restarts it
    /// rather than letting the earlier log's timer cut the new one short. The
    /// guard reads the wall clock and this timer the monotonic one, so that only
    /// happens when the wall clock jumps ahead.
    private func beginWaterCooldown(_ state: inout State) -> Effect<Action> {
        state.lastWaterLoggedAt = now
        state.waterCooldownEndsAt = now.addingTimeInterval(WaterLogCooldown.interval)
        // Floored at 1: the count is read after the repository persisted, so it
        // is never really 0 - but a stub that returns an entry without writing
        // it through would hand the view a "0th glass".
        state.waterPraise = max(1, state.todayWaterLogCount(now: now))
        return .run { [clock] send in
            try await clock.sleep(for: .seconds(WaterLogCooldown.interval))
            await send(.waterCooldownFinished)
        }
        .cancellable(id: CancelID.waterCooldown, cancelInFlight: true)
    }

    /// Sleeps to the next local midnight and reports it, or cancels when there is
    /// nothing on screen to report it to.
    ///
    /// **It re-reads the clock on the far side of the sleep instead of trusting the
    /// duration it slept.** A suspended process, a manual clock change and a timezone
    /// edit all land here, and the only question that matters is whether the day is
    /// still the one this was armed against - so that, rather than elapsed time, is
    /// what decides whether anything is reported.
    ///
    /// That check is also what makes the effect inert under a frozen clock, which is
    /// how every test in this suite runs unless it says otherwise: the default
    /// `ImmediateClock` returns from the sleep at once, the day is unchanged, and the
    /// effect finishes having sent nothing and left nothing in flight. A test that
    /// wants the boundary advances a `TestClock` *and* its date generator.
    private func dayTick(state: State) -> Effect<Action> {
        guard state.isDayClockRunning else { return .cancel(id: CancelID.dayTick) }
        return .run { [clock, date] send in
            let armed = DayKey(date.now)
            guard let boundary = Self.nextDayBoundary(after: date.now) else { return }
            let wait = boundary.timeIntervalSince(date.now)
            guard wait > 0 else { return }
            try await clock.sleep(for: .seconds(wait))
            guard DayKey(date.now) != armed else { return }
            await send(.dayChanged)
        }
        // `cancelInFlight` because two of these would each report the same boundary and
        // each re-arm, doubling on every day the app stays open. The false transitions
        // are already paired with a cancel, so this is insurance rather than the
        // mechanism - the same arrangement the thunder scheduler is under.
        .cancellable(id: CancelID.dayTick, cancelInFlight: true)
    }

    /// The first instant of the next local day, plus a second.
    ///
    /// The second is not a rounding fudge - it is what stops the tick dying silently.
    /// Woken *at* the boundary, clock granularity can leave `date.now` a hair short of
    /// it, and this effect reports nothing when the day has not changed, so a wake that
    /// lands early would report nothing and re-arm nothing. Landing past the boundary
    /// makes the day change the certainty the guard assumes it is.
    ///
    /// Built by calendar arithmetic rather than by adding 86,400 so a DST day is 23 or
    /// 25 hours as its zone says, and `startOfDay` so a zone whose clocks skip midnight
    /// still resolves to a real instant.
    private static func nextDayBoundary(
        after date: Date,
        calendar: Calendar = .current
    ) -> Date? {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: date) else { return nil }
        return calendar.startOfDay(for: tomorrow).addingTimeInterval(1)
    }

    private enum CancelID: Hashable {
        case waterCooldown
        /// The long-running thunder scheduler. Cancelled the moment
        /// `State.isThunderAudible` goes false - backgrounding, a tab switch,
        /// the sound toggle, Reduce Motion, or the tank completing - so a
        /// sleeping effect can never outlive the flash it was answering.
        case thunder
        /// The midnight refresh for the day-scoped chrome. Cancelled the moment
        /// `State.isDayClockRunning` goes false - a backgrounding, a tab switch, the
        /// tank completing - so no sleeping effect outlives the screen it was watching.
        case dayTick
    }

    /// The tap that recorded nothing because it landed inside the ten-second
    /// cooldown - a burst tap rather than a drink.
    ///
    /// It carries the same tank identity as `waterLoggedCommands` so the refused
    /// taps sit alongside the real logs for the same tank, and `source` so a
    /// masher moving between the FAB, the sheet and the wrist is visible as a
    /// move rather than as the problem disappearing.
    ///
    /// Both guards below mirror the reducer's, in order, so this can never
    /// report a throttle for a tap that was actually dropped for another reason:
    /// a tap with no tank, or on a completed one, is a plain no-op and emits
    /// nothing at all.
    private static func waterLogThrottledCommands(
        state: State,
        source: WaterLogSource
    ) -> [AnalyticsCommand] {
        @Dependency(\.date.now) var now
        guard
            let tank = state.currentTank,
            !tank.isCompleted,
            state.waterLogCooldownRemaining(now: now) != nil
        else { return [] }
        return [.track(.init(
            id: .waterLogThrottled,
            properties: [
                .source:      .string(source.rawValue),
                .tankId:      .string(tank.id.uuidString),
                .tankOrdinal: .int(tank.tankOrdinal),
                .speciesId:   .string(tank.companionSpecies.id),
                .dayNumber:   .int(TankDayCounter.dayNumber(startedAt: tank.startedAt, now: now)),
                // Excludes this tap, because nothing was persisted - which is
                // the point. Read beside `water_logged`'s own `today_count` it
                // says how far into the day the burst landed.
                .todayCount:  .int(state.todayWaterLogCount(now: now)),
            ]
        ))]
    }

    /// The deletion counterpart to `waterLoggedCommands`, carrying the same identity so the
    /// two sides of a tank's water ledger join on `tank_id` and subtract.
    ///
    /// Two omissions, both deliberate. There is no `source`: deletion is reachable only from
    /// the log sheet, since the quick-add FAB and the wrist both only add, so a constant
    /// would say nothing. And there is no `counted_toward_tank`: on a log that reports
    /// whether the entry advanced the bar, which is a fact about the entry, while the
    /// analogue here is whether removing it retracted the bar - a question about a row that
    /// no longer exists and one that needs the day's cap to answer.
    ///
    /// The sharper question deletions raise is not on this event either: whether the creature
    /// went BACKWARDS is a stage transition rather than a property of one entry, so it wants
    /// its own event beside `progression_creature_advanced` rather than a boolean here. That
    /// is a separate decision and deliberately not made by adding this one.
    private static func waterLogDeletedCommands(state: State) -> [AnalyticsCommand] {
        guard let tank = state.currentTank else { return [] }
        @Dependency(\.date.now) var now
        return [.track(.init(
            id: .waterLogDeleted,
            properties: [
                .tankId:      .string(tank.id.uuidString),
                .tankOrdinal: .int(tank.tankOrdinal),
                .speciesId:   .string(tank.companionSpecies.id),
                .dayNumber:   .int(TankDayCounter.dayNumber(startedAt: tank.startedAt, now: now)),
                // Already excludes the removed entry, for the reason the call site records.
                .todayCount:  .int(state.todayWaterLogCount(now: now)),
            ]
        ))]
    }
}

// MARK: - State helpers

extension TankFeature.State {

    /// Inserts today's `DayKey` into `@Shared(.daysActive)` if not already
    /// present. Called on every water log so the days-active counter
    /// reflects user activity.
    mutating func recordActivityToday(now: Date, calendar: Calendar = .current) {
        let key = DayKey(now, calendar: calendar)
        $daysActive.withLock { _ = $0.insert(key) }
    }

    /// Public entry point for the parent (TankNavigationStack) to commit a
    /// confirmed new-tank flow. Returns an effect that re-enters this feature
    /// via `.newTankConfirmed`, where the actual mutation runs with access
    /// to `@Dependency(\.date.now)` and `@Dependency(\.uuid)`.
    public func confirmNewTank(
        theme: SpeciesTheme,
        journey: Journey,
        species: Species,
        name: String,
        variantID: String? = nil
    ) -> Effect<TankFeature.Action> {
        .send(.newTankConfirmed(
            theme: theme,
            journey: journey,
            species: species,
            name: name,
            variantID: variantID
        ))
    }

    /// Present the colour-morph sheet. Called by the navigation stack when the
    /// naming step asks for it, mirroring `presentPaywall`.
    public mutating func presentMorphOffer(species: Species, variants: [CreatureVariant]) {
        // No guard on an empty roster. The sheet's init is failable, so an empty
        // one arrives here as nil, which is already "do not present" - and
        // keeping the check would put the same invariant in two places.
        self.morphOffer = MorphOfferFeature.State(
            species: species,
            variants: variants,
            entryPoint: .creatureNaming
        )
    }

    /// Public entry point for the parent to open the paywall on this feature
    /// (e.g. when the pushed ThemePicker hits a locked theme). The paywall
    /// stays a sheet `@Presents`-style on this feature.
    /// `lockedTheme` is the paid biome that gated the user, where one did - the
    /// tapped theme card, or the theme of a tapped premium journey. It rides
    /// every paywall event beside `entry_point`, which is what makes "which
    /// biome sells" a breakdown rather than a cross-event join nobody can run.
    /// `nil` for every entry point that is not gated by a theme.
    public mutating func presentPaywall(
        entryPoint: PaywallEntryPoint,
        lockedTheme: SpeciesTheme? = nil,
        presentation: PaywallFeature.Presentation = .standard
    ) {
        self.paywall = PaywallFeature.State(
            entryPoint: entryPoint,
            lockedTheme: lockedTheme,
            presentation: presentation
        )
    }
}

extension TankFeature {

    /// Offer premium after completing tanks 1, 3, 6, 9... for free users.
    static func presentsTankCompletedPaywall(ordinal: Int, entitlement: Entitlement) -> Bool {
        guard !entitlement.isPremium else { return false }
        return ordinal == 1 || (ordinal > 0 && ordinal % 3 == 0)
    }
}

extension TankFeature.State {

    /// Public entry point for the parent to push HealthKit steps-read access
    /// down from `HealthSyncFeature`, which owns the probe. Tank never resolves
    /// it itself - two probes could disagree, and the one the step observer
    /// actually armed on is the one that matters here.
    ///
    /// Returns the connect prompt's impression when this answer is what turns the prompt
    /// on in front of someone - the case no `tank_viewed` can cover, because that event
    /// fires before the probe lands and so always reads the optimistic default. The parent
    /// has to run the effect; a caller that only sets up state (a test, a snapshot)
    /// discards it explicitly.
    public mutating func reduce(canReadSteps: Bool) -> Effect<TankFeature.Action> {
        let wasShowing = showsStepsConnectPrompt
        self.canReadSteps = canReadSteps
        guard !wasShowing, isStepsConnectPromptInFront else { return .none }
        return .send(.stepsConnectPromptAppeared)
    }

    /// Builds and seats a fresh `Tank` into `@Shared(.currentTank)`.
    /// Increments `lifetimeTanksStarted` so the next tank's ordinal is
    /// correct, then snapshots the current lifetime steps so the per-tank
    /// steps bar reads 0 on day 1. Records today's DayKey so a tank-creation
    /// counts as an active day even if the user doesn't log water on it.
    /// `journeyID`, `waterSegmentsPerBar` (= species's stage count − 1, one
    /// segment per stage transition), and `stepsSegmentsPerBar` (= journey's
    /// segment count) are captured immutably for the tank's life — see `Tank`
    /// field doc for the rationale on each.
    mutating func beginNewTank(
        species: Species,
        name: String,
        journeyID: String,
        waterSegmentsPerBar: Int,
        stepsSegmentsPerBar: Int,
        now: Date,
        tankID: UUID,
        variantID: String? = nil,
        purchasedMorphs: [String: UInt64] = [:],
        calendar: Calendar = .current
    ) {
        let nextOrdinal = lifetimeTanksStarted + 1
        let tank = Tank(
            id: tankID,
            startedAt: now,
            // Steps are counted per-tank now: HealthSync re-anchors its observer
            // at this tank's `startedAt` (via the `.tankStarted` delegate), so
            // `lifetimeSteps` resets to 0 below and the bar reads it directly.
            // Snapshot stays 0 (kept for schema stability).
            tankStartStepsSnapshot: 0,
            tankOrdinal: nextOrdinal,
            companionSpecies: species,
            journeyID: journeyID,
            waterSegmentsPerBar: waterSegmentsPerBar,
            stepsSegmentsPerBar: stepsSegmentsPerBar,
            // Snapshotted, never read live. The credited count derives from the
            // lifetime hydration log, so a cap applied at render time would
            // recompute over water already banked and could walk an in-flight
            // tank's creature backwards - the one thing the app promises never
            // happens. Tanks started before the cap shipped carry `nil` and
            // stay uncapped for the rest of their lives.
            dailyWaterLogCap: ProgressionBudgets.defaultDailyWaterLogCap,
            companionName: name,
            decorPlacements: [],
            completedAt: nil,
            variantID: variantID,
            purchasedMorphs: purchasedMorphs
        )
        $lifetimeTanksStarted.withLock { $0 = nextOrdinal }
        $currentTank.withLock { $0 = tank }
        // Reset the per-tank step counter so the bar shows 0 immediately, until
        // the re-anchored observer reports steps since this tank's startedAt.
        $lifetimeSteps.withLock { $0 = 0 }
        recordActivityToday(now: now, calendar: calendar)
    }
}

// MARK: - View

public struct TankView: View {

    @Bindable var store: StoreOf<TankFeature>

    /// Reduce-motion env observed at the Tank level so the value can flow
    /// down to the simulation reducer via `.reduceMotionChanged(...)`. The
    /// simulation's swim-param math reads it through Tank's pushSimulationInputs.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Foreground/background observed at the Tank level so the ambient loops
    /// stop when the app backgrounds and resume when it returns.
    @Environment(\.scenePhase) private var scenePhase

    public init(store: StoreOf<TankFeature>) {
        self.store = store
    }

    public var body: some View {
        ZStack {
            // The water and the creature live HERE, as a sibling of the phase
            // switch, rather than once inside each phase's content. Separate
            // `case` branches of a switch have distinct structural identity, so
            // the active -> completed flip used to destroy the `.active` subtree
            // and build the `.completed` one, taking the SpriteKit worlds inside
            // it along with it - both the creature scene and the ambient
            // particle field, each of which holds its own `@State` scene object.
            //
            // That teardown lands in the same frame the final water log sets the
            // stage transition, because the whole progression cascade is one
            // synchronous store turn: the tank is archived and the transition
            // flag is set before SwiftUI renders even once. So the old scene
            // never got a frame in which to draw the bloom, and its replacement
            // had no record of the stage it was leaving - it took the instant
            // swap, skipped the glow and bubble burst, and parked a fresh node
            // at the scene origin for the rest of the freeze window. One stable
            // position above the switch is what lets the same scene survive the
            // flip and finish the transition it already started.
            //
            // Keyed on the tank's id rather than on "is there a tank", because
            // the scene MUST reset for a DIFFERENT tank and `currentTank` never
            // goes nil on the way there - starting a new tank replaces the
            // completed one in place, so a plain non-nil check would silently
            // carry the previous creature's node, swim clock and far-plane phase
            // into it. A changed id rebuilds, an unchanged id (the completion
            // flip writes only `completedAt`) preserves, and nil -> non-nil (the
            // first tank, out of the empty state) inserts it fresh. Anyone
            // changing when a tank's id is assigned is changing when this scene
            // resets.
            if let tankID = store.currentTank?.id {
                TankSceneLayer(store: store)
                    .id(tankID)
            }

            Group {
                switch store.phase {
                case .empty:
                    EmptyStateView(
                        onCreateTapped: { store.send(.createFirstTankTapped) },
                        onPremiumTapped: premiumPillAction,
                        reduceMotion: store.reduceMotion
                    )
                case .active:
                    if let tank = store.currentTank {
                        ActiveTankContent(store: store, tank: tank)
                    }
                case .completed:
                    if let tank = store.currentTank {
                        CompletedTankContent(store: store, tank: tank)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Moved off the `Group` and onto the stack. It is an OPAQUE fill and the
        // phase content now sits ABOVE the scene layer, so left where it was it
        // would paint the system background straight over the water. Down here
        // it is the floor under everything, which is the only role it ever had:
        // it was reachable solely through the empty state, and that supplies its
        // own Still Water scene anyway.
        .background(.background)
        .navigationBarTitleDisplayMode(.inline)
        .alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))
        .sheet(item: $store.scope(\.waterLog, action: \.waterLog)) { childStore in
            WaterLogView(store: childStore)
        }
        .sheet(item: $store.scope(\.waterReminders, action: \.waterReminders)) { childStore in
            WaterRemindersView(store: childStore)
        }
        .sheet(item: $store.scope(\.paywall, action: \.paywall)) { childStore in
            PaywallView(store: childStore)
        }
        .sheet(item: $store.scope(\.morphOffer, action: \.morphOffer)) { childStore in
            MorphOfferView(store: childStore)
        }
        .sheet(item: $store.scope(\.stats, action: \.stats)) { childStore in
            StatsView(store: childStore)
        }
        .onChange(of: reduceMotion, initial: true) { _, new in
            store.send(.reduceMotionChanged(new))
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            store.send(.foregroundChanged(phase == .active))
        }
        .onChange(of: store.currentTank?.journeyID) { _, _ in
            store.send(.ambientAudioReevaluate)
        }
        .onChange(of: store.soundEnabled) { _, _ in
            // Sound can be toggled from OUTSIDE this scene — the Settings SOUND
            // toggle writes the same `.soundEnabled` shared key without routing
            // through `.soundToggled`. React to it so the loop starts/stops
            // immediately, instead of waiting for the next lifecycle event (the
            // in-scene speaker already reevaluates inside `.soundToggled`).
            store.send(.ambientAudioReevaluate)
        }
        .onAppear { store.send(.sceneVisibilityChanged(true)) }
        .onDisappear { store.send(.sceneVisibilityChanged(false)) }
        .onLoad { store.send(.onLoad) }
    }

    /// The empty state's Premium crown, or `nil` for a subscriber. The crown and
    /// nothing else: there is no tank to log water for, to remind about or to
    /// share, and the Stats screen is all zeros before a first tank exists, so the
    /// pill row here carries the one control that has something to do.
    ///
    /// Hoisted rather than written as a ternary at the call site, on the same rule
    /// `ActiveTankScreenContent` records: a bare closure literal in one branch of a
    /// ternary against an optional function type is the shape Swift's inference
    /// gives up on.
    private var premiumPillAction: (() -> Void)? {
        guard store.showsPremiumPill else { return nil }
        return { store.send(.premiumPillTapped) }
    }
}

// MARK: - Hoisted tank scene

/// The live tank visual - the shared water backdrop plus the creature-only
/// SpriteKit scene - lifted out of the active / completed content wrappers so
/// both phases render ONE instance of it and completing a tank never rebuilds
/// the SpriteKit world mid-celebration. Two scene objects ride on this identity,
/// not one: the creature scene, and the ambient particle field the backdrop
/// owns.
///
/// Its own view struct rather than an inline `ZStack` in `TankView.body` so the
/// simulation reads invalidate only this subtree, instead of re-running the
/// whole phase switch on every keyframe step.
///
/// This layer must stay reachable by touch: tap, double-tap and long-press are
/// gesture recognizers the scene installs on its own `SKView`, and everything
/// the chrome lays over it is either non-hit-testing (the inert scene slot, the
/// layout stacks and spacers) or a real control that should win the touch.
private struct TankSceneLayer: View {

    let store: StoreOf<TankFeature>

    var body: some View {
        ZStack {
            TankBackgroundView(
                keyframe: store.simulation.activeKeyframe,
                progress: store.simulation.stepsFraction,
                reduceMotion: store.simulation.reduceMotion
            )
            CreatureSimulationView(
                store: store.scope(\.simulation, action: \.simulation)
            )
        }
        // Greedy and full-bleed so this layer occupies exactly the rect the
        // scene slot occupies inside the phase content. That slot is what the
        // active screen measures for its band offset, and the offset decides
        // where the creature rests, so the two rects have to agree - state it
        // explicitly rather than relying on the children happening to be greedy.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }
}

/// Stands in for the tank scene inside the phase content, now that the real
/// water and creature layer is mounted one level up so it can survive the
/// active -> completed flip.
///
/// It has to be both greedy and invisible: an `EmptyView` would collapse the
/// phase content around it and let the chrome fall together, but anything that
/// actually draws would cover the scene it is standing in for.
///
/// It no longer MEASURES anything. It used to report its global midY as the
/// scene's centre, for centring the creature in the water band - but a slot is
/// not the scene, only a placeholder where the scene would be, and the two can
/// disagree about their rects for reasons that never surface (they sit at
/// different depths, on different sides of the safe area). `CreatureSimulationView`
/// reports its own midY now.
///
/// `allowsHitTesting(false)` is the load-bearing part, and it is why this is a
/// named type rather than a `Color.clear` literal at each call site.
/// `Color.clear` hit-tests like any other filled shape, and this slot now sits
/// ABOVE the real `SKView` instead of being it - so without the modifier an
/// invisible full-screen rectangle would swallow every creature tap, double-tap
/// and long-press. That failure has no visual symptom at all: the creature
/// simply stops reacting to touch. Keeping the rule with the type is what stops
/// either screen from leaving it out.
private struct TankSceneSlot: View {
    var body: some View {
        Color.clear.allowsHitTesting(false)
    }
}

// MARK: - Active tank content

/// Sizes the full-bleed active layout. In the running app (`fixedHeight <= 0`)
/// it fills its container so the scene can bleed past the safe area; snapshot
/// tests pass the device height so the otherwise-unbounded ZStack has a
/// concrete canvas to render into.
private struct CanvasFill: ViewModifier {
    let fixedHeight: CGFloat
    func body(content: Content) -> some View {
        if fixedHeight > 0 {
            content
                .frame(maxWidth: .infinity)
                .frame(height: fixedHeight)
        } else {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct ActiveTankContent: View {

    @Bindable var store: StoreOf<TankFeature>
    let tank: Tank

    @Dependency(\.date.now) private var now

    var body: some View {
        // The tank scene is now the screen's full-bleed background; the chrome
        // (pills, mood line, progress bars, CTA) floats over it on Liquid Glass.
        // No ScrollView / GeometryReader — the layout is one fixed screen with
        // the water filling everything behind the floating controls.
        // `store.chromeNow` is read for two reasons at once. It is the observed
        // property that re-runs this body - and so re-reads the clock below - when the
        // reducer reports the day rolled over, which is the whole fix: a water log
        // mutates `hydrationLog`, which neither this body nor `TankView`'s observes, so
        // nothing else would. And it is the value rendered, so the notice and
        // `tank_viewed`'s `water_cap_reached` read ONE clock rather than two that agree
        // only until the app is left open past midnight.
        //
        // The fallback is this view's own read, which is right before the first refresh:
        // SwiftUI built this body moments ago, so its clock is the fresher of the two.
        ActiveTankScreenContent(store: store, tank: tank, now: store.chromeNow ?? now) {
            // The real water and creature layer is mounted by `TankView`, below
            // this content, so it keeps one identity across the completion flip.
            // What the slot still has to do is measure: the chrome centers the
            // creature between the pills and the bars from this view's global
            // midY.
            TankSceneSlot()
        }
    }
}

/// The active tank as a full-bleed scene with floating Liquid Glass chrome: the
/// scene is the background layer (edge to edge, under the status bar and behind
/// the floating tab bar); the pills, mood line, progress bars, and CTA float
/// over it on glass, kept legible by soft top/bottom scrims.
///
/// Extracted from `ActiveTankContent` so snapshot tests can render it at a fixed
/// device-sized canvas — the full-bleed ZStack has no intrinsic height, so
/// `.sizeThatFits` would render at 0; snapshots pass `minContentHeight` = the
/// device height and capture via `.image(layout: .fixed)`, with a static
/// stand-in for the live SpriteKit scene (Metal doesn't render through the
/// snapshot path). `internal` so `@testable import` reaches it; `now` is
/// injected rather than read from `@Dependency(\.date.now)` so the mood-label
/// day count is deterministic under test.
struct ActiveTankScreenContent<Scene: View>: View {

    let store: StoreOf<TankFeature>
    let tank: Tank
    let now: Date
    /// Canvas height to pin the full-bleed layout to. `0` in the running app —
    /// the layout fills its container and the scene bleeds past the safe area;
    /// snapshot tests pass the device height so the unbounded ZStack renders.
    let minContentHeight: CGFloat
    /// Pins the steps-notice copy variant for snapshots. `nil` ships, reading the
    /// real device. Without it a baseline recorded on an iPad simulator captures
    /// the iPad copy and one recorded on an iPhone captures the other, so the
    /// images would flip depending on which simulator happened to run them.
    let forcedIsPad: Bool?
    let scene: Scene

    /// Opens the Health app from the steps-access notice. iOS exposes no deep
    /// link to the per-app Health pane, so this lands on Health's root and the
    /// notice's copy names the path from there.
    @Environment(\.openURL) private var openURL

    // The water band's two edges, in global points: the bottom of the top row and
    // the top of the water FAB. `pushCreatureBand()` reports their midpoint to
    // the simulation, which subtracts it from the scene's own midY - measured by
    // the scene itself, not from here.
    @State private var pillsBottomY: CGFloat = 0
    @State private var fabTopY: CGFloat = 0

    init(
        store: StoreOf<TankFeature>,
        tank: Tank,
        now: Date,
        minContentHeight: CGFloat = 0,
        forcedIsPad: Bool? = nil,
        @ViewBuilder scene: () -> Scene
    ) {
        self.store = store
        self.tank = tank
        self.now = now
        self.minContentHeight = minContentHeight
        self.forcedIsPad = forcedIsPad
        self.scene = scene()
    }

    var body: some View {
        ZStack {
            // Full-bleed slot for the tank visual. In the running app the water
            // and the creature are mounted one level up, in `TankView`, so they
            // outlive this screen's identity; what sits here is an inert
            // stand-in that reserves the space and hit-tests through.
            // It reports nothing - it used to report the scene's rect for the
            // creature's centring, which is exactly the assumption that could be
            // wrong, since a stand-in is not the thing it stands in for. The
            // scene measures itself now. Snapshot tests fill the same slot with a
            // static placeholder.
            scene
                .ignoresSafeArea()
            floatingChrome
        }
        .modifier(CanvasFill(fixedHeight: minContentHeight))
    }

    /// Reports the visible water band so the creature can rest centred in it.
    ///
    /// The band runs from the bottom of the top row (name, day counter, pills) to
    /// the top of the water FAB - the last edge of chrome above the bottom
    /// cluster, not the top of the progress card below it. The band is above
    /// screen centre because that cluster is taller than the top row, which is
    /// the whole reason an offset exists.
    ///
    /// **The FAB's row used to be counted as water rather than as an edge**, on
    /// the reasoning that a small floating circle sits *over* the water instead
    /// of bounding it. Half true and the wrong half: the circle leaves the water
    /// either side of it readable, but the creature is drawn at the band's centre
    /// at full size, so a band measured past the FAB's row centres it low enough
    /// to collide with the two 56pt buttons - which is the one thing the centring
    /// exists to avoid. The bottom edge is therefore the topmost chrome below the
    /// water, and the morph button shares the FAB's row and its height, so
    /// measuring the FAB measures both.
    ///
    /// This view reports the BAND only. It used to also report the scene's centre,
    /// measured off the invisible slot standing where the scene would be, and
    /// subtract the two itself - but the slot is not the scene, and two views can
    /// disagree about their rects in ways nothing surfaces. `CreatureSimulationView`
    /// now reports its own midY and the reducer subtracts, so each rect is measured
    /// by the view that owns it.
    ///
    /// Guarded so a partial or inverted measurement is ignored; `onGeometryChange`
    /// re-fires and corrects as each edge settles.
    private func pushCreatureBand() {
        guard pillsBottomY > 0, fabTopY > pillsBottomY else { return }
        store.send(.simulation(.bandCenterChanged((pillsBottomY + fabTopY) / 2)))
    }

    /// The floating chrome respects the safe area so nothing collides with the
    /// status bar or the tab bar; the scene behind it does not. A greedy
    /// `Spacer` pins the top row to the top and the control cluster to the
    /// bottom, leaving the water visible between them.
    private var floatingChrome: some View {
        VStack(spacing: 12) {
            topRow
                // Pills' bottom edge (global) = the top of the creature's band.
                .onGeometryChange(for: CGFloat.self) {
                    $0.frame(in: .global).maxY
                } action: { pillsBottomY = $0; pushCreatureBand() }
            Spacer(minLength: 8)
            // Primary Log-water action: a circular drop FAB floating
            // bottom-right in the water above the bars. A small floating circle
            // rather than a full-width CTA, so it doesn't stack as a second
            // heavy slab over the glass tab bar — the full-width bars stay the
            // one calm element above the tab bar. (The sound toggle now lives
            // as the rightmost pill in the top row.)
            // The morph button balances the FAB on the row that already
            // exists rather than floating beside the creature, and its leading
            // alignment is what keeps the water between them readable.
            HStack {
                if store.showsMorphButton {
                    // The creature in the tank, morph and all - the same
                    // `variantID` the scene draws its sprite from.
                    MorphButton(
                        species: tank.companionSpecies,
                        variantID: tank.variantID
                    ) {
                        store.send(.morphButtonTapped)
                    }
                }
                Spacer()
                QuickAddWaterButton(cooldownEndsAt: store.waterCooldownEndsAt) {
                    store.send(.quickAddWaterTapped(.tankFab))
                }
                .accessibilityIdentifier(AccessibilityID.Tank.quickAddWater)
                // FAB's top edge (global) = the bottom of the creature's band.
                // Measured on the button rather than on the row that holds it,
                // even though the two agree today: the morph button beside it is
                // the same 56pt circle, so the row's top IS the FAB's top - but
                // that is a coincidence of the current contents, and a taller
                // sibling arriving on this row would move the band with no
                // symptom except a creature sitting slightly high. Measuring the
                // control the band is named after removes the assumption.
                .onGeometryChange(for: CGFloat.self) {
                    $0.frame(in: .global).minY
                } action: { fabTopY = $0; pushCreatureBand() }
            }
            .padding(.bottom, 12)
            bars
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 30)
    }

    /// Water logs recorded today - the number on the leftmost water pill; tapping
    /// the pill opens the water-log sheet. Computed on `State` so the pill and the
    /// share card's "Today" line read the same value. Deterministic under snapshot
    /// because `now` is injected.
    private var todayWaterCount: Int {
        // `.state` explicitly: the Store's dynamic member lookup forwards
        // properties, not methods, so this can't be called through the store
        // directly.
        store.state.todayWaterLogCount(now: now)
    }

    // The creature's name, the day counter, and the quick-stat pills, in whichever
    // of two arrangements the width can hold:
    //
    //   A   Guppy >                 [W][R][S][*][^]      one pill row
    //       Day 3 - Sub-adult
    //
    //   B   Clownfish >     [W][R]                       two-row pill grid
    //       Day 3 - Sub-adult   [S][*][^]
    //
    // **A survives only while the pills fit inside half the row.** `HalvedPillRow`
    // reports twice the block's own width when `ViewThatFits` measures it, so the
    // branch is rejected the moment the pills would cross the midpoint - that type
    // carries the mechanism, and the argument for why the grid is the better-looking
    // arrangement rather than merely the fallback.
    //
    // **What it resolves to:** five pills are 258 pt and six are 306, against a
    // half-row of 168 pt on a 375 pt phone and 200 on a 440. No phone holds this
    // screen's block in half its width at any type size, so the active tank is B on
    // every phone and A on an iPad. The completed screen's three circles are 134 pt,
    // inside half of even the narrowest row - though that screen is a plain `HStack`
    // and never comes through here at all.
    //
    // **This replaced a rule that was the name's.** A survived while the name still
    // fit beside a fixed 258 pt block, which left it 67 pt on a 375 pt phone and 29
    // with the Premium crown: the creature's name at the pills' size, on the pills'
    // baseline, in a sliver. The name can still force the step down - it is the second
    // term of `HalvedPillRow.idealWidth` - but it never binds now, since wherever the
    // pills clear the half there are hundreds of points left for the text.
    //
    // **The name is naturally sized rather than greedy**, which an even earlier version
    // got wrong: `maxWidth: .infinity` beside a fixed pill row meant it truncated
    // rather than failing, and a branch that always "fits" can never step down - so
    // "Guppy" came out as "Gupp...".
    //
    // **B is the floor**, which is what bounds the text block at about half the screen
    // without anyone hardcoding a half. `ViewThatFits` renders its last branch even
    // when that branch does not fit, so a 32-character name does not escape into a
    // full-width line - it lands in B and truncates against the grid, which leaves it
    // 163 pt of the row's 335 on a 375 pt phone. (There WAS a third branch that stacked
    // the pills under a full-width name. It is gone: a 32-character name spanning the
    // screen above a floating row of pills looked exactly as bad as it sounds.)
    //
    // **B earns its place on height, not width.** Wrapping the pills makes the block
    // narrower (162 pt against 258, or 306 with the crown) and taller (84 against 38),
    // and the height is not a cost because the day counter moves up beside the grid and
    // wraps inside space the pills had already claimed. Measured, the longest localized
    // day line is Italian at ~203 pt, so it does wrap at 163; two lines is 40 pt against
    // the 46 the grid leaves under a 38 pt name. Free. Put the day counter back on its
    // own line below and B is 104 pt tall for no gain.
    //
    // **B is 162 pt for both tiers**, because the grid breaks where the top row first
    // covers the bottom one and that lands at three pills either way - the crown only
    // lengthens the second row. So subscribing moves no text in B at all.
    private var topRow: some View {
        ViewThatFits(in: .horizontal) {
            VStack(alignment: .leading, spacing: 0) {
                // Not a plain `HStack`: this one reports twice the pills' own width
                // to the fit test, which is the half rule above.
                HalvedPillRow(spacing: 10) {
                    creatureNameButton
                    quickStatPills(.singleRow)
                }
                // Full width in this arrangement, on its own line under the row -
                // which is why A stays 58 pt tall. Capping it here to match B would
                // wrap it in the common case and cost every screen 20 pt for nothing.
                moodLabel
            }

            HStack(alignment: .top, spacing: 10) {
                textColumn
                quickStatPills(.twoRows)
            }
        }
        // Only the TOP chrome adapts to the scene: the water gradient is bright
        // at the top (dark text needed over a bright scene in Light mode) but
        // dark at the bottom on EVERY journey, so the bottom bars stay white
        // (their default) - a single scene-wide color can't serve both ends.
        .sceneOverlayBackdrop(journeyID: tank.journeyID)
    }

    /// Name over day counter, for the grid arrangement - the one branch that puts both
    /// beside the pills rather than only the name.
    private var textColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            creatureNameButton
            moodLabel
        }
        // Greedy so the pills stay pinned to the trailing edge instead of packing
        // against the text. Safe for the fit test: a `maxWidth: .infinity` frame
        // reports its CHILD's ideal when asked with no proposal, which is the name's
        // natural width - the number the branches are chosen on.
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The creature's name, and the second door onto its detail sheet.
    ///
    /// The sheet's only other entry is a long-press on the SpriteKit creature,
    /// and over 90 days that gesture fired 8 times from 4 people - every one of
    /// them a developer device - while 9 real users tapped the creature ~70
    /// times between them and got a leap animation. The creature was never hard
    /// to find; a long-press has no affordance, so nobody guessed it was a door.
    ///
    /// A name is the affordance that gesture lacked: it is a proper noun the
    /// user typed, it sits directly above the animal, and the sheet it opens is
    /// where that name is edited. It is also the only route VoiceOver has - the
    /// scene beneath is an `.isImage` element with no custom action, so until
    /// this button existed the sheet was unreachable with VoiceOver on.
    ///
    /// A sixth quick-stat pill was the other candidate and was rejected twice
    /// over. It points away from where the intent demonstrably is - those 70
    /// taps landed on the creature, not in the corner - and the row cannot
    /// carry both: on the narrowest phone still in the field (375 pt) it has
    /// 335 pt, the five pills take 258, and a sixth circle plus its gap would
    /// take 48 of the 77 left, leaving the name and its chevron 29. This
    /// arrangement can hold five pills and a name, or six pills and no name.
    ///
    /// A sixth pill has since shipped anyway - the Premium crown - and the
    /// arithmetic above is why it could not have been this one. It costs the
    /// single row nothing in practice, because that arrangement is now gated on
    /// the pills fitting inside half the row (`HalvedPillRow`) and neither 258 pt
    /// nor 306 does on any phone: both tiers get the grid, which breaks at three
    /// pills either way and leaves the name 163 pt. `QuickStatPillsView.splitIndex`
    /// carries that half of it.
    private var creatureNameButton: some View {
        Button {
            store.send(.simulation(.creatureNameTapped))
        } label: {
            HStack(spacing: 4) {
                Text(verbatim: tank.companionName)
                    .font(.headline)
                    // Primary over the water, against the day line's secondary -
                    // that contrast is the whole hierarchy between the two lines.
                    .sceneOverlayForegroundStyle()
                    // Truncates rather than wraps or shrinks the row, and only ever
                    // in the grid arrangement - which is the floor, so anything
                    // shorter gets a wider column or the single-row layout first.
                    // The budget there is ~191 pt on the narrowest phone still in
                    // the field (375 pt - three people on a 12 mini, an SE 2 and an
                    // 11 Pro), about 21 characters, so only the longest species
                    // defaults ("Japanese giant salamander") are cut. Acceptable
                    // here in a way it is not one line below, because the user chose
                    // this string and the sheet this button opens shows it whole.
                    .lineLimit(1)
                    .truncationMode(.tail)
                    // A gentle backstop before the ellipsis, mirroring the pill
                    // count's. Buys a couple of characters; never a second line.
                    // Not lower than this: past ~0.85 the name renders visibly
                    // smaller than the day line beneath it, which inverts the
                    // hierarchy the two lines exist to establish.
                    .minimumScaleFactor(0.85)
                // The affordance, and the reason it is a glyph rather than a
                // surface. Bold text over water reads as a heading, not a
                // control - which is the same failure as the long-press, one
                // step less severe. The obvious fix is the row's own vocabulary,
                // a glass capsule matching the five pills beside it, and it does
                // not fit: a capsule adds 16 pt of padding to a column that is
                // 67 pt on a 375 pt iPhone, leaving ~5 characters. A trailing
                // chevron is the standard iOS "there is more behind this", costs
                // ~12 pt, and is already the affordance on this screen's own
                // steps-access row.
                //
                // Dimmer than the label, as a disclosure chevron always is - it
                // has to be noticed, not compete with the name.
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .sceneOverlayForegroundStyle(secondary: true)
                    // Decorative: the Button's label is the name, and the hint
                    // below says what tapping it does.
                    .accessibilityHidden(true)
            }
            // NO `maxWidth: .infinity` here, and that absence is load-bearing.
            // A greedy name accepts whatever width it is offered and truncates, so
            // the branch holding it can never fail and `ViewThatFits` has nothing
            // to step down to - which is exactly how "Guppy" came out as "Gupp..."
            // on a phone. Naturally sized, the name reports the width it actually
            // needs, and an arrangement that cannot hold it hands over to the next.
            //
            // It still truncates in the LAST arrangement, and that is deliberate: a
            // pathological name has to stop somewhere, and stopping it against the
            // pill grid at ~191 pt beats the full-width line it used to reach. See
            // the note on `topRow`.
            //
            // Pads the tap target out vertically to the pills' own height: 22 pt of
            // `.headline` plus 2x8 is the same 38 pt a capsule is, so the row's
            // height is unchanged and the target is the name plus its chevron
            // rather than the glyphs alone.
            //
            // NOT `maxHeight: .infinity`, which is what shipped first and
            // broke the layout. A greedy child makes the HStack greedy, and
            // this row lives in the chrome's flexible VStack alongside a
            // Spacer - so instead of matching the 38 pt pills it expanded to
            // fill the water and pushed the day-counter line halfway down the
            // screen, with `contentShape` swallowing every tap in the band it
            // had claimed. The height has to be bounded here, not inherited.
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The label is the name, which VoiceOver reads as "Goldie, button" - true
        // but silent on what it does, so the hint carries that.
        .accessibilityHint(Text("Tank.CreatureName.Hint", bundle: .module))
        .accessibilityIdentifier(AccessibilityID.Tank.creatureName)
    }

    private var moodLabel: some View {
        MoodLabelView(
            dayNumber: TankDayCounter.dayNumber(startedAt: tank.startedAt, now: now),
            species: tank.companionSpecies,
            // The drawn stage, so the caption and the creature beneath it never disagree -
            // this line shares a row with the bar that CAN recede past it.
            stageIndex: store.progression.computedStageIndex
        )
        // Wraps rather than truncates - a stage name chopped mid-word ("Ma-/duro")
        // is the failure this line has always been protected from.
        .fixedSize(horizontal: false, vertical: true)
        // Greedy at layout, but reporting an ideal of zero, and the pair is the
        // subtle half of this row.
        //
        // The day counter is LONGER than the name in every locale - measured, 182 pt
        // in English up to ~203 in Italian, against ~52 for "Guppy". So a text column
        // reporting its natural width reports the DAY COUNTER's, and every branch
        // would then be chosen on how long a stage name happens to be rather than on
        // whether the creature's name fits: the layout would break to a third line
        // because of "Giorno 27 - Embrione in cozza". That is absurd - the day line is
        // meant to wrap, and wrapping it is free inside the height the pills already
        // take.
        //
        // `idealWidth: 0` takes it out of the no-proposal query, leaving the name as
        // the only thing a branch is measured against; `maxWidth: .infinity` still
        // hands it the whole column to wrap in once a branch has been chosen.
        .frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
        // Breathing room under the creature's name, which the two VStacks that
        // hold this pair set to zero. Applied here rather than as their spacing
        // because this label appears in both arrangements and they would then
        // have to be kept in step by hand; one value on the label cannot drift.
        //
        // Vertical only, so the `idealWidth: 0` above survives it - the
        // no-proposal query this is taken out of is horizontal, and padding the
        // top does not put it back in.
        //
        // It costs arrangement A 7 pt of height outright. In B it is free until
        // the day line wraps: the pill grid leaves 46 pt under a 38 pt name and a
        // two-line label is 40, so a wrapping locale takes 47 and grows the row by
        // 1. That lands on the water, which the creature re-centres in, rather
        // than on anything that can clip.
        .padding(.top, 7)
        // The mood label doubles as the active screen's XCUITest root anchor:
        // it's a single Text leaf, so the id lands on it alone and can't leak
        // onto the pills / bars / CTA the way an id on the enclosing container
        // would. Replaces the old ScrollView anchor, gone now that the full-bleed
        // layout has no scroll container. `ViewThatFits` builds all three branches
        // to measure them but renders only one, so the id stays unique in the tree
        // even though this label appears in each.
        .accessibilityIdentifier(AccessibilityID.Tank.root)
    }

    /// The pills, in whichever arrangement the chosen branch asked for. A function
    /// rather than a property because the three branches want two different blocks,
    /// and `ViewThatFits` builds all of them to measure - so each has to be able to
    /// name its own.
    private func quickStatPills(_ layout: QuickStatPillsView.Layout) -> some View {
        QuickStatPillsView(
            layout: layout,
            onStatsTap:     { store.send(.statsPillTapped) },
            hydrationCount: todayWaterCount,
            onHydrationTap: { store.send(.viewWaterLogsTapped) },
            reminderCount:  store.enabledReminderCount,
            onRemindersTap: { store.send(.remindersPillTapped) },
            soundEnabled: store.soundEnabled,
            onSoundTap: { store.send(.soundToggled) },
            // The active screen shares a day-N progress report — postable
            // on any day of the tank, unlike the completed screen's
            // once-per-tank trophy portrait.
            onShareTap: { store.send(.shareProgressTapped) },
            onPremiumTap: premiumPillAction,
            shareAccessibilityID: AccessibilityID.Tank.shareProgress
        )
        // The block reports one fixed width whatever it's offered, so this only
        // stops a parent stretching it — it can't be squeezed into changing its
        // spacing. It is also what makes the fit test meaningful: the pills claim
        // a known width, so the branch's ideal is the name's width plus a constant.
        .fixedSize(horizontal: true, vertical: false)
    }

    /// The Premium crown's tap, or `nil` for a subscriber - which is how the row
    /// loses the sixth pill rather than dimming it. There is nothing to sell
    /// somebody who has already bought, so the control is absent, not disabled.
    ///
    /// Hoisted out of the call site rather than written as a ternary there: a bare
    /// closure literal in one branch of a ternary against an optional function type
    /// is exactly the shape Swift's inference gives up on.
    private var premiumPillAction: (() -> Void)? {
        guard store.showsPremiumPill else { return nil }
        return { store.send(.premiumPillTapped) }
    }

    private var bars: some View {
        // The bars are bottom chrome (white text over the always-dark bottom),
        // but the empty-segment TRACK needs the scene classification so it goes
        // light over the dark scenes / Dark mode and dark over a bright scene in
        // Light mode — the bars aren't under the scene backdrop env (that would
        // wrongly darken their text), so the flag is passed explicitly.
        let backdropIsBright = SceneOverlay.isBrightInLightMode(journeyID: tank.journeyID)
        return VStack(spacing: 14) {
            WaterBarView(
                // Credited, not raw: the bar is a progression surface, so a
                // day's fifth log leaves it exactly where it was. The notice
                // below is what explains that.
                logCount: store.progression.computedCreditedWaterLogCount,
                logBudget: ProgressionBudgets.waterLogsBudget(forTankOrdinal: tank.tankOrdinal),
                segmentsPerBar: tank.waterSegmentsPerBar,
                backdropIsBright: backdropIsBright
            )
            // Directly under the bar it explains, on the steps notice's
            // precedent below. One slot, two states, never both.
            //
            // The praise is the transient one - up for the ten seconds the
            // quick-add button is inert - and it takes the slot while it is
            // there, because it belongs to the tap that just happened. The cap
            // notice is the standing sentence underneath it: only ever on screen
            // once the day's allowance is met, so the bar never carries an unmet
            // target, and back the moment the praise clears.
            if let position = store.waterPraise {
                // The over-water treatment is applied here rather than inside
                // the shared view, because the same line is also drawn on the
                // water-log sheet's material card and on the watch, where the
                // ambient `.primary` is already right. Only this surface sits on
                // the tank's glass over dark water, where `.primary` renders
                // black against the very panel its two neighbours - the cap
                // notice below and both bar labels - draw white text on. The
                // drop icon sets its own tint, so it stays blue.
                WaterPraiseLine(position: position)
                    .sceneOverlayForegroundStyle()
            } else if store.state.showsDailyWaterCapNotice(now: now) {
                DailyWaterCapNoticeView(creatureName: tank.companionName)
            }
            StepsBarView(
                // Credited, matching the water bar above: at target pace the
                // steps bar fills FIRST and the tank then waits on water, so
                // without this the last stretch of most tanks reads
                // "48,000 / 40,000" over a bar that is already full.
                stepDelta: store.progression.creditedStepDelta,
                stepBudget: ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal),
                segmentsPerBar: tank.stepsSegmentsPerBar,
                backdropIsBright: backdropIsBright
            )
            // Directly under the bar it explains, inside the same glass panel -
            // the pinned `0 / N` is the thing that needs the sentence, so the
            // sentence belongs against it rather than somewhere else on screen.
            if store.showsStepsConnectPrompt {
                StepsAccessNoticeView(forcedIsPad: forcedIsPad) {
                    store.send(.connectAppleHealthTapped)
                    if let url = URL(string: "x-apple-health://") {
                        openURL(url)
                    }
                }
            }
        }
        .padding(16)
        // Clear Liquid Glass panel (iOS 26, high transparency) — a translucent
        // backing that still lets the water + bubbles read through it, matching
        // the pills / FAB glass. Non-interactive (display only), so no
        // `.contentShape`; falls back to an opaque fill under Reduce
        // Transparency / in snapshots via the SharedUI helper.
        .glassSurface(in: RoundedRectangle(cornerRadius: 20, style: .continuous), clear: true)
    }

}

// MARK: - Completed tank content

struct CompletedTankContent: View {

    @Bindable var store: StoreOf<TankFeature>
    let tank: Tank

    var body: some View {
        // Full-bleed like the active screen — the scene fills the canvas and the
        // celebration chrome floats over it. No ScrollView / GeometryReader.
        CompletedTankScreenContent(store: store, tank: tank) {
            // As on the active screen, the real water and creature layer is
            // mounted by `TankView` below this content - and it is deliberately
            // the SAME instance the active screen was rendering, which is what
            // lets the stage transition fired at the completion instant survive
            // and play out. The celebration aura still stacks directly over this
            // slot inside `CompletedTankScreenContent`, and since the whole phase
            // content sits above the hoisted layer, the aura still renders over
            // the creature.
            TankSceneSlot()
        }
        // Replay the in-scene bloom + reset the creature offset each time the
        // completed scene appears. Lives here (with the real scene) rather than
        // inside the extracted content so a snapshot of that content triggers no
        // store mutation and renders deterministically.
        .onAppear {
            store.send(.completedSceneAppeared)
            // The active screen offsets the creature up into its water band; the
            // completed screen keeps it at scene center (≈ the completed band's
            // center, since the top / bottom chrome are roughly balanced).
            store.send(.simulation(.bandCenterChanged(nil)))
        }
    }
}

/// The completed tank's full vertical layout — everything inside the
/// `ScrollView`. Extracted from `CompletedTankContent` so snapshot tests can
/// render it via `.image(layout: .sizeThatFits)` without fighting
/// `ScrollView`'s missing intrinsic content size, and can pass a static
/// stand-in for the live SpriteKit scene (Metal content doesn't render
/// through the snapshot path). `internal` so `@testable import` reaches it.
/// The entrance/gleam animations are render-only chrome that settle (no
/// `@State` seeding) under Reduce Motion — how the snapshot tests drive it.
struct CompletedTankScreenContent<Scene: View>: View {

    let store: StoreOf<TankFeature>
    let tank: Tank
    /// Live viewport height from the enclosing `GeometryReader`, or `0` under
    /// snapshot tests / previews (see `ActiveTankScreenContent.minContentHeight`).
    /// Lets the completed scene card flex to fill the canvas; a no-op at `0` so
    /// baselines are unchanged.
    let minContentHeight: CGFloat
    let scene: Scene

    /// One-shot header entrance animation, re-seeded on every appearance (see
    /// `.onAppear`) and suppressed under Reduce Motion (pure polish — the header
    /// text still carries all the information).
    @State private var headerIn = false

    // Explicit init keeps the initializer `internal` (the private `@State`
    // above would otherwise make the synthesized memberwise init private and
    // unreachable from snapshot tests) and pins `scene` as the trailing
    // closure regardless of the `@State` declarations that follow.
    init(
        store: StoreOf<TankFeature>,
        tank: Tank,
        minContentHeight: CGFloat = 0,
        @ViewBuilder scene: () -> Scene
    ) {
        self.store = store
        self.tank = tank
        self.minContentHeight = minContentHeight
        self.scene = scene()
    }

    /// Localized common name for the matured creature's species, as a `Text`
    /// so the lookup is deferred to render time.
    ///
    /// Two separate traps shape this, and the obvious spelling hits both. The
    /// key is built at runtime, so it **must** reach `LocalizedStringKey` as a
    /// `String` variable: writing `LocalizedStringKey("Tank.Species.\(id)")`
    /// inline picks the `StringInterpolation` overload, which asks for
    /// `Tank.Species.%@` and renders the formatted key. And the result has to
    /// stay a `Text` rather than a resolved `String`, because
    /// `String(localized:)` reads the *process* language — interpolating one
    /// here put the English "goldfish" inside an otherwise-German sentence
    /// ("goldfish ist jetzt ausgewachsen." where the catalog has "Dein
    /// Goldfisch"). Interpolating a `Text` into the surrounding format leaves
    /// both halves to follow the environment locale.
    ///
    /// The eager lookup below is a presence probe only and is never rendered:
    /// it preserves the raw-id fallback for a future species that ships
    /// without a `Tank.Species.<id>` entry (matching the gallery cell's
    /// id-display precedent). A key that exists but lacks one translation
    /// still resolves through the base localization, so the probe fires only
    /// when the entry is absent everywhere.
    private var speciesDisplayName: Text {
        let id = tank.companionSpecies.id
        let key = "Tank.Species.\(id)"
        let hasCatalogEntry = String(
            localized: String.LocalizationValue(key),
            bundle: .module
        ) != key
        guard hasCatalogEntry else { return Text(verbatim: id) }
        return Text(LocalizedStringKey(key), bundle: .module)
    }

    var body: some View {
        ZStack {
            // Full-bleed slot for the celebration scene. The matured creature
            // keeps swimming in the layer `TankView` mounts beneath this screen;
            // the sustained aquatic aura (radiant glow + rising bubbles,
            // Reduce-Motion-safe) is held over it here, and the transient
            // in-scene bloom plays inside the scene under both.
            ZStack {
                scene
                // Foreground celebration overlay (the shared, palette-driven
                // aura). Self-hides for accessibility; renders over the creature.
                TankAuraView(
                    palette: tank.companionSpecies.theme.galleryGradientColors,
                    reduceMotion: store.reduceMotion
                )
            }
            .ignoresSafeArea()
            floatingChrome
        }
        .modifier(CanvasFill(fixedHeight: minContentHeight))
        .onAppear {
            // Header entrance only — the scene-bloom `completedSceneAppeared`
            // send is on the outer `CompletedTankContent` wrapper, so a snapshot
            // of this extracted content mutates no store state. Skipped under
            // Reduce Motion (how snapshots drive it): the header renders settled.
            guard !store.reduceMotion else { return }
            headerIn = false
            withAnimation(.spring(response: 0.5, dampingFraction: 0.72)) {
                headerIn = true
            }
        }
    }

    /// The floating celebration chrome — pills + header pinned to the top, stats
    /// grid + CTA to the bottom, the water (and swimming creature) visible
    /// between. Respects the safe area so nothing collides with the status bar
    /// or the tab bar.
    private var floatingChrome: some View {
        VStack(spacing: 16) {
            // Only the TOP chrome adapts to the scene (dark text over a bright
            // scene in Light mode); the bottom stats grid + CTA stay white,
            // because the water gradient's bottom stop is dark on EVERY journey.
            VStack(spacing: 16) {
                topRow
                header
            }
            .sceneOverlayBackdrop(journeyID: tank.journeyID)
            Spacer(minLength: 8)
            statsGrid
            actions
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 30)
    }

    private var topRow: some View {
        HStack {
            Spacer()
            // Stats · Sound · Share, grouped and right-aligned - three count-less
            // circles, the active row minus its two water pills (a finished tank
            // takes no more logs, so neither today's count nor a reminder to add to
            // it has anything to act on). All render through QuickStatPillsView so
            // the two screens' pills are the same object, not a matched pair.
            QuickStatPillsView(
                onStatsTap: { store.send(.statsPillTapped) },
                soundEnabled: store.soundEnabled,
                onSoundTap: { store.send(.soundToggled) },
                onShareTap: { store.send(.shareCompletionTapped) }
            )
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text("Tank.Completion.Hero", bundle: .module)
                .font(.title.bold())
                // White over the live glass/water, adaptive over the opaque
                // snapshot / Reduce-Transparency fallback.
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                // Doubles as the completed screen's XCUITest root anchor — a
                // single Text leaf, so the id lands on it alone (can't leak onto
                // the pills / stats / CTA). Replaces the old ScrollView anchor.
                .accessibilityIdentifier(AccessibilityID.Tank.completedRoot)
            Text(verbatim: tank.companionName)
                .font(.title2.weight(.semibold))
                // Was `.tint` (blue) — unreadable over blue water; white reads.
                .sceneOverlayForegroundStyle()
                // Two lines that shrink to fit, matching the gallery entry's
                // hero. Names are bounded at 32 Characters now, but 32 of them
                // at `.title2` still wraps to three lines on a narrow phone -
                // and this header sits above a stats grid and a CTA on a screen
                // that does not scroll, so an unbounded one pushes the celebration
                // out from under itself. Shrinking rather than truncating,
                // because this is the one screen whose entire subject is the
                // creature the user named.
                .lineLimit(2)
                .minimumScaleFactor(0.6)
            Text("Tank.Completion.Subtitle \(speciesDisplayName)", bundle: .module)
                .font(.subheadline)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        // Spring entrance on appearance. `scaleEffect`/`offset`/`opacity`
        // are render transforms — the header keeps its layout slot, so the
        // scene card below never jumps. Static (fully in place) under
        // Reduce Motion.
        .scaleEffect(store.reduceMotion ? 1 : (headerIn ? 1 : 0.9))
        .opacity(store.reduceMotion ? 1 : (headerIn ? 1 : 0))
        .offset(y: store.reduceMotion ? 0 : (headerIn ? 0 : 10))
    }

    /// Per-tank completion stats. Prefers the archived `GalleryRecord`
    /// (precomputed + frozen at the completion instant); falls back to
    /// deriving from the tank if the record can't be resolved (defensive —
    /// archiving is automatic and persisted, so this should always hit).
    private var stats: (days: Int, steps: Int, waterLogs: Int) {
        if let record = store.completedRecord {
            return (record.daysToComplete, record.totalSteps, record.totalWaterLogs)
        }
        let days = tank.completedAt.map {
            TankDayCounter.dayNumber(startedAt: tank.startedAt, now: $0)
        } ?? 0
        return (
            days,
            // `lifetimeSteps` is already this tank's own count (HealthSync
            // anchors the observer at the tank's startedAt), so read it directly
            // — no snapshot subtraction (the snapshot is vestigial / may carry a
            // stale baseline from an older build).
            max(0, store.lifetimeSteps),
            // Raw, so the fallback reports the same number the archived record
            // would have: the completion stats are a report, not a bar.
            store.progression.computedWaterLogCount
        )
    }

    private var statsGrid: some View {
        let s = stats
        return HStack(spacing: 12) {
            CompletionStatCell(
                value: s.days.formatted(),
                labelKey: "Tank.Completion.Stat.Days"
            )
            CompletionStatCell(
                value: s.steps.formatted(),
                labelKey: "Tank.Completion.Stat.Steps"
            )
            CompletionStatCell(
                value: s.waterLogs.formatted(),
                labelKey: "Tank.Completion.Stat.WaterLogs"
            )
        }
    }

    // Only the primary "Start a new tank" CTA lives here now — Share moved up
    // into the top row as a Liquid Glass pill.
    private var actions: some View {
        // The reusable translucent glass CTA (this button is its reference
        // shape). Same clear-glass capsule + white label, now shared with
        // onboarding and any other over-water screen.
        Button {
            store.send(.startNewTankTapped)
        } label: {
            Text("Tank.Completion.CTA.StartNew", bundle: .module)
        }
        // Accent-tinted, like every other CTA carrying the attention pulse. A clear
        // capsule takes its colour from what is behind it, and behind this is the
        // water - so the one control moving the screen forward ended up with no
        // colour of its own. The two travel together now: if it pulses, it is tinted.
        .glassButtonStyle(tint: .accentColor)
        .accessibilityIdentifier(AccessibilityID.Tank.startNewTank)
    }
}

/// One cell of the completed-scene stats grid (days / steps / water logs).
/// Mirrors the gallery detail's stat cell so the completion screen and the
/// later gallery entry read consistently.
private struct CompletionStatCell: View {

    let value: String
    let labelKey: LocalizedStringKey

    var body: some View {
        VStack(spacing: 4) {
            Text(verbatim: value)
                .font(.title2.bold())
                .monospacedDigit()
                .sceneOverlayForegroundStyle()
            Text(labelKey, bundle: .module)
                .font(.caption)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        // Clear Liquid Glass panel (iOS 26) so the celebration water reads
        // through it, matching the active screen's bars + pills.
        .glassSurface(in: RoundedRectangle(cornerRadius: 12, style: .continuous), clear: true)
        // One element ("5, Days") instead of value + label as two VoiceOver stops.
        .accessibilityElement(children: .combine)
    }
}
