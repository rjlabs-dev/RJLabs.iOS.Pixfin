import Foundation
import Models

/// Pure-rules namespace for the metric → growth math.
///
/// These functions are deterministic and side-effect-free; ProgressionFeature
/// composes them into reducer state, but TankFeature, WidgetFeature, and any
/// future progress-bar surface can call them directly to render values
/// without going through a reducer round-trip.
///
/// **Per-tank segment counts.** The water and steps bars no longer share a
/// global `segmentsPerBar` constant. Each tank carries its own
/// `waterSegmentsPerBar` (= the species's growth-stage count) and
/// `stepsSegmentsPerBar` (= the journey's segment count). The functions
/// here take those counts as parameters; nothing in this namespace assumes
/// a fixed bar density. The `defaultSegmentsPerBar` constant below is
/// retained as a *fallback default* for legacy call sites and for tests
/// that haven't been migrated to a per-tank-shape — no production tank
/// path should rely on it once `TankFeature` is wired through.
public enum ProgressionBudgets {

    /// Backwards-compatibility default for call sites that haven't yet been
    /// updated to pass per-tank segment counts. Production tanks created
    /// via `TankFeature.beginNewTank` snapshot the species's stage count
    /// and the journey's segment count into the tank itself, so this
    /// fallback only fires for legacy fixtures.
    public static let defaultSegmentsPerBar = 5

    // MARK: - Budgets per tank ordinal

    /// First tank is intentionally easier so the user reaches their first
    /// "tank complete" celebration around day 5 at target pace; second steps
    /// up; third+ settles into the steady-state 10-day pacing. Ordinal-based
    /// (not per-species, not per-journey) — the *total* effort to complete a
    /// tank is the same regardless of which species/journey the user picked;
    /// only the segment density (granularity of feedback) varies.
    public static func stepsBudget(forTankOrdinal n: Int) -> Int {
        switch n {
        case 1:  return 40_000
        case 2:  return 50_000
        default: return 60_000
        }
    }

    /// Mirrors the steps ramp on the manual-log side: 15 logs to fill the
    /// first tank's water bar (5 days at 3 logs/day target pace), 23 for the
    /// second, 30 for the third+. Same ordinal-based reasoning as
    /// `stepsBudget` — total logs to fill the bar are species-agnostic;
    /// a 7-stage species just spreads those logs across more visual
    /// thresholds.
    public static func waterLogsBudget(forTankOrdinal n: Int) -> Int {
        switch n {
        case 1:  return 15
        case 2:  return 23
        default: return 30
        }
    }

    // MARK: - Daily water cap

    /// How many water logs in one calendar day count toward a tank's
    /// progression. Snapshotted onto every new `Tank` as `dailyWaterLogCap`;
    /// tanks created before the cap shipped carry `nil` and stay uncapped.
    ///
    /// Four, not five, and not three. The `waterLogsBudget` ramp above encodes
    /// "three a day" (15 logs over ~5 days, 30 over ~10), so four leaves a real
    /// drinker headroom while keeping water the gentle pacing gate. Five would
    /// push the step pace needed to avoid an early-maturing creature from
    /// 8,000/day to 10,000/day, and most people walk 4,000-5,000.
    ///
    /// The cap exists to spread the creature's growth across the tank's life -
    /// the daily reason to open the app. It is not an anti-cheat measure and
    /// must never read as one: a log past it still persists, still mirrors to
    /// HealthKit, still counts on the "Today" pill, and still shows in Stats and
    /// personal bests. Only the water bar and the creature's stage stop
    /// advancing.
    public static let defaultDailyWaterLogCap = 4

