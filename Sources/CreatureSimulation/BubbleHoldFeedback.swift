import SwiftUI

/// Shared timing and impact cues for the tank and onboarding bubble holds.
package enum BubbleHoldFeedback {
    package static let duration = 7.0
    package static let ticksPerHold = 100
    package static let floorTickIntensity = 0.5

    package static var milestoneFeedback: SensoryFeedback { .impact(weight: .heavy, intensity: 1) }

    /// Seconds between two ticks: the onboarding hold's 100 ticks over its 7 seconds.
    package static var tickInterval: TimeInterval { duration / Double(ticksPerHold) }

    /// The tank's hold has no end, so its ticks keep counting for as long as the
    /// creature is held, at the onboarding hold's pace.
    package static func tick(afterElapsed elapsed: TimeInterval) -> Int {
        Int((max(0, elapsed) / tickInterval).rounded(.down))
    }

    /// The last mark passed, excluding the end of the hold.
    package static func tick(forLevel level: Double) -> Int {
        let level = min(1, max(0, level))
        return min(ticksPerHold - 1, Int((level * Double(ticksPerHold)).rounded(.down)))
    }

    package static func tickIntensity(atLevel level: Double) -> Double {
        let level = min(1, max(0, level))
        return floorTickIntensity + (1 - floorTickIntensity) * level
    }

    /// Ticks build in strength, with a full impact at each fifth of the hold.
    package static func feedback(from old: Int, to new: Int, level: Double) -> SensoryFeedback? {
        guard new > old else { return nil }
        let ticksPerMilestone = ticksPerHold / 5
        if new / ticksPerMilestone > old / ticksPerMilestone {
            return milestoneFeedback
        }
        return .impact(weight: .heavy, intensity: tickIntensity(atLevel: level))
    }
}
