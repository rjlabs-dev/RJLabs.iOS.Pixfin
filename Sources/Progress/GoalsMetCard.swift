import Models
import SharedUI
import SwiftUI

/// "Goals met", at the top of the tab: every day the reader has walked their plan, counted, and
/// this week a day at a time - the reference's Day Streak card, with nothing to lose.
///
///     12 goals met
///     Every day you walk your plan counts, and none are ever lost.
///       M     T     W     T     F     S     S
///      (✓)   (◔)   (✓)   (◑)   ( )   ( )   ( )
///
/// **A count, never a streak.** It only goes up, and the line under it says so, which is the
/// tour's promise said once more. **Before the first goal met** the count gives way to what earns
/// one, rather than a zero. **The week** is the locale's, its first weekday first, each day under
/// the tank's own ring (`DailyWalkRing`): the check for a day that met its goal, the way there for
/// one short of it - today as far as it has got - and an empty track for a day to come or before
/// the plan started. No red, no cross, and nothing called missed.
///
/// Full width, and no title above it: the count is its own heading.
struct GoalsMetCard: View {

    /// The count and the week, or `nil` while the plan's first day is not known yet.
    let goalsMet: ProgressGoalsMet?
    /// What the plan's cards draw, by steps access and the read.
    let content: ProgressFeature.PlanCards
    /// The day the tab counts from: the placeholder's week while it waits.
    let today: DayKey
    let onConnectHealth: () -> Void

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        Group {
            switch content {
            case .connectPrompt:
                ConnectAppleHealthPrompt(onConnect: onConnectHealth)
            case .waiting, .plan:
                if content == .plan, let goalsMet {
                    counted(goalsMet)
                } else {
                    // The read, or the plan's first day, is on its way: the card as it will be laid
                    // out, with nothing to read in it - a count before the reader's week is not
                    // theirs.
                    counted(.placeholder(today: today, calendar: .current))
                        .redacted(reason: .placeholder)
                        .opacity(0.4)
                        .accessibilityHidden(true)
                        .overlay { ProgressView() }
                }
            }
        }
        .statCardSurface()
    }

    private func counted(_ goalsMet: ProgressGoalsMet) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                heading(goalsMet.count)
                Text("Progress.GoalsMet.Line", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            week(goalsMet.week)
        }
    }

    // MARK: The count

    /// "12 goals met", the count inside its phrase so the plural can follow it and the CJK
    /// catalogs can put it after their words. Before the first goal met, what earns one.
    private func heading(_ count: Int) -> some View {
        Group {
            if count > 0 {
                Text("Progress.GoalsMet \(count)", bundle: .module)
                    .font(.title.weight(.bold).monospacedDigit())
            } else {
                Text("Progress.GoalsMet.None", bundle: .module)
                    .font(.title3.weight(.semibold))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier(AccessibilityID.Progress.goalsMet)
    }

    // MARK: This week

    /// Seven columns, a weekday's initial over its ring - each one element to VoiceOver, which
    /// says in words what the ring shows.
    private func week(_ days: [ProgressGoalsMet.Day]) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(days) { day in
                VStack(spacing: 8) {
                    Text(verbatim: initial(of: day.day))
                        .font(day.isToday ? Font.caption.weight(.bold) : Font.caption.weight(.medium))
                        .foregroundStyle(day.isToday ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary)
                    DailyWalkRing(
                        fraction: fraction(of: day.status),
                        isMet: day.status == .met,
                        ground: .plain,
                        diameter: Self.ringDiameter
                    )
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(day))
            }
        }
    }

    /// The share of the ring the day fills: the way to its goal, or nothing.
    private func fraction(of status: ProgressGoalsMet.Day.Status) -> Double {
        switch status {
        case .met: 1
        case let .partway(fraction): fraction
        case .toCome, .beforePlan: 0
        }
    }

    /// The day's weekday as one letter, or one character: "M", "月", "一".
    private func initial(of day: DayKey) -> String {
        var writing = counting
        writing.locale = locale
        guard let date = day.start(in: counting) else { return "" }
        let symbols = writing.veryShortStandaloneWeekdaySymbols
        let index = counting.component(.weekday, from: date) - 1
        return symbols.indices.contains(index) ? symbols[index] : ""
    }

    /// "Monday, goal met", "Tuesday, 60% of the goal", "Friday, still to come", and today's said
    /// as today.
    private func spoken(_ day: ProgressGoalsMet.Day) -> Text {
        let date = day.day.start(in: counting) ?? Date()
        let weekday = Text(date, format: .dateTime.weekday(.wide))
        let name = day.isToday ? Text("Progress.GoalsMet.Day.Today \(weekday)", bundle: .module) : weekday
        switch day.status {
        case .met:
            return Text("Progress.GoalsMet.Day.Met \(name)", bundle: .module)
        case let .partway(fraction):
            // Rounded down, so a day a few steps short never reads as all of the way.
            let percent = Int((fraction * 100).rounded(.down))
            return Text("Progress.GoalsMet.Day.Partway \(name) \(Text(percent, format: .percent))", bundle: .module)
        case .toCome:
            return Text("Progress.GoalsMet.Day.ToCome \(name)", bundle: .module)
        case .beforePlan:
            return Text("Progress.GoalsMet.Day.BeforePlan \(name)", bundle: .module)
        }
    }

    /// The calendar the days are read in, with the environment's time zone.
    private var counting: Calendar {
        var counting = calendar
        counting.timeZone = timeZone
        return counting
    }

    /// Big enough to read as a day across a phone's width, where seven columns share about 310 pt.
    static let ringDiameter: CGFloat = 28
}
