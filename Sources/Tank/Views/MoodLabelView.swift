import Foundation
import Progression
import SwiftUI

/// "Day N · {mood}" caption shown above the tank scene.
///
/// `dayNumber` rolls over at local midnight using calendar-day math, so day
/// counts are deterministic regardless of the time the user opened the app.
/// Mood text comes from `ProgressionBudgets.mood(forWaterSegment:)` and is
/// localized per-case via Tank's xcstrings.
struct MoodLabelView: View {

    let dayNumber: Int       // 1-based — the tank's first day reads "Day 1"
    let waterSegment: Int    // 0...waterSegmentsPerBar
    let waterSegmentsPerBar: Int

    var body: some View {
        HStack(spacing: 6) {
            Text("Tank.Mood.Day \(dayNumber)", bundle: .module)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(verbatim: "·")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
            Text(moodKey, bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var moodKey: LocalizedStringKey {
        switch ProgressionBudgets.mood(forWaterSegment: waterSegment, segmentsPerBar: waterSegmentsPerBar) {
        case .sprouting:      return "Tank.Mood.Sprouting"
        case .settling:       return "Tank.Mood.Settling"
        case .reefForming:    return "Tank.Mood.ReefForming"
        case .coralThriving:  return "Tank.Mood.CoralThriving"
        case .nearCompletion: return "Tank.Mood.NearCompletion"
        case .complete:       return "Tank.Mood.Complete"
        }
    }
}

/// Pure-Foundation helper for the day-number computation. Counts whole
/// calendar days from `startedAt` to `now` and adds 1 so the tank's first
/// day reads "Day 1". Clamped at 1.
public enum TankDayCounter {

    public static func dayNumber(
        startedAt: Date,
        now: Date,
        calendar: Calendar = .current
    ) -> Int {
        let startOfStart = calendar.startOfDay(for: startedAt)
        let startOfNow = calendar.startOfDay(for: now)
        let components = calendar.dateComponents([.day], from: startOfStart, to: startOfNow)
        return max(1, (components.day ?? 0) + 1)
    }
}
