import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import Paywall

/// The trial reminder's arithmetic - when it comes and which deadline it states - and its
/// withdrawal at launch. What a purchase hands it is `PaywallFeatureTests`'.
struct TrialReminderTests {

    /// A calendar fixed to one zone, so the wall-clock times below are the same on every
    /// machine that runs them.
    private static let vilnius = TrialReminderTests.calendar("Europe/Vilnius")

    private static func calendar(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier)!
        return calendar
    }

    private static func at(
        _ month: Int,
        _ day: Int,
        _ hour: Int,
        _ minute: Int = 0,
        year: Int = 2026,
        in calendar: Calendar = TrialReminderTests.vilnius
    ) throws -> Date {
        try #require(calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute
        )))
    }

    /// The week the examples share: bought on Monday 5 October at 14:37, so it ends the next
    /// Monday at 14:37 and the latest moment that still leaves two days is Saturday at 14:37.
    private static func mondayWeek() throws -> (start: Date, end: Date) {
        let start = try at(10, 5, 14, 37)
        return (start, start.addingTimeInterval(7 * 24 * 60 * 60))
    }

    private static func reminder(
        walkTime: OnboardingProfile.WalkTime?,
        name: String? = nil
    ) throws -> TrialReminder {
        let week = try mondayWeek()
        return try #require(TrialReminder(
            trialEnd: week.end,
            walkTime: walkTime,
            name: name,
            now: week.start,
            calendar: vilnius
        ))
    }

    // MARK: - When it comes

    /// A walk time earlier in the day than the week began still fits on Saturday, the latest
    /// day that leaves two days.
    @Test("a morning walk time: Saturday, the latest day that still leaves two days")
    func morningWalkComesOnSaturday() throws {
        let reminder = try Self.reminder(walkTime: .init(option: .morning, hour: 7, minute: 0))
        #expect(reminder.fireDate == (try Self.at(10, 10, 7)))
    }

    /// One later in the day than the week began would leave less than two days on Saturday,
    /// so it comes the evening before.
    @Test("an evening walk time later than the week began: the evening before")
    func eveningWalkComesTheDayBefore() throws {
        let reminder = try Self.reminder(walkTime: .init(option: .evening, hour: 19, minute: 30))
        #expect(reminder.fireDate == (try Self.at(10, 9, 19, 30)))
    }

    /// Exactly two days is two days: the walk time the week began on stays on Saturday, and a
    /// minute later does not.
    @Test("a walk time at the minute the week began stays on Saturday; a minute later moves back a day")
    func walkTimeAtTheBoundary() throws {
        let atTheMinute = try Self.reminder(walkTime: .init(option: .afterWork, hour: 14, minute: 37))
        #expect(atTheMinute.fireDate == (try Self.at(10, 10, 14, 37)))

        let aMinuteLater = try Self.reminder(walkTime: .init(option: .afterWork, hour: 14, minute: 38))
        #expect(aMinuteLater.fireDate == (try Self.at(10, 9, 14, 38)))
    }

    /// Without a time of its own - "It changes day to day", or a reader the tour never asked -
    /// it comes mid-morning.
    @Test("no walk time, or one that changes day to day: 10:00", arguments: [
        nil,
        OnboardingProfile.WalkTime(option: .varies),
    ])
    func noWalkTimeComesAtTen(walkTime: OnboardingProfile.WalkTime?) throws {
        let reminder = try Self.reminder(walkTime: walkTime)
        #expect(reminder.fireDate == (try Self.at(10, 10, 10)))
    }

    /// Nothing is queued for a moment that has passed: StoreKit's sandbox, which runs a week
    /// in minutes, is where that happens.
    @Test("a reminder that would come due by now is no reminder")
    func pastReminderIsNil() throws {
        let week = try Self.mondayWeek()
        let tenOnSaturday = try Self.at(10, 10, 10)

        #expect(TrialReminder(
            trialEnd: week.end, walkTime: nil, name: nil,
            now: tenOnSaturday.addingTimeInterval(-60), calendar: Self.vilnius
        ) != nil)
        #expect(TrialReminder(
            trialEnd: week.end, walkTime: nil, name: nil,
            now: tenOnSaturday, calendar: Self.vilnius
        ) == nil)
        #expect(TrialReminder(
            trialEnd: week.start.addingTimeInterval(3 * 60), walkTime: nil, name: nil,
            now: week.start, calendar: Self.vilnius
        ) == nil)
    }

    // MARK: - The deadline it states

    /// A day before the week ends - the last moment a cancellation avoids the charge - rounded
    /// down to the hour so it reads "2:00 PM" rather than the minute the purchase landed on.
    @Test("the deadline is a day before the week ends, rounded down to the hour")
    func deadlineIsADayBeforeRoundedDown() throws {
        let reminder = try Self.reminder(walkTime: nil)
        #expect(reminder.deadline == (try Self.at(10, 11, 14)))
    }

    /// Every combination the arithmetic can meet, across the clock changes in zones that have
    /// them and a zone whose offset is not a whole hour: the reminder always comes with two
    /// days left and less than three (give or take the hour a clock change moves), at the
    /// walk time, at least 23 hours before a deadline that is never later than a day before
    /// the end and always on the hour. Failures are collected, so a broken rule reports a
    /// handful of examples rather than thousands of issues.
    @Test("the rules hold at every start time, across clock changes", arguments: [
        "Europe/Vilnius", "America/New_York", "Asia/Kolkata",
    ])
    func rulesHoldEverywhere(zone: String) throws {
        let calendar = Self.calendar(zone)
        let timeZone = calendar.timeZone
        let hour: TimeInterval = 60 * 60
        let week: TimeInterval = 7 * 24 * hour
        let walkTimes: [OnboardingProfile.WalkTime?] = [
            nil,
            .init(option: .varies),
            .init(option: .morning, hour: 0, minute: 0),
            .init(option: .morning, hour: 7, minute: 0),
            .init(option: .lunch, hour: 12, minute: 30),
            .init(option: .evening, hour: 19, minute: 45),
            .init(option: .evening, hour: 23, minute: 59),
        ]

        // Twenty days of starts on each side of the zone's next two clock changes, so every
        // one of them lands inside some week. A zone without any gets a plain span.
        let origin = try Self.at(9, 1, 0, in: calendar)
        var spans: [Date] = []
        var cursor = origin
        for _ in 0..<2 {
            guard let change = timeZone.nextDaylightSavingTimeTransition(after: cursor) else { break }
            spans.append(change.addingTimeInterval(-10 * 24 * hour))
            cursor = change
        }
        if spans.isEmpty { spans = [origin] }

        var failures: [String] = []
        for spanStart in spans {
            for dayOffset in 0..<20 {
                for startHour in stride(from: 0, to: 24, by: 3) {
                    for startMinute in [0, 37] {
                        let day = spanStart.addingTimeInterval(TimeInterval(dayOffset) * 24 * hour)
                        guard let start = calendar.date(
                            bySettingHour: startHour, minute: startMinute, second: 0, of: day
                        ) else { continue }
                        let end = start.addingTimeInterval(week)

                        for walkTime in walkTimes {
                            let label = "\(zone) start \(start) walk \(String(describing: walkTime))"
                            guard let reminder = TrialReminder(
                                trialEnd: end, walkTime: walkTime, name: nil, now: start, calendar: calendar
                            ) else {
                                failures.append("\(label): no reminder")
                                continue
                            }
                            let left = end.timeIntervalSince(reminder.fireDate)
                            if left < 48 * hour || left >= 73 * hour {
                                failures.append("\(label): \(left / hour)h left when it comes")
                            }
                            let beforeDeadline = reminder.deadline.timeIntervalSince(reminder.fireDate)
                            if beforeDeadline < 23 * hour {
                                failures.append("\(label): \(beforeDeadline / hour)h before the deadline")
                            }
                            let deadlineToEnd = end.timeIntervalSince(reminder.deadline)
                            if deadlineToEnd < 24 * hour || deadlineToEnd >= 25 * hour {
                                failures.append("\(label): deadline \(deadlineToEnd / hour)h before the end")
                            }
                            let deadlineClock = calendar.dateComponents([.minute, .second], from: reminder.deadline)
                            if deadlineClock.minute != 0 || deadlineClock.second != 0 {
                                failures.append("\(label): deadline off the hour")
                            }
                            let fireClock = calendar.dateComponents([.hour, .minute], from: reminder.fireDate)
                            let wanted = (walkTime?.hour ?? TrialReminder.fallbackHour, walkTime?.minute ?? TrialReminder.fallbackMinute)
                            if fireClock.hour != wanted.0 || fireClock.minute != wanted.1 {
                                failures.append("\(label): comes at \(fireClock), not the walk time")
                            }
                        }
                    }
                }
            }
        }

        #expect(failures.isEmpty, "\(failures.count) failures, first: \(failures.prefix(5))")
    }

    // MARK: - Its words

    /// The name is the reader's own text, so it goes into the sentence as an argument; without
    /// one the sentence names no creature at all, since a species name would need an article.
    @Test("the body names the companion when the reader named it, and no creature otherwise")
    func bodyNamesTheCompanion() throws {
        let named = try Self.reminder(walkTime: nil, name: "Pip")
        let unnamed = try Self.reminder(walkTime: nil)

        #expect(named.body.contains("Pip"))
        #expect(!unnamed.body.contains("Pip"))
        #expect(named.body != unnamed.body)
        for text in [named.title, named.body, unnamed.body] {
            #expect(!text.hasPrefix("Paywall."), "a raw key means the catalog was not found")
            #expect(!text.contains("%"), "an unfilled placeholder")
        }
    }

    // MARK: - The special offer's three days

    /// The three days the examples share: bought on Monday 5 October at 14:37, so they end on
    /// Thursday at 14:37, and the latest moment that still leaves a day and a half is Wednesday
    /// at 02:37.
    private static func mondayThreeDays() throws -> (start: Date, end: Date) {
        let start = try at(10, 5, 14, 37)
        return (start, start.addingTimeInterval(3 * 24 * 60 * 60))
    }

    private static func threeDayReminder(walkTime: OnboardingProfile.WalkTime?) throws -> TrialReminder {
        let days = try mondayThreeDays()
        return try #require(TrialReminder(
            trialEnd: days.end,
            walkTime: walkTime,
            name: nil,
            trial: .threeDays,
            now: days.start,
            calendar: vilnius
        ))
    }

    /// Two days before three free days end would be their first hours, so the offer's reminder
    /// comes a day and a half before: on Tuesday, whether the walk time is in the morning, the
    /// evening, or the 10:00 a reader with none gets.
    @Test("the three days' reminder comes on the latest walk time a day and a half before they end")
    func threeDaysComeADayAndAHalfBefore() throws {
        #expect(try Self.threeDayReminder(walkTime: .init(option: .morning, hour: 7, minute: 0)).fireDate
            == (try Self.at(10, 6, 7)))
        #expect(try Self.threeDayReminder(walkTime: .init(option: .evening, hour: 19, minute: 30)).fireDate
            == (try Self.at(10, 6, 19, 30)))
        #expect(try Self.threeDayReminder(walkTime: nil).fireDate == (try Self.at(10, 6, 10)))
    }

    /// The deadline is the same rule as the week's: a day before the end, on the hour.
    @Test("the three days' deadline is a day before they end, rounded down to the hour")
    func threeDaysDeadline() throws {
        #expect(try Self.threeDayReminder(walkTime: nil).deadline == (try Self.at(10, 7, 14)))
    }

    /// "Your free trial", never "your free week": it is not one.
    @Test("the three days' reminder has a title of its own")
    func threeDaysTitle() throws {
        let threeDays = try Self.threeDayReminder(walkTime: nil)
        let week = try Self.reminder(walkTime: nil)
        #expect(threeDays.title != week.title)
        for text in [threeDays.title, threeDays.body] {
            #expect(!text.hasPrefix("Paywall."), "a raw key means the catalog was not found")
            #expect(!text.contains("%"), "an unfilled placeholder")
        }
    }

    /// The three days' rules at every start time and walk time, across clock changes: it comes
    /// with between a day and a half and two and a half days left (give or take the hour a clock
    /// change moves), never before the purchase, at the walk time, and more than half a day
    /// before a deadline a day before the end, on the hour.
    @Test("the three days' rules hold at every start time, across clock changes", arguments: [
        "Europe/Vilnius", "Asia/Kolkata",
    ])
    func threeDayRulesHoldEverywhere(zone: String) throws {
        let calendar = Self.calendar(zone)
        let timeZone = calendar.timeZone
        let hour: TimeInterval = 60 * 60
        let threeDays: TimeInterval = 3 * 24 * hour
        let walkTimes: [OnboardingProfile.WalkTime?] = [
            nil,
            .init(option: .morning, hour: 0, minute: 0),
            .init(option: .morning, hour: 7, minute: 0),
            .init(option: .lunch, hour: 12, minute: 30),
            .init(option: .evening, hour: 23, minute: 59),
        ]

        let origin = try Self.at(9, 1, 0, in: calendar)
        var spans: [Date] = []
        if let change = timeZone.nextDaylightSavingTimeTransition(after: origin) {
            spans.append(change.addingTimeInterval(-4 * 24 * hour))
        }
        if spans.isEmpty { spans = [origin] }

        var failures: [String] = []
        for spanStart in spans {
            for dayOffset in 0..<8 {
                for startHour in stride(from: 0, to: 24, by: 3) {
                    for startMinute in [0, 37] {
                        let day = spanStart.addingTimeInterval(TimeInterval(dayOffset) * 24 * hour)
                        guard let start = calendar.date(
                            bySettingHour: startHour, minute: startMinute, second: 0, of: day
                        ) else { continue }
                        let end = start.addingTimeInterval(threeDays)

                        for walkTime in walkTimes {
                            let label = "\(zone) start \(start) walk \(String(describing: walkTime))"
                            guard let reminder = TrialReminder(
                                trialEnd: end, walkTime: walkTime, name: nil, trial: .threeDays,
                                now: start, calendar: calendar
                            ) else {
                                failures.append("\(label): no reminder")
                                continue
                            }
                            let left = end.timeIntervalSince(reminder.fireDate)
                            if left < 36 * hour || left >= 61 * hour {
                                failures.append("\(label): \(left / hour)h left when it comes")
                            }
                            if reminder.fireDate <= start {
                                failures.append("\(label): comes before the purchase")
                            }
                            let beforeDeadline = reminder.deadline.timeIntervalSince(reminder.fireDate)
                            if beforeDeadline < 11 * hour {
                                failures.append("\(label): \(beforeDeadline / hour)h before the deadline")
                            }
                            let fireClock = calendar.dateComponents([.hour, .minute], from: reminder.fireDate)
                            let wanted = (walkTime?.hour ?? TrialReminder.fallbackHour, walkTime?.minute ?? TrialReminder.fallbackMinute)
                            if fireClock.hour != wanted.0 || fireClock.minute != wanted.1 {
                                failures.append("\(label): comes at \(fireClock), not the walk time")
                            }
                        }
                    }
                }
            }
        }

        #expect(failures.isEmpty, "\(failures.count) failures, first: \(failures.prefix(5))")
    }

    // MARK: - Taken down at launch

    /// Almost every launch has no reminder queued, and those never ask StoreKit anything: the
    /// unimplemented subscription service fails the test if they do.
    @Test("with no reminder queued, launch asks StoreKit nothing")
    func nothingQueuedAsksNothing() async {
        let notifications = QueuedReminder(pending: false)

        await TrialReminder.withdrawIfObsolete(
            notificationsService: notifications,
            subscriptionService: UnimplementedSubscriptionService()
        )

        #expect(notifications.cancelled.value == 0)
    }

    /// Only a definite "no" takes it down: a week that will renew still needs its warning, and
    /// an answer StoreKit could not give leaves the promise standing.
    @Test("a queued reminder comes down only when the free week will not renew",
          arguments: [FreeTrialRenewal.willRenew, .unknown, .wontRenew])
    func queuedReminderFollowsTheRenewal(renewal: FreeTrialRenewal) async {
        let notifications = QueuedReminder(pending: true)
        let subscriptions = RenewalAnswer(renewal: renewal)

        await TrialReminder.withdrawIfObsolete(
            notificationsService: notifications,
            subscriptionService: subscriptions
        )

        #expect(subscriptions.reads.value == 1)
        #expect(notifications.cancelled.value == (renewal == .wontRenew ? 1 : 0))
    }
}

