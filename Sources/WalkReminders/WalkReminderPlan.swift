import AppDependencies
import Foundation
import Models
import Progression
import SharedUI
#if os(iOS)
import UIKit
#endif

/// The creature a walk reminder speaks for: its name for the title, its picture for the
/// attachment, and - while its tank is running - what today's walk buys it.
public struct WalkReminderCompanion: Equatable, Sendable {

    /// What the projection line needs from the running tank. `nil` when there is no tank to
    /// project on yet: onboarding sets a reminder before the purchase starts one.
    public struct Progress: Equatable, Sendable {
        public let stepDelta: Int
        public let tankOrdinal: Int
        public let growthSegmentsPerBar: Int

        public init(stepDelta: Int, tankOrdinal: Int, growthSegmentsPerBar: Int) {
            self.stepDelta = stepDelta
            self.tankOrdinal = tankOrdinal
            self.growthSegmentsPerBar = growthSegmentsPerBar
        }
    }

    public let name: String
    public let species: Species
    public let variantID: String?
    public let progress: Progress?

    public init(name: String, species: Species, variantID: String? = nil, progress: Progress? = nil) {
        self.name = name
        self.species = species
        self.variantID = variantID
        self.progress = progress
    }

    /// The running tank's creature, or `nil` for a tank that has finished - its creature has
    /// grown up, and walking grows nothing until the next tank starts, so the reminder goes
    /// back to the words that are true whatever there is.
    ///
    /// `lifetimeSteps` is `@Shared(.currentLifetimeSteps)`, which counts from the tank's start.
    public init?(tank: Tank?, lifetimeSteps: Int) {
        guard let tank, !tank.isCompleted else { return nil }
        let name = tank.companionName.trimmingCharacters(in: .whitespaces)
        self.init(
            name: name.isEmpty ? tank.companionSpecies.defaultCompanionName : name,
            species: tank.companionSpecies,
            variantID: tank.variantID,
            progress: Progress(
                stepDelta: max(0, lifetimeSteps - tank.tankStartStepsSnapshot),
                tankOrdinal: tank.tankOrdinal,
                growthSegmentsPerBar: tank.growthSegmentsPerBar
            )
        )
    }
}

/// Which walk reminders to queue, on which days, saying what.
///
/// **A rolling window of dated reminders, not a repeating one.** A repeating calendar
/// notification says the same words every day and cannot be skipped for one of them. Dated
/// ones can say what is true on their day and be left out of a day that does not need them:
///
/// - **None today once today's goal is met.** A reminder to walk, arriving after the walk,
///   is a nag. The tank re-queues the moment a read finds the goal met.
/// - **Today's say what today's walk buys** - "Sunny reaches the next stage by Thursday" -
///   from the same arithmetic as the line under the tank's bar. Only today's: the projection
///   counts from the steps walked so far, and a later day's would assume walks that have not
///   happened. The window is rebuilt far more often than daily - on every launch, background
///   ones included, and whenever the tank's reading of the walk changes - so most days'
///   reminders are rebuilt on their own day.
/// - **Every one names the companion** and carries its picture.
///
/// **The window is as long as iOS's queue allows**, capped at `longestWindowDays`. The system
/// keeps 64 pending notifications per app; `pendingBudget` leaves room for the trial reminder
/// and a margin. Somebody who does not open the app, and whose phone delivers no steps, for
/// longer than the window stops being reminded - which by then is the right answer anyway.
public enum WalkReminderPlan {

    /// Pending walk reminders the plan may queue at once, out of iOS's 64.
    public static let pendingBudget = 56

    /// The longest window, in days, whatever the budget would allow.
    public static let longestWindowDays = 28

    /// Days of reminders to queue for `enabledCount` reminders a day: the budget shared out,
    /// never less than today and tomorrow and never more than `longestWindowDays`.
    public static func windowDays(enabledCount: Int) -> Int {
        guard enabledCount > 0 else { return 0 }
        return min(longestWindowDays, max(2, pendingBudget / enabledCount))
    }

