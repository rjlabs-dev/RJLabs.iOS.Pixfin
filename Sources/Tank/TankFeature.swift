import Analytics
import AppDependencies
import AudioServices
import CompletionShare
import ComposableArchitecture
import CreatureSimulation
// The diving buddy's lines, its picker and its drawing, for its visits to the tank.
import Diver
import Foundation
import Models
import Morph
import Paywall
import Progression
import SharedUI
import Sharing
import SwiftUI
import TankBackground
import TankMemory
// For re-queueing the walk reminders (opened from Settings) when the goal their
// notifications state moves.
import WalkReminders
import WidgetGuideUI

/// The Home tab's root feature — the thick aggregator that owns every
/// home-tab presentation surface and composes the progression math reducer.
///
/// Owns the @Shared persistence slices that drive the home tab and composes
/// `ProgressionFeature` for the steps → growth math plus
/// `CreatureSimulationFeature` for the SpriteKit scene's per-frame state.
/// The new-tank flow (`ThemePickerFeature` → `SpeciesPickerFeature` →
/// `CreatureNamingFeature`) is pushed onto the parent
/// `TankNavigationStackFeature`'s path as three separate destinations; this
/// feature emits `.delegate(.openNewTankFlow)` to request the first push and
/// exposes `confirmNewTank(theme:journey:species:name:)` so the parent can
/// commit the result of the final step. `PaywallFeature` and `MorphFeature`
/// are presented as sheets on this feature. The simulation feature owns the `CreatureDetailFeature`
/// sheet so the scene's interaction lifecycle stays self-contained.
///
/// View phases are derived from `currentTank`:
///  - `nil` → empty state, primary CTA opens the new-tank flow
///  - non-nil and `completedAt == nil` → active tank, scene + steps bar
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
        /// Whether this person has ever started a tank, kept in the Keychain so a reinstall
        /// remembers it (`SharedReaderKey.firstTankStarted`). Set by every tank this feature
        /// begins; the gate reads it beside `lifetimeTanksStarted`.
        @Shared public var firstTankStarted: Bool
        /// Whether this person has ever started a second tank, kept in the Keychain beside
        /// `firstTankStarted` (`SharedReaderKey.secondTankStarted`). Set by every tank this
        /// feature begins past the first; the gate reads it too.
        @Shared public var secondTankStarted: Bool
        /// The tank chosen and named in the new-tank flow and stopped at the paywall, kept
        /// until a tank starts (`NewTankDraft`). Written by the navigation stack at the gate
        /// (`reduce(newTankDraft:)`), cleared by every tank this feature begins.
        @Shared public var newTankDraft: NewTankDraft?
        @Shared public var galleryRecords: [GalleryRecord]
        @Shared public var daysActive: Set<DayKey>

        /// The user's walk-reminder schedule, read to re-queue the reminders when the day's
        /// goal moves. The same App Group file `WalkRemindersFeature` writes from Settings,
        /// reached through a second `Shared` on the same key: two `Shared`s on one file
        /// storage key resolve to one underlying store.
        @Shared public var reminderSchedule: [WalkReminder]

        /// Today's walk - today's steps against the day's goal - as last read from Health,
        /// or `nil` before the first read. Drawn under the steps bar, and only on the day it
        /// was read for, so a walk read yesterday never passes for today's.
        ///
        /// The tank's own goal is 40,000 to 60,000 steps over a week or two, which is too
        /// far away to answer "what should I do today?" - this is the answer.
        ///
        /// **Shared and persisted, and this feature is its only writer.** A read writes it
        /// (`.dailyWalkLoaded`, and only when the read says something new), a denial clears
        /// it (`reduce(canReadSteps:)`), and nothing else touches it. Persisted so a relaunch
        /// draws the walk read earlier that day at once, and shared so `WatchSyncFeature`
        /// can hand it to the widget and the watch, which cannot read Health. A finished
        /// tank leaves it where it is: the snapshot drops it for a finished tank or no tank,
        /// and the next tank's first read replaces it.
        @Shared var dailyWalk: DailyWalk?

        /// Whether HealthSync's steps-access answer has reached this tank at least once.
        ///
        /// `canReadSteps` alone cannot say so: it defaults to `true` so the connect prompt
        /// never flashes during the launch probe, and reading today's walk on that
        /// optimism would draw "Today 0 / 5,000" to somebody with no access for the moment
        /// before the prompt replaced it. So nothing reads today's walk until an answer has
        /// arrived, and the first readable answer is what reads it first.
        var hasStepsAccessAnswer: Bool

        /// The day's walking goal last worked out, kept for the walk reminders, whose text
        /// states it (`WalkRemindersFeature`). Written here, when a read moves it.
        @Shared public var dailyWalkGoal: Int

        /// What the walk reminders were last queued saying, in this process
        /// (`WalkReminderPlan.Signature`). `nil` until the first reading of the walk queues
        /// them, which every process does once: launch has queued them already, but from
        /// slices this feature may since have moved.
        var queuedWalkReminderSignature: WalkReminderPlan.Signature?

        /// The day the met goal was last cheered on screen, as `DayKey.compactValue`. What
        /// keeps the cheer to once a day across relaunches.
        @Shared public var dailyWalkCheeredDay: Int

        /// What the diving buddy has said on its visits, which its next line is picked against
        /// (`DiverLinePicker`): the hello story's place, the lines each pool has used, today's
        /// taps. Written with every line it picks, so a relaunch carries on where it was.
        @Shared var diverLineHistory: DiverLineHistory

        /// The diving buddy owes its hello: the progress update and a line after it. Owed at
        /// every launch and on a return from the background after `diverHelloAbsence` or more
        /// away, and paid on the first look at a running tank after it; a met goal's high five
        /// pays it too, taking its place.
        var diverHelloOwed: Bool

        /// When the app last went to the background, read on the return to tell a real absence
        /// from a quick trip out (Settings, the app switcher), which owes the buddy no hello, only
        /// its next line. `nil` until the first trip out of this process.
        var backgroundedAt: Date?

        /// The tank has come into view with the app already open (a tab switch back, a sheet or
        /// cover gone) and the buddy owes it a line. Dropped when the tank goes out of view
        /// again, and paid by any visit that begins.
        var diverRevealOwed = false

        /// Whether the tank was in view at the last check, so a reveal is told from a tank that
        /// stayed in view.
        var diverTankWasInView = false

        /// Whether the diving buddy has said its tap tip, or the reader has tapped it already,
        /// which makes the tip moot. Said once, after the first hello or goal's line.
        @Shared var diverTapTipSaid: Bool

        /// The tap tip has just been said: the owed widget offer waits for the next look at the
        /// tank, so the tip is not followed straight away by a question. In memory, cleared
        /// once nobody is looking (`canAnimateScene` off).
        var diverWidgetOfferWaitsForNextLook = false

        /// Whether the diving buddy has made its offer to read its lines aloud, the onboarding
        /// tour's step after the tap tip: set as the offer begins, so an offer cut off before it
        /// was answered (the app left, the tank out of view) is not made again. Persisted so it is
        /// asked once. The key keeps its old name, "answered", for the installs that have it.
        @Shared var diverVoiceOfferAnswered: Bool
        /// Whether the diving buddy reads its lines aloud: the switch Settings' Sound section
        /// keeps, which the voice offer turns on. Every line the buddy says reads it.
        @Shared var diverVoiceEnabled: Bool

        /// Whether the diving buddy has made its sound offer, once after the onboarding tour: set
        /// as the offer begins, so one cut off before it was answered is not made again.
        /// Persisted so it is asked once. The key keeps its old name, "answered".
        @Shared var diverSoundOfferAnswered: Bool

        /// Whether the diving buddy has shown that a single tap on the companion opens its
        /// details, the onboarding tour's step after the voice offer. Persisted so it is shown
        /// once.
        @Shared var diverCreatureTapDemoShown: Bool

        /// The day the buddy last showed a demo in full, as `DayKey.compactValue` (0 none since
        /// the touch demos came): the next touch demo waits for a later day.
        @Shared var diverTapDemoDay: Int

        /// The touches on the companion the reader knows, one bit each (`CreatureTouch`): shown by
        /// the buddy, or made by the reader first. A touch known is never demonstrated.
        @Shared var diverCreatureTouchesKnown: Int

        /// Whether the diving buddy has said that Settings can switch the weather sky on, and
        /// that Settings can set walk reminders: the two tips after the onboarding tour, each
        /// said once.
        @Shared var diverWeatherTipSaid: Bool
        @Shared var diverRemindersTipSaid: Bool
        /// Whether the diving buddy has asked for an App Store rating, once per install
        /// (`DiverLine.reviewOffer`): set only when "Rate Pixfin" is tapped, so a request cut
        /// off by leaving the tank is asked again. Not reset with a tank.
        @Shared var diverReviewOfferMade: Bool
        /// Whether a first tank's completed screen has said its rating request: one cut off
        /// opens the next completed visit straight on the request, the congratulation and the
        /// numbers said once (`resumesDiverCompletionReviewOffer`).
        @Shared var diverCompletionReviewOfferSaid: Bool
        /// Whether the diving buddy has offered to share a second tank's completion
        /// (`DiverLine.shareOffer`), set as it is said so a cut-off offer is not made again.
        @Shared var diverShareOfferMade: Bool
        /// Taps on the diving buddy in a row while the tank stays in view, across its talks (a
        /// reader taps, reads the line, and taps again once it has gone), started over when the
        /// tank leaves the screen. The fourth asks for a rating on a first tank past 15,000 steps
        /// (`isDiverTapReviewOfferDue`).
        var diverConsecutiveTaps = 0

        /// The tap tip has just been said (or made moot by a tap) in the visit still up: the
        /// voice offer waits for the buddy's next talk, a new visit. Cleared when a visit ends.
        var diverVoiceOfferWaitsForNextTalk = false

        /// The diving buddy's visit, while it is on screen; `nil` the rest of the time. At most
        /// one at a time, and nothing else on the tank waits on it: the bar's travel, a stage-up,
        /// the completion bloom, archival and every control go ahead as if it were not there.
        var diverVisit: DiverVisit?

        /// How many visits have begun in this process, which numbers the next one. A visit's
        /// timers carry its number, so a timer left over from an earlier visit changes nothing.
        var diverVisitCount = 0
        /// The first or second tank whose completed visit the buddy has talked through to its end
        /// (a second tank's share offer answered) and "Start a new tank" pointed at, in this
        /// process. A later look
        /// at it is congratulated without the offer, and its button is there at once.
        var diverCompletionTalkFinishedTankID: UUID?

        /// The reader's answers to the onboarding tour, read for one of them: how active they
        /// said their days are, which sets today's goal while Health has too little of their
        /// week to set one from (`DailyWalkGoal.starterSteps(for:)`). Read and never written:
        /// the tour is the one writer.
        @Shared var onboardingProfile: OnboardingProfile

        /// Whether the in-scene ambient soundscape plays. Off by default; the
        /// speaker toggle on the tank scene flips it. Gates `updateAmbientAudio`
        /// alongside scene visibility + foreground.
        @Shared public var soundEnabled: Bool

        /// Whether the weather sky may be drawn at all, the reader's choice in Settings. On
        /// by default; off, `showsSky` is false and no location is read.
        @Shared public var weatherEnabled: Bool

        /// Whether this tank may draw the weather sky: the reader's choice, unless the
        /// running journey brings its own weather (`Tank.blocksWeather`). Read this rather
        /// than the flag, which can be on under such a tank: one restored from iCloud, or
        /// carried over an update from before weather existed.
        public var isWeatherWanted: Bool {
            weatherEnabled && currentTank?.blocksWeather != true
        }

        public var progression: ProgressionFeature.State
        public var simulation: CreatureSimulationFeature.State

        /// The step count the bar **draws**, which is deliberately not always
        /// `progression.creditedStepDelta`.
        ///
        /// It lags in two ways. While a travel is in flight it is on its way to the live
        /// count, one leg and one stage-up at a time. And **while nobody is watching it is
        /// held where it was last seen**: a delivery that lands with the app backgrounded,
        /// or with the user on another tab, advances everything that is not drawn on this
        /// screen - progression, the widget, the watch, a completion - and leaves the
        /// drawn number alone, so the walk taken away from the app is still there to fill
        /// in on the return. That is the whole point rather than a side effect: a bar that
        /// snapped in the background would already be at its new value by the time anyone
        /// looked, and the walk would never be seen as a walk.
        ///
        /// It is the END of the leg in flight rather than where the bar is at this
        /// instant: a leg lands its stop here in one step and SwiftUI walks the drawn bar
        /// there over the leg's duration. What the bar has actually *reached* is what the
        /// two drawn segments below record.
        ///
        /// Kept as a `Double` because the bar is handed to `AnimatedStepsBarView`, which
        /// interpolates it - an `Int` would quantize the very thing this exists to
        /// smooth.
        ///
        /// Seeded from the live count at `init` rather than at `.onLoad`, so the first
        /// frame of a relaunch draws the tank's real progress instead of an empty bar
        /// that corrects itself an action later.
        public var displayedStepDelta: Double

        /// The growth segment the creature is **drawn** at - its sprite, and the stage
        /// the buddy's announcement names. The bar's companion, and held and
        /// caught up with it.
        ///
        /// Not `progression.computedGrowthSegment`, and the difference is the defect this
        /// exists to fix. A delivery is true the instant it lands, so the live segment
        /// jumps with it; drawn from that, a whole walk arriving at once turned the
        /// creature into its final stage in the first frame, while the bar had not yet
        /// crossed the first line and every stage-up still to come would play over a
        /// creature that had already changed. This one only moves when the bar reaches a
        /// line - by the stage-up owed there, or instantly where none is.
        ///
        /// What the creature is drawn at, not what it has earned: analytics, the widget,
        /// the watch and the share card all keep reading the live stage.
        var displayedGrowthSegment: Int

        /// The journey segment the scenery is **drawn** at - the water's keyframe, and the
        /// creature's place in it. Moves when the bar passes one of the journey's lines,
        /// for the same reason the creature does: a scene that shifted to the end of the
        /// walk the moment it landed would say the walk was over while the bar was still
        /// climbing.
        var displayedStepsSegment: Int

        /// The tank `displayedStepDelta` describes.
        ///
        /// Holding a count across a backgrounding means the drawn number can outlive the
        /// reason it was right, so something has to say which tank it belongs to. Without
        /// it a tank started - or restored - while nobody was looking would inherit the
        /// previous one's count and hold it, and the reconcile would have no way to tell
        /// a held value from a stale one. Compared against `currentTank?.id` after every
        /// action; a mismatch snaps, whoever is looking.
        var displayedTankID: UUID?

        /// The travel in flight, or `nil` when the bar is at rest.
        ///
        /// Started by whatever finds the drawn tank lagging the live one while somebody
        /// can watch it - a delivery, or a return to the tab or the foreground - and
        /// halted the moment nobody can, which leaves the bar held where it had got to.
        var stepsBarTravel: StepsBarTravel?

        /// Stage-ups progression has reported that the bar has not reached yet, lowest
        /// first.
        ///
        /// The advance is true the moment its delivery lands, and its flourish is owed
        /// until the bar arrives at the line that bought it - which may be seconds later on
        /// screen, or a whole backgrounding later off it. That is why an advance raised
        /// with nobody watching is no longer played on the return as soon as the tank is
        /// back: the bar is still holding the steps that bought it, so the catch-up plays
        /// it when it gets there.
        ///
        /// Owed only once. A count that comes down and walks back up recrosses lines the
        /// user has already watched, and progression's crossing memory reports nothing
        /// for them, so nothing is owed and the creature changes at those lines without
        /// a flourish.
        var pendingStageAdvances: [ProgressionFeature.CreatureStageAdvance]

        /// The tank completed while the drawn bar was still short of full - a travel
        /// carrying it there in front of somebody, or the bar held off screen - so the
        /// archive waits for the bar to arrive, its last stage-up included, before the
        /// celebration takes the screen.
        ///
        /// The completed screen does not draw the bar, so archiving on contact took it off
        /// screen mid-fill: on a long walk read as the app opens, that threw away the whole
        /// climb and every stage-up along it, which is the payoff the tank was walked for.
        /// Released only by the travel's end, so a tank completed off screen waits for the
        /// return's catch-up (or, if the process dies first, the launch reconcile).
        var completionAwaitsTravel: Bool

        /// The bar has arrived at full with the creature's last stage-up played, but the
        /// diving buddy is still saying its stage-up line: the archive waits for that line
        /// to be read, then the buddy turns to congratulating the reader in place. Archiving
        /// as the travel ended cut the stage-up line off mid-sentence for the completed one.
        /// Released when the line has been read (`diverDepartureDue`), or by
        /// `releaseCompletionHeldForDiverLine` once no stage-up line is up any more (the tank
        /// out of sight, the visit ended), so the hold can never outlast the line.
        var completionAwaitsDiverLine: Bool

        /// The creature's last stage-up is held for the completed screen: the bar travelled
        /// to full on a completing tank, and the creature is drawn one stage short until it
        /// has swum down into its place there (`creatureSettledInPlace`), where it transforms.
        ///
        /// Played on the active screen, the transformation's halo went off up where the
        /// creature rests over the bar (at the top of the water when the buddy is talking),
        /// and the completed screen then moved the creature down out of it: it read as a
        /// spin first and a move after. Held, the creature moves down first and transforms
        /// in place, the completion bloom being that transformation. Never persisted: a
        /// process that dies first opens on the grown creature, as the launch reconcile does.
        var completionStageUpHeld = false

        /// App-wide premium entitlement — written only by
        /// `SubscriptionService` implementations (purchase / restore /
        /// launch reconcile / renewal updates); Tank just reads it and owns
        /// the paywall sheet's presentation slot.
        @Shared public var entitlement: Entitlement

        /// Device-local weather and chrome, never stored or mirrored.
        public var locationAuthorization: LocationAuthorization = .notDetermined
        /// The last forecast fetched. A failed fetch keeps it, but only for the next request
        /// to draw while it runs (`weatherSky`): once a fetch has failed and nothing is in
        /// flight, the sky reads as unavailable rather than as old weather.
        public var forecast: TankForecast?
        /// The last fetch failed - no network, a timeout, a location fix that never came.
        /// Cleared by the next success, and by weather or location going away.
        public var weatherUnavailable = false
        /// A tap on "Weather unavailable" is being answered: "Updating…" is drawn and
        /// further taps are ignored until both the request and the spinner's minimum are done.
        public var isRetryingWeather = false
        /// The retry spinner has been up for its minimum, so the retry may resolve.
        public var weatherRetryMinimumElapsed = false
        public var weatherRequestID: Int?
        public var weatherRequestSequence = 0
        public var showsForecast = false
        public var externallyCovered = false
        /// The tour's hand-off curtain of bubbles is over the app (`pixfinHandOffCurtainUp`):
        /// nothing celebrates under it, as under a sheet.
        public var handOffCurtainUp = false
        /// The hand-off curtain has just gone: the diving buddy keeps quiet a moment
        /// (`diverHandOffQuiet`), so the reader takes in their tank before it speaks.
        public var diverQuietAfterHandOff = false

        /// What the weather part of the active tank draws, in one place for the view,
        /// analytics and tests.
        public enum WeatherSky: Equatable, Sendable {
            /// The plain tank: weather off, location not allowed, a completed tank, or a
            /// fetch started mid-session that has not answered yet.
            case none
            /// A forecast: the sky and the readout.
            case loaded(TankForecast)
            /// A fetch failed: the sky layout with a neutral sky and the retry button,
            /// `updating` while a tap on it, or a request with no forecast to draw, is being
            /// answered.
            case unavailable(updating: Bool)
        }

        public var weatherSky: WeatherSky {
            guard isWeatherWanted, phase == .active, locationAuthorization == .allowed else { return .none }
            // Held through the spinner's minimum even when the retry already succeeded,
            // so "Updating…" never flickers.
            if isRetryingWeather { return .unavailable(updating: true) }
            if weatherUnavailable {
                // A request in flight after a failure - the return from the background, say -
                // keeps the last forecast up until it answers, rather than "Weather
                // unavailable" for the second it takes. With none to keep, "Updating…".
                guard weatherRequestID != nil else { return .unavailable(updating: false) }
                return forecast.map(WeatherSky.loaded) ?? .unavailable(updating: true)
            }
            if let forecast { return .loaded(forecast) }
            return .none
        }

        /// The sky layout, which success and failure share. Completed tanks keep their layout.
        public var showsSky: Bool { weatherSky != .none }

        /// The forecast the sky is drawing, or nil when it draws none.
        public var loadedForecast: TankForecast? {
            if case let .loaded(forecast) = weatherSky { return forecast }
            return nil
        }

        public var isWeatherUnavailable: Bool {
            if case .unavailable = weatherSky { return true }
            return false
        }

        /// On screen with the sky it will keep: the forecast in, the fetch failed, or no
        /// forecast wanted (weather off, location refused - which turns weather off - a
        /// journey with its own weather, or a completed tank). What the tour's hand-off
        /// curtain waits for before it lets the tank be seen.
        public var isSettledOnScreen: Bool {
            guard isSceneVisible else { return false }
            guard isWeatherWanted, phase == .active else { return true }
            return forecast != nil || weatherUnavailable
        }

        /// The accessibility environment, also forwarded to the creature simulation.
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

        /// The clock the tank's **day-scoped** chrome renders from - the day counter.
        ///
        /// The fourth external input, threaded through `State` like reduce-motion,
        /// foreground and scene visibility, and for the same reason: a view that reads
        /// the world directly cannot be told when the world moved. `ActiveTankContent`
        /// read `@Dependency(\.date.now)` in its `body` and nothing ever re-ran it at
        /// midnight, so a screen held open across it kept yesterday's day number.
        ///
        /// Written from `.dayChanged` and whenever the tank comes back in front of
        /// someone (`isDayClockRunning`). `nil` before either, where the view's own read
        /// is the fresher of the two - SwiftUI built it moments ago - so the render site
        /// falls back to it.
        ///
        /// **Day resolution only.** It is deliberately pinned at the boundary rather than
        /// tracking real time, so it is correct for anything asking *which day* and wrong
        /// for anything asking *what time*. Nothing sub-day may read it.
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

        /// A tank has just been seated, and the report for it is already made -
        /// so the load that follows owes nothing.
        ///
        /// **This exists because `TankView` is no longer mounted when there is
        /// no tank.** The Home tab's root is the new-tank flow's theme step in
        /// that state, so the moment a tank appears SwiftUI builds this view
        /// *fresh* - and `.onLoad` is `@State`-backed per view identity, so it
        /// fires again mid-session where it used to fire once at launch. Two
        /// things already report that exact moment: `newTankConfirmed`, through
        /// the `tankStarted` delegate beside `tank_created`, and a CloudKit
        /// restore, through `cloudRestoreCompleted`. Without this the first tank
        /// of every install recorded `$screen: tank` and `tank_viewed` twice -
        /// and `tank_viewed` is the denominator every other tank-tab number is
        /// divided by.
        ///
        /// Set by whichever of those two seated the tank, consumed by the next
        /// `.onLoad`. It is deliberately *not* `launchReportOwed` inverted:
        /// that one defers a report nobody has made yet, while this one cancels
        /// one already made.
        var tankReportAlreadyMade: Bool = false

        /// Whether the tank scene is actually on screen and drawing. Both halves
        /// are needed and neither implies the other: backgrounding the app does
        /// not fire the view's `onDisappear`, so `isSceneVisible` stays true with
        /// the phone in a pocket, while switching tabs leaves the app
        /// foregrounded. Pushed to the simulation, which uses it to hold a stage
        /// transformation until there is someone to watch it.
        public var canAnimateScene: Bool { isSceneVisible && isForeground }

        /// Whether a full-screen paywall covers the tank: the hard gate's. SwiftUI keeps the view under a full-screen cover on screen, so
        /// `isSceneVisible` stays true under one, and the tank's soundscape - the celebration's
        /// music on a finished tank - played on under the paywall. Everything the tank plays on
        /// its own reads this and goes quiet; it comes back when the cover goes.
        public var isUnderFullScreenCover: Bool { paywall != nil || memory?.isCameraUp == true }

        /// Whether there is a day boundary worth watching for: an active tank, in front
        /// of someone.
        ///
        /// Both halves are load-bearing. `canAnimateScene` because a midnight timer is
        /// pointless in the background - iOS suspends the process, and the return to the
        /// foreground re-reads the clock anyway - and pointless on another tab, where
        /// nothing day-scoped is drawn. `phase == .active` because the day counter only
        /// exists on a running tank; a completed one renders its frozen archived stats
        /// and an empty one renders none of it.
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
        ///
        /// The scene is a storm either way it can be: the `river-storm` journey,
        /// or a thunderstorm in the weather sky (`showsWeatherLightning`), whose
        /// lightning reads the same `StormFlashView` schedule, so one scheduler
        /// serves both.
        public var isThunderAudible: Bool {
            guard soundEnabled, isSceneVisible, isForeground, !isUnderFullScreenCover, !reduceMotion,
                  currentTank?.isCompleted == false
            else { return false }
            return isStormJourney || showsWeatherLightning
        }

        /// Whether the journey itself is the storm, so its backdrop already
        /// draws the lightning over the water.
        var isStormJourney: Bool {
            SurfaceShimmerView.depthFraction(
                for: simulation.activeKeyframe?.particleConfig
            ) != nil
        }

        /// Whether the weather sky is showing a thunderstorm, whose strikes
        /// light the sky and the water below it.
        public var showsWeatherLightning: Bool {
            loadedForecast?.condition == .thunderstorm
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

        /// Which weather loop was last asked for (`nil` for none), and how many
        /// weather decisions have been made. The same optimistic bookkeeping and stamp as the
        /// journey loop's above, counted separately because the two layers are
        /// independent: either can change without the other.
        public var weatherAudioLoop: String?
        public var weatherAudioSequence: Int

        /// The weather loop that should sound: the storm bed under a thunderstorm
        /// sky, rain under a rainy one, and nothing otherwise. Only with sound on and
        /// the tank on screen and in front, and never in UI-test runs, which stay
        /// silent as the journey loop does.
        var desiredWeatherLoop: String? {
            #if DEBUG
            if UITestLaunchArgument.uiTestRun.isEnabled { return nil }
            #endif
            guard soundEnabled, isSceneVisible, isForeground, !isUnderFullScreenCover,
                  let forecast = loadedForecast else { return nil }
            switch forecast.condition {
            case .thunderstorm: return AmbientAudioID.thunderstorm
            case .rain: return AmbientAudioID.weatherRain
            default: return nil
            }
        }

        /// The hard paywall - the door, presented over everything.
        ///
        /// It lives on Tank rather than at the root for one concrete reason:
        /// the tab reports `tank_viewed` from its own load, and a load that
        /// happens *under* the gate is a screen nobody saw. Every one of those
        /// guards reads this slot, so moving the gate somewhere Tank cannot see
        /// would silently re-open a defect that took a device log to find.
        ///
        /// Seated by `TankNavigationStackFeature.State.evaluateHardGate`, which owns
        /// the gate's policy, or by the Home Screen shortcut opening its gift directly.
        ///
        /// **The slot is here; the cover is not.** `TankNavigationStack`
        /// presents it, because this view is not mounted at all when there is no
        /// tank - and a fresh install straight out of onboarding has none, which
        /// is the gate's single most important moment. The state stays here for
        /// the reason above: the guards that read it are Tank's.
        @Presents public var paywall: PaywallFeature.State?

        /// The colour-morph sheet, opened from the new-tank flow's naming step.
        ///
        /// It lives here rather than on that step because the step is a
        /// navigation-stack element: confirming a tank collapses the path and
        /// cancels the in-flight effects of everything removed, so its
        /// `.applied` delegate could be lost on the very tap that sends it.
        /// Tank outlives the stack, and the sheet overlays the pushed picker
        /// exactly as the paywall does.
        ///
        /// **The slot is here; the sheet is not**, for the paywall's reason.
        /// `TankNavigationStack` presents it, because with no tank the naming
        /// step is pushed over the tab's theme-step root and this view is not
        /// mounted at all. Presented from `TankView`, the row seated a sheet
        /// nothing drew: for anybody starting a tank with none running, it did
        /// nothing.
        @Presents public var morphSheet: MorphFeature.State?

        /// A memory being made for the running tank's current stage, from the camera button on
        /// the water: the replace question, the system camera and the caption sheet
        /// (`TankMemoryFeature`), which talks back only through its delegate. Presented by
        /// `TankView`, which is mounted whenever a tank is running, the only time the button
        /// shows.
        @Presents public var memory: TankMemoryFeature.State?

        /// The completed tank's share picker: a card for each memory the tank kept, then the
        /// creature's portrait (`CompletionShareFeature`). Its Share opens it only when the tank
        /// kept a memory; with none the portrait goes straight to the share sheet.
        @Presents public var sharePicker: CompletionShareFeature.State?

        /// Colour morphs the active tank's species offers, re-derived on load
        /// and on every new tank rather than stored, because the bundled
        /// catalog is the source of truth and the species can change.
        ///
        /// Gated on the art being on disk, which is what lets the catalog ship
        /// ahead of its sprites: nothing is ever offered that cannot be drawn.
        public var availableMorphs: [CreatureVariant]

        /// The how-to for putting Pixfin outside the app - on the Home Screen, the Lock
        /// Screen, the Apple Watch - over the tank. Settings' sheet (`WidgetGuideSheet`),
        /// presented here when the reader answers the diving buddy's offer of it with "Show me
        /// how", on the places they picked on the onboarding tour's placement page. Store-less,
        /// so a plain value the sheet's binding clears on the way down.
        public var widgetGuide: WidgetGuide?

        /// Whether the Health access guide (`HealthAccessGuideSheet`) is up: how to turn on
        /// Steps for Pixfin in iOS Settings, opened by the connect prompt under the steps bar.
        /// Health's own sheet shows once, so once it has been answered the guide is the only
        /// way forward this screen can offer.
        public var showsHealthAccessGuide = false

        /// The how-to the tour's answers asked for, which the diving buddy offers once the tank
        /// is in front of somebody (`isDiverWidgetSuggestionDue`), after its hello. Owed by the
        /// tour's hand-off to the companion's tank (`reduce(widgetGuideOwed:)`), and settled by
        /// the offer itself: as it begins the guide moves to `diverWidgetGuideOffered`, so an
        /// offer cut off before it was answered is not made again. Held in memory for the session
        /// that received the hand-off.
        var widgetGuideOwed: WidgetGuide?

        /// The how-to the buddy's widget offer on screen is asking about, until it is answered:
        /// "Show me how" moves it into `widgetGuide`, "Not now" drops it.
        var diverWidgetGuideOffered: WidgetGuide?

        public init(
            currentTank: Shared<Tank?> = Shared(wrappedValue: nil, .currentTank),
            lifetimeSteps: Shared<Int> = Shared(wrappedValue: 0, .currentLifetimeSteps),
            lifetimeTanksStarted: Shared<Int> = Shared(wrappedValue: 0, .lifetimeTanksStarted),
            firstTankStarted: Shared<Bool> = Shared(wrappedValue: false, .firstTankStarted),
            secondTankStarted: Shared<Bool> = Shared(wrappedValue: false, .secondTankStarted),
            newTankDraft: Shared<NewTankDraft?> = Shared(wrappedValue: nil, .newTankDraft),
            galleryRecords: Shared<[GalleryRecord]> = Shared(wrappedValue: [], .galleryRecords),
            daysActive: Shared<Set<DayKey>> = Shared(wrappedValue: [], .daysActive),
            // Not a named key in `SharedKeys.swift` like its neighbours - the schedule's
            // storage is declared where it is written, as `URL.walkReminders`, and this
            // is the second reader of it. Injectable so tests get an isolated schedule.
            reminderSchedule: Shared<[WalkReminder]> = Shared(
                wrappedValue: [],
                .fileStorage(URL.walkReminders)
            ),
            soundEnabled: Shared<Bool> = Shared(wrappedValue: false, .soundEnabled),
            weatherEnabled: Shared<Bool> = Shared(wrappedValue: true, .weatherEnabled),
            entitlement: Shared<Entitlement> = Shared(wrappedValue: .notSubscribed, .iapEntitlements),
            dailyWalk: Shared<DailyWalk?> = Shared(wrappedValue: nil, .dailyWalk),
            dailyWalkGoal: Shared<Int> = Shared(wrappedValue: 0, .dailyWalkGoal),
            dailyWalkCheeredDay: Shared<Int> = Shared(wrappedValue: 0, .dailyWalkCheeredDay),
            onboardingProfile: Shared<OnboardingProfile> = Shared(
                wrappedValue: OnboardingProfile(),
                .onboardingProfile
            ),
            diverLineHistory: Shared<DiverLineHistory> = Shared(wrappedValue: .fresh, .diverLineHistory),
            diverHelloOwed: Bool = true,
            diverTapTipSaid: Shared<Bool> = Shared(wrappedValue: false, .diverTapTipSaid),
            diverVoiceOfferAnswered: Shared<Bool> = Shared(wrappedValue: false, .diverVoiceOfferAnswered),
            diverVoiceEnabled: Shared<Bool> = Shared(wrappedValue: false, .diverVoiceEnabled),
            diverSoundOfferAnswered: Shared<Bool> = Shared(wrappedValue: false, .diverSoundOfferAnswered),
            diverCreatureTapDemoShown: Shared<Bool> = Shared(wrappedValue: false, .diverCreatureTapDemoShown),
            diverTapDemoDay: Shared<Int> = Shared(wrappedValue: 0, .diverTapDemoDay),
            diverCreatureTouchesKnown: Shared<Int> = Shared(wrappedValue: 0, .diverCreatureTouchesKnown),
            diverWeatherTipSaid: Shared<Bool> = Shared(wrappedValue: false, .diverWeatherTipSaid),
            diverRemindersTipSaid: Shared<Bool> = Shared(wrappedValue: false, .diverRemindersTipSaid),
            diverReviewOfferMade: Shared<Bool> = Shared(wrappedValue: false, .diverReviewOfferMade),
            diverCompletionReviewOfferSaid: Shared<Bool> = Shared(wrappedValue: false, .diverCompletionReviewOfferSaid),
            diverShareOfferMade: Shared<Bool> = Shared(wrappedValue: false, .diverShareOfferMade)
        ) {
            self._currentTank = currentTank
            self._lifetimeSteps = lifetimeSteps
            self._lifetimeTanksStarted = lifetimeTanksStarted
            self._firstTankStarted = firstTankStarted
            self._secondTankStarted = secondTankStarted
            self._newTankDraft = newTankDraft
            self._galleryRecords = galleryRecords
            self._daysActive = daysActive
            self._reminderSchedule = reminderSchedule
            self._soundEnabled = soundEnabled
            self._weatherEnabled = weatherEnabled
            self._dailyWalk = dailyWalk
            self.hasStepsAccessAnswer = false
            self._dailyWalkGoal = dailyWalkGoal
            self._dailyWalkCheeredDay = dailyWalkCheeredDay
            self._onboardingProfile = onboardingProfile
            self._diverLineHistory = diverLineHistory
            self.diverHelloOwed = diverHelloOwed
            self._diverTapTipSaid = diverTapTipSaid
            self._diverVoiceOfferAnswered = diverVoiceOfferAnswered
            self._diverVoiceEnabled = diverVoiceEnabled
            self._diverSoundOfferAnswered = diverSoundOfferAnswered
            self._diverCreatureTapDemoShown = diverCreatureTapDemoShown
            self._diverTapDemoDay = diverTapDemoDay
            self._diverCreatureTouchesKnown = diverCreatureTouchesKnown
            self._diverWeatherTipSaid = diverWeatherTipSaid
            self._diverRemindersTipSaid = diverRemindersTipSaid
            self._diverReviewOfferMade = diverReviewOfferMade
            self._diverCompletionReviewOfferSaid = diverCompletionReviewOfferSaid
            self._diverShareOfferMade = diverShareOfferMade
            // Progression shares the same two slices, so the bar and the creature's
            // stage derive from exactly what this feature reads.
            //
            // Bound to a local first because the bar below is derived from it: `self` is
            // not fully initialized yet, so reading `self.progression` here is illegal -
            // and under `@ObservableState` the accessor that would do it is exactly what
            // the compiler rejects. Same reason the tank is read off the parameter rather
            // than off `self.currentTank`.
            let progression = ProgressionFeature.State(
                tank: currentTank,
                lifetimeSteps: lifetimeSteps
            )
            self.progression = progression
            self.simulation = CreatureSimulationFeature.State()
            // At rest on the count the tank already has, with the creature and the
            // scenery drawn where that count puts them. Starting at zero and correcting
            // on the first action would draw one empty frame - and on a relaunch mid-tank
            // that frame is the whole tank's progress missing.
            self.displayedStepDelta = Double(progression.creditedStepDelta)
            self.displayedGrowthSegment = progression.computedGrowthSegment
            self.displayedStepsSegment = progression.computedStepsSegment
            self.displayedTankID = currentTank.wrappedValue?.id
            self.stepsBarTravel = nil
            self.pendingStageAdvances = []
            self.completionAwaitsTravel = false
            self.completionAwaitsDiverLine = false
            self._entitlement = entitlement
            self.reduceMotion = false
            self.canReadSteps = true
            self.isSceneVisible = false
            self.isForeground = true
            self.chromeNow = nil
            self.launchReportOwed = false
            self.audioJourneyID = nil
            self.ambientAudioSequence = 0
            self.weatherAudioLoop = nil
            self.weatherAudioSequence = 0
            self.availableMorphs = []
        }

        // Computed view-phase. View switches on this; reducer never reads it.
        public var phase: Phase {
            guard let tank = currentTank else { return .empty }
            return tank.isCompleted ? .completed : .active
        }

        /// Re-derive `availableMorphs` from the active tank's species.
        ///
        /// Called on load and on every new tank rather than cached, for the
        /// reason the naming step re-derives its own: the species changes, and
        /// the art gate's answer changes the day the sprites ship.
        public mutating func resolveMorphs(using repository: any VariantRepository) {
            guard let species = currentTank?.companionSpecies else {
                availableMorphs = []
                return
            }
            availableMorphs = repository
                .variants(forSpeciesID: species.id)
                .filter { species.resolvesEveryStage(variant: $0.id) }
        }

        /// Whether to show the "steps aren't reaching Pixfin" prompt under the
        /// steps bar.
        ///
        /// Shown for the whole life of a running tank, because without step access
        /// the tank cannot move at all: the steps bar is pinned at 0, and steps are
        /// the only thing that grows the creature or completes the tank. Suppressed
        /// on a completed tank, which has nothing left to gate.
        ///
        /// Never shown in the running app of a development build
        /// (`hidesStepsConnectPromptInDevelopment`), and since every reader of the
        /// prompt reads it here, its impression is never counted there either.
        public var showsStepsConnectPrompt: Bool {
            #if DEBUG && targetEnvironment(simulator)
            if Self.hidesStepsConnectPromptInDevelopment { return false }
            #endif
            return phase == .active && !canReadSteps
        }

        #if DEBUG && targetEnvironment(simulator)
        /// Whether this is the running app of a development build on the simulator, which
        /// never shows the connect prompt.
        ///
        /// There a DEBUG build reads Health from `MockHealthKitService`, and the mock's only answer
        /// to "can steps be read" is whether it holds any. Every process starts it with none,
        /// so a fresh tank and every relaunch read as no access, and the prompt would sit
        /// under every tank saying something that is not true of anybody. Steps reach a tank
        /// there through the DEBUG section at the foot of Settings instead. A device build
        /// reads real Health, so its prompt tells the truth and stays.
        ///
        /// Keyed on the dependency context rather than on the build alone, because every test
        /// builds in DEBUG too: `.test` keeps the prompt where the reducer and snapshot suites
        /// cover it, and `.live` is the app itself.
        static var hidesStepsConnectPromptInDevelopment: Bool {
            @Dependency(\.context) var context
            return context == .live
        }
        #endif

        /// Whether the connect prompt is on a tank screen someone is looking at, which is
        /// the condition its impression is counted on when an access answer turns it on.
        ///
        /// Every clause that declines has a later report of the tank that counts the prompt
        /// instead, which is what keeps it to one impression per appearance: the app in the
        /// foreground with no launch report owed (else the first activation's owed report),
        /// the tank tab on screen (else the switch back to it), and none of the three sheets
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
                && paywall == nil
                && morphSheet == nil
                && memory == nil
        }

        /// The creature's current growth stage paired with its index in the
        /// species's ladder - `nil` when no tank is mounted.
        ///
        /// Both halves are derived from ONE stage index, so a caller cannot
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
            // The stage the steps have bought, not `displayedStageIndex`: every event carrying
            // a creature reports this, and an event is a statement about the tank rather than
            // about a frame of it. The two differ only while the bar is travelling or held, and
            // the drawn creature arrives here once the bar has caught up.
            let index = progression.computedStageIndex
            return (
                ProgressionBudgets.growthStage(at: index, species: species),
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
        /// from `currentTank`, so Share - and the diving buddy's line naming the
        /// tank's days and steps - works even when the archived record can't be found — e.g. DEBUG's
        /// in-memory gallery resets to its seed on relaunch while the completed
        /// tank persists, so `completedRecord` is nil while the completed scene
        /// (and its Share button) are still on screen. The derived record is
        /// render-only, never persisted: `id`/`seed` key off the tank id and
        /// `dailyEffort` stays empty (the portrait card doesn't use it).
        /// The completed tank's memories in the order they were kept, read off the shared
        /// collection: what its Share offers besides the portrait. Empty for a running tank.
        var completedTankMemories: [TankMemory] {
            guard let tank = currentTank, tank.isCompleted else { return [] }
            @Shared(.tankMemories) var tankMemories
            return tankMemories.memories(ofTank: tank.id)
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
                growthSegmentsPerBar: tank.growthSegmentsPerBar,
                stepsSegmentsPerBar: tank.stepsSegmentsPerBar,
                startedAt: tank.startedAt,
                completedAt: completedAt,
                daysToComplete: TankDayCounter.dayNumber(startedAt: tank.startedAt, now: completedAt),
                totalSteps: max(0, lifetimeSteps),
                decorPlacements: tank.decorPlacements,
                seed: UInt64(truncatingIfNeeded: tank.id.uuidString.hashValue),
                variantID: tank.variantID
            )
        }

        /// What keeping today's walk up buys the creature - the next stage, and the day it
        /// arrives - or `nil` when there is nothing honest to say (`DailyWalkProjection`).
        /// Read off the live count, like every other statement about the tank rather than
        /// about the frame the bar happens to be drawing.
        /// The creature the walk reminders speak for: the running tank's, or `nil` once it has
        /// finished.
        var walkReminderCompanion: WalkReminderCompanion? {
            WalkReminderCompanion(tank: currentTank, lifetimeSteps: progression.lifetimeSteps)
        }

        /// Whether the walk reminders may be queued at all (`PremiumGate.allowsWalkReminders`):
        /// not for a reader past the free tanks who is not subscribed.
        var allowsWalkReminders: Bool {
            PremiumGate.allowsWalkReminders(
                currentTank: currentTank,
                entitlement: entitlement,
                tanksStarted: lifetimeTanksStarted,
                firstTankStarted: firstTankStarted,
                secondTankStarted: secondTankStarted
            )
        }

        var dailyWalkProjection: DailyWalkProjection? {
            guard let walk = dailyWalk, let tank = currentTank, !tank.isCompleted else { return nil }
            return DailyWalkProjection(
                walk: walk,
                stepDelta: progression.creditedStepDelta,
                tankOrdinal: tank.tankOrdinal,
                growthSegmentsPerBar: tank.growthSegmentsPerBar
            )
        }

        /// Nothing is presented over the tank - none of the sheets this feature
        /// presents, nor the creature's detail sheet. The cheer waits for this: a loop
        /// played behind a sheet is a loop nobody saw.
        var isTankUncovered: Bool {
            !externallyCovered && !handOffCurtainUp
                && !showsForecast
                && paywall == nil
                && morphSheet == nil
                && memory == nil
                && widgetGuide == nil
                && !showsHealthAccessGuide
                && !simulation.isPresentingCreatureDetail
        }

        /// Owes the widget how-to for the places the tour's reader picked, which the diving
        /// buddy offers once the tank is in front of them (`isDiverWidgetSuggestionDue`). Called
        /// by the navigation stack when the tour's hand-off brings back those places.
        public mutating func reduce(widgetGuideOwed guide: WidgetGuide) {
            widgetGuideOwed = guide
        }

        /// Keeps the tank the hard paywall has just stopped at the naming confirm, so the
        /// paywall opens on it and a purchase starts it. Called by the navigation stack, which
        /// owns the gate.
        public mutating func reduce(newTankDraft draft: NewTankDraft) {
            $newTankDraft.withLock { $0 = draft }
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
        case refreshWeather
        #if DEBUG
        case debugWeatherChanged
        #endif
        case weatherAuthorizationResolved(LocationAuthorization, requestID: Int)
        case weatherRequestTimedOut(requestID: Int)
        case forecastLoaded(Result<TankForecast, Error>, requestID: Int)
        case forecastTapped
        case forecastClosed
        /// "Weather unavailable" was tapped: fetch again, past the 30-minute floor.
        case weatherRetryTapped
        /// The retry spinner has been up long enough to come down.
        case weatherRetryMinimumElapsed
        /// A retry tap's answer, once both the request and the spinner are done. Analytics only.
        case weatherRetryResolved(succeeded: Bool)
        /// The app went to the background: a weather request in flight is dropped, so the
        /// return starts a fresh one rather than timing out one that was suspended.
        case appBackgrounded
        case externalPresentationChanged(Bool)
        /// The completed-tank scene became visible (initial completion, tab
        /// return, pop-back from the celebration screen, or relaunch onto a
        /// completed tank). Replays the in-scene bloom so the moment lands
        /// every time — completion detection is one-shot and never re-fires
        /// on load, so without this the scene is visually identical to an
        /// in-progress tank.
        case completedSceneAppeared

        // User-initiated
        case startNewTankTapped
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
        /// The connect prompt under the steps bar was tapped: puts up the Health access
        /// guide, which explains the switch in iOS Settings before sending the user there.
        case connectAppleHealthTapped
        /// The Health access guide's Go to Settings was tapped. Takes the guide down; opening
        /// Settings is the view's job via `@Environment(\.openURL)`. The return to the
        /// foreground is what re-reads access, as it always has.
        case healthAccessGuideGoToSettingsTapped
        /// A steps-access answer turned the connect prompt on while the tank was in front of
        /// someone. Analytics only - sent by the effect `State.reduce(canReadSteps:)` returns,
        /// because the answer arrives as a push from the parent rather than as an action this
        /// feature's analytics could see.
        case stepsConnectPromptAppeared
        /// HealthSync's steps-access answer reached the tank. Sent first by the effect
        /// `State.reduce(canReadSteps:)` returns, every time, because the answer is a push from
        /// the parent rather than an action, and the checks made after every action - the
        /// diving buddy's above all, whose visits all wait for this answer - would otherwise
        /// wait for whatever action came next. A denial where the connect prompt is not put
        /// in front of anybody (already up, nobody looking, or the simulator's development
        /// build, which never draws it) sends nothing else, and the buddy's owed hello stayed
        /// unsaid until something happened to the tank.
        case stepsAccessAnswered
        /// The completed screen's Share button: shares the finished creature's portrait.
        case shareCompletionTapped
        /// The camera button on the running tank's water: starts a memory for the creature's
        /// current stage (`memory`).
        case memoryButtonTapped

        // SwiftUI environment changes propagated into the reducer
        case reduceMotionChanged(Bool)

        // Ambient-audio lifecycle (view → reducer → AmbientAudioService)
        /// The Home tab became / stopped being the on-screen tab (view
        /// `onAppear` / `onDisappear`). Gated against `isForeground`.
        case sceneVisibilityChanged(Bool)
        /// The app entered / left the foreground (`scenePhase == .active`), forwarded by
        /// `AppFeature` from the app screen's phase rather than watched here. Besides
        /// the audio lifecycle, a return asks a presented reminders sheet to re-read
        /// notification permission: it sends the user out to iOS Settings to fix it, and
        /// they come straight back to a sheet that loaded once. The first activation also
        /// delivers a launch report the tab held back while it loaded out of sight.
        case foregroundChanged(Bool)
        /// A leg of the bar's travel set off toward this count, carried by the animation
        /// that moves it there.
        ///
        /// Sent rather than written inline because a reducer mutation cannot carry an
        /// animation of its own - the animation rides on the action's delivery, which
        /// is what makes SwiftUI interpolate the count instead of cutting to it. So the
        /// reducer holds the leg's END from here on, and the bar on screen gets there
        /// over the leg's duration.
        case stepsBarLegStarted(Double)
        /// The leg in flight has had time to arrive at its stop.
        ///
        /// The travel's one decision point after a move: the creature and the scenery
        /// catch up to the line the bar has just reached - with a stage-up, if one is
        /// owed there, which the bar then waits out - and otherwise the next leg sets
        /// off, or the travel ends and a completion held for it goes ahead.
        case stepsBarLegFinished
        /// The local calendar day rolled over under a tank that is on screen.
        ///
        /// Sent by the midnight effect `isDayClockRunning` arms, and the only thing that
        /// can tell this screen the day moved: nothing else arrives at midnight, and the
        /// signals that do arrive - a step delivery, a watch snapshot - re-render the
        /// chrome around a clock nobody re-read.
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

        /// Read today's walk now. Sent by `State.reduce(canReadSteps:)`, which is where a
        /// readable answer arrives and which, being a state method, cannot reach Health
        /// itself.
        case refreshDailyWalk

        // The diving buddy's visits
        /// A visit began, or the visit on screen took on a new moment. Analytics only: sent by
        /// the effect that starts it, since a visit begins in the check made after every action
        /// rather than on an action of its own that analytics could see.
        case diverVisitShown(visitID: Int)
        /// The diver has risen into place, and its line starts coming in.
        case diverArrived(visitID: Int)
        /// The visit's line has been read and held: the diver ducks back down.
        case diverDepartureDue(visitID: Int)
        /// The diver is out of sight below the panel, and the visit is over.
        case diverLeft(visitID: Int)
        /// The diver was tapped (or activated with VoiceOver): it says another line.
        case diverTapped
        /// "Show me how" under the diver's offer of the widget how-to: the how-to goes up, and
        /// the diver ducks away behind it.
        case diverWidgetGuideTapped
        /// "Not now" under the diver's offer: it says the how-to stays in Settings, and ducks
        /// away once that is read.
        case diverWidgetGuideDeclined
        /// "Turn on voice" under the diver's voice offer: Pixfin's voice goes on, and the diver
        /// says (aloud) that Settings keeps the switch.
        case diverVoiceTurnedOn
        /// "Not now" under the voice offer: the diver says Settings keeps the switch.
        case diverVoiceDeclined
        /// "Turn on sound" under the diver's sound offer: sound goes on, and the diver says
        /// Settings keeps the switch.
        case diverSoundTurnedOn
        /// "Not now" under the sound offer: the diver says Settings keeps the switch.
        case diverSoundDeclined
        /// "Turn on weather" under the diver's weather offer: location is asked for where the
        /// app never has, then `diverWeatherLocationAnswered` turns the sky on.
        case diverWeatherTurnedOn
        /// Location's answer for the weather offer: `nil` where the prompt could not be shown,
        /// `prompted` where the system's prompt was just put up for it. Allowed, the weather
        /// switch goes on and the diver says Settings keeps it. Refused before, with no prompt
        /// left to show, the switch goes on and Pixfin's page in the iOS Settings app opens to
        /// allow location there. Refused at the prompt just now, it says Settings can allow it.
        case diverWeatherLocationAnswered(LocationAuthorization?, prompted: Bool)
        /// "Not now" under the weather offer: the diver says Settings keeps the switch.
        case diverWeatherDeclined
        /// "Share" under a second tank's share offer: the share sheet comes up with the creature's
        /// portrait, as the Share circle on later tanks brings it, and the diver says the
        /// Gallery keeps it to share again.
        case diverShareTapped
        /// "Not now" under the share offer: the diver says the Gallery keeps it to share later.
        case diverShareDeclined
        /// "Rate Pixfin" under the buddy's rating request: Apple's rating dialog is asked for, which
        /// may or may not show, and the buddy thanks the reader.
        case diverReviewAccepted
        /// A talked-through tank's last line, pointing at "Start a new tank", has come in whole: the
        /// button fades in.
        case diverStartNewTankNudgeShown(visitID: Int)
        /// The creature-tap demo has played out and the diver is back on its perch: the visit
        /// ends.
        case diverTapDemoFinished(visitID: Int)
        /// A step of the creature-tap demo has played (its touches, or its line read): the demo
        /// moves on to the next.
        case diverTapDemoStepEnded(visitID: Int)
        /// Pixfin's voice started saying a line of the visit (`speaking`), or said it to the end:
        /// a line whose time is up stays until it has been said.
        case diverVoiceChanged(visitID: Int, DiverLine, speaking: Bool)
        /// A line held for Pixfin's voice has been said (or waited for long enough): what was
        /// held goes on.
        case diverVoiceWaitEnded(visitID: Int)
        /// The creature-tap demo's diver touches the creature as the reader can: the creature
        /// answers as it would the reader, through `simulation`, unreported.
        case diverTapDemoTouched(visitID: Int, DiverTapDemoTouch)
        /// The tour's hand-off curtain went up over the app, or has gone (`pixfinHandOffCurtainUp`).
        case handOffCurtainChanged(Bool)
        /// The quiet after the hand-off curtain is over: the diving buddy may speak.
        case diverHandOffQuietEnded

        // Effect results
        /// Today's walk came back from Health: today's steps and the day's goal, from one
        /// read of the goal's week and today.
        case dailyWalkLoaded(DailyWalk)
        /// Per-day breakdown for a just-archived tank, computed off the main
        /// thread (per-day steps need a HealthKit query). Patches the matching
        /// gallery record's `dailyEffort` by `tankID`.
        case dailyEffortComputed(tankID: UUID, Result<[DayEffort], Error>)

        // Parent-driven new-tank commit (dispatched from TankNavigationStack
        // when the naming step emits `.delegate(.confirmed(...))`, or when a
        // purchase hands back a creature chosen before paying).
        case newTankConfirmed(
            theme: SpeciesTheme,
            journey: Journey,
            species: Species,
            name: String,
            variantID: String?
        )

        #if DEBUG
        /// Development builds only: puts the tank back to its first day - the same creature,
        /// name, colour morph, theme and scene, with no steps and not complete. Sent by the app
        /// root for the DEBUG section at the foot of Settings, by way of
        /// `TankNavigationStackFeature.State.debugResetTank()`.
        case debugResetTank
        case debugJourneySelected(String)
        case debugCreatureSelected(String, journeyID: String? = nil)
        #endif

        // Child reducers / presentations
        case progression(ProgressionFeature.Action)
        case simulation(CreatureSimulationFeature.Action)
        case paywall(PresentationAction<PaywallFeature.Action>)
        case morphSheet(PresentationAction<MorphFeature.Action>)
        case memory(PresentationAction<TankMemoryFeature.Action>)
        case sharePicker(PresentationAction<CompletionShareFeature.Action>)

        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// Tank-completion broadcast. AppRoot may invalidate other tabs (e.g.
        /// the gallery already auto-mirrors via @Shared but its on-screen
        /// list might want a refresh).
        case tankCompleted(Tank)
        /// Parent (TankNavigationStack) should push the new-tank flow
        /// (`ThemePickerFeature` → `SpeciesPickerFeature` → `CreatureNamingFeature`)
        /// onto its path, starting with the theme step. Emitted by the
        /// completed-scene "Start a new tank" CTA - the only one left, since a
        /// user with no tank is already looking at the theme step.
        case openNewTankFlow
        /// A fresh tank was just created (`newTankConfirmed`). AppRoot forwards
        /// this to HealthSync's `.reanchor` so the step observer re-anchors at
        /// the new tank's `startedAt` (per-tank step counting).
        case tankStarted
    }

    // MARK: Dependencies

    @Dependency(\.locationService)       var locationService
    @Dependency(\.openURL)               var openURL
    @Dependency(\.weatherService)        var weatherService
    @Dependency(\.healthKitService)      var healthKitService
    @Dependency(\.hapticsService)        var hapticsService
    // Only to re-queue the walk reminders when the day's goal moves: their text states it.
    @Dependency(\.notificationsService)  var notificationsService
    @Dependency(\.sharingService)        var sharingService
    @Dependency(\.variantRepository)     var variantRepository
    @Dependency(\.journeyRepository)     var journeyRepository
    #if DEBUG
    @Dependency(\.speciesRepository)     var speciesRepository
    #endif
    @Dependency(\.ambientAudioService)   var ambientAudioService
    @Dependency(\.soundEffectService)    var soundEffectService
    @Dependency(\.date.now)              var now
    // The generator, not the snapshot: the thunder scheduler is a long-running
    // loop and has to re-read the wall clock on every pass to stay drift-free.
    @Dependency(\.date)                  var date
    @Dependency(\.continuousClock)       var clock
    @Dependency(\.uuid)                  var uuid
    // The diving buddy's lines: the one source of chance its picker takes, and the locale its
    // line is measured in for how long it takes to read.
    @Dependency(\.withRandomNumberGenerator) var withRandomNumberGenerator
    @Dependency(\.locale)                var locale
    @Dependency(\.reviewPromptService)   var reviewPromptService

    /// The tanks whose completed screen the diving buddy talks through to "Start a new tank",
    /// which waits for it, with no Share circle of their own: the first and second.
    static let diverTalkedThroughTankOrdinals: ClosedRange<Int> = 1...2
    /// The tank whose talk-through offers to share the moment, Share and Not now on the buddy's
    /// own buttons: the second. The first has no sharing; from the third on the Share circle is
    /// back beside "Start a new tank".
    static let diverShareOfferTankOrdinal = 2
    /// The rating request on taps: from the fourth tap in a row, on a first tank whose drawn bar is
    /// past this many steps. A first tank that never asks there asks on its completed screen.
    static let diverReviewOfferTap = 4
    static let diverReviewOfferMinimumSteps = 15_000

    // MARK: Body

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.progression, action: \.progression) { ProgressionFeature() }
        Scope(\.simulation,  action: \.simulation)  { CreatureSimulationFeature() }
            // A reaction starting — a tap blip, a double-tap fart, or a periodic
            // celebration beat — flips `simulation.activeReaction` non-nil. Play
            // that reaction's one-shot SFX. Not gated on `soundEnabled`: that switch
            // is the tank's ambient soundscape only (the journey bed, rain and
            // thunder), and the creature's own sounds play with it off - a tap
            // answered in silence reads as broken. Still gated on scene visible +
            // foregrounded, so an off-screen or backgrounded celebration beat stays
            // silent; the `.ambient` session keeps the ring/silent switch in charge.
            // CreatureSimulation owns the reaction lifecycle but is kept free of
            // audio/AppDependencies deps, so playback is orchestrated here, where
            // the sound service already lives.
            .onChange(of: \.simulation.activeReaction) { _, reaction in
                Reduce { state, _ in
                    guard
                        let reaction,
                        state.isSceneVisible, state.isForeground,
                        // Not under a full-screen paywall either: the scene stays "visible"
                        // under a cover, and a finished tank's celebration beat played a
                        // reaction's sound every few seconds under the hard gate.
                        !state.isUnderFullScreenCover
                    else { return .none }
                    return .run { [soundEffectService] _ in
                        await soundEffectService.play(reaction.soundEffectName)
                    }
                }
            }
            // A growth-stage advance — or the completion bloom, which reuses the
            // same transition — flips `simulation.activeStageTransition` non-nil.
            // Play the one-shot stage-up flourish, gated like the reaction cue (a
            // creature sound, so not on the ambient switch).
            .onChange(of: \.simulation.activeStageTransition) { _, transition in
                Reduce { state, _ in
                    guard
                        transition != nil,
                        state.isSceneVisible, state.isForeground,
                        !state.isUnderFullScreenCover
                    else { return .none }
                    return .run { [soundEffectService] _ in
                        await soundEffectService.play(SoundEffectID.stageUp)
                    }
                }
            }
        Reduce { state, action in
            // Run the action-specific handler first, then settle what the tank draws -
            // the bar, the creature's stage and the scenery follow the live count
            // unless a travel is carrying them there or nobody is watching - and only
            // then re-push the simulation's rendering inputs, which read the settled
            // stage and scenery, so the SpriteKit scene sees them on its next
            // `update(_:)` tick. Both are O(1) and idempotent - calling them on actions
            // that don't move any input is a no-op recomputation.
            let effect = self.core(state: &state, action: action)
            self.settleStepsBar(state: &state)
            self.pushSimulationInputs(state: &state)
            // Last, because it reads what the two above settle: the cheer waits for the
            // bar to finish travelling and for any stage-up to play out, and asking after
            // every action is what lets it go the moment they have - with no hook of its own
            // on each of the ways a travel or a flourish can end.
            let cheer = self.cheerDailyWalkIfDue(state: &state)
            // A completion held for the buddy's stage-up line goes ahead once that line is no
            // longer up, before the buddy is asked, so it turns to the completed tank at once.
            let heldCompletion = self.releaseCompletionHeldForDiverLine(state: &state)
            // The diving buddy, asked the cheer's way and after it: a met goal's visit rides on
            // the cheer, and an owed hello waits for any other moment that is due. It also
            // offers an owed widget how-to after its hello, and says a line for a tank that has
            // just come into view.
            let diver = self.reconcileDiverVisit(state: &state)
            // The weather layer follows the sky, the sound switch and whether anybody is
            // looking, all of which several actions move; asked here, it needs none of them.
            let weather = self.updateWeatherAudio(state: &state)
            return .merge(effect, cheer, heldCompletion, diver, weather)
        }
        .ifLet(\.$paywall,        action: \.paywall)        { PaywallFeature() }
        .ifLet(\.$morphSheet,     action: \.morphSheet)     { MorphFeature() }
        .ifLet(\.$memory,         action: \.memory)         { TankMemoryFeature() }
        .ifLet(\.$sharePicker,    action: \.sharePicker)    { CompletionShareFeature() }
        // The soundscape goes quiet under a full-screen paywall and comes back when it goes
        // (`isUnderFullScreenCover`). Out here, after the `ifLet`s, so a cover this feature
        // seats or takes down - a paywall closing - is seen; one seated
        // from outside it is asked for by `AppFeature`.
        .onChange(of: \.isUnderFullScreenCover) { _, _ in
            Reduce { state, _ in
                self.updateAmbientAudio(state: &state)
            }
        }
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
        // Attached out here, after the `ifLet`s, so it sees every state change
        // this body makes, a presented child's included - whatever completes the
        // tank has to stop the thunder just as surely as backgrounding does.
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
        // The midnight refresh for the day-scoped chrome, which is the day counter.
        // Nothing else reaches this screen at a day boundary, so without it a tank left
        // open across midnight renders yesterday's day number indefinitely - the state
        // to be in at 1am, since the only thing that clears it is a view lifecycle event
        // the user has to cause.
        //
        // Declarative rather than armed by hand from `.onLoad` / `foregroundChanged` /
        // `sceneVisibilityChanged`: one predicate covers every way this screen arrives
        // and leaves, including the ones a child causes. `chromeNow` is refreshed on the
        // way in for the case the view cannot self-heal - a tab return does not
        // necessarily re-run `TankView.body`, where a scene-phase change does - and the
        // false edge cancels, so a sleeping tick never outlives the screen.
        //
        // Attached out here, after the `ifLet`s, for the same reason the thunder
        // scheduler is: whatever completes the tank has to stop the tick just as surely
        // as backgrounding does.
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
        if let effect = weatherAction(state: &state, action: action) { return effect }
        switch action {

        case .refreshWeather, .weatherAuthorizationResolved, .weatherRequestTimedOut, .forecastLoaded,
             .forecastTapped, .forecastClosed,
             .weatherRetryTapped, .weatherRetryMinimumElapsed, .weatherRetryResolved, .appBackgrounded,
             .externalPresentationChanged:
            return .none

        #if DEBUG
        case .debugWeatherChanged:
            return .none
        #endif

        case .binding:
            return .none

        case .onLoad:
            // The analytics map reports a load only while the app is in the foreground; one
            // out of sight leaves the report to the first activation, which this records.
            state.launchReportOwed = !state.isForeground
            // Consumed here, read pre-base by the analytics map: a load that
            // follows a tank being seated is this view remounting, not a new
            // open, and the thing that seated the tank reported it already.
            state.tankReportAlreadyMade = false
            state.resolveMorphs(using: variantRepository)
            if state.currentTank != nil {
                // Today's walk too, for the one load that needs it: this view mounting
                // mid-session around a tank seated after the access answer arrived. At
                // launch the answer has not arrived yet, so this reads nothing and the
                // answer's own arrival does the reading.
                return .merge(
                    .send(.progression(.start)),
                    readDailyWalk(state: state),
                    refreshWeather(state: &state)
                )
            }
            return .none

        case .completedSceneAppeared:
            #if DEBUG
            // Screenshot capture (04_GrowUp): skip the transient bloom replay so the still-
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

        // MARK: New-tank flow entry points

        case .startNewTankTapped:
            // The stack handles the tap synchronously, so another tap cannot enqueue
            // a second delegate before the first one has opened the flow.
            return .none

        case let .newTankConfirmed(_, journey, species, name, variantID):
            // Journey is now explicit — picked by the user in the
            // JourneyPickerFeature step between theme and species, or the scene
            // a creature chosen on the paywall was drawn in there. The
            // repository default is still the seed for the picker's
            // initial selection; render paths fall back to it if a tank's
            // journey id ever fails to resolve at render time.
            state.beginNewTank(
                species: species,
                name: name,
                journeyID: journey.id,
                // n growth stages → n-1 steps-bar segments. The creature starts
                // at stage 0 and each segment walked is one of the n-1
                // transitions to the terminal stage, so the bar fills exactly
                // when the creature matures (no dead final segment). `max(1,)`
                // floors a hypothetical 1-stage species at a usable bar.
                growthSegmentsPerBar: max(1, species.stageCount - 1),
                stepsSegmentsPerBar: journey.segmentsPerBar,
                now: now,
                tankID: uuid(),
                variantID: variantID
            )
            // The species just changed, so the button's offers have to be
            // re-derived before the tank screen draws one for the wrong fish.
            state.resolveMorphs(using: variantRepository)
            if let newTank = state.currentTank {
                // The tab's root switches from the flow's theme step to this
                // tank the instant the slice is written, so `TankView` mounts
                // fresh and its `.onLoad` fires. `tankStarted` below reports
                // this moment already; the load must not report it again.
                state.tankReportAlreadyMade = true
                return .merge(
                    .send(.progression(.tankStarted(newTank))),
                    // Re-anchor HealthSync's step observer at this tank's
                    // startedAt so steps count per-tank.
                    .send(.delegate(.tankStarted)),
                    // Today's walk is drawn only on a running tank, so a new one is
                    // the first place it can appear since the last tank completed.
                    readDailyWalk(state: state),
                    // Weather is drawn only on a running tank too.
                    refreshWeather(state: &state)
                )
            }
            return .none

        #if DEBUG
        case let .debugJourneySelected(id):
            guard let tank = state.currentTank, !tank.isCompleted,
                  let journey = journeyRepository.journey(id: id),
                  journey.theme == tank.companionSpecies.theme,
                  journey.id != tank.journeyID else { return .none }
            // Preserve this run and its creature; only the backdrop and its scenery
            // segment count change. Normal builds keep journeys fixed at creation.
            let updated = Tank(
                id: tank.id,
                startedAt: tank.startedAt,
                tankStartStepsSnapshot: tank.tankStartStepsSnapshot,
                tankOrdinal: tank.tankOrdinal,
                companionSpecies: tank.companionSpecies,
                journeyID: journey.id,
                growthSegmentsPerBar: tank.growthSegmentsPerBar,
                stepsSegmentsPerBar: journey.segmentsPerBar,
                companionName: tank.companionName,
                decorPlacements: tank.decorPlacements,
                completedAt: tank.completedAt,
                variantID: tank.variantID
            )
            state.$currentTank.withLock { $0 = updated }
            return updateAmbientAudio(state: &state)

        case .debugResetTank, .debugCreatureSelected:
            guard let tank = state.currentTank else { return .none }
            let selectedSpecies: Species?
            let selectedJourney: Journey?
            if case let .debugCreatureSelected(id, journeyID) = action {
                guard let species = speciesRepository.species(id: id),
                      species.id != tank.companionSpecies.id else { return .none }
                selectedSpecies = species
                if let journeyID {
                    guard let journey = journeyRepository.journey(id: journeyID),
                          journey.theme == species.theme else { return .none }
                    selectedJourney = journey
                } else {
                    selectedJourney = journeyRepository.journeys(in: species.theme).first
                        ?? journeyRepository.defaultJourney(for: species.theme)
                }
            } else {
                selectedSpecies = nil
                selectedJourney = nil
            }
            let species = selectedSpecies ?? tank.companionSpecies
            // A new tank identity, keeping the old creature unless another was selected,
            // so everything that keys on the tank boundary treats it as a fresh start:
            // the drawn bar snaps to empty instead of travelling backwards, the scene is rebuilt
            // around the first stage, progression's crossing memory starts over so every
            // stage-up plays again, and HealthSync re-anchors at the new start (the app root
            // sends that). The ordinal is kept, so the budget is the one this tank was walking
            // toward and the count of tanks started does not move.
            //
            // No `tankStarted` delegate, and no `tankReportAlreadyMade`: this view stays
            // mounted, since there is a tank on both sides, and nobody created a tank.
            let reset = Tank(
                id: uuid(),
                startedAt: now,
                tankStartStepsSnapshot: 0,
                tankOrdinal: tank.tankOrdinal,
                companionSpecies: species,
                journeyID: selectedJourney?.id ?? tank.journeyID,
                growthSegmentsPerBar: selectedSpecies == nil ? tank.growthSegmentsPerBar : max(1, species.stageCount - 1),
                stepsSegmentsPerBar: selectedJourney?.segmentsPerBar ?? tank.stepsSegmentsPerBar,
                companionName: tank.companionName,
                variantID: selectedSpecies == nil ? tank.variantID : nil
            )
            state.$currentTank.withLock { $0 = reset }
            state.$lifetimeSteps.withLock { $0 = 0 }
            // The diving buddy starts over with the tank: its line history (the hello story,
            // the lines each pool has used, today's count, the last day and stage announced)
            // and the tour it gives once - the tap tip, the voice offer, the creature-tap demo,
            // the widget offer's wait and the offers and tips after it - so a fresh tank hears
            // them all again, from a hello on the next look. The two switches stay as they are.
            state.$diverLineHistory.withLock { $0 = .fresh }
            state.$diverTapTipSaid.withLock { $0 = false }
            state.$diverVoiceOfferAnswered.withLock { $0 = false }
            state.$diverSoundOfferAnswered.withLock { $0 = false }
            state.$diverCreatureTapDemoShown.withLock { $0 = false }
            state.$diverTapDemoDay.withLock { $0 = 0 }
            state.$diverCreatureTouchesKnown.withLock { $0 = 0 }
            state.$diverWeatherTipSaid.withLock { $0 = false }
            state.$diverRemindersTipSaid.withLock { $0 = false }
            // Debug tooling: a reset tank can be asked for a rating, and offered a share, again,
            // which are otherwise each made once per install.
            state.$diverReviewOfferMade.withLock { $0 = false }
            state.$diverCompletionReviewOfferSaid.withLock { $0 = false }
            state.$diverShareOfferMade.withLock { $0 = false }
            state.diverConsecutiveTaps = 0
            state.diverWidgetOfferWaitsForNextLook = false
            state.diverVoiceOfferWaitsForNextTalk = false
            state.diverHelloOwed = true
            state.morphSheet = nil
            state.resolveMorphs(using: variantRepository)
            return .merge(
                .send(.progression(.tankStarted(reset))),
                // Ends any transformation still owed to the tank being replaced. A tank
                // finished from Settings and never looked at has its completion bloom parked,
                // waiting for the tank to be on screen, and it would otherwise play over the
                // first stage of this one.
                .send(.simulation(.stageTransitionFinished)),
                .send(.simulation(.reactionFinished)),
                readDailyWalk(state: state)
            )
        #endif

        // MARK: Sheet reveals

        case .cloudRestoreCompleted:
            // A restore seats a tank the tab did not have, so the root switches
            // from the flow's theme step to this view and `.onLoad` fires again.
            // The analytics map reports the restored creature from this action;
            // the remount must not report it a second time.
            state.tankReportAlreadyMade = true
            return .none

        case .screenReappeared:
            return .none

        case .tabReappeared:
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
            //
            // The bar first: coming back to this tab is a return like any other, so a walk
            // taken while the user was reading the Gallery fills in when they come back to
            // the tank - and leaving it halts a travel mid-way, holding the bar where it
            // had got to. Before the parked transformation below, which is a completion
            // bloom the travel has to wait out rather than start over.
            let visibilityBar = syncStepsBar(state: &state)
            let visibilityAudio = updateAmbientAudio(state: &state)
            // Coming back to this tab re-reads today's walk: the day may have turned while
            // the user was on another tab, where the midnight tick does not run.
            let visibilityWalk: Effect<Action> = visible ? readDailyWalk(state: state) : .none
            return .merge(
                visibilityBar,
                visibilityAudio,
                resumeParkedTransformation(state: &state),
                visibilityWalk
            )

        case let .foregroundChanged(foreground):
            // Back from the background after a real absence: the diving buddy owes its hello
            // again. A quick trip out - to Settings for Health access, the app switcher - owes no
            // hello, or a reader going back and forth hears the same one on every return; the
            // tank coming back into view brings the buddy's next line instead, as a tab switch
            // back does.
            if foreground && !state.isForeground {
                let away = state.backgroundedAt.map { now.timeIntervalSince($0) }
                if away.map({ $0 >= Self.diverHelloAbsence }) ?? true { state.diverHelloOwed = true }
            } else if !foreground && state.isForeground {
                state.backgroundedAt = now
            }
            state.isForeground = foreground
            // The first activation settles an owed launch report: the analytics map has
            // already delivered it off the pre-base flag, or left it to the reveal when a
            // paywall covers the tab. Either way nothing is owed after it.
            if foreground { state.launchReportOwed = false }
            // The catch-up: the bar has been held at whatever the user last saw, and this
            // is the moment it fills in - or, on the way out, the moment a travel halts
            // where it had got to. Before the parked transformation below, for the reason
            // the tab switch gives.
            let foregroundBar = syncStepsBar(state: &state)
            let foregroundAudio = updateAmbientAudio(state: &state)
            // A return is where a walk taken away from the app lands, and where the day may
            // have turned while the app was suspended - the midnight tick does not run in
            // the background.
            let foregroundWalk: Effect<Action> = foreground ? readDailyWalk(state: state) : .none
            return .merge(
                foregroundBar,
                foregroundAudio,
                resumeParkedTransformation(state: &state),
                foregroundWalk
            )

        // The one place the chrome's clock moves without a view lifecycle event behind
        // it. Re-armed rather than looped - see the action's note.
        case .dayChanged:
            state.chromeNow = now
            // A new day is a new walk: today's steps start again from nothing, and the goal
            // is read again from the week that now ends yesterday.
            return .merge(dayTick(state: state), readDailyWalk(state: state))

        case .ambientAudioReevaluate:
            // Also sent when a paywall goes up from outside this feature (`AppFeature`), which
            // the thunder's `onChange` below cannot see: it compares the state an action
            // found with the state it leaves, and the cover changed before this action came.
            let thunder: Effect<Action> = state.isThunderAudible ? .none : .cancel(id: CancelID.thunder)
            return .merge(updateAmbientAudio(state: &state), thunder)

        // MARK: Simulation child (the simulation reducer handles its own actions
        // through the Scope composition above; the two cases below are the steps
        // bar's travel listening in, and everything else is left to it).

        // A stage-up the travel raised has started. The creature is drawn at its new
        // stage from this action on - the same turn the scope above set the
        // transformation, so the scene meets the new sprite and the flourish that
        // reveals it together, and never the one without the other.
        case .simulation(.stageAdvanced):
            if case let .holding(revealing?)? = state.stepsBarTravel?.phase {
                state.displayedGrowthSegment = revealing
            }
            return .none

        // A transformation has finished - the flourish's own window closing, which is
        // what the bar was stopped for. Only a travel that is holding moves on; this
        // also fires for the completion bloom and for stage-ups nothing was waiting on.
        case .simulation(.stageTransitionFinished):
            guard state.stepsBarTravel?.isHolding == true else { return .none }
            return advanceStepsBarTravel(state: &state)

        // The creature has swum into its place on the completed screen, and the scope above
        // has started the completion bloom there: a held last stage-up is drawn from this
        // action on, so the scene meets the grown sprite and the transformation revealing
        // it together.
        case .simulation(.creatureSettledInPlace):
            guard state.completionStageUpHeld else { return .none }
            state.completionStageUpHeld = false
            state.drawLiveTank()
            return .none

        // The reader touching the companion themselves: a touch they have made needs no demo
        // from the buddy. Not while the creature is the demo's alone, when the touch did nothing.
        case .simulation(.creatureTapped), .simulation(.creatureNameTapped):
            state.noteCreatureTouchKnown(.details)
            return .none

        case .simulation(.creatureDoubleTapped):
            state.noteCreatureTouchKnown(.doubleTap)
            return .none

        case .simulation(.creatureLongPressed):
            state.noteCreatureTouchKnown(.longPress)
            return .none

        case .simulation:
            return .none

        // MARK: Steps access

        case .stepsConnectPromptAppeared:
            // Reported, not acted on - see the analytics map.
            return .none

        case .stepsAccessAnswered:
            // Nothing to do here: arriving is the point, so the checks after every action run.
            return .none

        case .connectAppleHealthTapped:
            // Nothing here can grant access - iOS offers no in-app route once it is
            // decided - so the prompt explains the switch in Settings and sends the
            // user there.
            state.showsHealthAccessGuide = true
            return .none

        case .healthAccessGuideGoToSettingsTapped:
            state.showsHealthAccessGuide = false
            return .none

        // MARK: Completion celebration

        case .shareCompletionTapped:
            // Share the matured creature portrait of the just-completed tank, or, when the
            // tank kept memories, open the picker of their cards with the portrait's last.
            // Fire-and-forget — no follow-up action; analytics is tracked in
            // `mapAnalytics`. `shareableRecord` (archived record, or a
            // tank-derived fallback) means Share works even when the archived
            // record isn't resolvable — see its doc comment.
            guard let record = state.shareableRecord, state.sharePicker == nil else { return .none }
            // The scene is resolved here rather than in the card: a completed
            // tank's water is its journey's TERMINAL keyframe, and only this
            // side of the boundary can reach the journey catalog.
            let completionScene = journeyRepository.scene(
                journeyID: record.journeyID,
                theme: record.theme,
                progress: 1
            )
            let memories = state.completedTankMemories
            guard memories.isEmpty else {
                state.sharePicker = CompletionShareFeature.State(
                    record: record,
                    memories: memories,
                    portraitScene: completionScene
                )
                return .none
            }
            return .run { [sharingService, completionScene] _ in
                let matureIndex = max(0, record.species.growthStages.count - 1)
                await sharingService.share(
                    .creaturePortrait(record, stageIndex: matureIndex, scene: completionScene)
                )
            }

        // MARK: Morph sheet

        // A morph confirmed on a RUNNING tank - the mid-tank apply a variety's
        // encyclopedia entry opens. (The creature detail sheet's colour row
        // presents and applies its own sheet.)
        //
        // The creation flow reaches this same delegate and never gets past the
        // guard: a tank cannot be started while one is running, so through the
        // whole of that flow `currentTank` is either nil or a completed tank.
        // There the pick belongs to the naming step, which has no tank to write
        // to yet, and the navigation stack hands it down instead.
        case let .morphSheet(.presented(.delegate(.applied(variantID)))):
            // Read the sheet's species BEFORE closing it. The guard below asks
            // which creature was on offer, and a nil sheet would answer that
            // with whatever makes the check pass.
            let sheetSpeciesID = state.morphSheet?.species.id
            state.morphSheet = nil
            guard
                let tank = state.currentTank,
                !tank.isCompleted,
                // Defensive: the sheet is presented for one species, and writing
                // another species' morph id onto this tank resolves to no art
                // at all - `uiImage` falls back to the canonical sprite, so it
                // would look like the purchase silently did nothing.
                sheetSpeciesID == tank.companionSpecies.id
            else { return .none }

            // A field write and a sprite swap, and nothing else: a morph is
            // pigment, so applying one to a creature that has been swimming for
            // days costs nothing and abandons nothing. A nil id is the way back
            // to the species' own colouring.
            state.$currentTank.withLock { live in
                // id-equality guards the window where a new tank was started
                // from another surface while this sheet was still mounted -
                // the same guard the rename in the creature-detail sheet uses.
                guard live?.id == tank.id else { return }
                live?.variantID = variantID
            }
            return .none

        // Declining. Nothing to fan out: the `.applied` delegate above is the
        // only thing the sheet decides, and a second channel here could only
        // disagree with it.
        case .morphSheet(.presented(.delegate(.dismissed))):
            state.morphSheet = nil
            return .none

        case .morphSheet:
            return .none

        // MARK: Memories

        // `startMemory()` holds the rules (running tank, button not faded, no demo playing),
        // shared with the Gallery's empty Memories button.
        case .memoryButtonTapped:
            state.startMemory()
            return .none

        // Saved or not, the flow is over; the memory itself is already filed by the flow.
        case .memory(.presented(.delegate(.saved))),
             .memory(.presented(.delegate(.cancelled))):
            state.memory = nil
            return .none

        case .memory:
            return .none

        case .sharePicker(.presented(.delegate(.closed))):
            state.sharePicker = nil
            return .none

        case .sharePicker:
            return .none

        // MARK: Paywall

        // The service already published the fresh entitlement to the shared
        // slice every gating read observes — Tank's only job is dismissing
        // the sheet.
        case .paywall(.presented(.delegate(.subscribed))):
            state.paywall = nil
            return .none

        // The Home Screen gift can close; its parent re-evaluates the normal gate.
        // Hard gates ignore dismissal, including a pending Ask to Buy purchase:
        // approval has not granted access until the entitlement is published.
        case .paywall(.presented(.delegate(.dismissed))):
            if state.paywall?.entryPoint == .homeScreenGift { state.paywall = nil }
            return .none

        case .paywall:
            return .none

        // MARK: Progression delegates

        case .progression(.delegate(.tankCompleted)):
            // Live completion - a (foreground or background) step delivery just
            // walked the bar to its terminal segment.
            //
            // Held for the travel carrying the bar there, when somebody is watching it:
            // the travel archives the tank itself once it has arrived at full and the
            // creature's last stage-up has played. The completed screen does not draw
            // the bar, so archiving straight away takes it off screen mid-travel - and
            // on the delivery that matters, a long walk read at the moment the app opens,
            // that throws away the entire climb and every stage-up along it.
            //
            // Held off screen too, while the drawn tank is still short of the walk that
            // completed it: the bar is held where the user last saw it, so the return's
            // catch-up carries it to full and the celebration follows the fill rather than
            // being found already up. It used to archive at once with nobody looking, and a
            // walk that closed the tank while the user was on another tab came back as the
            // completed screen with the climb that earned it never shown.
            //
            // A completion with nothing left to draw - the bar already at the count that
            // filled it - archives at once, and the launch reconcile below is untouched: it
            // has no travel behind it.
            if state.stepsBarTravel != nil || (!state.canAnimateScene && state.drawnTankLags) {
                state.completionAwaitsTravel = true
                return .none
            }
            return archiveCompletedTank(state: &state)

        case .progression(.delegate(.tankCompletedOnLaunch)):
            // Reconciled at launch: the tank's steps bar was already full but it
            // had never been archived. Archive and show the completed scene.
            return archiveCompletedTank(state: &state)

        case .progression(.delegate(.restoreSyncCompleted)):
            // The restore is settled - the tank is seated and the re-anchored observer has
            // delivered the steps behind its creature. Re-report the tab, whose launch row
            // described a creature that did not exist yet.
            return .send(.cloudRestoreCompleted)

        case let .progression(.delegate(.creatureAdvanced(advance))):
            // Owed, not played. The advance is true the moment the delivery lands, but
            // the bar is still short of the line that makes it true - on screen by a leg
            // or two, off screen by however long the user is away - so the stage-up
            // plays when the travel carries the bar there, and the bar waits out the
            // flourish before it moves on. Playing it now would morph the creature over a
            // bar visibly short of its own milestone, and a delivery closing several
            // stages at once would morph it several times while the bar crawled.
            //
            // The milestone buzz waits with it, for the same reason: a buzz is a claim
            // that something just happened on screen, so it rides the flourish rather
            // than the delivery.
            state.owe(advance)
            // A delivery has already set the travel off, so this is a no-op on the way
            // in; it only matters when an advance is the first thing to find the drawn
            // tank lagging.
            return syncStepsBar(state: &state)

        case .progression(.stepsChanged):
            // Start the bar travelling toward the new count - or, off screen, leave it
            // held where the user last saw it. First, and outside every guard below:
            // those guard the *activity day*, and a delivery to a tank that fails them
            // still moved the number the bar is owed.
            //
            // Today's walk rides along: a delivery is new steps, and today's count is the
            // one number it moves that the tank does not already hold.
            //
            // Sequenced rather than inlined into one `.merge(...)`: passing `&state` to one
            // argument while reading it for another is overlapping access.
            let barSync = syncStepsBar(state: &state)
            let barEffect = Effect<Action>.merge(barSync, readDailyWalk(state: state))

            // Walking during a running tank is what makes a day active; a tank's
            // first day is recorded when it starts.
            //
            // The same-day test is what keeps "running" honest, and a plain
            // `!isCompleted` would not do it in either direction. Progression's
            // `Scope` runs first, so by the time this case is reached the delivery
            // that completed the tank has already set `completedAt` - dropping
            // every completed tank would lose the day a tank finished on. And a
            // completed tank stays seated until the user starts the next one,
            // while the step observer keeps delivering against its old anchor the
            // whole time, so admitting every completed tank would hand someone who
            // left a finished tank for three weeks three weeks of active days in
            // which nothing grew.
            guard let tank = state.currentTank else { return barEffect }
            if let completedAt = tank.completedAt, DayKey(completedAt) != DayKey(now) {
                return barEffect
            }
            state.recordActivityToday(now: now)
            return barEffect

        case let .stepsBarLegStarted(steps):
            // The end of a leg, delivered with the animation that carries it. The
            // reducer's value lands here in one step; the interpolation the user sees
            // is SwiftUI walking `AnimatedStepsBarView` from the old value to this one.
            //
            // Guarded on a travel, so a leg that set off for a tank since replaced - the
            // reconcile clears the travel when it snaps - cannot draw its count on the
            // tank that replaced it.
            guard state.stepsBarTravel != nil else { return .none }
            state.displayedStepDelta = steps
            return .none

        case .stepsBarLegFinished:
            guard state.stepsBarTravel?.phase == .moving else { return .none }
            return advanceStepsBarTravel(state: &state)

        case .progression:
            return .none

        // MARK: Today's walk

        case .refreshDailyWalk:
            return readDailyWalk(state: state)

        case let .dailyWalkLoaded(walk):
            // Written only when the read says something new. Every write is a file save and a
            // snapshot pushed to the widget and the watch, and most reads say nothing new: a
            // return, a tab switch or a delivery that brought no steps today reads the same walk
            // it already holds.
            if walk != state.dailyWalk {
                state.$dailyWalk.withLock { $0 = walk }
            }
            if walk.goal != state.dailyWalkGoal {
                state.$dailyWalkGoal.withLock { $0 = walk.goal }
            }
            // The reminders' words are fixed when they are queued - the goal, the companion,
            // what today's walk buys it - and a met goal takes today's off the queue. So a
            // reading that changes any of that re-queues them. Unchanged is the usual answer,
            // and costs nothing.
            let signature = WalkReminderPlan.signature(
                goal: walk.goal,
                walk: walk,
                companion: state.walkReminderCompanion,
                now: now
            )
            guard signature != state.queuedWalkReminderSignature else { return .none }
            state.queuedWalkReminderSignature = signature
            return requeueWalkReminders(state: state)

        // MARK: The diving buddy

        case .diverVisitShown, .diverArrived, .diverDepartureDue, .diverLeft, .diverTapped,
             .diverWidgetGuideTapped, .diverWidgetGuideDeclined, .diverSoundTurnedOn, .diverSoundDeclined,
             .diverVoiceTurnedOn, .diverVoiceDeclined,
             .diverWeatherTurnedOn, .diverWeatherLocationAnswered, .diverWeatherDeclined,
             .diverShareTapped, .diverShareDeclined, .diverStartNewTankNudgeShown,
             .diverReviewAccepted,
             .diverTapDemoFinished, .diverTapDemoTouched, .diverTapDemoStepEnded,
             .diverVoiceChanged, .diverVoiceWaitEnded,
             .handOffCurtainChanged, .diverHandOffQuietEnded:
            return reduceDiverVisit(state: &state, action: action)

        // MARK: Effect results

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

        // MARK: Delegate (no internal handling)

        case .delegate:
            return .none
        }
    }
}

