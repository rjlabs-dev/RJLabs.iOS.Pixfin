import Models
import SharedUI
import SwiftUI

// MARK: - Your steps

/// "Your steps": one week's walking a day at a time against each day's goal, and the week's
/// average a day - the reference's Daily Average card, with a week menu for the four weeks it
/// offers.
///
///     Your steps                                   ( Last week ⌃⌄ )
///     5,300 steps a day on average
///      6,210   7,910                  ▁▁▁   (a tick at each day's goal)
///       ███     ███     ███
///       Mon     Tue     Wed    Thu    Fri    Sat    Sun
///
/// **A bar that reached its goal is green**, the tank's ring's green, and every other bar a neutral
/// grey - never red: a day short of its goal is only part of the way there. **Each day's goal is a
/// short tick across its bar**, from the plan's first day on; a day before the plan had none.
///
/// **The week is chosen from a menu, not four segments.** The reference's segmented control does
/// not fit: at 13 pt semibold English "2 weeks ago" is 78 pt and Italian "Questa settimana" 111 pt,
/// against about 60 pt a segment on a 375 pt phone, so seven of the nine languages would truncate.
/// A menu holds the week's full name in every language, and says which week the chart shows.
///
/// **The chart is one element to VoiceOver**, which reads each day in words: its steps, its goal,
/// and whether it was met.
struct YourStepsCard: View {