    /// Every request to queue, in time order.
    ///
    /// `goal` is the goal the tank last read (`@Shared(.dailyWalkGoal)`), `0` before one.
    /// `walk` is today's walk as the tank last read it, if any: what says whether today's goal
    /// is met, and what today's projection counts from.
    public static func requests(
        reminders: [WalkReminder],
        goal: Int,
        walk: DailyWalk?,
        companion: WalkReminderCompanion?,
        attachmentPNG: Data?,
        now: Date,
        calendar: Calendar = .current
    ) -> [WalkReminderRequest] {
        let enabled = reminders.filter(\.isEnabled)
            .sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
        let days = windowDays(enabledCount: enabled.count)
        guard days > 0 else { return [] }

        let today = DayKey(now, calendar: calendar)
        let todaysWalk = walk?.carried(to: today)
        let metToday = todaysWalk?.isMet == true && (todaysWalk?.goal ?? 0) > 0
        let startOfToday = calendar.startOfDay(for: now)

        let title = self.title(companion: companion)
        let laterBody = body(goal: goal, companion: companion, projection: nil, now: now, calendar: calendar)
        let todayBody = body(
            goal: goal,
            companion: companion,
            projection: projection(goal: goal, walk: todaysWalk, today: today, companion: companion),
            now: now,
            calendar: calendar
        )

        var requests: [WalkReminderRequest] = []
        for offset in 0..<days {
            if offset == 0, metToday { continue }
            guard let day = calendar.date(byAdding: .day, value: offset, to: startOfToday) else { continue }
            for reminder in enabled {
                guard
                    let fire = calendar.date(bySettingHour: reminder.hour, minute: reminder.minute, second: 0, of: day),
                    fire > now
                else { continue }
                requests.append(WalkReminderRequest(
                    reminderID: reminder.id,
                    fireDate: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire),
                    title: title,
                    body: offset == 0 ? todayBody : laterBody,
                    attachmentPNG: attachmentPNG
                ))
            }
        }
        return requests
    }

    /// What today's walk buys, or `nil` when there is nothing honest to say: no running tank,
    /// no goal, or a next stage more than a week away (`DailyWalkProjection`'s own rule).
    static func projection(
        goal: Int,
        walk: DailyWalk?,
        today: DayKey,
        companion: WalkReminderCompanion?
    ) -> DailyWalkProjection? {
        guard let progress = companion?.progress else { return nil }
        let walk = walk ?? DailyWalk(day: today, steps: 0, goal: goal)
        return DailyWalkProjection(
            walk: walk,
            stepDelta: progress.stepDelta,
            tankOrdinal: progress.tankOrdinal,
            growthSegmentsPerBar: progress.growthSegmentsPerBar
        )
    }

    // MARK: - Words
    //
    // Resolved here, in the app's language, and baked into the request: the notification
    // daemon would resolve a deferred key against the system language, which ignores the
    // per-app Preferred Language (see `WalkRemindersFeature.notificationTitle`).

    /// "Time for a walk with Sunny", or the unnamed title with no companion.
    public static func title(companion: WalkReminderCompanion?) -> String {
        guard let companion else { return WalkRemindersFeature.notificationTitle }
        return String(localized: "WalkReminders.Notification.Title.Named \(companion.name)", bundle: .module)
    }

    /// The day's steps, then what today's walk buys the companion or that every step counts:
    /// "4,800 steps today. Next stage by Thursday."
    ///
    /// **The name is the title's alone.** Said again here it filled the banner's two lines with
    /// the name twice and left no room for the number, which is the personal part. The body is
    /// written without it, as noun phrases that agree with nothing - the stage, never the
    /// creature - so no language has to give the creature a gender.
    ///
    /// With no goal yet, the goal-free body, which is true whatever the numbers are.
    public static func body(
        goal: Int,
        companion: WalkReminderCompanion?,
        projection: DailyWalkProjection?,
        now: Date,
        calendar: Calendar = .current
    ) -> String {
        guard companion != nil else { return WalkRemindersFeature.notificationBody(goal: goal) }
        guard goal > 0 else { return WalkRemindersFeature.notificationBody(goal: 0) }
        let steps = goal.formatted()
        guard let projection else {
            return String(localized: "WalkReminders.Notification.Body.Steps \(steps)", bundle: .module)
        }
        let when = whenPhrase(daysFromToday: projection.daysFromToday, now: now, calendar: calendar)
        switch projection.milestone {
        case .nextStage:
            return String(localized: "WalkReminders.Notification.Body.Steps.NextStage \(steps) \(when)", bundle: .module)
        case .growsUp:
            return String(localized: "WalkReminders.Notification.Body.Steps.FinalStage \(steps) \(when)", bundle: .module)
        }
    }

    /// "today", "tomorrow" or "by Thursday", as the tank says it under the bar.
    static func whenPhrase(daysFromToday days: Int, now: Date, calendar: Calendar) -> String {
        switch days {
        case ...0:
            return String(localized: "WalkReminders.Notification.When.Today", bundle: .module)
        case 1:
            return String(localized: "WalkReminders.Notification.When.Tomorrow", bundle: .module)
        default:
            let date = calendar.date(byAdding: .day, value: days, to: now) ?? now
            let weekday = date.formatted(.dateTime.weekday(.wide))
            return String(localized: "WalkReminders.Notification.When.Weekday \(weekday)", bundle: .module)
        }
    }

    // MARK: - Picture

    /// Long edge, in pixels, of the companion's picture. A notification draws it as a small
    /// square thumbnail and, expanded, about the width of the banner: 512 covers both at 3x.
    static let attachmentMaxDimension: CGFloat = 512

    /// PNG bytes of the companion's hero art, in the colour morph it wears.
    ///
    /// **The hero, not a growth-stage sprite**, because the thumbnail is a small square: a fish
    /// in profile is about three times as wide as it is tall, so a stage sprite fitted into one
    /// is a thin band of colour. The hero is the near-square card art drawn to read at exactly
    /// that size - the rule the tank's morph button follows. `nil` where the art is not
    /// shipped, which leaves the reminder without a picture rather than without the reminder.
    public static func attachmentPNG(for companion: WalkReminderCompanion?) -> Data? {
        #if os(iOS)
        guard let companion,
              let art = companion.species.uiImage(.hero, variant: companion.variantID)
        else { return nil }
        return CreatureSpriteTransfer.encode(art, maxDimension: attachmentMaxDimension)
        #else
        return nil
        #endif
    }
}

