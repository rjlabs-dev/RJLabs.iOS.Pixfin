import Charts
import Models
import Progression
import SharedUI
import SwiftUI

// MARK: - Your plan

/// "Your plan": today's goal, what is left of today's walk, the plan's bar from where it started
/// to 8,000 a day, the day it gets there, and how it is set - the reference's Current Weight card,
/// kept for a plan. The plan page's promise, kept every day after the tour.
///
///     Your plan                                 ( about 25 min left )
///     5,300 steps a day
///     [===========-------------------------------------------------]
///     Start: 4,800                                      Target: 8,000
///     8,000 steps a day by Sunday, November 22, if you walk your plan.
///     (i) How we set it
///
/// **The number is today's goal**, the one under the tank's steps bar, and the pill is today's walk
/// in the tank's own words (`DailyWalkStatusText`). **The sentence is the plan page's, counted from
/// today** (`WalkPlanWords`), so it moves as the reader walks, as the reference's "At your goal by"
/// does. **The bar waits** until the plan's first day is known, the first seconds of a first
/// launch; the number and the sentence do not need it.
///
/// **A plan that started at 8,000 a day or past it gets the plan page's scale instead of the bar**
/// (`WalkPlanTargetScale`): "Your plan: 11,500" pointed at past "Target: 8,000". A bar from its
/// start would put the larger number under the left end and 8,000 under the right, and read as a
/// fall. A plan that started short of 8,000 and climbed past it keeps its bar, full: its start is
/// still where it began.
struct YourPlanCard: View {

