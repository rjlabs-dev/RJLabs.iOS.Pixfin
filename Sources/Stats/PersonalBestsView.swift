import Models
import SwiftUI

/// A single all-time record — the value plus the day it happened (the day itself
/// for "best day", the week's first day for "best week").
public struct PersonalBest: Hashable, Sendable {
    public let value: Int
    public let day: DayKey

    public init(value: Int, day: DayKey) {
        self.value = value
        self.day = day
    }
}

/// Longest-ever run of consecutive qualifying days, plus the run that's still
/// going (0 once it's broken). "Qualifying" is per metric: a day that clears
/// that metric's daily goal (steps count / water-log count).
public struct StreakRecord: Hashable, Sendable {
    public let longest: Int
    public let current: Int
    /// First and last day of the longest run — `nil` when there's no qualifying
    /// run (`longest == 0`). Drives the date-range caption under the record.
    public let longestStart: DayKey?
    public let longestEnd: DayKey?

    public init(
        longest: Int,
        current: Int,
        longestStart: DayKey? = nil,
        longestEnd: DayKey? = nil
    ) {
        self.longest = longest
        self.current = current
        self.longestStart = longestStart
        self.longestEnd = longestEnd
    }

    public static let none = StreakRecord(longest: 0, current: 0)
}

/// One metric's personal bests — best day, week, month, and streak. A `nil`
/// best day/week/month means no qualifying activity yet (renders as "—").
public struct MetricBests: Hashable, Sendable {
    public let bestDay: PersonalBest?
    public let bestWeek: PersonalBest?
    public let bestMonth: PersonalBest?
    public let streak: StreakRecord

    public init(
        bestDay: PersonalBest?,
        bestWeek: PersonalBest?,
        bestMonth: PersonalBest?,
        streak: StreakRecord
    ) {
        self.bestDay = bestDay
        self.bestWeek = bestWeek
        self.bestMonth = bestMonth
        self.streak = streak
    }

    public static let empty = MetricBests(bestDay: nil, bestWeek: nil, bestMonth: nil, streak: .none)
}

/// The premium Personal-bests card body: stacked Steps then Water halves, each
/// showing Best day · Best week · Longest streak (with the current streak beside
/// it). Pure view — record values in, no store. The parent (`StatsFeature`'s
/// `personalBestsCard`) wraps it in the shared `statCardSurface()` and supplies
/// the loading overlay. When steps access is denied the steps half shows the
/// same Connect-Apple-Health prompt as the weekly card instead of records.
struct PersonalBestsView: View {

