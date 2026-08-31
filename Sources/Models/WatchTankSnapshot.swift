import Foundation

/// Immutable projection of the phone's gameplay state, shipped to the watch
/// over `WatchSyncService` (WCSession).
///
/// App Group containers do **not** cross the watch ⇄ phone device boundary, so
/// the phone — the source of truth — pushes this snapshot and the watch (and
/// its complication) render from it. The snapshot embeds the active `Tank`
/// rather than pre-flattened display values: the watch derives bar segments,
/// growth stage, and the creature sprite from it via `ProgressionBudgets`,
/// reusing the *exact* phone-side logic so the two surfaces can never drift.
/// The few values not derivable from `Tank` alone — the lifetime counters,
/// today's count, and the day number — ride along.
public struct WatchTankSnapshot: Equatable, Codable, Sendable {

    /// The active in-progress tank, or `nil` when the user has no tank yet
    /// (fresh install, or between completing one and starting the next).
    public var tank: Tank?

    /// Latest cumulative HealthKit step count. The watch computes the per-tank
    /// steps-bar delta as `currentLifetimeSteps - tank.tankStartStepsSnapshot`,
    /// mirroring `TankFeature`.
    public var currentLifetimeSteps: Int

    /// Per-tank water-log count *credited toward progression* - logs recorded
    /// at or after the active tank's `startedAt`, capped at the tank's
    /// `dailyWaterLogCap` per calendar day. Computed phone-side from the
    /// lifetime hydration log (which doesn't cross the device boundary), so the
    /// watch and widget derive the water bar + creature stage from it via
    /// `ProgressionBudgets`, exactly as the phone does. The steps side rides
    /// along the same way via `currentLifetimeSteps`.
    ///
    /// Credited rather than raw because every consumer of it is a progression
    /// surface: the wrist's water ring, the widget's bar, and the growth stage
    /// both of them resolve. `todayWaterCount` below is the uncapped one - it
    /// reports what the user logged today, which is a different question.
    public var tankWaterLogCount: Int

    /// Count of water logs recorded today, uncapped - drives the watch's water
    /// page "today" readout (the bar comes from `tankWaterLogCount`). Counts
    /// every log, including any past the day's progression cap: the readout is
    /// a report of what the user did, and the wrist's optimistic bump on a tap
    /// is correct against it for the same reason.
    public var todayWaterCount: Int

    /// 1-based day counter for the active tank (`0` when there's no tank),
    /// computed phone-side so the watch glance needn't read the clock.
    public var dayNumber: Int

    /// Lifetime count of matured creatures (== completed tanks).
    public var creaturesRaised: Int

    /// Number of distinct active days — the "Days active" pill.
    public var daysActive: Int

    /// When the phone built this snapshot. Lets the watch keep the newer of two
    /// deliveries and decide whether to supersede its optimistic state.
    public var generatedAt: Date

    public init(
        tank: Tank?,
        currentLifetimeSteps: Int,
        tankWaterLogCount: Int,
        todayWaterCount: Int,
        dayNumber: Int,
        creaturesRaised: Int,
        daysActive: Int,
        generatedAt: Date
    ) {
        self.tank = tank
        self.currentLifetimeSteps = currentLifetimeSteps
        self.tankWaterLogCount = tankWaterLogCount
        self.todayWaterCount = todayWaterCount
        self.dayNumber = dayNumber
        self.creaturesRaised = creaturesRaised
        self.daysActive = daysActive
        self.generatedAt = generatedAt
    }

    /// Builds a snapshot, deriving the one field that needs the clock-and-tank
    /// together: the 1-based `dayNumber` (calendar-day math so it rolls at local
    /// midnight, not on a 24h boundary; `0` when there's no tank). The water
    /// counts are passed in precomputed — the phone derives them from the
    /// lifetime hydration log, while the widget (which only has the cached
    /// snapshot, not the log) carries `tankWaterLogCount` forward and resets
    /// `todayWaterCount` to 0 for a future day. Lifetime counters
    /// (`creaturesRaised`, `daysActive`) pass through verbatim.
    ///
    /// Shared by the phone's `WatchSyncFeature` (phone → watch push) and the
    /// iOS home-screen widget's timeline provider, so both surfaces compute the
    /// day counter identically.
    public static func make(
        tank: Tank?,
        currentLifetimeSteps: Int,
        tankWaterLogCount: Int,
        todayWaterCount: Int,
        creaturesRaised: Int,
        daysActive: Int,
        now: Date,
        calendar: Calendar = .current
    ) -> WatchTankSnapshot {
        let dayNumber: Int = tank.map { tank in
            let elapsed = calendar.dateComponents(
                [.day],
                from: calendar.startOfDay(for: tank.startedAt),
                to: calendar.startOfDay(for: now)
            ).day ?? 0
            return max(1, elapsed + 1)
        } ?? 0
        return WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: currentLifetimeSteps,
            tankWaterLogCount: tankWaterLogCount,
            todayWaterCount: todayWaterCount,
            dayNumber: dayNumber,
            creaturesRaised: creaturesRaised,
            daysActive: daysActive,
            generatedAt: now
        )
    }

    /// The "no data yet" snapshot — what the watch shows before its first
    /// delivery from the phone.
    public static let empty = WatchTankSnapshot(
        tank: nil,
        currentLifetimeSteps: 0,
        tankWaterLogCount: 0,
        todayWaterCount: 0,
        dayNumber: 0,
        creaturesRaised: 0,
        daysActive: 0,
        generatedAt: .distantPast
    )

    public var hasActiveTank: Bool { tank != nil }

    /// Whether the wrist can log water right now. Mirrors the phone's quick-add
    /// guard (an active, *incomplete* tank): with no tank — or a completed one
    /// not yet replaced — the phone drops the log, so the watch must neither
    /// offer the action nor optimistically count it.
    public var canLogWater: Bool {
        guard let tank else { return false }
        return !tank.isCompleted
    }
}
