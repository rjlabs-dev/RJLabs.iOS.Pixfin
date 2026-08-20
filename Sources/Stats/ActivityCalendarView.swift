import Models
import SharedUI
import SwiftUI

/// Which metric the activity calendar is showing.
public enum CalendarMetric: Hashable, Sendable {
    case steps
    case water
}

/// The premium activity-calendar card body: a Steps/Water toggle + month nav,
/// then a month heatmap grid (each past/today day shaded by its value, future
/// days blank) and a Less→More legend.
///
/// Pure view — a binding + values + nav closures in, no store. The parent
/// (`StatsFeature`'s `calendarCard`) wraps it in the shared `statCardSurface()`.
/// "Future" is data-driven (a day with no `DayCount` hasn't happened in the
/// window yet) and `today` is passed in, so snapshots are deterministic.
struct ActivityCalendarView: View {

    @Binding var metric: CalendarMetric
    /// First day of the displayed month.
    let monthStart: Date
    /// Today, for the ring — only rings a cell when today falls in this month.
    let today: DayKey
    /// The active metric's per-day values for the month (one `DayCount` per day
    /// that has happened; missing days render as future/blank).
    let days: [DayCount]
    let onPreviousMonth: () -> Void
    let onNextMonth: () -> Void
    /// When true and the Steps metric is selected, the heatmap is replaced by
    /// the Connect-Apple-Health prompt — the toggle stays so Water (always
    /// readable from the local log) is still reachable.
    var stepsDenied: Bool = false
    var onConnectHealth: () -> Void = {}