    let steps: MetricBests
    let water: MetricBests
    /// Daily-goal thresholds a day must clear to extend each streak — shown in
    /// the footnote so users know what "longest streak" measures.
    let stepsGoal: Int
    let waterGoal: Int
    /// Whether HealthKit step access is denied — the steps half then shows the
    /// Connect prompt rather than (empty) records.
    let stepsDenied: Bool
    let onConnectHealth: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            stepsHalf
            Divider()
            waterHalf
            footnote
        }
    }

    /// Explains what "longest streak" means right on the card — the streak rows
    /// alone don't convey "consecutive days clearing a goal". States both bars
    /// from `stepsGoal` / `waterGoal` so the copy can't drift from the rule.
    private var footnote: some View {
        Text(
            "Stats.PersonalBests.StreakFootnote \(stepsGoal.formatted()) \(waterGoal.formatted())",
            bundle: .module
        )
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var stepsHalf: some View {
        VStack(alignment: .leading, spacing: 10) {
            metricTitle("Stats.Steps.Title")
            if stepsDenied {
                ConnectAppleHealthPrompt(onConnect: onConnectHealth)
            } else {
                records(for: steps)
            }
        }
    }

    private var waterHalf: some View {
        VStack(alignment: .leading, spacing: 10) {
            metricTitle("Stats.Water.Title")
            records(for: water)
        }
    }

    private func metricTitle(_ key: LocalizedStringKey) -> some View {
        Text(key, bundle: .module)
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func records(for bests: MetricBests) -> some View {
        recordRow(
            title: "Stats.PersonalBests.BestDay",
            value: bests.bestDay.map { $0.value.formatted() },
            caption: bests.bestDay.map { Self.dayCaption($0.day) }
        )
        recordRow(
            title: "Stats.PersonalBests.BestWeek",
            value: bests.bestWeek.map { $0.value.formatted() },
            caption: bests.bestWeek.map { Self.weekCaption($0.day) }
        )
        recordRow(
            title: "Stats.PersonalBests.BestMonth",
            value: bests.bestMonth.map { $0.value.formatted() },
            caption: bests.bestMonth.map { Self.monthCaption($0.day) }
        )
        streakRow(bests.streak)
    }

    private func recordRow(title: LocalizedStringKey, value: String?, caption: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title, bundle: .module)
                .font(.subheadline)
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                Text(value ?? "—")
                    .font(.headline)
                    .monospacedDigit()
                if let caption {
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func streakRow(_ streak: StreakRecord) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Stats.PersonalBests.Streak", bundle: .module)
                .font(.subheadline)
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                if streak.longest > 0 {
                    Text("Stats.PersonalBests.DayCount \(streak.longest)", bundle: .module)
                        .font(.headline)
                        .monospacedDigit()
                    if let range = Self.streakRangeCaption(streak) {
                        Text(range)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if streak.current > 0 {
                        Text("Stats.PersonalBests.Current \(streak.current.formatted())", bundle: .module)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text(verbatim: "—")
                        .font(.headline)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// "May 3, 2026" — the day a best-day record was set (year included since
    /// records are all-time and can span years).
    private static func dayCaption(_ key: DayKey) -> String {
        guard let date = StatBar.date(for: key) else { return "" }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    /// "4 Dec – 10 Dec 2025" — the best rolling 7-day window (its first day
    /// through the 7th). Same range format as the longest streak; the year shows
    /// once when both ends share it, on both across a boundary (records are
    /// all-time and can span years).
    private static func weekCaption(_ key: DayKey) -> String {
        guard let start = StatBar.date(for: key) else { return "" }
        let endDate = Calendar.current.date(byAdding: .day, value: 6, to: start) ?? start
        return dateRangeCaption(from: key, to: DayKey(endDate, calendar: .current)) ?? ""
    }

    /// "May 2026" — the calendar month of the best-month record.
    private static func monthCaption(_ key: DayKey) -> String {
        guard let date = StatBar.date(for: key) else { return "" }
        return date.formatted(.dateTime.month(.abbreviated).year())
    }

    /// The span of the longest streak — same range format as the best week.
    private static func streakRangeCaption(_ streak: StreakRecord) -> String? {
        guard let start = streak.longestStart, let end = streak.longestEnd else { return nil }
        return dateRangeCaption(from: start, to: end)
    }

    /// A localized date range — "12 Apr – 4 May 2026" in English, "2026年4月12日
    /// 〜5月4日" in Japanese — collapsing to a single date when both ends fall on
    /// the same day. Which part of the range gets elided is the locale's call,
    /// not ours. `nil` when either date can't be resolved. Shared by the
    /// best-week window and the longest-streak span.
    private static func dateRangeCaption(from startKey: DayKey, to endKey: DayKey) -> String? {
        guard let start = StatBar.date(for: startKey), let end = StatBar.date(for: endKey)
        else { return nil }
        // A single day, or a defensive fallback if the bounds ever arrive
        // reversed (the range operator below would trap on that).
        guard start < end else {
            return end.formatted(.dateTime.month(.abbreviated).day().year())
        }
        // Foundation's interval style elides the shared part of the range the
        // way each locale expects: English trails the year ("Jul 29 – Aug 4,
        // 2026"), Japanese leads with it ("2026年7月29日～8月4日"). Dropping the
        // year from the *start* date by hand instead hardcodes the English
        // convention — it reads backwards in Japanese, and in the year-first
        // regions that use ISO dates it left a bare "07-29" next to a full
        // "2026-08-04". The style also supplies the locale's own range
        // separator, so the two-placeholder template isn't needed either.
        return (start..<end).formatted(.interval.month(.abbreviated).day().year())
    }
}
