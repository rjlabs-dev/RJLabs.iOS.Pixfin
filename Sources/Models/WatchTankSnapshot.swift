import Foundation

/// Immutable projection of the phone's gameplay state, shipped to the watch
/// over `WatchSyncService` (WCSession).
///
/// App Group containers do **not** cross the watch ⇄ phone device boundary, so
/// the phone — the source of truth — pushes this snapshot and the watch (and
/// its complication) render from it. The snapshot embeds the active `Tank`
/// rather than pre-flattened display values: the watch derives the steps bar,
/// growth stage, and the creature sprite from it via `ProgressionBudgets`,
/// reusing the *exact* phone-side logic so the two surfaces can never drift.
/// The few values not derivable from `Tank` alone - the lifetime counters, the
/// day number and today's walk - ride along.
///
/// Not persisted to iCloud: it lives in the WatchConnectivity payload and two
/// App Group cache files (`WatchSnapshotStore`, `WidgetSnapshotStore`), all of
/// which are rewritten on the next gameplay change.
public struct WatchTankSnapshot: Equatable, Codable, Sendable {

    /// The active in-progress tank, or `nil` when the user has no tank yet
    /// (fresh install, or between completing one and starting the next).
    public var tank: Tank?

    /// Latest cumulative HealthKit step count. The watch computes the per-tank
    /// steps-bar delta as `currentLifetimeSteps - tank.tankStartStepsSnapshot`,
    /// mirroring `TankFeature` - see `tankStepDelta`.
    public var currentLifetimeSteps: Int

    /// Today's walk - today's steps against the day's goal - as the phone last read
    /// it, for the day this snapshot is projected onto (`make`). `nil` with no tank, a
    /// completed one, or before the tank has read a walk at all: a surface with no walk
    /// draws what it drew before there was one.
    ///
    /// Only as fresh as the phone's last read, like the step count above: the widget and
    /// the watch cannot read Health themselves.
    public var dailyWalk: DailyWalk?

    /// The steps a completed tank archived with (`GalleryRecord.totalSteps`): every step from
    /// its start to its completion, uncapped. `nil` while the tank runs, or with none to tell.
    /// Without it a completed tank's count would be `tankStepDelta`, which keeps rising with
    /// every step walked after the tank finished. Optional on the wire, like `dailyWalk`.
    public var completedTankSteps: Int?

    /// 1-based day counter for the active tank (`0` when there's no tank),
    /// computed phone-side so the watch glance needn't read the clock.
    public var dayNumber: Int

    /// Lifetime count of matured creatures (== completed tanks).
    public var creaturesRaised: Int

    /// Number of distinct active days — the "Days active" count.
    public var daysActive: Int

    /// When the phone built this snapshot. Lets the watch keep the newer of two
    /// deliveries.
    public var generatedAt: Date

    public init(
        tank: Tank?,
        currentLifetimeSteps: Int,
        dailyWalk: DailyWalk? = nil,
        completedTankSteps: Int? = nil,
        dayNumber: Int,
        creaturesRaised: Int,
        daysActive: Int,
        generatedAt: Date
    ) {
        self.tank = tank
        self.currentLifetimeSteps = currentLifetimeSteps
        self.dailyWalk = dailyWalk
        self.completedTankSteps = completedTankSteps
        self.dayNumber = dayNumber
        self.creaturesRaised = creaturesRaised
        self.daysActive = daysActive
        self.generatedAt = generatedAt
    }

