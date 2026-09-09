import Foundation

/// The minimum spacing between two water logs.
///
/// A water log records *the act of drinking*, so two of them cannot be a
/// fraction of a second apart - a person does not finish one glass and start
/// another in the time it takes to tap twice. This is the domain refusing to
/// record something physically impossible, the same way a step counter declines
/// forty steps a second; it is deliberately **not** an anti-abuse rule, and it
/// must never read as one.
///
/// It is a separate axis from the daily progression cap
/// (`ProgressionBudgets.defaultDailyWaterLogCap`), and the two are easy to
/// confuse. The cap is about the **tank**: how much of a day's drinking the
/// creature is allowed to grow on, spread across the tank's life. This is about
/// the **person**: how fast a human can physically drink. The cap says "four a
/// day count"; this says "not twice in ten seconds". A user may log as many
/// times as they like across a day, and nothing here stops them.
///
/// **Why it exists.** The launch cohort's logging was overwhelmingly burst
/// tapping rather than drinking: 770 of 890 logs arrived within two seconds of
/// the one before, peaking at 93 logs inside a single minute. That is a thumb on
/// a button, not a habit, and it reached the completed-tank stats grid and the
/// share card as a real number.
///
/// **Why ten seconds.** Measured against that same cohort, a ten-second spacing
/// covers 795 of the 890 logs while genuine drinking - the 7% more than an hour
/// apart - is untouched. Widening it all the way to a full minute would catch
/// only 18 more, so the extra restriction buys almost nothing and starts to feel
/// like a lockout. Ten is the point where the guard is free.
public enum WaterLogCooldown {

    /// Seconds that must pass between two logs.
    public static let interval: TimeInterval = 10

    /// Seconds still to wait before another log may be recorded, or `nil` when
    /// one may be recorded now.
    ///
    /// `nil` for an empty log and for a `lastLoggedAt` in the future: a clock
    /// that has gone backwards (a timezone change, a manual clock edit, an
    /// iCloud restore carrying a newer device's entry) must not lock the button
    /// out until it catches up. Erring open is the right direction - the cost of
    /// a missed guard is one extra log, and the cost of a stuck guard is a user
    /// who cannot log at all.
    public static func remaining(after lastLoggedAt: Date?, now: Date) -> TimeInterval? {
        guard let lastLoggedAt else { return nil }
        let elapsed = now.timeIntervalSince(lastLoggedAt)
        guard elapsed >= 0, elapsed < interval else { return nil }
        return interval - elapsed
    }

    /// Seconds still to wait before `hydrationLog` may take another entry, or
    /// `nil` when it may take one now.
    ///
    /// Reads the log's **latest** entry rather than its last element: the
    /// lifetime slice is appended to by three surfaces and merged by CloudKit,
    /// so array order is not a guarantee about time.
    public static func remaining(in hydrationLog: [HydrationEntry], now: Date) -> TimeInterval? {
        remaining(after: hydrationLog.map(\.loggedAt).max(), now: now)
    }

    /// Whether `hydrationLog` may take another entry at `now`.
    public static func allows(_ hydrationLog: [HydrationEntry], now: Date) -> Bool {
        remaining(in: hydrationLog, now: now) == nil
    }
}
