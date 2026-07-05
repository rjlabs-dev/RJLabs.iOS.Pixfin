import Foundation
import Models
import SharedUI
import SwiftUI

/// "Day N · {Stage}" caption shown above the tank scene.
///
/// Shows the tank's day counter plus the creature's current localized
/// growth-stage name (e.g. "Hatchling", "Medusa") — the real progress signal.
/// The whole line is one localized format so word order stays per-locale
/// correct.
///
/// `dayNumber` rolls over at local midnight using calendar-day math, so day
/// counts are deterministic regardless of the time the user opened the app.
struct MoodLabelView: View {

    let dayNumber: Int            // 1-based — the tank's first day reads "Day 1"
    let species: Species
    let waterSegment: Int         // drives the current growth-stage name

    var body: some View {
        Text(
            "Tank.Mood.Line \(dayNumber) \(stageName)",
            bundle: .module
        )
        // Bold to match the quick-stat pills' in-pill count weight.
        .font(.subheadline.weight(.bold))
        // White over the live glass/water, adaptive over the opaque fallback
        // (Reduce Transparency / snapshots) — the same treatment as the
        // quick-stat pill captions, so the mood line reads over the tank water
        // instead of staying muted gray.
        .sceneOverlayForegroundStyle(secondary: true)
        // The "Day N · Stage" caption is the active tank's top textual anchor —
        // expose it as a heading so VoiceOver users can orient via the rotor.
        .accessibilityAddTraits(.isHeader)
    }

    /// Localized current growth-stage name. Stage names live in SharedUI's
    /// catalog (`GrowthStage.<id>.Name`, via `stage.nameKey`) — the same
    /// source the Encyclopedia renders. Resolved to a `String` so it feeds
    /// the single `Tank.Mood.Line` format (no cross-bundle `Text`
    /// concatenation, word order stays localizable).
    private var stageName: String {
        let stage = species.growthStage(forWaterSegment: waterSegment)
        return String(
            localized: String.LocalizationValue(stage.nameKey),
            bundle: .sharedUI
        )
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