    let plan: ProgressPlan
    let content: ProgressFeature.PlanCards
    @Binding var showsHowWeSetIt: Bool
    let onConnectHealth: () -> Void

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            switch content {
            case .connectPrompt:
                ConnectAppleHealthPrompt(onConnect: onConnectHealth)
            case .waiting:
                // Laid out as it will be, so the card does not grow when the read lands, but
                // with nothing to read in it: a starter goal drawn before the reader's week is
                // not their plan.
                numbers
                    .redacted(reason: .placeholder)
                    .opacity(0.4)
                    .accessibilityHidden(true)
                    .overlay { ProgressView() }
            case .plan:
                numbers
                WalkPlanHowWeSetIt(
                    isExpanded: $showsHowWeSetIt,
                    goalWindowDays: StepPace.windowDays,
                    target: WalkPlanProjection.targetSteps,
                    ink: .plain
                )
                .accessibilityIdentifier(AccessibilityID.Progress.planHowWeSetIt)
            }
        }
        .statCardSurface()
        // A container, so VoiceOver can read the goal before the pill beside the title: "Your
        // plan", "5,300 steps a day", "about 25 minutes left", then the rest in order.
        .accessibilityElement(children: .contain)
    }

    // MARK: The title and the pill

    /// The title, with today's walk beside it where the two fit and under it where they do not -
    /// a long unit ("noch etwa 1 Std., 5 Min.") beside a long title can outrun a phone.
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                title
                Spacer(minLength: 8)
                todayPill
            }
            VStack(alignment: .leading, spacing: 8) {
                title
                todayPill
            }
        }
    }

    private var title: some View {
        Text("Progress.Plan.Title", bundle: .module)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
            .accessibilitySortPriority(3)
    }

    /// Today's walk: "about 25 min left", then "Goal met" with the check the tank's ring turns
    /// into. Only over the plan's numbers: a prompt or a card still waiting has no walk to state.
    @ViewBuilder
    private var todayPill: some View {
        if content == .plan {
            PlanPill {
                HStack(spacing: 5) {
                    if plan.walk.isMet {
                        Image(systemName: "checkmark.circle.fill")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color.white, Color.green)
                            .accessibilityHidden(true)
                    }
                    DailyWalkStatusText(isMet: plan.walk.isMet, minutesLeft: plan.walk.minutesLeft)
                        .foregroundStyle(plan.walk.isMet ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.Progress.planToday)
            .accessibilitySortPriority(1)
        }
    }

    // MARK: The numbers

    private var numbers: some View {
        VStack(alignment: .leading, spacing: 12) {
            goalLine
            bar
            targetLine
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "5,300 steps a day", the number drawn large inside its phrase, so the words around it keep
    /// their own order in every language ("1日5,300歩", "每天 5,300 步"): the words the share card
    /// posts under "My plan" (`WalkPlanWords`).
    private var goalLine: some View {
        WalkPlanWords.dailyGoal(
            Text(plan.todayGoal, format: .number).font(.largeTitle.weight(.bold).monospacedDigit())
        )
        .font(.title3.weight(.semibold))
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier(AccessibilityID.Progress.plan)
        .accessibilitySortPriority(2)
    }

    /// The bar from the goal the plan started at to 8,000, filled to today's goal, over "Start:
    /// 4,800" and "Target: 8,000" - the labels the share card's bar carries too (`WalkPlanWords`).
    /// The start's number is not drawn until its day is known. For a plan that started at 8,000 or
    /// past it, today's goal against 8,000 on the scale instead. One element to VoiceOver, the two
    /// labels: the bar is the same statement drawn.
    private var bar: some View {
        VStack(alignment: .leading, spacing: 8) {
            if plan.startedAtOrPastTarget {
                WalkPlanTargetScale(
                    goal: plan.todayGoal,
                    target: WalkPlanProjection.targetSteps,
                    ink: .plain
                )
            } else {
                PlanBar(fraction: plan.barFraction)
                    .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    if let start = plan.start {
                        WalkPlanWords.barStart(Self.emphasized(start.goal))
                    }
                    Spacer(minLength: 0)
                    WalkPlanWords.barTarget(Self.emphasized(WalkPlanProjection.targetSteps))
                }
                .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    /// "8,000 steps a day by Sunday, November 22, if you walk your plan", counted from today.
    private var targetLine: Text {
        var counting = calendar
        counting.timeZone = timeZone
        return WalkPlanWords.targetLine(
            goal: plan.todayGoal,
            target: WalkPlanProjection.targetSteps,
            daysToTarget: plan.daysToTarget,
            from: plan.walk.day.start(in: counting) ?? Date(),
            locale: locale,
            calendar: calendar,
            timeZone: timeZone
        )
    }

    /// A number the label around it is read with, in the label's own words: the reference's
    /// "Start: **94 kg**".
    private static func emphasized(_ value: Int) -> Text {
        Text(value, format: .number)
            .fontWeight(.semibold)
            .foregroundStyle(.primary)
    }
}

// MARK: - Plan progress

/// "Plan progress": the plan's goal on every day since it started, and where walking it leads -
/// the reference's Weight Progress card, with how far it has come in the pill.
///
///     Plan progress                           ( ⚑ 35% of the way )
///                                                     Target: 8,000
///     (the goal each day, solid) · (today) - - - (the rise) - - - -
///     Start: 4,800
///     Sep 12                  Sep 26                        Nov 22
///
/// **The rise always starts from today** (`ProgressPlan.rise`), so a reader behind what the tour
/// first promised is never drawn a gap for it. **Quiet axes**, like the plan page's chart: the
/// numbers on the line itself, each with its name - "Start: 4,800", "Target: 8,000" - and dates
/// only at the start, today and the day the plan arrives, the ones that collide giving way. **No
/// range selector**: the line starts where the plan did, so every range would draw the same line
/// for months.
///
/// **One element to VoiceOver**, read as its title, the percentage and the plan's sentence: the
/// chart says in words what it shows.
struct PlanProgressCard: View {

    let plan: ProgressPlan
    let content: ProgressFeature.PlanCards
    let onConnectHealth: () -> Void

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    /// The chart has a plan to draw: the read has landed and the plan's first day is known.
    private var drawsPlan: Bool {
        content == .plan && plan.start != nil
    }

    var body: some View {
        if drawsPlan {
            card
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.Progress.planProgress)
        } else {
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            switch content {
            case .connectPrompt:
                ConnectAppleHealthPrompt(onConnect: onConnectHealth)
            case .waiting, .plan:
                if drawsPlan {
                    chart
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(targetLine)
                } else {
                    // The read or the plan's first day is still on its way: the chart as a first
                    // day would draw it, with nothing to read in it.
                    chart
                        .opacity(0.4)
                        .accessibilityHidden(true)
                        .overlay { ProgressView() }
                }
            }
        }
        .statCardSurface()
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                title
                Spacer(minLength: 8)
                percentPill
            }
            VStack(alignment: .leading, spacing: 8) {
                title
                percentPill
            }
        }
    }

    private var title: some View {
        Text("Progress.PlanProgress.Title", bundle: .module)
            .font(.title3.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    /// "35% of the way", behind a flag. None for a plan that started at 8,000 a day or more, which
    /// had no way to go, and none while the chart waits.
    @ViewBuilder
    private var percentPill: some View {
        if drawsPlan, let percent = plan.percentOfTheWay {
            PlanPill {
                HStack(spacing: 5) {
                    Image(systemName: "flag")
                        .accessibilityHidden(true)
                    Text(
                        "Progress.PlanProgress.Percent \(Text(percent, format: .percent).fontWeight(.semibold).foregroundStyle(.primary))",
                        bundle: .module
                    )
                }
                .foregroundStyle(.secondary)
            }
        }
    }

    /// The chart, from the plan - or, until its first day is known, from today as though it were
    /// the first day.
    private var chart: some View {
        let walked = plan.walked.isEmpty
            ? [WalkPlanProjection.Point(day: 0, steps: plan.todayGoal)]
            : plan.walked
        var counting = calendar
        counting.timeZone = timeZone
        let startDay = plan.start?.day ?? plan.walk.day
        return PlanProgressChart(
            walked: walked,
            rise: plan.rise,
            todayIndex: plan.todayIndex,
            arrivalIndex: plan.arrivalIndex,
            startDate: startDay.start(in: counting) ?? Date(),
            locale: locale,
            calendar: counting
        )
    }

    /// The plan's sentence, which the chart is read as.
    private var targetLine: Text {
        var counting = calendar
        counting.timeZone = timeZone
        return WalkPlanWords.targetLine(
            goal: plan.todayGoal,
            target: WalkPlanProjection.targetSteps,
            daysToTarget: plan.daysToTarget,
            from: plan.walk.day.start(in: counting) ?? Date(),
            locale: locale,
            calendar: calendar,
            timeZone: timeZone
        )
    }
}

/// The line on Plan progress: the goal each day from the plan's first day to today, solid, over a
/// soft fill; from today the plan page's rise to 8,000 a day, dashed; and the target as a dashed
/// rule. The start and today are points, the start labelled "Start: 4,800" and the rule "Target:
/// 8,000" - named, as the plan page's line's numbers are (`WalkPlanBarLabel`), because a bare number
/// at each end of a line reads as where the line goes: for a plan that started past 8,000, a fall
/// from its start to the target.
struct PlanProgressChart: View {

    /// The goal each day from the plan's first day through today, `day` counted from the first.
    let walked: [WalkPlanProjection.Point]
    /// From today to the day the goal reaches the target; empty once it has.
    let rise: [WalkPlanProjection.Point]
    let todayIndex: Int
    let arrivalIndex: Int?
    /// The plan's first day, which `day` `0` is.
    let startDate: Date
    let locale: Locale
    /// The calendar the days are counted and written in, its time zone set.
    let calendar: Calendar

    var body: some View {
        let target = WalkPlanProjection.targetSteps
        let steps = walked.map(\.steps) + rise.map(\.steps) + [target]
        let low = steps.min() ?? target
        let high = steps.max() ?? target
        let margin = max(Self.minimumMargin, (high - low) / 4)
        let bottom = max(0, low - margin)
        let lastDay = max(1, arrivalIndex ?? todayIndex)
        let start = walked.first
        let today = walked.last
        // Labels go on the side of the line they cannot sit on: the start's below a start under
        // the rule and above one over it, and the rule's above unless the line ends on or over
        // it at the right-hand edge, where the rule's label is.
        let startIsPastTarget = (start?.steps ?? 0) >= target
        let endsOnTheRule = rise.isEmpty && (today?.steps ?? 0) >= target

        Chart {
            ForEach(walked, id: \.day) { point in
                AreaMark(
                    x: .value(WalkPlanWords.chartDay, point.day),
                    yStart: .value(WalkPlanWords.chartFloor, bottom),
                    yEnd: .value(WalkPlanWords.chartSteps, point.steps)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.accentColor.opacity(0.3), Color.accentColor.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value(WalkPlanWords.chartDay, point.day),
                    y: .value(WalkPlanWords.chartSteps, point.steps),
                    series: .value(WalkPlanWords.chartPlan, "walked")
                )
                .foregroundStyle(Color.accentColor)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }

            ForEach(rise, id: \.day) { point in
                LineMark(
                    x: .value(WalkPlanWords.chartDay, point.day),
                    y: .value(WalkPlanWords.chartSteps, point.steps),
                    series: .value(WalkPlanWords.chartPlan, "rise")
                )
                .foregroundStyle(Color.accentColor.opacity(0.6))
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round, dash: [5, 6]))
            }

            RuleMark(y: .value(WalkPlanWords.chartTarget, target))
                .foregroundStyle(.secondary)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .annotation(position: endsOnTheRule ? .bottom : .top, alignment: .trailing, spacing: 4) {
                    WalkPlanBarLabel(.target, value: target, ink: .plain)
                        .font(.caption)
                }

            if let start {
                PointMark(
                    x: .value(WalkPlanWords.chartDay, start.day),
                    y: .value(WalkPlanWords.chartSteps, start.steps)
                )
                .foregroundStyle(Color.accentColor)
                .symbolSize(Self.pointSize)
                .annotation(position: startIsPastTarget ? .top : .bottom, alignment: .leading, spacing: 4) {
                    WalkPlanBarLabel(.start, value: start.steps, ink: .plain)
                        .font(.caption)
                }
            }

            if let today, today.day != start?.day {
                PointMark(
                    x: .value(WalkPlanWords.chartDay, today.day),
                    y: .value(WalkPlanWords.chartSteps, today.steps)
                )
                .foregroundStyle(Color.accentColor)
                .symbolSize(Self.pointSize)
            }
        }
        .chartXAxis {
            AxisMarks(values: labelDays) { value in
                if let day = value.as(Int.self) {
                    AxisValueLabel(
                        anchor: anchor(for: day, lastDay: lastDay),
                        collisionResolution: .greedy(priority: priority(for: day))
                    ) {
                        Text(verbatim: label(for: day))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .chartYAxis(.hidden)
        // Room at both ends for the points, which would otherwise be cut in half at the edges.
        .chartXScale(domain: 0...lastDay, range: .plotDimension(padding: 8))
        .chartYScale(domain: bottom...(high + margin))
        .frame(height: Self.height)
    }

    /// The days that carry a date: the plan's first, today, and the day it arrives.
    private var labelDays: [Int] {
        Array(Set([0, todayIndex] + (arrivalIndex.map { [$0] } ?? []))).sorted()
    }

    /// Where a colliding label gives way: today's stays, then the start's, then the arrival's,
    /// which the plan's sentence names in words anyway.
    private func priority(for day: Int) -> Double {
        if day == todayIndex { return 3 }
        if day == 0 { return 2 }
        return 1
    }

    /// The first day's label runs right from its point and the last's left from it, so neither
    /// hangs off the card's edge.
    private func anchor(for day: Int, lastDay: Int) -> UnitPoint {
        if day == 0 { return .topLeading }
        if day >= lastDay { return .topTrailing }
        return .top
    }

    /// "Sep 12", "12. Sept.", "9月12日": the day `day` days into the plan.
    private func label(for day: Int) -> String {
        let date = calendar.date(byAdding: .day, value: day, to: startDate) ?? startDate
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day().locale(locale)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }

    static let height: CGFloat = 150
    /// The least room above and below the line and the rule, in steps: a plan a hundred steps
    /// short of the target still draws two lines, not one.
    static let minimumMargin = 400
    static let pointSize: CGFloat = 60
}

// MARK: - Pieces

/// The reference's pill: a short fact in a grey capsule at a card's top-right.
struct PlanPill<Content: View>: View {

    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .font(.subheadline)
            // One line beside the title; under it, where the header puts it when the two do not
            // fit side by side (`ViewThatFits`), a second line before anything is cut off - which
            // only the largest text sizes need.
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color(.tertiarySystemFill)))
    }
}

/// Your plan's bar: a track from the start's goal to 8,000, filled to today's.
private struct PlanBar: View {

    /// `0...1`, or `nil` while the plan's first day is not known, when the track is drawn alone.
    let fraction: Double?

    private static let height: CGFloat = 8

    var body: some View {
        Capsule()
            .fill(Color(.tertiarySystemFill))
            .frame(height: Self.height)
            .overlay(alignment: .leading) {
                if let fraction, fraction > 0 {
                    GeometryReader { proxy in
                        // Never narrower than it is tall, so a plan a few steps along still
                        // shows a rounded start rather than a sliver.
                        Capsule()
                            .fill(Color.accentColor)
                            .frame(width: max(Self.height, proxy.size.width * fraction))
                    }
                }
            }
    }
}
