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

/// One metric's personal bests - best day, week and month - and which of them the reader has
/// just set. A `nil` record means no activity yet (renders as "—").
///
/// It carried a streak as well - the longest run of days at 10,000 steps or more, and
/// the run still going - until the Progress tab took this card over. The onboarding tour
/// promises there are no streaks to lose, and a record of the longest one is a streak by
/// another name.
public struct MetricBests: Hashable, Sendable {
    public let bestDay: PersonalBest?
    public let bestWeek: PersonalBest?
    public let bestMonth: PersonalBest?
    /// The records the reader has just set, which the card tags "New": worked out beside the
    /// records, from the same read (`ProgressFeature.metricBests(from:today:calendar:)`, whose
    /// rule is `ProgressFeature.isNewRecord`). Nothing is kept: a tag seven days old simply goes,
    /// and a record beaten again just moves.
    public let newRecords: Set<Period>

    /// What a record is held over.
    public enum Period: Hashable, Sendable {
        case day
        case week
        case month
    }

    public init(
        bestDay: PersonalBest?,
        bestWeek: PersonalBest?,
        bestMonth: PersonalBest?,
        newRecords: Set<Period> = []
    ) {
        self.bestDay = bestDay
        self.bestWeek = bestWeek
        self.bestMonth = bestMonth
        self.newRecords = newRecords
    }

    /// Whether the record held over `period` is one the reader has just set.
    public func isNew(_ period: Period) -> Bool {
        newRecords.contains(period)
    }

    public static let empty = MetricBests(bestDay: nil, bestWeek: nil, bestMonth: nil)
}

/// The Personal-bests card body: the steps records - Best day · Best week · Best month.
/// Pure view - record values in, no store. The parent (`ProgressFeature`'s
/// `personalBestsCard`) puts the card's title over it, wraps both in the shared
/// `statCardSurface()` and supplies the loading overlay. When steps access is denied
/// it shows the same Connect-Apple-Health prompt as every steps card instead of records.
struct PersonalBestsView: View {

    let steps: MetricBests
    /// Whether HealthKit step access is denied - the card then shows the
    /// Connect prompt rather than (empty) records.
    let stepsDenied: Bool
    let onConnectHealth: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            metricTitle("Progress.Steps.Title")
            if stepsDenied {
                ConnectAppleHealthPrompt(onConnect: onConnectHealth)
            } else {
                records(for: steps)
            }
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
            title: "Progress.PersonalBests.BestDay",
            value: bests.bestDay.map { $0.value.formatted() },
            caption: bests.bestDay.map { Self.dayCaption($0.day) },
            isNew: bests.isNew(.day)
        )
        recordRow(
            title: "Progress.PersonalBests.BestWeek",
            value: bests.bestWeek.map { $0.value.formatted() },
            caption: bests.bestWeek.map { Self.weekCaption($0.day) },
            isNew: bests.isNew(.week)
        )
        recordRow(
            title: "Progress.PersonalBests.BestMonth",
            value: bests.bestMonth.map { $0.value.formatted() },
            caption: bests.bestMonth.map { Self.monthCaption($0.day) },
            isNew: bests.isNew(.month)
        )
    }

    /// A record's row: its name, then its value over the day it was set. A record the reader has
    /// just set carries the "New" tag ahead of its value, so every value keeps the trailing edge
    /// and the column of numbers stays straight.
    private func recordRow(title: LocalizedStringKey, value: String?, caption: String?, isNew: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title, bundle: .module)
                .font(.subheadline)
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if isNew {
                        NewRecordTag()
                    }
                    Text(value ?? "—")
                        .font(.headline)
                        .monospacedDigit()
                }
                if let caption {
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        // "Best day, 12,400, May 3, 2026, new": the word comes last, after the day, so the tag is
        // hidden where it is drawn and said as the row's value instead.
        .accessibilityValue(isNew ? Text("Progress.PersonalBests.New", bundle: .module) : Text(verbatim: ""))
    }

    /// "May 3, 2026" — the day a best-day record was set (year included since
    /// records are all-time and can span years).
    private static func dayCaption(_ key: DayKey) -> String {
        guard let date = key.start(in: .current) else { return "" }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    /// "4 Dec – 10 Dec 2025" - the best rolling 7-day window (its first day
    /// through the 7th). The year shows once when both ends share it, on both
    /// across a boundary (records are all-time and can span years).
    private static func weekCaption(_ key: DayKey) -> String {
        guard let start = key.start(in: .current) else { return "" }
        let endDate = Calendar.current.date(byAdding: .day, value: 6, to: start) ?? start
        return dateRangeCaption(from: key, to: DayKey(endDate, calendar: .current)) ?? ""
    }

    /// "May 2026" — the calendar month of the best-month record.
    private static func monthCaption(_ key: DayKey) -> String {
        guard let date = key.start(in: .current) else { return "" }
        return date.formatted(.dateTime.month(.abbreviated).year())
    }

    /// A localized date range — "12 Apr – 4 May 2026" in English, "2026年4月12日
    /// 〜5月4日" in Japanese — collapsing to a single date when both ends fall on
    /// the same day. Which part of the range gets elided is the locale's call,
    /// not ours. `nil` when either date can't be resolved.
    private static func dateRangeCaption(from startKey: DayKey, to endKey: DayKey) -> String? {
        guard let start = startKey.start(in: .current), let end = endKey.start(in: .current)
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

/// "New", ahead of a record the reader set in the last seven days (`ProgressFeature.isNewRecord`).
///
/// Drawn the way What's New draws its own marker (`NewBadge`), the accent on a wash of itself, so
/// the app has one look for "new": never red, since nothing about a record is a warning, and never
/// white on a solid fill, which is legible only on an accent dark enough. Its own word rather than
/// that view, since a record is not a release and some languages say the two differently.
///
/// Hidden from VoiceOver: the row says the word itself, after the day the record was set.
private struct NewRecordTag: View {

    var body: some View {
        Text("Progress.PersonalBests.New", bundle: .module)
            .font(.caption2.weight(.bold))
            .foregroundStyle(.tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.accentColor.opacity(0.15)))
            // One short word, kept whole: at the largest type sizes the row's other text gives way
            // before it does.
            .fixedSize()
            .accessibilityHidden(true)
    }
}