// MARK: - Today's walk

extension TankFeature {

    /// Reads today's walk from Health: the goal's week and today, in one query.
    ///
    /// Only for a running tank - nothing else draws the walk - and only once HealthSync's
    /// answer says steps are readable (see `State.hasStepsAccessAnswer`). A read that fails,
    /// on a locked store or a permission since revoked, leaves the line as it was; the next
    /// delivery, return or tab switch asks again. Cancels one already in flight, since every
    /// trigger wants the same answer and the newest read is the one worth having.
    ///
    /// A week with too little in it sets the goal from how active the reader said their days
    /// are, on the onboarding tour; a week with something to say sets it whatever they said.
    private func readDailyWalk(state: State) -> Effect<Action> {
        guard state.hasStepsAccessAnswer, state.canReadSteps, state.phase == .active else {
            return .none
        }
        let now = self.now
        let activity = state.onboardingProfile.activity
        return .run { [healthKitService] send in
            let calendar = Calendar.current
            let window = DailyWalk.window(endingAt: now, calendar: calendar)
            guard let days = try? await healthKitService.dailySteps(from: window.from, to: window.to)
            else { return }
            await send(.dailyWalkLoaded(DailyWalk(
                dailyCounts: days,
                today: now,
                calendar: calendar,
                activity: activity
            )))
        }
        .cancellable(id: CancelID.dailyWalk, cancelInFlight: true)
    }

