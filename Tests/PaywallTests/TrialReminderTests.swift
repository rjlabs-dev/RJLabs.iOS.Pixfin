import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import Paywall

/// The trial reminder's arithmetic - which day it comes, at what time, and which deadline it
/// states - and its withdrawal at launch. What the reminder page and a purchase hand it is
/// `PaywallFeatureTests`'.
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

    /// The trial the examples share: bought on Sunday 29 November at 14:37, so its 14 days end
    /// on Sunday 13 December at 14:37.
    private static func sundayTrial() throws -> (start: Date, end: Date) {
        let start = try at(11, 29, 14, 37)
        return (start, try #require(vilnius.date(byAdding: .day, value: 14, to: start)))
    }

    private static func reminder(
        _ lead: TrialReminder.Lead = .twoDays,
        walkTime: OnboardingProfile.WalkTime? = nil,
        name: String? = nil
    ) throws -> TrialReminder {
        let trial = try sundayTrial()
        return try #require(TrialReminder(
            trialEnd: trial.end,
            lead: lead,
            walkTime: walkTime,
            name: name,
            now: trial.start,
            calendar: vilnius
        ))
    }

    // MARK: - Which day

    /// The page draws "December 11 - 2 days before" and "December 10 - 3 days before" for a
    /// trial that ends on the 13th, and the reminder comes on the day the reader picked.
    @Test("the reminder comes on the day the page drew for the pick", arguments: TrialReminder.Lead.allCases)
    func comesOnThePickedDay(lead: TrialReminder.Lead) throws {
        let trial = try Self.sundayTrial()
        let pageDay = try #require(TrialReminder.day(trialEnd: trial.end, lead: lead, calendar: Self.vilnius))
        #expect(pageDay == (try Self.at(12, 13 - lead.rawValue, 0)))

        let reminder = try Self.reminder(lead, walkTime: .init(option: .morning, hour: 7, minute: 0))
        #expect(reminder.fireDate == (try Self.at(12, 13 - lead.rawValue, 7)))
        #expect(reminder.lead == lead)
    }

    /// An evening walk time later in the day than the trial began still comes on the picked
    /// day: the page named a date, and the deadline is still a day and more away.
    @Test("an evening walk time stays on the picked day")
    func eveningWalkStaysOnTheDay() throws {
        let reminder = try Self.reminder(walkTime: .init(option: .evening, hour: 19, minute: 30))
        #expect(reminder.fireDate == (try Self.at(12, 11, 19, 30)))
    }

    /// Without a time of its own - "It changes day to day", or a reader the tour never asked -
    /// it comes mid-morning.
    @Test("no walk time, or one that changes day to day: 10:00", arguments: [
        nil,
        OnboardingProfile.WalkTime(option: .varies),
    ])
    func noWalkTimeComesAtTen(walkTime: OnboardingProfile.WalkTime?) throws {
        let reminder = try Self.reminder(walkTime: walkTime)
        #expect(reminder.fireDate == (try Self.at(12, 11, 10)))
    }

    /// Nothing is queued for a moment that has passed: StoreKit's sandbox, which runs a trial
    /// in minutes, is where that happens.
    @Test("a reminder that would come due by now is no reminder")
    func pastReminderIsNil() throws {
        let trial = try Self.sundayTrial()
        let tenOnFriday = try Self.at(12, 11, 10)

        #expect(TrialReminder(
            trialEnd: trial.end, lead: .twoDays, walkTime: nil, name: nil,
            now: tenOnFriday.addingTimeInterval(-60), calendar: Self.vilnius
        ) != nil)
        #expect(TrialReminder(
            trialEnd: trial.end, lead: .twoDays, walkTime: nil, name: nil,
            now: tenOnFriday, calendar: Self.vilnius
        ) == nil)
        #expect(TrialReminder(
            trialEnd: trial.start.addingTimeInterval(3 * 60), lead: .twoDays, walkTime: nil, name: nil,
            now: trial.start, calendar: Self.vilnius
        ) == nil)
    }

    /// A reminder after the deadline would tell the reader to cancel once it is too late to
    /// avoid the charge, so there is none. Whole days never put the picked day past the
    /// deadline; the night the clocks go forward can. A trial ending at 00:30 on Monday 29 March
    /// 2027, after the 23-hour Sunday, has its deadline at 23:00 on Saturday, which a 23:59 walk
    /// time two days before falls after, and a 22:00 one does not.
    @Test("a reminder that would come after the deadline is no reminder")
    func afterTheDeadlineIsNil() throws {
        let end = try Self.at(3, 29, 0, 30, year: 2027)
        let start = try #require(Self.vilnius.date(byAdding: .day, value: -14, to: end))

        let late = TrialReminder(
            trialEnd: end, lead: .twoDays, walkTime: .init(option: .evening, hour: 23, minute: 59),
            name: nil, now: start, calendar: Self.vilnius
        )
        #expect(late == nil)

        let earlier = try #require(TrialReminder(
            trialEnd: end, lead: .twoDays, walkTime: .init(option: .evening, hour: 22, minute: 0),
            name: nil, now: start, calendar: Self.vilnius
        ))
        #expect(earlier.deadline == (try Self.at(3, 27, 23, year: 2027)))
        #expect(earlier.fireDate == (try Self.at(3, 27, 22, year: 2027)))
    }

    // MARK: - The deadline it states

    /// A day before the trial ends - the last moment a cancellation avoids the charge - rounded
    /// down to the hour so it reads "2:00 PM" rather than the minute the purchase landed on.
    @Test("the deadline is a day before the trial ends, rounded down to the hour")
    func deadlineIsADayBeforeRoundedDown() throws {
        let reminder = try Self.reminder()
        #expect(reminder.deadline == (try Self.at(12, 12, 14)))
    }

    /// Every combination the arithmetic can meet, across the clock changes in zones that have
    /// them and a zone whose offset is not a whole hour: the reminder comes on the picked day,
    /// at the walk time, after the purchase and before a deadline that is a day before the end
    /// (give or take the hour a clock change moves) and always on the hour. Failures are
    /// collected, so a broken rule reports a handful of examples rather than thousands.
    @Test("the rules hold at every start time, across clock changes", arguments: [
        "Europe/Vilnius", "America/New_York", "Asia/Kolkata",
    ])
    func rulesHoldEverywhere(zone: String) throws {
        let calendar = Self.calendar(zone)
        let timeZone = calendar.timeZone
        let hour: TimeInterval = 60 * 60
        let walkTimes: [OnboardingProfile.WalkTime?] = [
            nil,
            .init(option: .varies),
            .init(option: .morning, hour: 0, minute: 0),
            .init(option: .morning, hour: 7, minute: 0),
            .init(option: .lunch, hour: 12, minute: 30),
            .init(option: .evening, hour: 19, minute: 45),
            .init(option: .evening, hour: 22, minute: 0),
        ]

        // Twenty days of starts on each side of the zone's next two clock changes, so every
        // one of them lands inside some trial. A zone without any gets a plain span.
        let origin = try Self.at(9, 1, 0, in: calendar)
        var spans: [Date] = []
        var cursor = origin
        for _ in 0..<2 {
            guard let change = timeZone.nextDaylightSavingTimeTransition(after: cursor) else { break }
            spans.append(change.addingTimeInterval(-20 * 24 * hour))
            cursor = change
        }
        if spans.isEmpty { spans = [origin] }

        var failures: [String] = []
        for spanStart in spans {
            for dayOffset in 0..<20 {
                for startHour in stride(from: 0, to: 24, by: 3) {
                    for startMinute in [0, 37] {
                        let day = spanStart.addingTimeInterval(TimeInterval(dayOffset) * 24 * hour)
                        guard
                            let start = calendar.date(bySettingHour: startHour, minute: startMinute, second: 0, of: day),
                            let end = calendar.date(byAdding: .day, value: PaywallFeature.freeTrialDays, to: start)
                        else { continue }

                        for walkTime in walkTimes {
                            for lead in TrialReminder.Lead.allCases {
                                let label = "\(zone) start \(start) walk \(String(describing: walkTime)) \(lead)"
                                guard let reminder = TrialReminder(
                                    trialEnd: end, lead: lead, walkTime: walkTime, name: nil,
                                    now: start, calendar: calendar
                                ) else {
                                    failures.append("\(label): no reminder")
                                    continue
                                }
                                let pageDay = TrialReminder.day(trialEnd: end, lead: lead, calendar: calendar)
                                if pageDay != calendar.startOfDay(for: reminder.fireDate) {
                                    failures.append("\(label): not on the day the page drew")
                                }
                                if reminder.fireDate <= start {
                                    failures.append("\(label): comes before the purchase")
                                }
                                if reminder.fireDate >= reminder.deadline {
                                    failures.append("\(label): comes after the deadline")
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
                                let wanted = (
                                    walkTime?.hour ?? TrialReminder.fallbackHour,
                                    walkTime?.minute ?? TrialReminder.fallbackMinute
                                )
                                if fireClock.hour != wanted.0 || fireClock.minute != wanted.1 {
                                    failures.append("\(label): comes at \(fireClock), not the walk time")
                                }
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
        let named = try Self.reminder(name: "Pip")
        let unnamed = try Self.reminder()

        #expect(named.body.contains("Pip"))
        #expect(!unnamed.body.contains("Pip"))
        #expect(named.body != unnamed.body)
        for text in [named.title, named.body, unnamed.body] {
            #expect(!text.hasPrefix("Paywall."), "a raw key means the catalog was not found")
            #expect(!text.contains("%"), "an unfilled placeholder")
        }
    }

    /// "Ends in 2 days" for the two days' pick and "in 3 days" for the three days': the title
    /// says the day the reader asked for.
    @Test("each pick has a title of its own")
    func eachPickHasItsTitle() throws {
        let two = try Self.reminder(.twoDays)
        let three = try Self.reminder(.threeDays)
        #expect(two.title != three.title)
        #expect(two.title.contains("2"))
        #expect(three.title.contains("3"))
        for text in [two.title, three.title] {
            #expect(!text.hasPrefix("Paywall."), "a raw key means the catalog was not found")
        }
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

    /// Only a definite "no" takes it down: a trial that will renew still needs its warning, and
    /// an answer StoreKit could not give leaves the promise standing.
    @Test("a queued reminder comes down only when the free trial will not renew",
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

/// Answers whether the free trial will renew, and counts the times it is asked.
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