    /// Water logs credited toward the tank that began at `start` - the number
    /// the water bar renders and the creature's growth stage derives from.
    ///
    /// At most `dailyCap` logs count per calendar day, in the user's own
    /// timezone (`DayKey` off the supplied calendar). A hard cap: no rollover,
    /// no banking, so missing a day does not grant eight the next one.
    /// `dailyCap == nil` is uncapped and returns the raw count.
    ///
    /// **Two** bounds, and the second one is not the daily cap. The result is
    /// also clamped to `waterLogsBudget(forTankOrdinal:)`, because nothing stops
    /// a user logging past a full water bar: every logging path guards only on
    /// `!tank.isCompleted`, and completion is AND-gated on steps, so the
    /// documented "creature mature, water bar full, steps partial" state accepts
    /// logs indefinitely. Unclamped, the bar's own readout runs past its
    /// denominator - "18 / 15" over a bar that is visibly full. Every *fill*
    /// already clamped (`waterSegment`, `waterFraction`, the segment renderer);
    /// clamping the count is what makes the printed numbers agree with them, at
    /// every render site at once rather than one label at a time.
    ///
    /// Clamping here cannot walk progress backwards: `waterSegment` floors at
    /// `segments` for any count at or above the budget, so a clamped and an
    /// unclamped count resolve to the same terminal segment and the same stage.
    ///
    /// The raw count is still the honest report of what the user did, which is
    /// why `GalleryRecord.totalWaterLogs` and the `water_log_count` analytics
    /// property keep reading it - those report a habit and are bounded by
    /// neither rule. This is the *progression* count, and the two deliberately
    /// disagree once anyone logs a fifth glass in a day or a log past a full bar.
    public static func creditedWaterLogCount(
        hydrationLog: [HydrationEntry],
        since start: Date,
        dailyCap: Int?,
        tankOrdinal: Int,
        calendar: Calendar = .current
    ) -> Int {
        let budget = waterLogsBudget(forTankOrdinal: tankOrdinal)
        let inTank = hydrationLog.lazy.filter { $0.loggedAt >= start }
        guard let dailyCap, dailyCap > 0 else { return min(inTank.count, budget) }
        var perDay: [DayKey: Int] = [:]
        for entry in inTank {
            perDay[DayKey(entry.loggedAt, calendar: calendar), default: 0] += 1
        }
        return min(perDay.values.reduce(0) { $0 + min($1, dailyCap) }, budget)
    }

    /// Where one day stands against a capped tank's daily water allowance.
    ///
    /// A named type rather than a tuple because two unrelated callers read it
    /// and one of them is a test assertion: the notice under the water bar
    /// wants `isReached`, and the `water_logged` analytics payload wants
    /// `countedTowardTank`.
    public struct DailyWaterCapState: Hashable, Sendable {

        /// Logs this tank recorded on this calendar day, uncapped. Can exceed
        /// `cap` - that is precisely the case the notice exists for.
        public let loggedToday: Int
        /// `min(loggedToday, cap)` - how many of them advanced the tank.
        public let credited: Int
        /// The tank's snapshotted allowance.
        public let cap: Int

        public init(loggedToday: Int, credited: Int, cap: Int) {
            self.loggedToday = loggedToday
            self.credited = credited
            self.cap = cap
        }

        /// Whether the day's allowance is spent. True on the log that *reaches*
        /// the cap, not only past it, so the notice appears as an achievement
        /// ("today's water is in") rather than as a correction after a log that
        /// went nowhere.
        public var isReached: Bool { loggedToday >= cap }

        /// Whether the most recent of `loggedToday` advanced the tank. A log is
        /// always the latest of its day, so its position in the day *is* the
        /// day's count - the fourth counts, the fifth does not.
        public var countedTowardTank: Bool { loggedToday <= cap }
    }

    /// Where today stands against the daily allowance of the tank that began at
    /// `start`.
    ///
    /// Returns `nil` when the tank is uncapped, which is the same answer as
    /// "there is nothing to say here": a pre-cap tank has no day allowance to
    /// be done with, and every log it takes counts.
    public static func todayWaterCapState(
        hydrationLog: [HydrationEntry],
        since start: Date,
        dailyCap: Int?,
        now: Date,
        calendar: Calendar = .current
    ) -> DailyWaterCapState? {
        guard let dailyCap, dailyCap > 0 else { return nil }
        // Both filters, not just the day one: a tank started at 10am today does
        // not own the glass its owner drank at 8am.
        let today = hydrationLog.lazy.filter {
            $0.loggedAt >= start && calendar.isDate($0.loggedAt, inSameDayAs: now)
        }.count
        return DailyWaterCapState(
            loggedToday: today,
            credited: min(today, dailyCap),
            cap: dailyCap
        )
    }

    // MARK: - Segment derivation

    /// Number of `1/segmentsPerBar` thresholds the water bar has crossed
    /// for the given log count, in `0...segmentsPerBar`. Callers pass the
    /// *credited* count (`creditedWaterLogCount`), never the raw one - the
    /// daily cap is a progression rule, so it belongs on every input to the
    /// growth math. Integer division
    /// lands at canonical thresholds — for tank #1 with budget=15 and
    /// `segmentsPerBar=5` this gives 3/6/9/12/15 logs per segment; with
    /// `segmentsPerBar=7` it gives 2.14/4.28/… (floored).
    public static func waterSegment(
        logCount: Int,
        tankOrdinal: Int,
        segmentsPerBar: Int
    ) -> Int {
        let segments = max(1, segmentsPerBar)
        let budget = waterLogsBudget(forTankOrdinal: tankOrdinal)
        guard budget > 0, logCount > 0 else { return 0 }
        let raw = (logCount * segments) / budget
        return min(raw, segments)
    }

