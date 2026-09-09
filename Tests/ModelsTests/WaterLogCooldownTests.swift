import Foundation
import Testing

@testable import Models

/// The ten-second minimum spacing between two water logs — the guard against
/// burst tapping, applied at the tank's quick-add path and the log sheet alike.
///
/// The interval itself is a shipped product decision (measured against the
/// launch cohort: ten seconds covers the bursts and never touches real
/// drinking), so it is pinned here rather than left to whatever the constant
/// happens to say.
struct WaterLogCooldownTests {

    private static let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private static func entry(_ offset: TimeInterval) -> HydrationEntry {
        HydrationEntry(loggedAt: now.addingTimeInterval(offset))
    }

    @Test("the interval is ten seconds")
    func intervalIsTen() {
        // Pinned to a typed local: `#expect` type-checks its operands
        // independently, so a bare integer literal against a `TimeInterval`
        // resolves to a heterogeneous comparison that answers false for
        // numerically equal values.
        let ten: TimeInterval = 10
        #expect(WaterLogCooldown.interval == ten)
    }

    @Test("a first-ever log is always allowed")
    func emptyLogAllows() {
        #expect(WaterLogCooldown.remaining(after: nil, now: Self.now) == nil)
        #expect(WaterLogCooldown.allows([], now: Self.now))
    }

    @Test("a log inside the window is refused, and reports the time left")
    func insideWindowRefused() {
        let tolerance: TimeInterval = 0.000_1
        let cases: [(offset: TimeInterval, expected: TimeInterval)] = [
            (0, 10),
            (-1, 9),
            (-9.5, 0.5),
        ]
        for (offset, expected) in cases {
            let remaining = WaterLogCooldown.remaining(
                after: Self.now.addingTimeInterval(offset),
                now: Self.now
            )
            #expect(remaining != nil, "offset \(offset) should be refused")
            #expect(abs((remaining ?? 0) - expected) < tolerance, "offset \(offset)")
        }
    }

    @Test(
        "a log at or past the window is allowed",
        arguments: [-10.0, -10.001, -60.0, -86_400.0]
    )
    func outsideWindowAllowed(offset: TimeInterval) {
        #expect(WaterLogCooldown.remaining(
            after: Self.now.addingTimeInterval(offset),
            now: Self.now
        ) == nil)
    }

    /// A clock that has gone backwards — a timezone change, a manual clock edit,
    /// an iCloud restore carrying a newer device's entry — must not lock the
    /// button out until real time catches up. The guard errs open: one extra log
    /// is cheap, a user who cannot log at all is not.
    @Test("a log timestamped in the future is allowed rather than locking out")
    func futureEntryAllows() {
        #expect(WaterLogCooldown.remaining(
            after: Self.now.addingTimeInterval(3600),
            now: Self.now
        ) == nil)
    }

    /// Three surfaces append to the lifetime slice and CloudKit merges it, so
    /// array order is not a guarantee about time. Reading the last *element*
    /// here would let an out-of-order log open the gate.
    @Test("the newest entry decides, not the last element")
    func readsMaxNotLast() {
        let outOfOrder = [Self.entry(-2), Self.entry(-3600)]
        #expect(!WaterLogCooldown.allows(outOfOrder, now: Self.now))

        let reversed = [Self.entry(-3600), Self.entry(-2)]
        #expect(!WaterLogCooldown.allows(reversed, now: Self.now))
    }

    @Test("a log slice whose newest entry is old allows another")
    func staleLogAllows() {
        #expect(WaterLogCooldown.allows(
            [Self.entry(-3600), Self.entry(-40)],
            now: Self.now
        ))
    }
}
