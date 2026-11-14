import Foundation
import Testing
import UserNotifications

@testable import AppDependencies

/// The trial reminder as `NotificationsServiceImpl` hands it to iOS, and which pending
/// requests each clean-up takes down. The live service goes through
/// `UNUserNotificationCenter.current()`, which needs an app around it, and these tests run
/// without one, so they drive the request and the filters the service is built from.
struct TrialReminderRequestTests {

    /// A calendar fixed to one zone, so the wall-clock fields below are the same on every
    /// machine that runs them.
    private static let vilnius = TrialReminderRequestTests.calendar("Europe/Vilnius")

    private static func calendar(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier)!
        return calendar
    }

    @Test("the request comes once, at the minute it is due, with the words it was given")
    func requestComesOnceAtItsMinute() throws {
        // Saturday 10 October 2026, 12:30 in Vilnius.
        let fireDate = try #require(Self.vilnius.date(from: DateComponents(
            year: 2026, month: 10, day: 10, hour: 12, minute: 30
        )))

        let request = NotificationsServiceImpl.trialReminderRequest(
            at: fireDate,
            title: "Your free trial ends in 2 days",
            body: "Keep walking with Pip, or cancel in Settings before then.",
            calendar: Self.vilnius
        )

        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        #expect(!trigger.repeats)
        let due = trigger.dateComponents
        #expect(due.year == 2026)
        #expect(due.month == 10)
        #expect(due.day == 10)
        #expect(due.hour == 12)
        #expect(due.minute == 30)
        #expect(request.content.title == "Your free trial ends in 2 days")
        #expect(request.content.body == "Keep walking with Pip, or cancel in Settings before then.")
        #expect(request.content.sound != nil)
    }

    /// On this machine's own calendar, which is the one the live service builds with and the
    /// trigger reads, so its next date is an instant this test can compare. At noon, where no
    /// clock change falls, and forty days out, so it is still to come whenever this runs.
    @Test("the trigger next comes due at the reminder's date")
    func triggerComesDueAtTheReminderDate() throws {
        let calendar = Calendar.current
        let day = try #require(calendar.date(byAdding: .day, value: 40, to: .now))
        let fireDate = try #require(calendar.date(bySettingHour: 12, minute: 30, second: 0, of: day))

        let request = NotificationsServiceImpl.trialReminderRequest(at: fireDate, title: "", body: "")

        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        #expect(trigger.nextTriggerDate() == fireDate)
    }

    /// iOS replaces a pending request that has the identifier of a new one, so a second free
    /// trial's reminder takes the place of the first rather than coming beside it.
    @Test("every trial reminder has the one identifier, so a new one replaces the old")
    func newReminderReplacesTheOld() {
        let first = NotificationsServiceImpl.trialReminderRequest(at: .now, title: "", body: "")
        let next = NotificationsServiceImpl.trialReminderRequest(
            at: .now.addingTimeInterval(24 * 60 * 60),
            title: "",
            body: ""
        )
        #expect(first.identifier == next.identifier)
    }

    /// The walk reminders are re-queued on every launch with reminders set, and on every
    /// change to what they say. If that took the trial reminder down with them, it would be
    /// gone days before it was due.
    @Test("a walk-reminder re-schedule leaves the trial reminder, and the trial reminder's clean-up leaves the walk reminders")
    func cleanUpsKeepToTheirOwn() {
        let trial = NotificationsServiceImpl.trialReminderRequest(at: .now, title: "", body: "").identifier
        let walk = NotificationsServiceImpl.reminderIdentifierPrefix + "\(UUID().uuidString).2026-10-10"
        let water = NotificationsServiceImpl.legacyReminderIdentifierPrefixes.map { $0 + UUID().uuidString }
        let pending = [walk, trial, "something.else"] + water

        #expect(NotificationsServiceImpl.walkReminderIdentifiers(among: pending) == [walk] + water)
        #expect(NotificationsServiceImpl.trialReminderIdentifiers(among: pending) == [trial])
        // And a tap on it is counted as what it is.
        #expect(PushNotificationKind(identifier: trial) == .trialReminder)
    }
}