    let steps: ProgressSteps
    /// What the card draws, by steps access and the read: the Connect prompt, the week waiting on
    /// the read, or the week.
    let content: ProgressFeature.PlanCards
    /// The week on show, as weeks back from this one.
    @Binding var weeksAgo: Int
    let reduceMotion: Bool
    let onConnectHealth: () -> Void

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            switch content {
            case .connectPrompt:
                ConnectAppleHealthPrompt(onConnect: onConnectHealth)
            case .waiting:
                // Laid out as it will be, so the card does not grow when the read lands, but with
                // nothing to read in it: a week of nothing before the reader's week is read.
                week
                    .redacted(reason: .placeholder)
                    .opacity(0.4)
                    .accessibilityHidden(true)
                    .overlay { ProgressView() }
            case .plan:
                week
            }
        }
        .statCardSurface()
        // A container, so VoiceOver reads the title and the week menu, then the headline and the
        // chart.
        .accessibilityElement(children: .contain)
    }

    // MARK: The title and the week

    /// The title, with the week menu beside it where the two fit and under it where they do not -
    /// "Semaine dernière" beside "Vos pas" fits a phone, but not at every text size.
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                title
                Spacer(minLength: 8)
                weekMenu
            }
            VStack(alignment: .leading, spacing: 4) {
                title
                weekMenu
            }
        }
    }

    private var title: some View {
        Text("Progress.YourSteps.Title", bundle: .module)
            .font(.title3.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    /// This week, last week, two and three weeks ago. Only over the week itself: a prompt, or a
    /// card still waiting, has no week to move.
    @ViewBuilder
    private var weekMenu: some View {
        if content == .plan {
            Picker(selection: $weeksAgo) {
                ForEach(0..<ProgressSteps.weeksShown, id: \.self) { week in
                    weekName(week)
                        .tag(week)
                }
            } label: {
                Text("Progress.YourSteps.Week", bundle: .module)
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier(AccessibilityID.Progress.stepsWeekPicker)
        }
    }

    /// "This week", "Last week", "2 weeks ago".
    private func weekName(_ weeksAgo: Int) -> Text {
        switch weeksAgo {
        case 0:  Text("Progress.YourSteps.Week.This", bundle: .module)
        case 1:  Text("Progress.YourSteps.Week.Last", bundle: .module)
        default: Text("Progress.YourSteps.Week.Ago \(weeksAgo)", bundle: .module)
        }
    }

    // MARK: The week

    private var week: some View {
        VStack(alignment: .leading, spacing: 16) {
            headline
            chart
        }
    }

    /// "5,300 steps a day on average", the number drawn large inside its phrase so the words
    /// around it keep their own order in every language; today's steps so far on the week's first
    /// day; and a plain line for a past week with nothing recorded.
    @ViewBuilder
    private var headline: some View {
        Group {
            switch steps.headline {
            case let .dailyAverage(average):
                Text("Progress.YourSteps.Average \(Self.emphasized(average))", bundle: .module)
            case let .todaySoFar(today):
                Text("Progress.YourSteps.TodaySoFar \(Self.emphasized(today))", bundle: .module)
            case .noSteps:
                Text("Progress.YourSteps.NoSteps", bundle: .module)
            }
        }
        .font(.body)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier(AccessibilityID.Progress.steps)
    }

    /// The week's bars, one element to VoiceOver that says each day in words.
    private var chart: some View {
        BarChartView(
            items: steps.days.enumerated().map { index, day in
                BarChartItem(
                    id: index,
                    value: day.steps,
                    // A day with nothing walked carries no number: "0" over an empty bar says less
                    // than the empty bar does.
                    valueLabel: day.steps > 0 ? day.steps.formatted(.number.locale(locale)) : "",
                    axisLabel: weekday(day.day, style: .abbreviated),
                    goal: day.goal
                )
            },
            minColumnWidth: Self.minimumColumnWidth,
            scrollAnchor: .leading,
            height: Self.chartHeight,
            animates: !reduceMotion,
            coloring: .goals
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Progress.YourSteps.Chart", bundle: .module))
        .accessibilityValue(spokenWeek)
    }

    // MARK: Words

    /// The week's days as VoiceOver reads them, one sentence each, the days still to come left out:
    /// the chart draws nothing for them.
    private var spokenWeek: Text {
        let sentences = steps.days.filter { !$0.isToCome }.map { spoken($0) }
        guard var joined = sentences.first else { return Text(verbatim: "") }
        for sentence in sentences.dropFirst() {
            joined = Text("Progress.YourSteps.Day.Join \(joined) \(sentence)", bundle: .module)
        }
        return joined
    }

    /// "Monday, 7,910 steps, goal met", "Tuesday, today, 4,300 of 6,700 steps", and a day before the
    /// plan without a goal: "Sunday, 5,580 steps".
    private func spoken(_ day: ProgressSteps.Day) -> Text {
        let weekdayName = Text(verbatim: weekday(day.day, style: .wide))
        let name = day.isToday ? Text("Progress.GoalsMet.Day.Today \(weekdayName)", bundle: .module) : weekdayName
        let walked = Text(day.steps, format: .number)
        guard let goal = day.goal else {
            return Text("Progress.YourSteps.Day.Steps \(name) \(walked)", bundle: .module)
        }
        if day.isMet {
            return Text("Progress.YourSteps.Day.Met \(name) \(walked)", bundle: .module)
        }
        return Text("Progress.YourSteps.Day.OfGoal \(name) \(walked) \(Text(goal, format: .number))", bundle: .module)
    }

    /// The day's weekday in the environment's language and calendar: "Mon", "Monday".
    private func weekday(_ day: DayKey, style: Date.FormatStyle.Symbol.Weekday) -> String {
        var counting = calendar
        counting.timeZone = timeZone
        let date = day.start(in: counting) ?? Date()
        var format = Date.FormatStyle.dateTime.weekday(style).locale(locale)
        format.calendar = counting
        format.timeZone = timeZone
        return date.formatted(format)
    }

    /// A number the words around it are read with, drawn large: the reference's "1,044 cals".
    private static func emphasized(_ value: Int) -> Text {
        Text(value, format: .number)
            .font(.largeTitle.weight(.bold).monospacedDigit())
            .foregroundStyle(.primary)
    }

    // MARK: Metrics

    static let chartHeight: CGFloat = 150
    /// Seven columns share the narrowest phone's card, about 311 pt: the chart's default 48 would
    /// make the week scroll there, cutting its first day off.
    static let minimumColumnWidth: CGFloat = 40
}

// MARK: - Changes

/// "Changes": how the reader's walking has moved, a row for each period - the average a day over
/// the last 7, 30 and 90 days against the same number of days before them, and since the plan
/// started - the reference's Weight Changes and Expenditure Changes, for steps.
///
///     Changes
///     Your average steps a day, compared with the days before.
///     ⟋   7 days                  ↗ Up
///          +600 a day
///     ⟍   30 days                 ↘ Down
///          −200 a day
///     ―   90 days                 → No change
///          +0 a day
///
/// **Up is the ring's green; Down and No change are in secondary ink** - a drop is stated plainly,
/// never in red. **The little line beside each row is decoration**: it draws the direction the words
/// already say, from one level to the other, and VoiceOver skips it.
///
/// **The period and its change stack**, where the reference puts them side by side: "Since your
/// plan started" beside a change a day and a direction does not fit the narrowest phone in any
/// language but Japanese and Chinese. At the accessibility text sizes the row stacks further, the
/// direction under the change.
///
/// **Each row is one element to VoiceOver**: "7 days, Up, +600 a day".
struct ChangesCard: View {

    let changes: ProgressChanges

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Progress.Changes.Title", bundle: .module)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(AccessibilityID.Progress.changes)
                Text("Progress.Changes.Line", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(changes.rows) { row in
                        stackedRow(row)
                    }
                }
            } else {
                // A grid, so every row's line and direction line up with the rows above them.
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 14) {
                    ForEach(changes.rows) { row in
                        GridRow(alignment: .center) {
                            ChangeGlyph(direction: row.direction)
                            periodAndChange(row)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                // The row's whole reading, carried by the one cell that is not
                                // decoration.
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(spoken(row))
                            direction(row)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
        .statCardSurface()
        .accessibilityElement(children: .contain)
    }

    /// A row at the accessibility text sizes: the line and the period, then the change, then the
    /// direction, each on a line of its own.
    private func stackedRow(_ row: ProgressChanges.Row) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                ChangeGlyph(direction: row.direction)
                period(row.period)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            change(row)
            direction(row)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(row))
    }

    /// "7 days" over "+600 a day".
    private func periodAndChange(_ row: ProgressChanges.Row) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            period(row.period)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            change(row)
        }
    }

    /// "+600 a day", in the primary ink for a rise and the secondary for a drop or no change.
    private func change(_ row: ProgressChanges.Row) -> some View {
        perDay(row.difference)
            .font(.body.weight(.semibold).monospacedDigit())
            .foregroundStyle(row.direction == .up ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// "↗ Up" in the ring's green, "↘ Down" and "→ No change" in secondary ink.
    private func direction(_ row: ProgressChanges.Row) -> some View {
        HStack(spacing: 4) {
            Image(systemName: Self.arrow(for: row.direction))
                .accessibilityHidden(true)
            directionName(row.direction)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(row.direction == .up ? Color.green : Color.secondary)
        .fixedSize()
    }

    // MARK: Words

    /// "7 days", or "Since your plan started".
    private func period(_ period: ProgressChanges.Period) -> Text {
        switch period {
        case let .days(count):
            Text("Progress.Changes.Days \(count)", bundle: .module)
        case .sincePlanStarted:
            Text("Progress.Changes.SincePlanStarted", bundle: .module)
        }
    }

    /// "+600 a day", "-200 a day", "+0 a day": the change, always signed. A bare "0 a day" beside
    /// "No change" could be read as no walking at all.
    private func perDay(_ difference: Int) -> Text {
        Text(
            "Progress.Changes.PerDay \(Text(difference, format: .number.sign(strategy: .always(includingZero: true))))",
            bundle: .module
        )
    }

    private func directionName(_ direction: ProgressChanges.Direction) -> Text {
        switch direction {
        case .up:       Text("Progress.Changes.Up", bundle: .module)
        case .down:     Text("Progress.Changes.Down", bundle: .module)
        case .noChange: Text("Progress.Changes.NoChange", bundle: .module)
        }
    }

    /// "7 days, Up, +600 a day".
    private func spoken(_ row: ProgressChanges.Row) -> Text {
        Text(
            "Progress.Changes.Row \(period(row.period)) \(directionName(row.direction)) \(perDay(row.difference))",
            bundle: .module
        )
    }

    static func arrow(for direction: ProgressChanges.Direction) -> String {
        switch direction {
        case .up:       "arrow.up.right"
        case .down:     "arrow.down.right"
        case .noChange: "arrow.right"
        }
    }
}

/// The little line beside a row of Changes: from the level the days before stood at to the level
/// the period stands at, over a soft fill - the direction the row's words say, drawn. Decoration:
/// VoiceOver skips it, and its shape is the direction's, never the period's own days.
struct ChangeGlyph: View {

    let direction: ProgressChanges.Direction

    var body: some View {
        let ink = direction == .up ? Color.green : Color.secondary
        ZStack {
            ChangeCurve(direction: direction, closed: true)
                .fill(ink.opacity(0.18))
            ChangeCurve(direction: direction, closed: false)
                .stroke(ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .accessibilityHidden(true)
    }

    static let size = CGSize(width: 32, height: 22)
}

/// The line a `ChangeGlyph` draws: an eased curve from one level to the other, flat for no change,
/// and closed to the bottom edge for its fill.
struct ChangeCurve: Shape {

    let direction: ProgressChanges.Direction
    let closed: Bool

    func path(in rect: CGRect) -> Path {
        let high = rect.minY + rect.height * 0.2
        let low = rect.minY + rect.height * 0.8
        let level = rect.minY + rect.height * 0.45
        let from: CGFloat
        let to: CGFloat
        switch direction {
        case .up:
            from = low
            to = high
        case .down:
            from = high
            to = low
        case .noChange:
            from = level
            to = level
        }
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: from))
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: to),
            control1: CGPoint(x: rect.midX, y: from),
            control2: CGPoint(x: rect.midX, y: to)
        )
        if closed {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}