    /// Re-queues the walk reminders for what they would now say. Nothing to do without a
    /// reminder that fires. A failure is left alone rather than surfaced: the reminders already
    /// queued still fire, and the next launch queues them again.
    private func requeueWalkReminders(state: State) -> Effect<Action> {
        let reminders = state.reminderSchedule
        guard reminders.contains(where: \.isEnabled) else { return .none }
        let goal = state.dailyWalkGoal
        let walk = state.dailyWalk
        let companion = state.walkReminderCompanion
        let allowed = state.allowsWalkReminders
        let now = self.now
        return .run { [notificationsService] _ in
            try? await WalkRemindersFeature.schedule(
                reminders,
                goal: goal,
                walk: walk,
                companion: companion,
                now: now,
                allowed: allowed,
                using: notificationsService
            )
        }
    }

    /// Cheers the day's goal the first time it is seen met: the creature loops the loop and
    /// the phone gives the payoff buzz. Once a day, and only when somebody can see it.
    ///
    /// Asked after every action, which is what makes "when somebody can see it" cheap to get
    /// right. Everything that has to be true is state - a running tank, on screen, nothing
    /// covering it, the bar at rest and the creature not already doing something - and the
    /// cheer simply goes on the first action after which all of it is. A walk read on a return
    /// waits for the bar's catch-up and its stage-ups to finish, and a goal met while the app
    /// was away is cheered on the first look at it that day rather than never.
    ///
    /// Written down before it plays, so it plays once: the persisted day is what stops the
    /// next relaunch cheering the same walk again.
    ///
    /// **Not before HealthSync has answered**, though a relaunch draws the walk kept from an
    /// earlier launch before then. That walk was read while steps could be, and a cheer is a
    /// claim they still can: the answer confirms it, or clears the walk.
    private func cheerDailyWalkIfDue(state: inout State) -> Effect<Action> {
        guard
            let walk = state.dailyWalk,
            walk.isMet,
            state.dailyWalkCheeredDay != walk.day.compactValue,
            state.phase == .active,
            state.hasStepsAccessAnswer,
            state.canReadSteps,
            state.canAnimateScene,
            state.isTankUncovered,
            state.stepsBarTravel == nil,
            state.simulation.activeReaction == nil,
            state.simulation.activeStageTransition == nil
        else { return .none }
        // Read last, and only here: a walk read before midnight and met is yesterday's news,
        // and the clock is not worth reading on every action to find that out.
        guard walk.day == DayKey(now) else { return .none }
        #if DEBUG
        // Marketing capture. A screenshot freezes the creature in its hero pose and reads the
        // curated week, whose today is over its goal, so the loop would land in the frame. Left
        // uncheered rather than marked, so nothing is recorded.
        if UITestLaunchArgument.screenshotPose.isEnabled { return .none }
        #endif
        state.$dailyWalkCheeredDay.withLock { $0 = walk.day.compactValue }
        // The diving buddy comes in for a high five as the loop starts. Its visit pays an owed
        // hello as well, so no hello follows it; one already on screen turns into it.
        state.diverHelloOwed = false
        let diver = beginDiverVisit(.goalMet, state: &state)
        return .merge(
            .send(.simulation(.dailyWalkMet)),
            .run { [hapticsService] _ in await hapticsService.dailyWalkMet() },
            diver
        )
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
    /// have changed.
    ///
    /// **What waits here now is a completion bloom, and only that.** A stage-up is
    /// never raised with nobody watching any more: the steps bar's travel raises it
    /// when the bar reaches its line, and the travel only runs in front of somebody,
    /// so an advance crossed off screen stays owed until the return's catch-up gets
    /// there. A tank that completes off screen still archives on the spot, though,
    /// and its bloom is parked until the tank is back - then resumed at once, with no
    /// bar to wait for, since the completed screen does not draw one.
    ///
    /// The one path this does not cover is a relaunch that connects no scene,
    /// where no view lifecycle runs at all and the simulation keeps its default
    /// of "visible", so a bloom raised then runs out with nobody watching. That is
    /// accepted rather than fixed: a background relaunch almost always builds the
    /// view, and the completed screen replays its bloom through
    /// `completedSceneAppeared` when the user opens the tank anyway.
    ///
    /// Returns `.none` in the ordinary case. Foreground and tab changes are
    /// frequent and almost never have a parked bloom waiting, so the action is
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

    // MARK: The steps bar's travel

    /// Keeps the steps bar's travel in step with whether anybody can watch it: sets one
    /// off when what the tank draws lags what its steps have bought, in front of
    /// somebody, and halts one the moment nobody can see it.
    ///
    /// Called from the moments that can change the answer: a step delivery, a stage
    /// advance, and the two lifecycle signals that make the tank watchable or not (a
    /// foreground change, a tab change).
    ///
    /// **Off screen the drawn tank is held, and that is the mechanism.** The bar, the
    /// creature's stage and the scenery are left where the user last saw them, so the
    /// walk they took while the app was away is still ahead of the bar when they come
    /// back and fills in then, stage-ups and all. Everything else about those
    /// deliveries has already happened - progression, the widget, the watch - only the
    /// drawing waits, and so does the archive of a tank they completed: the completed
    /// screen does not draw the bar, so it comes once the bar has filled.
    ///
    /// A held completion with nothing left to fill - a travel halted while the last
    /// stage-up was playing, say - still sets a travel off: it waits out that stage-up
    /// and then archives the tank, which is the travel's own ending.
    ///
    /// A travel already running is left alone: it reads the live count afresh at every
    /// stop, and paces its next leg from it there, so a delivery landing mid-way simply
    /// extends it - at the pace of the distance it now has, not the pace the first
    /// delivery set. A completed tank sets off nothing - its bar is not on the screen to
    /// travel - and nor does a tank the drawn count does not describe: the reconcile snaps
    /// that one, because a held number from a previous tank is staleness rather than
    /// anticipation.
    private func syncStepsBar(state: inout State) -> Effect<Action> {
        guard state.canAnimateScene else { return haltStepsBar(state: &state) }
        guard
            state.stepsBarTravel == nil,
            let tank = state.currentTank,
            !tank.isCompleted,
            state.displayedTankID == tank.id,
            state.drawnTankLags || state.completionAwaitsTravel
        else { return .none }
        state.stepsBarTravel = StepsBarTravel()
        return advanceStepsBarTravel(state: &state)
    }

    /// The travel's one decision point: brings the drawn creature and scenery up to the
    /// line the bar has reached, then sets the bar off for its next stop.
    ///
    /// Reached when a travel sets off, when a leg arrives at its stop, and when a
    /// transformation the travel was holding for finishes. In that order:
    ///
    ///  1. **A transformation already playing is waited out** - one that was parked and
    ///     has just resumed as the tank came back, say - rather than started over.
    ///  2. **The scenery goes to where the bar is**, straight away. It has no ceremony of
    ///     its own to wait for.
    ///  3. **The creature goes up one line at a time.** A line with a stage-up owed plays
    ///     it, and the travel holds there until the transformation's own window closes -
    ///     the bar stopped at its milestone while the creature changes, which is the
    ///     whole point of the travel. A line with nothing owed - a stage the user has
    ///     already watched, walked back up after the count came down - is simply drawn.
    ///  4. **The bar sets off for its next stop**, paced from the live count it has just
    ///     re-read, or, once it is at the live count with the creature caught up, the
    ///     travel ends and a completion held for it goes ahead.
    private func advanceStepsBarTravel(state: inout State) -> Effect<Action> {
        guard var travel = state.stepsBarTravel else { return .none }
        // A tank archived by another path meanwhile - the launch reconcile - has no bar on
        // screen to carry anywhere, and a completion held for this travel has already
        // happened; a replaced tank is the reconcile's to snap.
        guard
            let tank = state.currentTank,
            !tank.isCompleted,
            state.displayedTankID == tank.id
        else {
            state.stepsBarTravel = nil
            state.completionAwaitsTravel = false
            return .none
        }

        if state.simulation.activeStageTransition != nil {
            state.stepsBarTravel?.phase = .holding(revealing: nil)
            return .none
        }

        let drawn = state.displayedStepDelta
        let scene = state.stepsSegment(atDrawnCount: drawn)
        if state.displayedStepsSegment != scene {
            state.displayedStepsSegment = scene
        }

        let reached = state.growthSegment(atDrawnCount: drawn)
        while state.displayedGrowthSegment < reached {
            let next = state.displayedGrowthSegment + 1
            let stageIndex = tank.displayedStageIndex(forGrowthSegment: next)
            // The last line on a completing tank: its stage-up is the completed screen's to
            // play, once the creature is in its place there (`completionStageUpHeld`). The
            // bar goes on to full and the creature stays a stage short until then.
            if next == tank.growthSegmentsPerBar, state.completionAwaitsTravel {
                state.pendingStageAdvances.removeAll { $0.index == stageIndex }
                state.completionStageUpHeld = true
                break
            }
            if let owed = state.pendingStageAdvances.firstIndex(where: { $0.index == stageIndex }) {
                let advance = state.pendingStageAdvances.remove(at: owed)
                // The creature is drawn at `next` once the transformation below has
                // actually started - see `.simulation(.stageAdvanced)` - not here.
                state.stepsBarTravel?.phase = .holding(revealing: next)
                return .merge(
                    .send(.simulation(.stageAdvanced(stage: advance.stage, index: advance.index))),
                    // The milestone buzz, with the flourish it announces: a buzz is a claim
                    // that something just happened on screen. The phone had none until the
                    // flourish did - `stageAdvanced()` existed but fired only from
                    // `WatchAppFeature`, so the wrist buzzed for a growth the phone it was
                    // synced to did not.
                    .run { [hapticsService] _ in await hapticsService.stageAdvanced() }
                )
            }
            state.displayedGrowthSegment = next
        }
        if state.displayedGrowthSegment > reached {
            state.displayedGrowthSegment = reached
        }

        let target = Double(state.progression.creditedStepDelta)
        guard drawn != target else { return finishStepsBarTravel(state: &state) }
        let stepBudget = ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal)
        let stop = StepsBarTravel.nextStop(
            from: drawn,
            toward: target,
            stepBudget: stepBudget,
            growthSegments: tank.growthSegmentsPerBar,
            sceneSegments: tank.stepsSegmentsPerBar
        )
        // Paced here rather than when the travel set off: a walk that landed while the last
        // leg was in flight is part of `target` now, and goes at its own pace instead of the
        // one a delivery of a step or two would have fixed for the whole travel.
        let duration = travel.setOffLeg(
            from: drawn,
            to: stop,
            toward: target,
            stepBudget: stepBudget,
            segmentsPerBar: tank.growthSegmentsPerBar
        )
        state.stepsBarTravel = travel
        // Linear, so the bar fills at one steady pace, the way steps arrive. The leg's end
        // lands in the reducer at once and SwiftUI walks the drawn bar there; the sleep is
        // what tells the travel the bar has actually arrived.
        return .run { [clock] send in
            await send(.stepsBarLegStarted(stop), animation: .linear(duration: duration))
            try await clock.sleep(for: .seconds(duration))
            await send(.stepsBarLegFinished)
        }
        .cancellable(id: CancelID.stepsBarTravel, cancelInFlight: true)
    }