    /// Per-tank step delta *credited toward progression* - the raw delta bounded
    /// to `stepsBudget(forTankOrdinal:)`, and floored at zero.
    ///
    /// The steps analogue of `creditedWaterLogCount`, carrying one of that
    /// function's two bounds rather than both: steps have no daily cap, only the
    /// budget. It exists for the same reason, and the steps side needs it more
    /// often than water does - at target pace the steps bar fills *first* (40k
    /// over 4 days against water's 15 logs over 5), so a tank spends its last
    /// stretch walked-out and waiting on water, and an imported HealthKit
    /// history overruns the budget on day one. Unbounded, the bar's own readout
    /// runs past its denominator: "48,000 / 40,000" over a full bar.
    ///
    /// Clamping cannot move progression, and doesn't need to: `stepsSegment` and
    /// `stepsFraction` below already clamp their own output, so a raw and a
    /// credited delta resolve to the same segment and the same fill. This is
    /// purely what makes the *printed* numbers agree with them.
    ///
    /// The raw delta never leaves the device. It used to ride
    /// `progression_steps_bar_filled` as `step_delta`, which put a HealthKit-
    /// derived measurement in front of a third-party processor: forbidden by
    /// Apple's HealthKit terms, special category under GDPR Article 9, and
    /// against this app's own stated position. Analytics reports steps only as
    /// a bucketed segment index (`steps_segment` on `tank_viewed`), which is
    /// app state rather than a measurement of the user.
    public static func creditedStepDelta(stepDelta: Int, tankOrdinal: Int) -> Int {
        min(max(0, stepDelta), stepsBudget(forTankOrdinal: tankOrdinal))
    }

    /// Number of `1/segmentsPerBar` thresholds the steps bar has crossed for
    /// the given per-tank step delta (lifetime steps minus the tank's start
    /// snapshot), in `0...segmentsPerBar`. Clamped on both ends so an
    /// imported HealthKit history can't overflow and a (theoretically)
    /// negative delta can't underflow.
    public static func stepsSegment(
        stepDelta: Int,
        tankOrdinal: Int,
        segmentsPerBar: Int
    ) -> Int {
        let segments = max(1, segmentsPerBar)
        let budget = stepsBudget(forTankOrdinal: tankOrdinal)
        guard budget > 0 else { return 0 }
        let nonNegative = max(0, stepDelta)
        let raw = (nonNegative * segments) / budget
        return min(raw, segments)
    }

    // MARK: - Continuous progress

    /// Water progress across the *whole* bar as a `0...1` fraction — the
    /// un-quantized companion to `waterSegment`. Segment crossings are the
    /// milestone events (they advance the creature's stage), but the bar
    /// itself renders from this so every single log moves something visibly:
    /// 2 of 30 logs shows a sliver inside the first segment rather than an
    /// untouched bar. `floor(fraction * segmentsPerBar)` reproduces
    /// `waterSegment` exactly, so the two never disagree.
    public static func waterFraction(logCount: Int, tankOrdinal: Int) -> Double {
        let budget = waterLogsBudget(forTankOrdinal: tankOrdinal)
        guard budget > 0 else { return 0 }
        return min(1, max(0, Double(logCount) / Double(budget)))
    }

    /// Steps progress across the whole bar as a `0...1` fraction — the
    /// un-quantized companion to `stepsSegment`, on the same rationale as
    /// `waterFraction`. Clamped on both ends so an imported HealthKit history
    /// can't overflow and a negative delta can't underflow.
    public static func stepsFraction(stepDelta: Int, tankOrdinal: Int) -> Double {
        let budget = stepsBudget(forTankOrdinal: tankOrdinal)
        guard budget > 0 else { return 0 }
        return min(1, max(0, Double(stepDelta) / Double(budget)))
    }

    // MARK: - Stage derivation

    /// Maps a water-bar segment count to the growth stage the species is
    /// currently at. Segments and growth stages are 1:1 — the water bar IS
    /// the growth bar — so `species.growthStages[segment]` (clamped) is the
    /// answer. Convenience function lives here so callers don't need to
    /// import `Models` just to do the clamp themselves.
    public static func growthStage(
        forWaterSegment segment: Int,
        species: Species
    ) -> GrowthStage {
        species.growthStage(forWaterSegment: segment)
    }

    /// Index into the species's `growthStages` array for the current water
    /// segment, clamped to `[0, stageCount-1]`. Used by ProgressionFeature
    /// to track stage transitions: a "stage advance" happens whenever this
    /// index increases.
    public static func growthStageIndex(
        forWaterSegment segment: Int,
        species: Species
    ) -> Int {
        let count = max(1, species.growthStages.count)
        return max(0, min(count - 1, segment))
    }
}