// MARK: - When to re-queue

extension WalkReminderPlan {

    /// Everything the queued reminders' words and days depend on, beside the schedule itself:
    /// the goal, which day it is and whether its goal is met, who they speak for, and what
    /// today's walk buys. The tank keeps the one it last queued for and re-queues when a new
    /// reading of the walk changes it, so a delivery that moves nothing a reminder says - the
    /// usual one - costs nothing.
    public struct Signature: Equatable, Sendable {
        let goal: Int
        let day: DayKey
        let metToday: Bool
        let companion: WalkReminderCompanion?
        let projection: DailyWalkProjection?
    }

    public static func signature(
        goal: Int,
        walk: DailyWalk?,
        companion: WalkReminderCompanion?,
        now: Date,
        calendar: Calendar = .current
    ) -> Signature {
        let today = DayKey(now, calendar: calendar)
        let todaysWalk = walk?.carried(to: today)
        // The step count moves on every delivery and the words never state it, so it stays
        // out; the projection it feeds is in, and changes only when its answer does.
        let companionWithoutSteps = companion.map {
            WalkReminderCompanion(name: $0.name, species: $0.species, variantID: $0.variantID)
        }
        return Signature(
            goal: goal,
            day: today,
            metToday: todaysWalk?.isMet == true && (todaysWalk?.goal ?? 0) > 0,
            companion: companionWithoutSteps,
            projection: projection(goal: goal, walk: todaysWalk, today: today, companion: companion)
        )
    }
}