    /// Builds a snapshot, deriving the two fields that need the clock and the tank
    /// together. Lifetime counters (`creaturesRaised`, `daysActive`) pass through
    /// verbatim.
    ///
    /// - The 1-based `dayNumber`: calendar-day math, so it rolls at local midnight
    ///   rather than on a 24h boundary; `0` when there's no tank.
    /// - `dailyWalk`, projected onto the day of `now`: dropped with no tank or a
    ///   completed one, which draw no walk, and otherwise carried to that day
    ///   (`DailyWalk.carried(to:)`) - itself on its own day, and no steps yet against
    ///   the same goal on any later one, so a surface starts the new day at midnight
    ///   without waiting for the phone's next read.
    ///
    /// Shared by the phone's `WatchSyncFeature` (phone → watch push) and both
    /// glance timeline providers - the iOS home-screen widget's and the watch
    /// complication's, which re-project the stored snapshot onto every entry's date -
    /// so every surface computes the day counter and today's walk identically.
    /// `dailyWalk` is deliberately not defaulted: a caller that forgot to pass the
    /// stored walk through would draw no walk at all, silently.
    public static func make(
        tank: Tank?,
        currentLifetimeSteps: Int,
        dailyWalk: DailyWalk?,
        completedTankSteps: Int? = nil,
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
        let walk: DailyWalk? = tank.flatMap { tank in
            guard !tank.isCompleted else { return nil }
            return dailyWalk?.carried(to: DayKey(now, calendar: calendar))
        }
        return WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: currentLifetimeSteps,
            dailyWalk: walk,
            // Only for a completed tank: a running one's count is its live delta.
            completedTankSteps: tank?.isCompleted == true ? completedTankSteps : nil,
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
        dayNumber: 0,
        creaturesRaised: 0,
        daysActive: 0,
        generatedAt: .distantPast
    )

    /// Steps walked during the active tank, floored at zero - the numerator of
    /// the steps bar on every glance surface. `0` with no tank.
    ///
    /// One definition so the wrist, the complication and the widget cannot
    /// disagree about the delta: the phone subtracts the tank's (vestigial)
    /// start snapshot in exactly this way.
    public var tankStepDelta: Int {
        guard let tank else { return 0 }
        return max(0, currentLifetimeSteps - tank.tankStartStepsSnapshot)
    }

    /// The steps actually walked in the tank, uncapped, for a label: a completed tank's
    /// archived total (`completedTankSteps`) when there is one, so it stops where the tank
    /// finished, else `tankStepDelta`.
    public var tankStepsWalked: Int {
        if tank?.isCompleted == true, let completedTankSteps { return completedTankSteps }
        return tankStepDelta
    }

    // MARK: Codable

    private enum CodingKeys: String, CodingKey {
        case tank
        case currentLifetimeSteps
        case dailyWalk
        case completedTankSteps
        case dayNumber
        case creaturesRaised
        case daysActive
        case generatedAt
    }

    /// Today's walk is optional on the wire in both directions: a snapshot an older
    /// build wrote has no `dailyWalk` key and reads here with no walk, and an older
    /// watch build decoding one written now ignores a key it does not know. It is
    /// written only when there is a walk, so a snapshot with none looks exactly like
    /// one from before the walk existed.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.tank = try c.decodeIfPresent(Tank.self, forKey: .tank)
        self.currentLifetimeSteps = try c.decode(Int.self, forKey: .currentLifetimeSteps)
        self.dailyWalk = try c.decodeIfPresent(DailyWalk.self, forKey: .dailyWalk)
        self.completedTankSteps = try c.decodeIfPresent(Int.self, forKey: .completedTankSteps)
        self.dayNumber = try c.decode(Int.self, forKey: .dayNumber)
        self.creaturesRaised = try c.decode(Int.self, forKey: .creaturesRaised)
        self.daysActive = try c.decode(Int.self, forKey: .daysActive)
        self.generatedAt = try c.decode(Date.self, forKey: .generatedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(tank, forKey: .tank)
        try c.encode(currentLifetimeSteps, forKey: .currentLifetimeSteps)
        try c.encodeIfPresent(dailyWalk, forKey: .dailyWalk)
        try c.encodeIfPresent(completedTankSteps, forKey: .completedTankSteps)
        try c.encode(dayNumber, forKey: .dayNumber)
        try c.encode(creaturesRaised, forKey: .creaturesRaised)
        try c.encode(daysActive, forKey: .daysActive)
        try c.encode(generatedAt, forKey: .generatedAt)
    }
}
