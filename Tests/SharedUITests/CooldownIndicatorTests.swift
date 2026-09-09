import Foundation
import SwiftUI
import Testing

@testable import SharedUI

/// The two pure pieces behind the water-log cooldown: the schedule that drives
/// the countdown ring, and the mapping from a log's position to its
/// congratulation.
@MainActor
struct CooldownIndicatorTests {

    private static let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    // MARK: - CooldownSchedule

    /// The schedule must **terminate**, or `TimelineView(.animation)`'s display
    /// link runs for as long as the screen is mounted — a real battery cost on
    /// the watch for a view with nothing left to draw.
    @Test("the schedule stops at the end date")
    func scheduleTerminates() {
        let endsAt = Self.now.addingTimeInterval(1)
        let dates = Array(
            CooldownSchedule(endsAt: endsAt).entries(from: Self.now, mode: .normal)
        )
        #expect(dates.first == Self.now)
        #expect(dates.last == endsAt)
        #expect(dates.allSatisfy { $0 <= endsAt })
        // Finite, and dense enough to animate: ~30fps over one second.
        #expect(dates.count > 20)
        #expect(dates.count < 60)
    }

    /// A start date already past the end yields one frame and stops, which is
    /// what makes an expired cooldown render as a single static frame at zero
    /// progress rather than as a stuck animation.
    @Test("an already-expired window yields a single entry")
    func expiredWindowYieldsOneEntry() {
        let dates = Array(
            CooldownSchedule(endsAt: Self.now.addingTimeInterval(-60))
                .entries(from: Self.now, mode: .normal)
        )
        #expect(dates == [Self.now])
    }

    /// Low-frequency mode is what SwiftUI asks for when the view is not the
    /// user's focus. A once-a-second ring is still a legible countdown, and it
    /// must still terminate.
    @Test("low-frequency mode ticks coarsely and still stops")
    func lowFrequencyTerminates() {
        let endsAt = Self.now.addingTimeInterval(10)
        let dates = Array(
            CooldownSchedule(endsAt: endsAt).entries(from: Self.now, mode: .lowFrequency)
        )
        #expect(dates.last == endsAt)
        #expect(dates.count == 11)
    }

    // MARK: - Praise copy

    /// The third variant is load-bearing rather than a fallback: praise is
    /// raised for every persisted log, including one past the daily allowance,
    /// and this is the branch that praises the *habit* and claims no tank
    /// progress. A position past 2 landing on either of the first two would put
    /// a claim on screen the app is not entitled to make.
    @Test(
        "position maps to its copy, and everything past two claims no progress",
        arguments: [
            (0, "Water.Praise.First"),
            (1, "Water.Praise.First"),
            (2, "Water.Praise.Second"),
            (3, "Water.Praise.More"),
            (4, "Water.Praise.More"),
            (14, "Water.Praise.More"),
        ] as [(Int, String)]
    )
    func praiseKeyMapping(position: Int, expected: String) {
        #expect(
            WaterPraiseLine.praiseKey(position: position)
                == LocalizedStringKey(expected)
        )
    }
}