    /// Ends a travel that has brought the bar to the live count with the creature caught
    /// up - and, if the tank completed on the way, archives it now that the bar is full
    /// and the creature's last stage-up has played.
    private func finishStepsBarTravel(state: inout State) -> Effect<Action> {
        state.stepsBarTravel = nil
        state.forgetShownStageAdvances()
        guard state.completionAwaitsTravel else { return .none }
        state.completionAwaitsTravel = false
        // The buddy still saying its stage-up line: the celebration waits for it to be read.
        if state.isDiverStageUpLineUp {
            state.completionAwaitsDiverLine = true
            return .none
        }
        return archiveCompletedTank(state: &state)
    }

    /// Archives a completion held for the buddy's stage-up line once no such line is up any
    /// more - the tank gone out of sight, or the visit ended some other way - so the hold
    /// never outlasts the line. The line read in front of somebody archives from
    /// `diverDepartureDue` instead, which keeps the visit up to congratulate in place.
    private func releaseCompletionHeldForDiverLine(state: inout State) -> Effect<Action> {
        guard state.completionAwaitsDiverLine, !state.isDiverStageUpLineUp else { return .none }
        state.completionAwaitsDiverLine = false
        return archiveCompletedTank(state: &state)
    }

    /// Stops a travel nobody can watch any more, leaving the bar, the creature and the
    /// scenery held wherever it had got them to - so the rest of the walk, stage-ups
    /// included, is still there to fill in when the tank is back in front of somebody.
    ///
    /// A leg cut off mid-way leaves the bar drawn at that leg's stop, since the reducer
    /// holds a leg's end from the moment it sets off. The creature and the scenery have
    /// not been shown that stop yet, and catching them up to it - with the stage-up, if
    /// the stop was a line one was owed at - is the first thing the return does.
    ///
    /// A completion held for the travel stays held, and that is a reversal. It used to go
    /// ahead here, on the reasoning that the tank is complete whether or not anybody comes
    /// back to see it arrive - but the return then opened on the completed screen with the
    /// rest of the climb thrown away. Held, the return's catch-up finishes the fill and the
    /// celebration follows it. Nothing else waits on it: progression, the widget and the
    /// watch have the completion already, and a process that dies first has the tank
    /// archived by the launch reconcile.
    private func haltStepsBar(state: inout State) -> Effect<Action> {
        guard state.stepsBarTravel != nil else { return .none }
        state.stepsBarTravel = nil
        return .cancel(id: CancelID.stepsBarTravel)
    }

