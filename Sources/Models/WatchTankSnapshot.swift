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
/// The few values not derivable from `Tank` alone — the lifetime counters and
/// the day number — ride along.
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
        dayNumber: Int,
        creaturesRaised: Int,
        daysActive: Int,
        generatedAt: Date
    ) {
        self.tank = tank
        self.currentLifetimeSteps = currentLifetimeSteps
        self.dayNumber = dayNumber
        self.creaturesRaised = creaturesRaised
        self.daysActive = daysActive
        self.generatedAt = generatedAt
    }

    /// Builds a snapshot, deriving the one field that needs the clock-and-tank
    /// together: the 1-based `dayNumber` (calendar-day math so it rolls at local
    /// midnight, not on a 24h boundary; `0` when there's no tank). Lifetime
    /// counters (`creaturesRaised`, `daysActive`) pass through verbatim.
    ///
    /// Shared by the phone's `WatchSyncFeature` (phone → watch push) and the
    /// iOS home-screen widget's timeline provider, so both surfaces compute the
    /// day counter identically.
    public static func make(
        tank: Tank?,
        currentLifetimeSteps: Int,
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

    // MARK: Codable

    private enum CodingKeys: String, CodingKey {
        case tank
        case currentLifetimeSteps
        case dayNumber
        case creaturesRaised
        case daysActive
        case generatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.tank = try c.decodeIfPresent(Tank.self, forKey: .tank)
        self.currentLifetimeSteps = try c.decode(Int.self, forKey: .currentLifetimeSteps)
        self.dayNumber = try c.decode(Int.self, forKey: .dayNumber)
        self.creaturesRaised = try c.decode(Int.self, forKey: .creaturesRaised)
        self.daysActive = try c.decode(Int.self, forKey: .daysActive)
        self.generatedAt = try c.decode(Date.self, forKey: .generatedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(tank, forKey: .tank)
        try c.encode(currentLifetimeSteps, forKey: .currentLifetimeSteps)
        try c.encode(dayNumber, forKey: .dayNumber)
        try c.encode(creaturesRaised, forKey: .creaturesRaised)
        try c.encode(daysActive, forKey: .daysActive)
        try c.encode(generatedAt, forKey: .generatedAt)
    }
}