    private let calendar = Calendar.current

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 14) {
            if metric == .steps && stepsDenied {
                metricPicker
                ConnectAppleHealthPrompt(onConnect: onConnectHealth)
            } else {
                controls
                weekdayHeader
                grid
                legend
            }
        }
        // Month nav swaps the grid in place; announce the new month so VoiceOver
        // users get feedback (focus otherwise stays on the nav button, which may
        // have just become disabled at the current month).
        .onChange(of: monthStart) { _, newValue in
            AccessibilityNotification.Announcement(
                AttributedString(newValue.formatted(.dateTime.month(.wide).year()))
            ).post()
        }
    }

    // MARK: Controls

    private var metricPicker: some View {
        Picker("", selection: $metric) {
            Text("Stats.Steps.Title", bundle: .module).tag(CalendarMetric.steps)
            Text("Stats.Water.Title", bundle: .module).tag(CalendarMetric.water)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier(AccessibilityID.Stats.calendarMetricToggle)
    }

    private var controls: some View {
        VStack(spacing: 12) {
            metricPicker

            HStack {
                Button(action: onPreviousMonth) {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel(Text("Stats.Calendar.PreviousMonth", bundle: .module))
                .accessibilityIdentifier(AccessibilityID.Stats.calendarPreviousMonth)

                Spacer()
                Text(monthStart, format: .dateTime.month(.wide).year())
                    .font(.subheadline.weight(.medium))
                    .accessibilityAddTraits(.isHeader)
                Spacer()

                Button(action: onNextMonth) {
                    Image(systemName: "chevron.right")
                }
                .disabled(!canGoToNextMonth)
                .accessibilityLabel(Text("Stats.Calendar.NextMonth", bundle: .module))
                .accessibilityIdentifier(AccessibilityID.Stats.calendarNextMonth)
            }
        }
    }

    private var weekdayHeader: some View {
        LazyVGrid(columns: Self.columns, spacing: 4) {
            ForEach(Array(orderedWeekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Grid

    private var grid: some View {
        LazyVGrid(columns: Self.columns, spacing: 4) {
            ForEach(gridSlots) { slot in
                switch slot {
                case .blank:
                    // Leading padding before day 1 — never a VoiceOver stop.
                    Color.clear.frame(minHeight: 44).accessibilityHidden(true)
                case .day(let day):
                    dayCell(day)
                }
            }
        }
    }

    /// One slot in the month grid: a leading blank (before day 1) or a day.
    /// Each kind gets a distinct, stable id so the two never collide in the
    /// LazyVGrid's id space. Two `ForEach(_, id: \.self)` over the overlapping
    /// ranges `0..<leadingBlanks` and `1...daysInMonth` shared the ids 1…N,
    /// which SwiftUI flagged ("used by multiple child views") and which
    /// scrambled the outer scroll position on month change.
    private enum GridSlot: Identifiable {
        case blank(Int)
        case day(Int)
        var id: String {
            switch self {
            case .blank(let index): return "blank-\(index)"
            case .day(let day):     return "day-\(day)"
            }
        }
    }

    private var gridSlots: [GridSlot] {
        (0..<leadingBlanks).map(GridSlot.blank)
            + (1...daysInMonth).map(GridSlot.day)
    }

    private func dayCell(_ day: Int) -> some View {
        let key = dayKey(for: day)
        let value = valuesByDay[key]
        return VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "\(day)")
                .font(.caption2)
                .foregroundStyle(textColor(value))
            Spacer(minLength: 2)
            if let value {
                Text(label(value))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(textColor(value))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(5)
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(cellColor(value))
        )
        .overlay {
            if key == today {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(Color.primary, lineWidth: 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(day: day, value: value))
    }

    // MARK: Legend

    private var legend: some View {
        HStack(spacing: 6) {
            Spacer()
            Text("Stats.Calendar.Less", bundle: .module)
                .font(.caption2)
                .foregroundStyle(.tertiary)
            ForEach(1...4, id: \.self) { tier in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(tierColor(tier))
                    .frame(width: 14, height: 14)
            }
            Text("Stats.Calendar.More", bundle: .module)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .accessibilityHidden(true)
    }

    // MARK: Layout helpers

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    private var daysInMonth: Int {
        calendar.range(of: .day, in: .month, for: monthStart)?.count ?? 30
    }

    /// Empty cells before day 1, from day 1's weekday relative to `firstWeekday`.
    private var leadingBlanks: Int {
        let weekdayOfFirst = calendar.component(.weekday, from: monthStart)
        return (weekdayOfFirst - calendar.firstWeekday + 7) % 7
    }

    /// Localized short weekday names, rotated to start at the calendar's
    /// `firstWeekday` (e.g. Sun first in the US).
    private var orderedWeekdaySymbols: [String] {
        let symbols = calendar.shortWeekdaySymbols
        let offset = calendar.firstWeekday - 1
        return Array(symbols[offset...] + symbols[..<offset])
    }

    private var valuesByDay: [DayKey: Int] {
        Dictionary(days.map { ($0.day, $0.count) }, uniquingKeysWith: { first, _ in first })
    }

    private func dayKey(for day: Int) -> DayKey {
        DayKey(
            year: calendar.component(.year, from: monthStart),
            month: calendar.component(.month, from: monthStart),
            day: day
        )
    }

    private var canGoToNextMonth: Bool {
        guard let todayDate = calendar.date(from: DateComponents(year: today.year, month: today.month, day: today.day)) else {
            return false
        }
        return calendar.compare(monthStart, to: todayDate, toGranularity: .month) == .orderedAscending
    }

    // MARK: Value → appearance

    /// 1…4 intensity tier. Fixed thresholds per metric so a given shade means
    /// the same activity level across months (steps in thousands; water in logs).
    private func tier(_ value: Int) -> Int {
        switch metric {
        case .steps:
            if value < 7_000 { return 1 }
            if value < 11_000 { return 2 }
            if value < 15_000 { return 3 }
            return 4
        case .water:
            if value <= 1 { return 1 }
            if value <= 3 { return 2 }
            if value <= 5 { return 3 }
            return 4
        }
    }

    private static func opacity(_ tier: Int) -> Double {
        switch tier {
        case 1: return 0.18
        case 2: return 0.42
        case 3: return 0.68
        default: return 1.0
        }
    }

    /// Pale (Less) → deep (More) accent ramp for a tier.
    ///
    /// Light mode fades the accent's opacity over the light card, so low tiers
    /// read pale and high tiers deep. On a *dark* background that inverts — a
    /// faint accent over black reads darker than a full accent — which made
    /// dark mode's ramp run backwards (Less darker than More). So in dark mode
    /// we mix the accent toward white for the low tiers instead, keeping the
    /// same light(Less) → deep(More) direction in both modes.
    private func tierColor(_ tier: Int) -> Color {
        switch colorScheme {
        case .dark:
            let whiteMix: Double
            switch tier {
            case 1: whiteMix = 0.70
            case 2: whiteMix = 0.46
            case 3: whiteMix = 0.22
            default: whiteMix = 0.0
            }
            return Color.accentColor.mix(with: .white, by: whiteMix)
        default:
            return Color.accentColor.opacity(Self.opacity(tier))
        }
    }

    /// Cell fill: the tier ramp for days with data; a faint system fill for
    /// future (no-data) days.
    private func cellColor(_ value: Int?) -> Color {
        guard let value else { return Color(.secondarySystemBackground) }
        return tierColor(tier(value))
    }

    /// Readable text per tier: white on the deep high tiers, dark on the pale
    /// low ones, muted (`.secondary`) for future days. In dark mode the low
    /// tiers are pale (mixed toward white), so their label must be a fixed dark
    /// rather than `.primary` (which is light in dark mode and would vanish on
    /// the pale fill).
    private func textColor(_ value: Int?) -> Color {
        guard let value else { return .secondary }
        if tier(value) >= 3 { return .white }
        return colorScheme == .dark ? Color.black.opacity(0.85) : .primary
    }

    /// Compact for steps ("8.2K"), plain for water ("5"); both via the locale's
    /// compact-number notation.
    private func label(_ value: Int) -> String {
        value.formatted(.number.notation(.compactName))
    }

    private func accessibilityLabel(day: Int, value: Int?) -> Text {
        let date = calendar.date(byAdding: .day, value: day - 1, to: monthStart) ?? monthStart
        let dateString = date.formatted(.dateTime.month(.wide).day())
        // Compose from already-localized parts into one verbatim string — string
        // interpolation rather than `Text + Text` (the `+` operator is deprecated
        // in iOS 26), and verbatim so the punctuation/assembly isn't treated as a
        // key. Order: "<date>[, Today][, <metric> <count>]".
        var parts = [dateString]
        // The today ring is visual-only — surface it so VoiceOver conveys it.
        if dayKey(for: day) == today {
            parts.append(String(localized: "Stats.Calendar.Today", bundle: .module))
        }
        if let value {
            let metricName = metric == .steps
                ? String(localized: "Stats.Steps.Title", bundle: .module)
                : String(localized: "Stats.Water.Title", bundle: .module)
            parts.append("\(metricName) \(value.formatted())")
        }
        return Text(verbatim: parts.joined(separator: ", "))
    }
}