    /// Decides, after every action, whether what the tank draws may keep lagging what its
    /// steps have bought - and is the reason no tank-seating path has to remember the bar
    /// exists.
    ///
    /// "What the tank draws" is the bar, the creature's stage and the scenery, which are
    /// held and caught up together. Three answers, in order:
    ///
    ///  - **A different tank than the drawn count describes → snap**, whoever is looking.
    ///    A new tank zeroes the delta and a restore seats a whole one, and neither is a
    ///    walk somebody is owed the sight of. This is the case `displayedTankID` exists
    ///    for: holding across a backgrounding means the drawn number can outlive the
    ///    tank it was right about. Whatever was owed or held for the old tank goes too.
    ///  - **Mid-travel → leave it.** The travel is carrying it there.
    ///  - **Otherwise: snap if watchable, hold if not.** The hold is the feature; the
    ///    snap catches a count that moved with no travel to carry it - a completed
    ///    tank's, whose bar is not drawn but whose creature is.
    ///
    /// O(1), and a no-op in the ordinary case where the two already agree.
    fileprivate func settleStepsBar(state: inout State) {
        let tankID = state.currentTank?.id
        guard state.displayedTankID == tankID else {
            state.stepsBarTravel = nil
            state.completionAwaitsTravel = false
            state.completionAwaitsDiverLine = false
            state.completionStageUpHeld = false
            state.pendingStageAdvances = []
            state.displayedTankID = tankID
            state.drawLiveTank()
            return
        }
        guard state.stepsBarTravel == nil, state.canAnimateScene else { return }
        state.drawLiveTank()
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
            // What the tank DRAWS rather than what its steps have bought: the two differ
            // while the bar is travelling or held, and the creature and the water are
            // part of the drawing. A creature that changed ahead of its own bar is the
            // defect the travel exists to prevent.
            growthSegment: state.displayedGrowthSegment,
            stepsSegment: state.displayedStepsSegment,
            journey: resolvedJourney,
            reduceMotion: state.reduceMotion
        )
        // While the diving buddy shows what touching the creature does, the reader's touches
        // on it wait.
        state.simulation.reduce(touchesLocked: state.diverVisit?.phase == .demonstrating)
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
        let desired: String? = (state.soundEnabled && state.isSceneVisible && state.isForeground
                                && !state.isUnderFullScreenCover)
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

