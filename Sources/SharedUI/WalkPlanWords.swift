#if os(iOS)
import SwiftUI

/// The words about the reader's walking plan that two surfaces say, said one way: where the plan
/// goes and the day it gets there, and how it is set, which onboarding's plan page says before the
/// price and the Progress tab's Your plan card again on every day after it; and a day's goal, the
/// ends of the plan's bar, the plan's own mark on its scale and the goals met so far, which the
/// Progress tab says and its share card posts.
///
/// **In SharedUI because both surfaces say them and neither may import the other** - the rule
/// `StepPace` keeps in `Progression` for the plan's numbers. SharedUI links no `Progression`, so
/// the numbers come in from the callers: the target, the days to it, and the week the goal is read
/// over. Every caller passes the same ones (`WalkPlanProjection.targetSteps`,
/// `WalkPlanProjection.daysToTarget(fromGoal:)`, `StepPace.windowDays`), which is what keeps the
/// words and the arithmetic in step.
public enum WalkPlanWords {

    // Labels shared by the walking-plan charts in Onboarding and Progress.
    public static var chartDay: Text { Text("WalkPlan.Chart.Day", bundle: .module) }
    public static var chartFloor: Text { Text("WalkPlan.Chart.Floor", bundle: .module) }
    public static var chartPlan: Text { Text("WalkPlan.Chart.Plan", bundle: .module) }
    public static var chartSteps: Text { Text("WalkPlan.Chart.Steps", bundle: .module) }
    public static var chartTarget: Text { Text("WalkPlan.Chart.Target", bundle: .module) }

    /// "5,300 steps a day": a day's goal, with `number` - the goal, formatted by the caller and set
    /// in its own font - inside its phrase, so the words keep their own order around it in every
    /// language ("1日5,300歩", "每天 5,300 步"). Your plan's big line, and the share card's.
    public static func dailyGoal(_ number: Text) -> Text {
        Text("WalkPlan.DailyGoal \(number)", bundle: .module)
    }

    /// "Start: 4,800", under the left end of the plan's bar: the goal the plan had on its first day,
    /// `number` set as the caller sets it.
    public static func barStart(_ number: Text) -> Text {
        Text("WalkPlan.Bar.Start \(number)", bundle: .module)
    }

    /// "Target: 8,000", under the right end of the plan's bar: the daily goal it rises toward.
    public static func barTarget(_ number: Text) -> Text {
        Text("WalkPlan.Bar.Target \(number)", bundle: .module)
    }

    /// "Your plan: 11,100", over the plan's own pointer on its scale (`WalkPlanTargetScale`): the
    /// plan's daily goal, `number` set as the caller sets it.
    public static func barPlan(_ number: Text) -> Text {
        Text("WalkPlan.Bar.Plan \(number)", bundle: .module)
    }

    /// "12 goals met": the days since the plan started that met their goal, `count` inside its
    /// phrase so the plural can follow it. At least one - before the first, the tab says what earns
    /// one instead and the share card leaves the line out.
    public static func goalsMet(_ count: Int) -> Text {
        Text("WalkPlan.GoalsMet \(count)", bundle: .module)
    }

    /// "8,000 steps a day by Sunday, November 8, if you walk your plan", or, for a plan already past
    /// the target, "Your plan is already above 8,000 steps a day. Walk it to stay there." - "already
    /// at" for a plan of exactly 8,000.
    ///
    /// `goal` is the plan's daily goal, which says whether a plan with no day to name is past the
    /// target or on it. `daysToTarget` is how many days from `today` the plan reaches `target` at the
    /// goal it has today, or `nil` once it has. The day is counted in `calendar` and `timeZone` and
    /// written in `locale`: the caller's environment, as a `Text` of a date would read them.
    ///
    /// **The plan is the subject once it is there, never the reader.** A plan is the reader's
    /// average plus a few minutes of walking, so a plan past 8,000 a day does not mean the reader
    /// walks that much yet. The sentence it replaced, "Your plan already reaches 8,000 steps a day.
    /// Keep it there.", also read as keeping the plan *at* 8,000, beside a line that seemed to fall
    /// to it.
    ///
    /// **The day carries its weekday**, so it reads without an article in every language: an
    /// Italian date takes "il" or "l'" by its number ("entro l'8 novembre", "entro il 9
    /// novembre"), which one format cannot choose, and "entro domenica 8 novembre" needs neither.
    public static func targetLine(
        goal: Int,
        target: Int,
        daysToTarget: Int?,
        from today: Date,
        locale: Locale,
        calendar: Calendar,
        timeZone: TimeZone
    ) -> Text {
        let targetText = Text(target, format: .number)
        var counting = calendar
        counting.timeZone = timeZone
        guard let arrival = arrival(daysToTarget: daysToTarget, from: today, calendar: counting) else {
            return goal > target
                ? Text("WalkPlan.Target.Above \(targetText)", bundle: .module)
                : Text("WalkPlan.Target.At \(targetText)", bundle: .module)
        }
        let day = Text(verbatim: arrivalDay(arrival, locale: locale, calendar: counting))
        return Text("WalkPlan.Target.Date \(targetText) \(day)", bundle: .module)
    }

