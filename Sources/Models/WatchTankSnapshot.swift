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

    /// Count of water logs recorded today — drives the watch's water page
    /// "today" readout (the bar itself comes from `tank.waterLogs`).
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
        todayWaterCount: Int,
        dayNumber: Int,
        creaturesRaised: Int,
        daysActive: Int,
        generatedAt: Date
    ) {
        self.tank = tank
        self.currentLifetimeSteps = currentLifetimeSteps
        self.todayWaterCount = todayWaterCount
        self.dayNumber = dayNumber
        self.creaturesRaised = creaturesRaised
        self.daysActive = daysActive
        self.generatedAt = generatedAt
    }

    /// Builds a snapshot from the raw gameplay slices, deriving the two
    /// fields that need the clock: `todayWaterCount` (the active tank's logs
    /// dated to `now`) and the 1-based `dayNumber` (calendar-day math so it
    /// rolls at local midnight, not on a 24h boundary; `0` when there's no
    /// tank). The caller passes lifetime counters and the lifetime-counter
    /// counts (`creaturesRaised`, `daysActive`) verbatim.
    ///
    /// Shared by the phone's `WatchSyncFeature` (phone → watch push) and the
    /// iOS home-screen widget's timeline provider, so both surfaces compute
    /// the day counter and today's count identically.
    public static func make(
        tank: Tank?,
        currentLifetimeSteps: Int,
        creaturesRaised: Int,
        daysActive: Int,
        now: Date,
        calendar: Calendar = .current
    ) -> WatchTankSnapshot {
        let todayWaterCount = tank?.waterLogs.filter {
            calendar.isDate($0.loggedAt, inSameDayAs: now)
        }.count ?? 0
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