    /// Starts, switches or stops the weather layer when `desiredWeatherLoop` changes,
    /// and only then, stamping each command so a superseded one is dropped by the service.
    fileprivate func updateWeatherAudio(state: inout State) -> Effect<Action> {
        let desired = state.desiredWeatherLoop
        guard desired != state.weatherAudioLoop else { return .none }
        state.weatherAudioLoop = desired
        state.weatherAudioSequence += 1
        let sequence = state.weatherAudioSequence
        return .run { [ambientAudioService] _ in
            await ambientAudioService.setWeather(desired, sequence: sequence)
        }
    }

    /// Archives the active tank to the gallery and fires the completion payoff
    /// (review prompt, haptic, celebration audio, in-scene bloom, daily-effort
    /// freeze, parent broadcast).
    ///
    /// The live completion path and the launch-reconcile path share this
    /// unchanged. They used to differ by a `notify` flag deciding whether a
    /// milestone push went out. That push is gone: it could only ever fire from a
    /// backgrounded process, and the case it was FOR - a tank finishing while the
    /// app is dead - is the case iOS is least willing to relaunch for, so the
    /// promise it made to the user was one the app could not keep. The payoff is
    /// now entirely in-scene, and the two paths are the same archival.
    func archiveCompletedTank(state: inout State) -> Effect<Action> {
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
            growthSegmentsPerBar: archived.growthSegmentsPerBar,
            stepsSegmentsPerBar: archived.stepsSegmentsPerBar,
            startedAt: archived.startedAt,
            completedAt: completionDate,
            daysToComplete: daysToComplete,
            // Raw, not the credited delta the bar rendered. The frozen record is
            // a report of what the user actually walked over the tank's life.
            totalSteps: max(0, state.lifetimeSteps),
            decorPlacements: archived.decorPlacements,
            seed: UInt64(truncatingIfNeeded: archived.id.uuidString.hashValue),
            // Frozen from the tank, like everything else here.
            variantID: archived.variantID
        )
        state.$galleryRecords.withLock { $0.insert(record, at: 0) }

        // No paywall here, and its absence is a requirement rather than a
        // deletion. A tank that matures while the user is watching keeps its
        // celebration: the gate arrives at the next launch, or the moment they
        // ask for another tank. See `PremiumGate`.

        // No rating request here either (removed 2026-11-23): the celebration is the
        // reader's, with nothing laid over it. Settings' Write a Review is the app's one door
        // to a rating.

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
            [healthKitService, start = archived.startedAt, end = completionDate, tankID = archived.id] send in
            await send(.dailyEffortComputed(tankID: tankID, Result {
                let (from, to) = Self.dailyEffortWindow(start: start, end: end)
                return Self.assembleDailyEffort(
                    steps: try await healthKitService.dailySteps(from: from, to: to)
                )
            }))
        }

        return .merge(
            hapticEffect,
            audioEffect,
            dailyEffortEffect,
            // In-scene bloom. A completion the bar travelled to has already shown
            // the creature's last stage-up and waited it out, so the bloom plays
            // after it rather than over it - and only once the creature has swum
            // down into its place on the completed screen, which the simulation
            // waits for. It is the only flourish a completion
            // gets otherwise - one reconciled at launch, or one archived with
            // nobody watching, where it is parked for the return - and the
            // simulation guards against it doubling up with one still playing.
            .send(.simulation(.completionBloom)),
            .send(.delegate(.tankCompleted(completedTank))),
            // The tank is no longer running, so a reader who is not subscribed may now be past
            // the free tanks and their grace: re-queueing is what takes their reminders down
            // (`PremiumGate.allowsWalkReminders`), rather than leaving weeks of them queued.
            requeueWalkReminders(state: state)
        )
    }

    /// Day-bucketed query window for a tank's lifecycle: from the start of the
    /// start day through the end of the completion day (exclusive `to` at the
    /// following midnight), so every active day — including the completion day —
    /// is covered. `dailySteps` walks days from a `startOfDay`-aligned `from`.
    static func dailyEffortWindow(start: Date, end: Date, calendar: Calendar = .current) -> (from: Date, to: Date) {
        let from = calendar.startOfDay(for: start)
        let endDay = calendar.startOfDay(for: end)
        let to = calendar.date(byAdding: .day, value: 1, to: endDay) ?? endDay
        return (from, to)
    }

    /// Turns the per-day steps series (zero-filled over the tank's window) into
    /// the record's `[DayEffort]`, day 1 → day N.
    static func assembleDailyEffort(steps: [DayCount]) -> [DayEffort] {
        steps.map { DayEffort(steps: $0.count) }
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
    /// octopus and index 4 for a goldfish - and both come from the same stage
    /// index via `creatureStage`, so they cannot disagree.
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

    /// Starts a memory for the creature's live stage, the camera button's flow, and says
    /// whether it did. Shared by the button and the Gallery's empty Memories button (through
    /// `TankNavigationStackFeature.State.openMemory()`), so the two refuse the same moments:
    /// only on a running tank, never over a memory already in progress, nor while the buddy's
    /// buttons have the camera button faded out (`memoryButtonYields`) or its creature-tap
    /// demo plays, whose diver taps the button itself. Nor over anything else the tank has up
    /// (a sheet, the forecast, a guide, the hand-off curtain): the Gallery's button is pressed
    /// on another tab, where whatever was left open over the tank is out of sight, and the
    /// camera cannot come up over it. The stage is the live one, the stage every event names,
    /// so a memory and its `memory_added` agree.
    @discardableResult
    public mutating func startMemory() -> Bool {
        guard
            phase == .active,
            memory == nil,
            paywall == nil,
            morphSheet == nil,
            widgetGuide == nil,
            !showsHealthAccessGuide,
            !showsForecast,
            !handOffCurtainUp,
            !simulation.isPresentingCreatureDetail,
            !memoryButtonYields,
            diverVisit?.phase != .demonstrating,
            let tank = currentTank,
            let stage = creatureStage
        else { return false }
        memory = TankMemoryFeature.State(
            tankID: tank.id,
            stageIndex: stage.index,
            creatureContext: creatureContext
        )
        return true
    }
}

extension TankFeature {