    /// The day a plan `daysToTarget` days short of its target gets there, counted from `today` in
    /// `calendar`, or `nil` for a plan already there.
    public static func arrival(daysToTarget: Int?, from today: Date, calendar: Calendar) -> Date? {
        guard let daysToTarget else { return nil }
        return calendar.date(byAdding: .day, value: daysToTarget, to: today)
    }

    /// The day the plan reaches its target, as `locale` writes a weekday, a day and a month -
    /// "Sunday, November 8", "Sonntag, 8. November", "domingo, 8 de noviembre" - with the day
    /// and the month tied together by no-break spaces, so a line never wraps between them.
    ///
    /// **Only the day and the month.** Tied to its weekday as well, the whole date moves to the
    /// next line as one block and leaves the sentence's last word alone on a line of its own. The
    /// fields are the formatter's own (`dateField`), since the day comes before the month in some
    /// languages and after it in others, and a weekday can stand beside either.
    public static func arrivalDay(_ arrival: Date, locale: Locale, calendar: Calendar) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide).locale(locale)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        let formatted = arrival.formatted(style.attributedStyle)
        let runs = formatted.runs.map { run in
            (text: String(formatted[run.range].characters), field: run.dateField)
        }
        var result = ""
        for (index, run) in runs.enumerated() {
            guard run.field == nil else {
                result += run.text
                continue
            }
            // A literal between two fields: tied only where those are the day and the month.
            let before = runs[..<index].last { $0.field != nil }?.field
            let after = runs[(index + 1)...].first { $0.field != nil }?.field
            let joinsDayAndMonth = (before == .day && after == .month) || (before == .month && after == .day)
            result += joinsDayAndMonth ? run.text.replacingOccurrences(of: " ", with: "\u{00A0}") : run.text
        }
        return result
    }
}

/// Which ink the plan's words, its scale and its labels take, on the two grounds they are drawn on.
public enum WalkPlanInk: Sendable {
    /// Over a live water scene: the plan page's adaptive white (`sceneOverlayForegroundStyle`).
    case overWater
    /// On a plain card: the system's own.
    case plain
}

/// "How we set it": how the daily goal is worked out, and the study behind the target it rises
/// toward - the reference app's "How we make recommendations", open only when the reader opens it.
/// At the foot of onboarding's plan page, and on the Progress tab's Your plan card.
///
/// **The system's disclosure**, so VoiceOver says whether it is open without the screen having to.
/// An id put on this view lands on the group, which hands it to the row that opens it and to the
/// words it shows. Whether it is open is the caller's to hold, so a snapshot can draw it open.
public struct WalkPlanHowWeSetIt: View {

    /// Which ink the words take. On a plain card the row that opens it is tinted like any control.
    public typealias Ink = WalkPlanInk

    @Binding private var isExpanded: Bool
    /// The days the goal is averaged over: `StepPace.windowDays`.
    private let goalWindowDays: Int
    /// The daily goal the plan rises toward: `WalkPlanProjection.targetSteps`.
    private let target: Int
    private let ink: Ink

    public init(isExpanded: Binding<Bool>, goalWindowDays: Int, target: Int, ink: Ink) {
        self._isExpanded = isExpanded
        self.goalWindowDays = goalWindowDays
        self.target = target
        self.ink = ink
    }

    public var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 8) {
                Text("WalkPlan.HowWeSetIt.Goal \(goalWindowDays)", bundle: .module)
                Text("WalkPlan.HowWeSetIt.Target \(Text(target, format: .number))", bundle: .module)
            }
            .font(.subheadline)
            .walkPlanInk(ink, secondary: true)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        } label: {
            Label {
                Text("WalkPlan.HowWeSetIt", bundle: .module)
            } icon: {
                Image(systemName: "info.circle")
            }
            .font(.subheadline.weight(.semibold))
            .walkPlanInk(ink, secondary: false)
        }
    }
}

private extension View {

    /// The ink `WalkPlanHowWeSetIt` draws its words in. Fixed for a screen's whole life, so the
    /// branch never flips under a drawn view.
    @ViewBuilder
    func walkPlanInk(_ ink: WalkPlanHowWeSetIt.Ink, secondary: Bool) -> some View {
        switch ink {
        case .overWater:
            sceneOverlayForegroundStyle(secondary: secondary)
        case .plain:
            if secondary {
                foregroundStyle(.secondary)
            } else {
                self
            }
        }
    }
}
#endif