/// Says whether a trial reminder is queued and counts the times it is taken down - the only
/// two calls the launch withdrawal makes.
private struct QueuedReminder: NotificationsService {

    let pending: Bool
    let cancelled = LockIsolated(0)

    func requestAuthorization() async throws -> Bool {
        Issue.record("The launch withdrawal never asks for notifications")
        return false
    }

    func isAuthorized() async -> Bool { true }

    func authorizationStatus() async -> NotificationAuthorization { .authorized }

    func scheduleReminders(_ requests: [WalkReminderRequest]) async throws {
        Issue.record("The launch withdrawal never queues walk reminders")
    }

    func cancelAllReminders() async {
        Issue.record("The launch withdrawal never touches the walk reminders")
    }

    func scheduleTrialReminder(at date: Date, title: String, body: String) async throws {
        Issue.record("The launch withdrawal never queues a trial reminder")
    }

    func hasPendingTrialReminder() async -> Bool { pending }

    func cancelTrialReminder() async {
        cancelled.withValue { $0 += 1 }
    }
}

/// Answers whether the free week will renew, and counts the times it is asked.
private struct RenewalAnswer: SubscriptionService {

    let renewal: FreeTrialRenewal
    let reads = LockIsolated(0)

    func currentEntitlement() async -> Entitlement { .notSubscribed }

    func refreshEntitlements() async throws -> Entitlement { .notSubscribed }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement { .notSubscribed }

    func restorePurchases() async throws -> Entitlement { .notSubscribed }

    func freeTrialRenewal() async -> FreeTrialRenewal {
        reads.withValue { $0 += 1 }
        return renewal
    }
}