    /// `morph_applied`'s payload, shared by the two surfaces that can apply
    /// one so they cannot describe the same event differently. `entry_point` is
    /// the only thing that separates them, and it is the whole reason the tank
    /// button can be judged against the naming step at all.
    ///
    /// `morph_reverted` carries the same shape, so the two are readable against
    /// each other - there the `variantID` is the morph that came off.
    ///
    /// `is_premium` is the **cohort** of whoever made the change, not a
    /// statement about payment - every morph is free to everyone who can open
    /// the app. Under the hard paywall a `false` here is somebody inside their
    /// grace seeing out a tank they were already running, which is the one
    /// population worth splitting these events by while it drains. It rides the
    /// funnel heads above for the same reason, so the rate has the same
    /// denominator as its numerator.
    static func morphAppliedProperties(
        tank: Tank,
        variantID: String?,
        entryPoint: MorphEntryPoint,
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
        var properties = state.creatureContext
        properties[.hasSky] = .bool(state.showsSky)
        properties[.weatherAvailable] = .bool(state.loadedForecast != nil)
        properties[.soundEnabled] = .bool(state.soundEnabled)
        properties[.isPremium] = .bool(state.entitlement.isPremium)
        if state.phase == .active {
            // The GROWTH bar, which is the one the tank draws and the one the
            // creature's stage is derived from - not the journey's scenery
            // resolution, whatever the wire name says. The two parted company
            // when the steps bar became the growth bar, and this property is
            // read against `creature_stage_index`, so it has to sit on that
            // denominator or the comparison means nothing.
            properties[.stepsSegment] = .int(state.progression.computedGrowthSegment)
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
    /// the same way. `day_number` because the prompt stays up for a tank's whole life, and
    /// the question worth asking is how long a tank sits stuck before its owner acts: without
    /// step access nothing on the tank moves at all. It replaced `water_segment`, which asked
    /// the same question of the water bar while water still grew the creature.
    static func stepsConnectPromptProperties(state: State) -> [AnalyticsParameterId: AnalyticsValue] {
        guard let tank = state.currentTank else { return [:] }
        @Dependency(\.date.now) var now
        return [
            .tankId:      .string(tank.id.uuidString),
            .tankOrdinal: .int(tank.tankOrdinal),
            .dayNumber:   .int(TankDayCounter.dayNumber(startedAt: tank.startedAt, now: now)),
        ]
    }

    static func mapAnalytics(state: State, action: Action) -> [AnalyticsCommand] {
        switch action {
        case .forecastTapped:
            guard state.loadedForecast != nil, !state.showsForecast else { return [] }
            return [.track(.init(id: .tankForecastOpened, properties: state.creatureContext))]

        case let .weatherRetryResolved(succeeded):
            return [.track(.init(id: .tankWeatherRetryTapped, properties: [.succeeded: .bool(succeeded)]))]

        case .onLoad:
            // Nothing at all while a paywall covers the tab, and the onboarding
            // hand-over is why. Finishing onboarding seats the hard paywall on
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
            // `isForeground` here is sound because `AppFeature` forwards the phase
            // the app screen appears in (its view's `onChange(of: scenePhase,
            // initial: true)`), and this tab is built inside that screen, so its
            // `.task`-backed `.onLoad` cannot start before the phase has landed. A
            // launch that never builds the view never loads the tab either, so the
            // flag's `true` default is never what this reads.
            //
            // An ordinary launch can take the owed path too, when the tab loads a
            // moment before the scene finishes activating - in production this
            // report and PostHog's `Application Opened` land within a few
            // milliseconds of each other. The report then follows the activation,
            // reads the same, and is still made once. The one difference is the
            // case above: a completion reconciled at launch has seated its paywall
            // by the activation, so the reveal carries the report instead.
            guard state.isForeground else { return [] }

            // And nothing when this load is the view remounting around a tank
            // that was just seated. `TankView` is not built while the tab is
            // rooted on the flow's theme step, so the first tank of an install
            // makes SwiftUI build it fresh - and whichever action seated that
            // tank (`newTankConfirmed`, or a CloudKit restore) has already
            // reported the moment. Read pre-base and cleared by this action's
            // own reducer branch, so it suppresses exactly one load.
            guard !state.tankReportAlreadyMade else { return [] }

            // This is the denominator every other tank-tab number is divided
            // by, so it carries the full creature context: without it "opens
            // per day" cannot be split by creature, by how grown that creature
            // is, or by which scene it is swimming through - and those are the
            // three things that change what the tab looks like between one open
            // and the next. Reading the stage here is safe despite the closure
            // running ahead of the reducer: it derives from the shared tank and
            // step count, and `.onLoad` only arms progression's crossing memory,
            // which moves neither.
            //
            // Sound rides along for a reason the toggle event cannot cover:
            // the soundscape is opt-in and off by default, so
            // `settings_sound_toggled` counts *flips* while this counts the
            // standing state - which is what says whether anyone is actually
            // listening, rather than how often the switch gets flipped. It is
            // carried even with no tank: unlike the creature properties it
            // always has a value, and a property that is sometimes absent is
            // harder to aggregate than one that is always there.
            //
            // The steps segment rides along because nothing else reports where
            // a tank sits between its start and its completion:
            // `progression_creature_advanced` fires only at a stage crossing and
            // `tank_archived_to_gallery` only at the end, so a tank whose owner
            // has step access but isn't walking emits nothing at all and looks
            // identical to a healthy one.
            //
            // It stays on the journey's five-segment scale rather than the bar's
            // own growth segments, so the column means one thing across every
            // build it has been recorded by; where the creature stands is
            // `creature_stage_index`.
            //
            // A segment index rather than a delta or a fraction, deliberately: a
            // count of the user's steps is HealthKit-derived data and must not
            // reach a third party, while which of five segments the scene is at
            // is a fact about the screen.
            //
            // Active-only: a completed tank's steps bar is full by definition, so
            // a terminal 5 there would say nothing.
            //
            // `is_premium` rides along, and what it answers has changed with the
            // hard paywall. It was the crown pill's denominator - the pill is
            // gone, and with it every standing upsell inside the app. What it
            // reports now is the cohort: a `tank_viewed` with `is_premium: false`
            // is somebody inside their grace, seeing out the tank they were
            // already running, since nobody else reaches this screen without
            // paying. That makes it the only measurement of how big the
            // grandfathered population is and how fast it drains.
            //
            // It is carried on every tank view rather than only the active ones,
            // like `sound_enabled` and unlike the steps segment: an entitlement
            // always has a value, and having it everywhere also
            // splits every other tank-tab number by tier, which person profiles
            // being off would otherwise make impossible.
            //
            // The stale-read window is a fresh install whose CloudKit restore
            // has not landed: the slice is persisted, so a normal launch reads
            // last-known-good before the StoreKit reconcile confirms it. Same
            // caveat `morph_applied`'s copy of this property carries.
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
            // the tank is in place.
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

        // The stack owns this impression: only it knows whether the flow already covers
        // the button. That lets it reject a repeated tap without recording another entry.
        case .startNewTankTapped:
            return []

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
            // One absence here is deliberate. (The paywall used to be a second:
            // it is no longer a sheet anything reveals, because the hard gate is
            // only ever taken down by a purchase.)
            //
            // The MORPH SHEET is absent because it is the
            // one this comment's own keep-the-lists-in-step rule failed to catch. It is
            // seated here but opened from two places: a variety's encyclopedia entry, where
            // closing it reveals the tank, and the creature-naming step, where the sheet sits over a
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

        // `paywall_dismissed`'s last route, kept as a backstop rather than a live
        // path. A full-screen cover has no dismissal gesture and the sheet draws
        // no close button, so the hard gate should never produce this - but if
        // some future presentation does let one close, an impression with no
        // outcome is the worst thing this funnel can record, and the guard costs
        // a line.
        //
        // It has to live here rather than in the navigation stack. This feature is
        // scoped into the stack as an earlier builder element, so by the time the
        // stack's own map runs, this reducer - including the `.ifLet` - has already
        // finished, and a read of `state.tank.paywall` from up there is always nil.
        case .paywall(.dismiss):
            guard let paywall = state.paywall else { return [] }
            return [PaywallFeature.dismissedCommand(state: paywall)]

        case .connectAppleHealthTapped:
            return [.track(.init(
                id: .tankConnectHealthTapped,
                properties: Self.stepsConnectPromptProperties(state: state)
            ))]

        case .healthAccessGuideGoToSettingsTapped:
            return [.track(.init(
                id: .tankHealthGuideSettingsTapped,
                properties: Self.stepsConnectPromptProperties(state: state)
            ))]

        // The cheer is what gets counted, so the goal is reported met exactly when somebody
        // saw it met - once a day, on screen - and never from a background delivery. The
        // connect prompt's shape, which is the tank and the day of it: the goal and the steps
        // are measurements of the user and stay on the device.
        case .simulation(.dailyWalkMet):
            guard state.currentTank != nil else { return [] }
            return [.track(.init(
                id: .tankDailyWalkMet,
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

        // The mid-tank apply. This closure runs before the reducer, so the tank
        // here still carries whatever morph it had - which is exactly why the
        // variant comes off the action rather than off `currentTank`.
        case let .morphSheet(.presented(.delegate(.applied(variantID)))):
            guard
                let tank = state.currentTank,
                !tank.isCompleted,
                let sheet = state.morphSheet,
                sheet.species.id == tank.companionSpecies.id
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
                    // Read off the sheet, not hardcoded: the entry point is what
                    // keeps the funnel's surfaces separable.
                    entryPoint: sheet.entryPoint,
                    isPremium: state.entitlement.isPremium
                )
            ))]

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
            // Everything before it in the morph funnel is intent. `is_premium` is
            // the cohort, not a statement about payment - nothing is charged for
            // a morph - so under the hard paywall a `false` is somebody inside
            // their grace. Rows from before the morph was free read it as "was
            // this paid for", which is what it meant then.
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

        case .shareCompletionTapped:
            // Mirrors the reducer's guards. Journey and days-to-complete come off the archived
            // record because they are what the trophy is OF (`AnalyticsEvent.tankCompletionShare`).
            // A tank that kept memories opens the picker, which reports what is then shared.
            guard let record = state.shareableRecord, state.sharePicker == nil else { return [] }
            let memoryCount = state.completedTankMemories.count
            guard memoryCount == 0 else {
                return [.track(.tankCompletionShare(
                    .tankCompletionSharePickerOpened,
                    record: record,
                    memoryCount: memoryCount
                ))]
            }
            return [.track(.tankCompletionShare(.tankCompletionShareTapped, record: record))]

        // The diving buddy's visit, as it begins or takes on a new moment: which moment, and the
        // creature it came for. Read off the visit the action names, already seated when this
        // runs. Never the line, its key or anything it says: a line can carry the companion's
        // name, today's steps or the days the tank took.
        case let .diverVisitShown(visitID):
            guard let visit = state.diverVisit, visit.id == visitID else { return [] }
            return [.track(.init(id: .diverVisitShown, properties: Self.diverVisitProperties(visit, state: state)))]

        // Guarded like the reducer, so a tap that drew no line is not counted. A tap on the
        // resting diver reports the visit it begins: `tapped`, or the tour's `sound_offer`.
        case .diverTapped:
            guard let visit = state.diverVisit, visit.phase != .leaving else {
                guard state.showsDiver, state.canAnimateScene else { return [] }
                var properties = state.creatureContext
                let moment: DiverVisit.Moment = state.diverTourStepDue ?? .tapped
                properties[.moment] = .string(moment.rawValue)
                return [.track(.init(id: .diverLineTapped, properties: properties))]
            }
            guard !visit.hasButtons, visit.phase != .demonstrating else { return [] }
            return [.track(.init(id: .diverLineTapped, properties: Self.diverVisitProperties(visit, state: state)))]

        // The reader's answer to the diver's offer of the widget how-to, guarded like the
        // reducer, so only an answer that did something is counted.
        case .diverWidgetGuideTapped:
            guard
                let visit = state.diverVisit,
                visit.phase != .leaving,
                visit.asksAboutWidgetGuide,
                state.diverWidgetGuideOffered != nil
            else { return [] }
            return [.track(.init(id: .diverWidgetGuideOpened, properties: Self.diverVisitProperties(visit, state: state)))]

        case .diverWidgetGuideDeclined:
            guard let visit = state.diverVisit, visit.phase != .leaving, visit.asksAboutWidgetGuide else {
                return []
            }
            return [.track(.init(id: .diverWidgetGuideDeclined, properties: Self.diverVisitProperties(visit, state: state)))]

        // The reader's answer to the diver's voice offer, guarded like the reducer.
        case .diverVoiceTurnedOn, .diverVoiceDeclined:
            guard let visit = state.diverVisit, visit.phase != .leaving, visit.asksAboutVoice else {
                return []
            }
            let id: AnalyticsEventId
            if case .diverVoiceTurnedOn = action { id = .diverVoiceTurnedOn } else { id = .diverVoiceDeclined }
            return [.track(.init(id: id, properties: Self.diverVisitProperties(visit, state: state)))]

        // The reader's answer to the diver's sound offer, guarded like the reducer.
        case .diverSoundTurnedOn, .diverSoundDeclined:
            guard let visit = state.diverVisit, visit.phase != .leaving, visit.asksAboutSound else {
                return []
            }
            let id: AnalyticsEventId
            if case .diverSoundTurnedOn = action { id = .diverSoundTurnedOn } else { id = .diverSoundDeclined }
            return [.track(.init(id: id, properties: Self.diverVisitProperties(visit, state: state)))]

        // The reader's answer to the diver's weather offer, guarded like the reducer. Whether
        // location was then allowed is not reported: location stays off the analytics.
        case .diverWeatherTurnedOn, .diverWeatherDeclined:
            guard let visit = state.diverVisit, visit.phase != .leaving, visit.asksAboutWeather else {
                return []
            }
            let id: AnalyticsEventId
            if case .diverWeatherTurnedOn = action { id = .diverWeatherTurnedOn } else { id = .diverWeatherDeclined }
            return [.track(.init(id: id, properties: Self.diverVisitProperties(visit, state: state)))]

        // The reader's answer to the buddy's rating request, guarded like the reducer. Whether
        // Apple then showed its dialog is never known, so it is not claimed.
        case .diverReviewAccepted:
            guard let visit = state.diverVisit, visit.phase != .leaving, visit.asksForReview else {
                return []
            }
            return [.track(.init(id: .diverReviewAccepted, properties: Self.diverVisitProperties(visit, state: state)))]

        // The reader's answer to a second tank's share offer, guarded like the reducer. "Share"
        // also reports `tank_completion_share_tapped` through the share it sends.
        case .diverShareTapped, .diverShareDeclined:
            guard let visit = state.diverVisit, visit.phase != .leaving, visit.asksAboutSharing else {
                return []
            }
            let id: AnalyticsEventId
            if case .diverShareTapped = action { id = .diverShareTapped } else { id = .diverShareDeclined }
            return [.track(.init(id: id, properties: Self.diverVisitProperties(visit, state: state)))]

        default:
            return []
        }
    }

    /// What both diving-buddy events carry: the visit's moment and the creature context the
    /// tank's view events share, so a visit joins the `tank_viewed` it happened on.
    static func diverVisitProperties(
        _ visit: DiverVisit,
        state: State
    ) -> [AnalyticsParameterId: AnalyticsValue] {
        var properties = state.creatureContext
        properties[.moment] = .string(visit.moment.rawValue)
        return properties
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

    enum CancelID: Hashable {
        case weather
        case weatherTimeout
        case weatherRetryMinimum

        /// The long-running thunder scheduler. Cancelled the moment
        /// `State.isThunderAudible` goes false - backgrounding, a tab switch,
        /// the sound toggle, Reduce Motion, or the tank completing - so a
        /// sleeping effect can never outlive the flash it was answering.
        case thunder
        /// The midnight refresh for the day-scoped chrome. Cancelled the moment
        /// `State.isDayClockRunning` goes false - a backgrounding, a tab switch, the
        /// tank completing - so no sleeping effect outlives the screen it was watching.
        case dayTick
        /// The steps bar's leg in flight. Cancelled when the travel halts because
        /// nobody can watch it, and replaced by each leg that follows it, so a leg's
        /// report can only ever arrive for the travel that set it off.
        case stepsBarTravel
        /// The read of today's walk in flight. Replaced by each read that follows it:
        /// every trigger asks the same question, and the newest answer is the one to keep.
        case dailyWalk
        /// The diving buddy rising into place. One visit at a time, so a new one replaces it.
        case diverArrival
        /// The diving buddy's stay and its ducking back down: one wait at a time, replaced by a
        /// tap's new line, and cancelled when a stage-up keeps the visit on screen.
        case diverDeparture
        /// A line held for Pixfin's voice: its limit, or the breath after the voice finished.
        case diverVoiceWait
        /// The diving buddy's quiet after the tour's hand-off curtain.
        case diverHandOffQuiet
        /// A talked-through tank's last line coming in, which "Start a new tank" waits for.
        case diverStartNewTankNudge
    }
}

// MARK: - State helpers

extension TankFeature.State {

    /// The growth stage the creature is drawn at: `displayedGrowthSegment` clamped to the
    /// species' ladder. What the scene's sprite shows and what the buddy names - so the
    /// two can never disagree, and neither can run ahead of the bar beneath them.
    var displayedStageIndex: Int {
        currentTank?.displayedStageIndex(forGrowthSegment: displayedGrowthSegment) ?? 0
    }

    /// The growth segments a drawn count has completed - the arithmetic progression runs
    /// on the live count, applied to the bar's. 0 with no tank.
    ///
    /// Truncating to a whole step is exact rather than a rounding: every count the bar is
    /// drawn at is one - a live count, or a stop, which is a line's whole step count.
    func growthSegment(atDrawnCount steps: Double) -> Int {
        guard let tank = currentTank else { return 0 }
        return heldGrowthSegment(ProgressionBudgets.stepsSegment(
            stepDelta: Int(steps),
            tankOrdinal: tank.tankOrdinal,
            segmentsPerBar: tank.growthSegmentsPerBar
        ))
    }

    /// `segment`, kept a line short of the last while the last stage-up is held for the
    /// completed screen (`completionStageUpHeld`).
    func heldGrowthSegment(_ segment: Int) -> Int {
        guard completionStageUpHeld, let tank = currentTank else { return segment }
        return min(segment, max(0, tank.growthSegmentsPerBar - 1))
    }

    /// The journey segments a drawn count has completed - the scenery's resolution rather
    /// than the creature's. 0 with no tank.
    func stepsSegment(atDrawnCount steps: Double) -> Int {
        guard let tank = currentTank else { return 0 }
        return ProgressionBudgets.stepsSegment(
            stepDelta: Int(steps),
            tankOrdinal: tank.tankOrdinal,
            segmentsPerBar: tank.stepsSegmentsPerBar
        )
    }

    /// Whether what the tank draws lags what its steps have bought: the bar away from the
    /// live count, or the creature or the scenery short of the bar.
    ///
    /// The second half is a travel cut off mid-leg. The bar is drawn at the leg's stop
    /// from the moment the leg sets off, so a halt leaves it there while the creature has
    /// not yet been shown the line it was travelling to - a return with nothing more
    /// walked still owes that line its stage-up.
    var drawnTankLags: Bool {
        let drawn = displayedStepDelta
        return drawn != Double(progression.creditedStepDelta)
            || displayedGrowthSegment != growthSegment(atDrawnCount: drawn)
            || displayedStepsSegment != stepsSegment(atDrawnCount: drawn)
    }

    /// Records a stage-up progression reported, owed until the bar reaches its line.
    ///
    /// Skipped when the creature is already drawn at or past that stage, where a
    /// transformation would reveal nothing: a delivery that reached the tank before the
    /// launch re-armed progression's crossing memory, say, reports stages the tank
    /// opened on.
    mutating func owe(_ advance: ProgressionFeature.CreatureStageAdvance) {
        guard
            advance.index > displayedStageIndex,
            !pendingStageAdvances.contains(where: { $0.index == advance.index })
        else { return }
        pendingStageAdvances.append(advance)
        pendingStageAdvances.sort { $0.index < $1.index }
    }

    /// Drops owed stage-ups the creature is already drawn at or past - left behind when
    /// the drawn tank snapped rather than travelled, so their lines were never reached.
    mutating func forgetShownStageAdvances() {
        let drawnStage = displayedStageIndex
        guard pendingStageAdvances.contains(where: { $0.index <= drawnStage }) else { return }
        pendingStageAdvances.removeAll { $0.index <= drawnStage }
    }

    /// Draws the tank exactly as its steps stand: the bar at the live count, the creature
    /// and the scenery at the segments that count completes.
    ///
    /// Writes only what differs, since the reconcile calls it after nearly every action.
    mutating func drawLiveTank() {
        let live = Double(progression.creditedStepDelta)
        if displayedStepDelta != live { displayedStepDelta = live }
        let growth = heldGrowthSegment(progression.computedGrowthSegment)
        if displayedGrowthSegment != growth { displayedGrowthSegment = growth }
        let scene = progression.computedStepsSegment
        if displayedStepsSegment != scene { displayedStepsSegment = scene }
        forgetShownStageAdvances()
    }

    /// Inserts today's `DayKey` into `@Shared(.daysActive)` if not already
    /// present. Called when a tank starts and on every step delivery to a
    /// tank, so the days-active counter counts the days somebody was walking
    /// toward a creature.
    ///
    /// Returns early rather than inserting into a set that already holds the
    /// day: step deliveries arrive many times a day, and every write to this
    /// slice is a save - and in a release build a CloudKit upload - that would
    /// change nothing.
    mutating func recordActivityToday(now: Date, calendar: Calendar = .current) {
        let key = DayKey(now, calendar: calendar)
        guard !daysActive.contains(key) else { return }
        $daysActive.withLock { _ = $0.insert(key) }
    }

    /// Public entry point for the parent (TankNavigationStack) to commit a new
    /// tank: a confirmed new-tank flow, or the creature a purchase hands back,
    /// chosen before paying, whose tank starts with no flow at all. Returns an
    /// effect that re-enters this feature via `.newTankConfirmed`, where the actual
    /// mutation runs with access to `@Dependency(\.date.now)` and `@Dependency(\.uuid)`.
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
    public mutating func presentMorph(species: Species, variants: [CreatureVariant]) {
        // No guard on an empty roster. The sheet's init is failable, so an empty
        // one arrives here as nil, which is already "do not present" - and
        // keeping the check would put the same invariant in two places.
        self.morphSheet = MorphFeature.State(
            species: species,
            variants: variants,
            entryPoint: .creatureNaming
        )
    }

    /// Public entry point for the parent to open the paywall on this feature
    /// Seats the hard paywall. The gate's policy lives one level up, in
    /// `TankNavigationStackFeature.State.evaluateHardGate` - this is only the
    /// presentation, kept here because the slot is Tank's (see `paywall`).
    public mutating func presentPaywall(
        entryPoint: PaywallEntryPoint,
        presentation: PaywallFeature.Presentation = .standard
    ) {
        self.paywall = PaywallFeature.State(
            entryPoint: entryPoint,
            presentation: presentation
        )
    }
}

extension TankFeature.State {

    /// Public entry point for the parent to push HealthKit steps-read access
    /// down from `HealthSyncFeature`, which owns the probe. Tank never resolves
    /// it itself - two probes could disagree, and the one the step observer
    /// actually armed on is the one that matters here.
    ///
    /// Always returns `.stepsAccessAnswered` first, so the checks made after every action
    /// (the diving buddy's owed hello, which waits for this answer) run on the answer itself.
    ///
    /// Also returns the connect prompt's impression when this answer is what turns the prompt
    /// on in front of someone - the case no `tank_viewed` can cover, because that event
    /// fires before the probe lands and so always reads the optimistic default. The parent
    /// has to run the effect; a caller that only sets up state (a test, a snapshot)
    /// discards it explicitly.
    ///
    /// A readable answer also reads today's walk, and at launch it is the first moment it
    /// can: nothing reads the walk on the optimistic default this answer replaces (see
    /// `hasStepsAccessAnswer`).
    ///
    /// An unreadable one clears the walk, so no surface - the tank, the widget, the watch -
    /// goes on drawing a walk that can no longer move. It is only ever a real denial: a read
    /// that could not open a locked store never arrives here as `false`, since HealthSync
    /// keeps the answer it last had, so a locked phone keeps its walk.
    public mutating func reduce(canReadSteps: Bool) -> Effect<TankFeature.Action> {
        let wasShowing = showsStepsConnectPrompt
        self.canReadSteps = canReadSteps
        self.hasStepsAccessAnswer = true
        if !canReadSteps, dailyWalk != nil {
            $dailyWalk.withLock { $0 = nil }
        }
        let walk: Effect<TankFeature.Action> = canReadSteps && phase == .active
            ? .send(.refreshDailyWalk)
            : .none
        // First, so the buddy's hello is asked for on the answer itself, whatever follows it.
        let answered: Effect<TankFeature.Action> = .send(.stepsAccessAnswered)
        guard !wasShowing, isStepsConnectPromptInFront else { return .concatenate(answered, walk) }
        return .concatenate(answered, .send(.stepsConnectPromptAppeared), walk)
    }

    /// Builds and seats a fresh `Tank` into `@Shared(.currentTank)`.
    /// Increments `lifetimeTanksStarted` so the next tank's ordinal is
    /// correct, then resets the per-tank step count so the steps bar reads 0
    /// on day 1. Records today's DayKey so a tank-creation counts as an active
    /// day even before its first step delivery lands.
    /// `journeyID`, `growthSegmentsPerBar` (= species's stage count − 1, one
    /// segment per stage transition), and `stepsSegmentsPerBar` (= journey's
    /// segment count) are captured immutably for the tank's life — see `Tank`
    /// field doc for the rationale on each.
    mutating func beginNewTank(
        species: Species,
        name: String,
        journeyID: String,
        growthSegmentsPerBar: Int,
        stepsSegmentsPerBar: Int,
        now: Date,
        tankID: UUID,
        variantID: String? = nil,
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
            growthSegmentsPerBar: growthSegmentsPerBar,
            stepsSegmentsPerBar: stepsSegmentsPerBar,
            companionName: name,
            decorPlacements: [],
            completedAt: nil,
            variantID: variantID
        )
        $lifetimeTanksStarted.withLock { $0 = nextOrdinal }
        // Each free tank is spent for good, a reinstall included.
        $firstTankStarted.withLock { $0 = true }
        if nextOrdinal >= 2 { $secondTankStarted.withLock { $0 = true } }
        // Whatever tank was waiting behind the paywall, this is the one that started.
        $newTankDraft.withLock { $0 = nil }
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
    @Environment(\.pixfinTankExternallyCovered) private var externallyCovered
    @Environment(\.pixfinHandOffCurtainUp) private var handOffCurtainUp

    /// Opens Pixfin's page in iOS Settings from the Health access guide.
    @Environment(\.openURL) private var openURL

    /// The iPhone Duo's hinge (`nil` on every other device) and the screen's size,
    /// which together decide how tall the weather sky is (`WeatherSkyMetrics`).
    @State private var hingePosture: DuoPosture?
    @State private var screenSize: CGSize = .zero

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
            // That teardown lands in the same frame the final step delivery sets
            // the stage transition, because the whole progression cascade is one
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
                    // Unreachable in the app: the Home tab's navigation root is
                    // the new-tank flow's theme step whenever there is no tank,
                    // so this view is only ever built with one. It draws nothing
                    // rather than being removed from the enum, because `phase` is
                    // also read by the analytics builder and by three `.active`
                    // guards, and a `nil`-phase rewrite of those buys nothing a
                    // comment does not.
                    Color.clear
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
        // The diving buddy's creature-tap demo, over the whole tank: it takes the diver off its
        // perch to the creature and brings it back.
        .overlayPreferenceValue(DiverTapDemoAnchorsKey.self) { anchors in
            TankDiverTapDemoHost(store: store, anchors: anchors)
        }
        .environment(\.weatherSkyMetrics, WeatherSkyMetrics.current(hinge: hingePosture, size: screenSize))
        .onHingePostureChange { hingePosture = $0 }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { screenSize = $0 }
        // Moved off the `Group` and onto the stack. It is an OPAQUE fill and the
        // phase content now sits ABOVE the scene layer, so left where it was it
        // would paint the system background straight over the water. Down here
        // it is the floor under everything, which is the only role it ever had:
        // it was reachable solely through the empty state, which is gone - the
        // tab shows the flow's theme step instead, and that draws its own water.
        .background(.background)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $store.showsForecast, onDismiss: { store.send(.forecastClosed) }) {
            if let forecast = store.loadedForecast {
                TankForecastSheet(forecast: forecast) { store.send(.forecastClosed) }
            }
        }
        // The hard paywall's cover is NOT here, and neither is the colour-morph
        // sheet. Both are presented by `TankNavigationStack`, over whichever root
        // the tab is showing, because this view is not mounted at all when there
        // is no tank - and a fresh install after onboarding, which is the gate's
        // single most important moment, has none, while the naming step's morph
        // row is reached from the theme-step root whenever nothing is running.
        // The state slots are still Tank's (`paywall`, `morphSheet`); only the
        // presentations moved.
        // The widget how-to, from the diving buddy's offer of it after the tour's hand-off:
        // Settings' sheet, on the places the reader picked on the tour's placement page.
        .sheet(item: $store.widgetGuide) { guide in
            WidgetGuideSheet(guide: guide)
        }
        // A memory for the creature's current stage, from the camera button on the water: the
        // replace question, the camera and the caption sheet hang off an invisible host.
        .background {
            if let memoryStore = store.scope(state: \.memory, action: \.memory.presented) {
                TankMemoryView(store: memoryStore)
            }
        }
        // The completed tank's Share, when the tank kept memories: their cards and the
        // portrait's, to pick one from.
        .sheet(item: $store.scope(state: \.sharePicker, action: \.sharePicker)) { pickerStore in
            CompletionShareView(store: pickerStore)
        }
        // How to turn on Steps in iOS Settings, from the connect prompt under the bar.
        .sheet(isPresented: $store.showsHealthAccessGuide) {
            HealthAccessGuideSheet {
                store.send(.healthAccessGuideGoToSettingsTapped)
                if let url = HealthAccessGuideSheet.settingsURL {
                    openURL(url)
                }
            }
        }
        .onChange(of: externallyCovered, initial: true) { _, value in
            store.send(.externalPresentationChanged(value))
        }
        .onChange(of: handOffCurtainUp, initial: true) { _, value in
            store.send(.handOffCurtainChanged(value))
        }
        .onChange(of: reduceMotion, initial: true) { _, new in
            store.send(.reduceMotionChanged(new))
        }
        .onChange(of: store.currentTank?.journeyID) { _, _ in
            store.send(.ambientAudioReevaluate)
        }
        .onChange(of: store.soundEnabled) { _, _ in
            // Sound is switched in Settings, which writes the same `.soundEnabled`
            // shared key. React to it so the loop starts/stops immediately, instead
            // of waiting for the next lifecycle event.
            store.send(.ambientAudioReevaluate)
        }
        .onAppear { store.send(.sceneVisibilityChanged(true)) }
        .onDisappear { store.send(.sceneVisibilityChanged(false)) }
        .onLoad { store.send(.onLoad) }
        .modifier(TankWeatherAppearance(forecast: store.loadedForecast,
                                           isVisible: store.isSceneVisible))
        .preference(key: TankSettledPreferenceKey.self, value: store.isSettledOnScreen)
    }
}

/// Night styling belongs to this screen, not the window that hosts the tabs.
private struct TankWeatherAppearance: ViewModifier {
    let forecast: TankForecast?
    let isVisible: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let isNight = forecast.map {
                $0.daylight(at: $0.previewDate ?? context.date) == .night
            } ?? false
            content
                .environment(\.pixfinTankIsNight, isNight)
                .environment(\.colorScheme, isNight ? .dark : colorScheme)
                // Local bar preferences follow the active navigation screen without
                // changing the window's traits during the tab selection animation.
                .toolbarColorScheme(isNight ? .dark : nil, for: .navigationBar, .tabBar)
                .toolbarBackground(.clear, for: .navigationBar)
                .toolbarBackground(isNight ? .visible : .automatic, for: .navigationBar)
                // The bar settings above never reach the status bar on this root
                // screen; the window's preference does, so the root takes it from here.
                .preference(key: TankNightPreferenceKey.self, value: isNight && isVisible)
        }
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
    @Environment(\.pixfinTankIsNight) private var isNight
    @Environment(\.weatherSkyMetrics) private var skyMetrics
    @State private var bubbleSound = SustainedSoundEffectPlayer(SoundEffectID.bubbleStream, loops: true)

    var body: some View {
        // The long press's bubble stream is the creature's sound, not the ambient soundscape,
        // so it plays with Ambient sounds off.
        let playsBubbleSound = store.canAnimateScene && store.simulation.isHoldingForBubbles
        GeometryReader { geometry in
            let inset: CGFloat = store.showsSky ? skyMetrics.waterTop : 0
            ZStack(alignment: .top) {
                ZStack {
                    TankBackgroundView(
                        keyframe: store.simulation.activeKeyframe,
                        reduceMotion: store.simulation.reduceMotion,
                        showsLightRays: !store.showsSky,
                        particleOpacity: isNight ? 0.45 : 1
                    )
                    .saturation(isNight ? 0.7 : 1)
                    .overlay {
                        if isNight {
                            // A cool wash over the journey's dark palette retains its
                            // biome color, with deeper water taking less light.
                            LinearGradient(
                                colors: [
                                    Color("Weather.Sky.NightTop", bundle: .sharedUI).opacity(0.18),
                                    Color("Weather.Sky.NightTop", bundle: .sharedUI).opacity(0.32),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .allowsHitTesting(false)
                        }
                    }
                    if let forecast = store.loadedForecast,
                       forecast.condition == .clear || forecast.condition == .partlyCloudy {
                        TimelineView(.periodic(from: .now, by: 60)) { context in
                            if forecast.daylight(at: forecast.previewDate ?? context.date) == .night {
                                WeatherMoonbeam(isPartlyCloudy: forecast.condition == .partlyCloudy)
                            } else {
                                WeatherSunRays()
                            }
                        }
                    }
                    if let forecast = store.loadedForecast,
                       WeatherPrecipitation.falls(forecast.condition) {
                        WeatherWaterPrecipitation(condition: forecast.condition,
                                                  reduceMotion: store.reduceMotion,
                                                  isActive: store.canAnimateScene)
                    }
                    // The weather storm's strikes light the water too. The storm
                    // journey's backdrop already draws them, so not twice there.
                    if store.showsWeatherLightning, !store.isStormJourney {
                        WeatherWaterLightning(reduceMotion: store.reduceMotion,
                                              isActive: store.canAnimateScene)
                    }
                    CreatureSimulationView(
                        store: store.scope(\.simulation, action: \.simulation)
                    )
                }
                .frame(width: geometry.size.width, height: max(0, geometry.size.height - inset))
                .clipped()
                .offset(y: inset)
                if store.showsSky {
                    let forecast = store.loadedForecast
                    // No forecast after a failed fetch: the band keeps its place and draws
                    // a neutral sky, so nothing below it moves.
                    WeatherSkyBand(forecast: forecast, reduceMotion: store.reduceMotion,
                                   isActive: store.canAnimateScene)
                        .frame(height: skyMetrics.bandHeight)
                        .overlay {
                            if forecast != nil {
                                // The readout remains the accessible forecast button above this layer.
                                Color.clear
                                    .contentShape(Rectangle())
                                    .onTapGesture { store.send(.forecastTapped) }
                                    .accessibilityHidden(true)
                            }
                        }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .onChange(of: playsBubbleSound, initial: true) { _, isPlaying in
            if isPlaying { bubbleSound.start() } else { bubbleSound.stop() }
        }
        .onDisappear { bubbleSound.stop() }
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

/// Stands the memory button under an iPhone Duo's status bar: a cluster in the top-right corner,
/// the time with a ring round the Wi-Fi fan, that the safe area does not clear. On a Duo the
/// tab bar is a column down the right-hand side, and the cluster stands over it; the button goes
/// in that column too, centred under the ring, so it neither stands in the cluster nor stands
/// out in the water beside it.
///
/// It only ever moves down: under the weather sky the button already stands in the water below
/// the waterline, and an open, upright Duo's readout stands under the ring there, so the button
/// keeps its depth and only lines up with the ring.
///
/// **Placed against the window, not the tank.** On a Duo the tank's own frame stops at the tab
/// bar's column (folded, 382 of the screen's 466 pt), which the cluster stands over, so neither
/// the Duo nor the ring can be told from it; the window, whose space `.global` is, is the screen.
///
/// Moved by an offset, not by layout, so the top chrome keeps its height and the creature's band
/// does not drop. The frame measured is the offset view's own layout frame, which the offset
/// does not move, so the two cannot chase each other.
private struct DuoStatusColumnPlacement: ViewModifier {

    /// The window's size: the screen, in the same space as `frame`.
    @State private var window: CGSize = .zero
    @State private var frame: CGRect = .zero

    /// The ring's centre, in from the screen's right edge: the same on both screens, either way
    /// up (measured off the Simulator's iPhone Duo, Xcode 27.1).
    static let ringInset: CGFloat = 47.5
    /// Room between the cluster's foot and the button.
    static let gap: CGFloat = 12

    /// Where the cluster ends, down from the screen's top. Open and upright the time stands
    /// beside the ring, which ends about 70 pt down; on its side the time stands over the ring,
    /// down to about 97 pt; folded, both stand under the front camera, down to about 151 pt.
    /// Folded on its side is unmeasured and takes the lowest of them, so the button is never
    /// in the cluster.
    static func clusterFoot(_ posture: DuoPosture, upright: Bool) -> CGFloat {
        switch (posture, upright) {
        case (.open, true):  70
        case (.open, false): 97
        case (.folded, _):   151
        }
    }

    /// Which of the Duo's screens this is, told by its size, which no other iPhone shares: 466 by
    /// 678 pt folded, 669 by 951 pt open, either way up. `nil` on every other device. Not read
    /// off the hinge (`onHingePostureChange`), which did not report the folded Duo here.
    static func posture(screen: CGSize) -> DuoPosture? {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return nil }
        let short = min(screen.width, screen.height), long = max(screen.width, screen.height)
        func matches(_ width: CGFloat, _ height: CGFloat) -> Bool {
            abs(short - width) < 1 && abs(long - height) < 1
        }
        if matches(466, 678) { return .folded }
        if matches(669, 951) { return .open }
        return nil
    }

    func body(content: Content) -> some View {
        // Measured OUTSIDE the offset: an offset moves its content's global frame but not its
        // own layout frame. Measured inside, each offset moved the frame it was worked out
        // from, the next pass undid it, and the two alternated for ever ("Geometry action is
        // cycling between duplicate values"), holding the first frame and the launch screen.
        content
            .offset(offset)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            // Re-read whenever the button's frame changes, which a turn of the device does.
            .background { WindowSizeReader(trigger: frame) { window = $0 } }
    }

    private var offset: CGSize {
        guard let posture = Self.posture(screen: window), frame.width > 0 else { return .zero }
        let upright = window.height > window.width
        let top = Self.clusterFoot(posture, upright: upright) + Self.gap
        return CGSize(
            width: window.width - Self.ringInset - frame.midX,
            height: max(0, top - frame.minY)
        )
    }
}

/// Reports the size of the window it is in: SwiftUI's geometry stops at the view's container,
/// which on an iPhone Duo is narrower than the screen. An invisible, untouchable UIKit view.
private struct WindowSizeReader: UIViewRepresentable {

    /// Anything whose change should read the window again.
    let trigger: CGRect
    let onChange: @MainActor (CGSize) -> Void

    func makeUIView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.isUserInteractionEnabled = false
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: ReaderView, context: Context) {
        view.onChange = onChange
        view.report()
    }

    final class ReaderView: UIView {
        var onChange: (@MainActor (CGSize) -> Void)?
        private var reported: CGSize?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }

        /// Reported on the next turn of the main queue, never during SwiftUI's own update.
        func report() {
            guard let size = window?.bounds.size, size != reported else { return }
            reported = size
            let onChange = onChange
            DispatchQueue.main.async { onChange?(size) }
        }
    }
}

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
        // (the steps bar) floats over it on Liquid Glass.
        // No ScrollView / GeometryReader — the layout is one fixed screen with
        // the water filling everything behind the floating controls.
        // `store.chromeNow` is read for two reasons at once. It is the observed
        // property that re-runs this body - and so re-reads the clock below - when the
        // reducer reports the day rolled over, which is the whole fix: nothing else
        // this body observes changes at midnight. And it is the value rendered, so the
        // day counter reads the reducer's clock rather than one of its own.
        //
        // The fallback is this view's own read, which is right before the first refresh:
        // SwiftUI built this body moments ago, so its clock is the fresher of the two.
        ActiveTankScreenContent(store: store, tank: tank, now: store.chromeNow ?? now) {
            // The real water and creature layer is mounted by `TankView`, below
            // this content, so it keeps one identity across the completion flip.
            // What the slot still has to do is stand in for the scene: greedy so
            // the chrome keeps its layout, and inert to touch.
            TankSceneSlot()
        }
    }
}

/// The active tank as a full-bleed scene with floating Liquid Glass chrome: the
/// scene is the background layer (edge to edge, under the status bar and behind
/// the floating tab bar); the steps bar floats over
/// it on glass, kept legible by soft top/bottom scrims.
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

    // The water band's two edges, in global points: the bottom of the top chrome (the
    // top of the water) and the top of the
    // steps bar's panel. `pushCreatureBand()` reports their
    // midpoint to the simulation, which subtracts it from the scene's own midY -
    // measured by the scene itself, not from here.
    @State private var topChromeBottomY: CGFloat = 0
    /// The steps panel's frame, in global points: where a wide tank's diving buddy line stands
    /// beside the creature (`TankDiverSideLine`).
    @State private var barsFrame: CGRect = .zero
    @State private var barsTopY: CGFloat = 0
    // How tall the weather sky is here: taller on an open, upright iPhone Duo.
    @Environment(\.weatherSkyMetrics) private var skyMetrics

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
            Group {
                if store.showsSky {
                    skyChrome
                } else {
                    floatingChrome
                }
            }
            // The active screen's XCUITest root anchor: a container element, so the id names
            // the chrome and never leaks onto the controls inside it.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AccessibilityID.Tank.root)
        }
        .modifier(CanvasFill(fixedHeight: minContentHeight))
        // The buddy starting to talk, or its visit ending (the line faded out), moves the
        // creature, and so does a new size while it is up at the top.
        .onChange(of: store.diverVisit?.phase) { _, _ in pushCreatureBand() }
        .onChange(of: store.simulation.creatureDisplayHeight) { _, _ in pushCreatureBand() }
        .onChange(of: store.simulation.creatureDisplayWidth) { _, _ in pushCreatureBand() }
    }

    /// Reports the visible water band so the creature can rest centred in it.
    ///
    /// The band runs from the top of the water to the top of the steps bar's panel. It sits above screen centre because
    /// the bottom cluster is tall, which is the whole reason an offset exists at all.
    ///
    /// The band is the water between the two blocks of chrome that span the screen, so
    /// every creature rests in the same place on every tank. (A morph button stood on its
    /// own row above the panel until 2026-11-22, inside the band rather than bounding it;
    /// the colour row in the creature's detail sheet replaced it.)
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
    ///
    /// **While the diving buddy talks, the creature rises to the top of the water**: the
    /// band shrinks to the creature's own height and a little swim room, just under the top
    /// of the water, and the creature glides there (the scene eases its rest point), then
    /// back only once the line has faded out entirely - the visit ending, not its line starting
    /// to go. Released at the start of the fade, the creature swam down while the words were
    /// still on screen, and the fading line, which follows it, slid down with it. The line then
    /// centres itself in the water left
    /// between the creature and the panel (`creatureRestingBottomY`), which follows the
    /// creature but never moves it, so the two cannot chase each other. Without a measured
    /// creature (or with too little water) the band stays the whole water.
    private func pushCreatureBand() {
        guard topChromeBottomY > 0, barsTopY > topChromeBottomY else { return }
        var top = topChromeBottomY + 12
        var bottom = barsTopY - 12
        let height = store.simulation.creatureDisplayHeight
        // Beside the creature on a wide tank, the line needs no room under it: the creature
        // stays where it rests.
        if store.diverVisit != nil, height > 0, diverSideLine == nil {
            // Without the weather sky the water reaches up to the status bar, and rising to
            // its top put the creature far higher than with the sky. It rises only as far as
            // the sky chrome's bottom edge would be (the readout's frame ends at the sky's
            // height, then the stack's 12 pt spacing), so it rests at one height either way.
            let waterTop = store.showsSky
                ? topChromeBottomY
                : max(topChromeBottomY, skyMetrics.skyHeight + 12)
            top = waterTop + Self.talkingCreatureTopInset
            bottom = min(bottom, top + height + Self.talkingCreatureSwimRoom)
        }
        guard bottom > top else { return }
        if store.showsSky {
            store.send(.simulation(.waterBandChanged(top: top, bottom: bottom)))
        } else {
            store.send(.simulation(.bandCenterChanged((top + bottom) / 2)))
        }
    }

    /// Where the diving buddy's line stands beside the creature on a wide tank, or nil to keep it
    /// beside the diver. The creature's resting centre is the whole water band's, which it keeps
    /// while the line stands beside it.
    private var diverSideLine: TankDiverSideLine? {
        let simulation = store.simulation
        return TankDiverSideLine.make(
            panel: barsFrame,
            creatureCentre: simulation.creatureRestingCenterX.flatMap { x in
                simulation.bandCenterY.map { CGPoint(x: x, y: $0) }
            },
            creatureWidth: simulation.creatureDisplayWidth
        )
    }

    /// The steps panel's middle, which the creature rests over: on a folded iPhone Duo the
    /// tab bar's column beside the panel puts it left of the screen's.
    private func pushPanelCenter(_ midX: CGFloat) {
        guard midX > 0, abs(midX - (store.simulation.panelCenterX ?? 0)) > 0.5 else { return }
        store.send(.simulation(.panelCenterXChanged(midX)))
    }

    /// While the buddy talks: the room between the top of the water and the creature's band,
    /// and the swim room the band gives on top of the creature's own height.
    static var talkingCreatureTopInset: CGFloat { 16 }
    static var talkingCreatureSwimRoom: CGFloat { 24 }

    /// The floating chrome respects the safe area so nothing collides with the
    /// status bar or the tab bar; the scene behind it does not. A greedy
    /// `Spacer` pins the top row to the top and the control cluster to the
    /// bottom, leaving the water visible between them.
    private var skyChrome: some View {
        GeometryReader { geometry in
            VStack(spacing: 12) {
                Group {
                    switch store.weatherSky {
                    case let .loaded(forecast):
                        WeatherReadout(forecast: forecast) { store.send(.forecastTapped) }
                    case let .unavailable(updating):
                        WeatherUnavailableReadout(updating: updating) { store.send(.weatherRetryTapped) }
                    case .none:
                        EmptyView()
                    }
                }
                .padding(.leading, 100)
                .padding(.bottom, 12)
                .frame(height: max(0, skyMetrics.skyHeight - geometry.safeAreaInsets.top - 8), alignment: .bottomTrailing)
                .offset(y: -14)
                VStack(spacing: 12) {
                    topChromeSlot
                }
                .onGeometryChange(for: CGFloat.self) {
                    $0.frame(in: .global).maxY
                } action: { topChromeBottomY = $0; pushCreatureBand() }
                Spacer(minLength: 8)
                bars
                    .onGeometryChange(for: CGRect.self) {
                        $0.frame(in: .global)
                    } action: { barsTopY = $0.minY; barsFrame = $0; pushCreatureBand(); pushPanelCenter($0.midX) }
                    .modifier(StepsPanelYield(hidden: store.diverHidesStepsPanel && diverSideLine == nil))
                    // The diving buddy peeks over the panel.
                    .overlay(alignment: .top) {
                        TankDiverVisitAnchor(store: store, sideLine: diverSideLine)
                    }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    private var floatingChrome: some View {
        VStack(spacing: 12) {
            VStack(spacing: 12) {
                // At the top of the water, nowhere near the steps bar, whose panel is the
                // tank's own business.
                topChromeSlot
            }
            // The top chrome's bottom edge (global) = the top of the creature's band. The
            // banner's, while it is up, so the creature rests in the water under it rather than
            // behind it.
            .onGeometryChange(for: CGFloat.self) {
                $0.frame(in: .global).maxY
            } action: { topChromeBottomY = $0; pushCreatureBand() }
            Spacer(minLength: 8)
            // The bar panel's top edge (global) = the bottom of the creature's band.
            bars
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .global)
                } action: { barsTopY = $0.minY; barsFrame = $0; pushCreatureBand(); pushPanelCenter($0.midX) }
                .modifier(StepsPanelYield(hidden: store.diverHidesStepsPanel && diverSideLine == nil))
                // The diving buddy peeks over the panel.
                .overlay(alignment: .top) {
                    TankDiverVisitAnchor(store: store, sideLine: diverSideLine)
                }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 20)
    }

    /// The top chrome: the memory button, top right, over the water. Under the weather sky it
    /// sits in the water just under the waterline, below the readout and its Apple Weather mark,
    /// which keep the sky's right-hand corner; without the sky it is the first thing in the safe
    /// area. The creature's band starts under it, so the creature never swims behind it.
    ///
    /// It fades out whenever the steps panel does for the buddy's buttons, and keeps its place
    /// while it is faded, so nothing moves. On a wide tank whose buddy line stands beside the
    /// creature the panel stays, and so does the button: the line is at the leading side.
    private var topChromeSlot: some View {
        HStack {
            Spacer(minLength: 0)
            if store.showsMemoryButton {
                TankMemoryButton { store.send(.memoryButtonTapped) }
                    // What the creature-tap demo's diver swims up to and taps: inside the Duo's
                    // offset, so the anchor follows the button to where it is drawn.
                    .anchorPreference(key: DiverTapDemoAnchorsKey.self, value: .bounds) {
                        DiverTapDemoAnchors(camera: $0)
                    }
                    .modifier(StepsPanelYield(hidden: store.memoryButtonYields && diverSideLine == nil))
                    .modifier(DuoStatusColumnPlacement())
            }
        }
    }

    private var bars: some View {
        // The bar is bottom chrome (white text over the always-dark bottom), but
        // the empty-segment TRACK needs the scene classification so it goes light
        // over the dark scenes / Dark mode and dark over a bright scene in Light
        // mode — the bar isn't under the scene backdrop env (that would wrongly
        // darken its text), so the flag is passed explicitly.
        let backdropIsBright = SceneOverlay.isBrightInLightMode(journeyID: tank.journeyID)
        return VStack(spacing: 14) {
            AnimatedStepsBarView(
                // The travelling count, not the live one. They are the same number
                // except for the second or two after a delivery, which is exactly the
                // window this screen exists to make visible - and the credited value is
                // what it travels toward, so the fill and its stage-ups stop at the budget.
                steps: store.displayedStepDelta,
                stepBudget: ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal),
                // Once the bar is full the label prints every step actually walked, past
                // the budget too: a long last-day walk or a return after weeks away reads
                // "200,000 / 40,000" (2026-11-25; it used to stop at the budget). Shown
                // only, like every step number.
                actualSteps: store.progression.stepDelta,
                // The creature's growth segments - one per stage transition - so
                // every segment walked is a stage the creature visibly reaches.
                // The journey's own count still paces the scene behind it.
                segmentsPerBar: tank.growthSegmentsPerBar,
                backdropIsBright: backdropIsBright
            )
            // Set here rather than inside the bar, which lives in SharedUI because
            // onboarding's meet page draws it too - that copy is not the tank's.
            .accessibilityIdentifier(AccessibilityID.Tank.stepsBar)
            // Directly under the bar it explains, inside the same glass panel -
            // the pinned `0 / N` is the thing that needs the sentence, so the
            // sentence belongs against it rather than somewhere else on screen.
            if store.showsStepsConnectPrompt {
                StepsAccessNoticeView(forcedIsPad: forcedIsPad) {
                    store.send(.connectAppleHealthTapped)
                }
            } else if let walk = store.dailyWalk, walk.day == DayKey(now) {
                // Today's walk, in the place the connect prompt takes when there is no
                // access - the two never show together, since a walk cannot be read
                // without the access the prompt asks for. Only on the day it was read for:
                // a screen held open past midnight shows nothing until the new day's read
                // lands, rather than yesterday's numbers as today's.
                DailyWalkView(
                    walk: walk,
                    backdropIsBright: backdropIsBright
                )
                .accessibilityIdentifier(AccessibilityID.Tank.dailyWalk)
            }
        }
        .padding(16)
        // Clear Liquid Glass panel (iOS 26, high transparency) — a translucent
        // backing that still lets the water + bubbles read through it, matching
        // the pills' glass. Non-interactive (display only), so no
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

    /// The floating celebration chrome — the header pinned to the top, the
    /// actions to the bottom, the water (and swimming creature) visible
    /// between. Respects the safe area so nothing collides with the status bar
    /// or the tab bar.
    private var floatingChrome: some View {
        VStack(spacing: 16) {
            // Only the TOP chrome adapts to the scene (dark text over a bright
            // scene in Light mode); the bottom CTA row stays white,
            // because the water gradient's bottom stop is dark on EVERY journey.
            header
                .sceneOverlayBackdrop(journeyID: tank.journeyID)
            Spacer(minLength: 8)
            VStack(spacing: 16) {
                // The days it took and the steps walked are the diving buddy's to say (its
                // completed visit), not a card of their own.
                actions
                    // On a first or second tank, held back while the buddy talks it through, and faded in
                    // once its line pointing at it has come in whole.
                    .modifier(StepsPanelYield(hidden: store.holdsStartNewTankForDiver))
            }
            // Faded for the buddy's share offer on a second tank, whose line and buttons take
            // this room, as the steps panel fades for an offer on a running tank.
            .modifier(StepsPanelYield(hidden: store.diverHidesStepsPanel))
            // The diving buddy peeks over the Share and "Start a new tank" row, cheering, and
            // stays - over the banner instead while one is up, so it never covers it.
            .overlay(alignment: .top) {
                TankDiverVisitAnchor(store: store)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 30)
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text("Tank.Completion.Hero", bundle: .sharedUI)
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
            Button {
                store.send(.simulation(.creatureNameTapped))
            } label: {
                Text(verbatim: tank.companionName)
                    .font(.title2.weight(.semibold))
                    .sceneOverlayForegroundStyle()
                    // Fit long names above the stats and CTA on this non-scrolling screen.
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Tank.CreatureName.Hint", bundle: .module))
            .accessibilityIdentifier(AccessibilityID.Tank.creatureName)
            // Shared with the paywall showcase's drawing of this screen.
            tank.companionSpecies.maturedLineText
                .font(.subheadline)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(AccessibilityID.Tank.completedSubtitle)
        }
        // Spring entrance on appearance. `scaleEffect`/`offset`/`opacity`
        // are render transforms — the header keeps its layout slot, so the
        // scene card below never jumps. Static (fully in place) under
        // Reduce Motion.
        .scaleEffect(store.reduceMotion ? 1 : (headerIn ? 1 : 0.9))
        .opacity(store.reduceMotion ? 1 : (headerIn ? 1 : 0))
        .offset(y: store.reduceMotion ? 0 : (headerIn ? 0 : 10))
    }

    /// Share beside "Start a new tank": a glass circle carrying the share glyph, then the
    /// accent-tinted CTA taking the rest of the row. Share is the trophy's portrait
    /// (`.shareCompletionTapped`); it is not a forward control, so it carries no tint.
    ///
    /// Not on a first or second tank (`diverTalkedThroughTankOrdinals`): the diving buddy talks
    /// those through, a second one with an offer to share it on buttons of its own, and "Start a
    /// new tank" takes the whole row.
    private var actions: some View {
        HStack(spacing: 12) {
            if !TankFeature.diverTalkedThroughTankOrdinals.contains(tank.tankOrdinal) {
                Button {
                    store.send(.shareCompletionTapped)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .accessibilityHidden(true)
                }
                .glassButtonStyle()
                .frame(width: 56)
                .accessibilityLabel(Text("Tank.Completion.CTA.Share", bundle: .module))
                .accessibilityIdentifier(AccessibilityID.Tank.shareCompletion)
            }
            // The reusable translucent glass CTA (this button is its reference
            // shape). Same clear-glass capsule + white label, now shared with
            // onboarding and any other over-water screen.
            Button {
                store.send(.startNewTankTapped)
            } label: {
                Text("Tank.Completion.CTA.StartNew", bundle: .sharedUI)
            }
            // Accent-tinted, like every other control that moves a screen forward. A clear
            // capsule takes its colour from what is behind it, and behind this is the
            // water - so the one control moving the screen forward ended up with no
            // colour of its own.
            .glassButtonStyle(tint: .accentColor)
            .accessibilityIdentifier(AccessibilityID.Tank.startNewTank)
        }
    }
}

