import AppDependencies
import Foundation
import Models

/// The reminder a free trial's purchase queues, on the day the reader picked on the paywall's
/// reminder page (`PaywallReminderPage`): "Your free trial ends in 2 days" (or 3), at the
/// reader's walk time on that day.
///
/// **Only the yearly plan's 14 free days get one, and only when the reader picked a day.** The
/// page is what promises it, and it is drawn only while the trial can be started; the special
/// offer's three free days come after a cancel and pass no such page, so nothing promises them a
/// reminder.
///
/// **Why this push can keep its promise when the tank-completion push could not.** That one had
/// to fire from a process iOS relaunched in the background, which is the thing iOS is least
/// willing to do, and it was removed rather than left promising what it could not deliver. This
/// one is a scheduled local notification: the notification daemon owns it once it is added, so
/// nothing has to be running when it comes due.
///
/// **When it comes.** At the reader's walk time (10:00 without one), on the calendar day the
/// page named: the day the trial ends, less the days picked. The page draws that day from the
/// moment it is on screen and the reminder from the trial StoreKit actually started, which are
/// the same day for a purchase made the day the page was seen.
///
/// **The deadline is a day before the trial ends, rounded down to the hour.** Apple charges for
/// a renewal within the last 24 hours of a period, and a cancellation only avoids the charge
/// made at least 24 hours before the end. So a reminder naming the end itself would promise a
/// cancellation that could already be too late, and nothing is charged before the deadline it
/// names, which is what "Nothing is charged until then" claims. Rounded down so it reads
/// "3:00 PM" rather than the minute the purchase happened to land on, and rounding down only
/// ever makes it earlier.
///
/// **Its copy is resolved here, in the app's language, and baked into the request** - the walk
/// reminders' rule, for their reason: iOS resolves a deferred key against the system language,
/// not Pixfin's own. Unlike theirs, it is not re-queued at launch, so a reader who switches the
/// app's language during the trial gets the reminder in the old one.
public struct TrialReminder: Equatable, Sendable {

    /// How long before the trial ends the reader asked to be reminded: the two rows of the
    /// reminder page. Raw values are the days, which is also the analytics `days_before`.
    public enum Lead: Int, CaseIterable, Hashable, Sendable {
        case twoDays = 2
        case threeDays = 3

        /// The rows' order on the page: the later day first, as the reference draws them.
        static let pageOrder: [Lead] = [.twoDays, .threeDays]
    }

    /// When it comes due.
    public let fireDate: Date
    /// The last moment a cancellation costs nothing, as the reminder states it.
    public let deadline: Date
    /// The name of the companion whose tank the free trial starts, when the reader gave it one.
    /// Without it the reminder says "your companion": a species name is a common noun, which
    /// needs an article that agrees with it in five languages.
    public let name: String?
    /// The day the reader picked.
    public let lead: Lead
    /// The zone `deadline` is written in: the calendar's that worked it out, so the time the
    /// reminder states is the one the arithmetic meant.
    let timeZone: TimeZone

    /// Where the reminder falls without a walk time - the tour's "It changes day to day", or a
    /// reader it never asked: mid-morning, when a phone is more likely to be looked at than not.
    static let fallbackHour = 10
    static let fallbackMinute = 0

    /// How long before the end of the free trial a cancellation has to be made.
    static let cancellationWindow: TimeInterval = 24 * 60 * 60

    /// The day the reminder for a trial ending at `trialEnd` falls on: the trial's last day,
    /// less the days picked. What the reminder page draws on its rows, from the end a trial
    /// started now would have.
    static func day(trialEnd: Date, lead: Lead, calendar: Calendar) -> Date? {
        calendar.date(byAdding: .day, value: -lead.rawValue, to: calendar.startOfDay(for: trialEnd))
    }

    /// The reminder for a free trial ending at `trialEnd`, or `nil` when it would come due before
    /// `now` or after the deadline it states: a trial too short to leave it anywhere sensible,
    /// which is what the sandbox's accelerated renewals make of 14 days.
    ///
    /// `walkTime` is the tour's answer: its time of day when it set one.
    public init?(
        trialEnd: Date,
        lead: Lead,
        walkTime: OnboardingProfile.WalkTime?,
        name: String?,
        now: Date,
        calendar: Calendar
    ) {
        let (hour, minute): (Int, Int) = {
            guard let hour = walkTime?.hour, (0..<24).contains(hour),
                  let minute = walkTime?.minute, (0..<60).contains(minute) else {
                return (Self.fallbackHour, Self.fallbackMinute)
            }
            return (hour, minute)
        }()

        guard
            let day = Self.day(trialEnd: trialEnd, lead: lead, calendar: calendar),
            let fireDate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
        else { return nil }

        let lastMoment = trialEnd.addingTimeInterval(-Self.cancellationWindow)
        let deadline = calendar.dateInterval(of: .hour, for: lastMoment)?.start ?? lastMoment
        // A reminder after the deadline would tell the reader to cancel when it is already too
        // late to avoid the charge, which is worse than none.
        guard fireDate > now, fireDate < deadline else { return nil }

        self.fireDate = fireDate
        self.deadline = deadline
        self.name = name
        self.lead = lead
        self.timeZone = calendar.timeZone
    }

    /// "Your free trial ends in 2 days", or in 3: the day the reader picked.
    public var title: String {
        switch lead {
        case .twoDays:
            String(localized: "Paywall.TrialReminder.Notification.Title.TwoDays", bundle: .module)
        case .threeDays:
            String(localized: "Paywall.TrialReminder.Notification.Title.ThreeDays", bundle: .module)
        }
    }

    /// "Keep walking with Pip, or cancel in Settings before Sunday, December 12 at 3:00 PM.
    /// Nothing is charged until then." The deadline carries its weekday, month and day as well
    /// as the time: the formatter's own word order and prepositions, in every language.
    public var body: String {
        let deadline = deadline.formatted(deadlineStyle)
        if let name {
            return String(
                localized: "Paywall.TrialReminder.Notification.Body \(name) \(deadline)",
                bundle: .module
            )
        }
        return String(
            localized: "Paywall.TrialReminder.Notification.Body.NoName \(deadline)",
            bundle: .module
        )
    }

    private var deadlineStyle: Date.FormatStyle {
        var style = Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day().hour().minute()
        style.timeZone = timeZone
        return style
    }
}

extension TrialReminder {

    /// Takes the queued reminder down when there is nothing left for it to warn about: the free
    /// trial was cancelled, refunded or is over. Run on every launch.
    ///
    /// **Only a definite "no" takes it down.** The reminder was promised on a page the reader
    /// saw, so an answer StoreKit could not give - offline, or a record that did not verify -
    /// leaves it where it is: a reminder about a trial the reader has already cancelled costs a
    /// moment's reading, and one missing from a trial they have not costs the charge.
    ///
    /// Asks StoreKit only when a reminder is queued, which on almost every launch it is not.
    public static func withdrawIfObsolete(
        notificationsService: any NotificationsService,
        subscriptionService: any SubscriptionService
    ) async {
        guard await notificationsService.hasPendingTrialReminder() else { return }
        guard await subscriptionService.freeTrialRenewal() == .wontRenew else { return }
        await notificationsService.cancelTrialReminder()
    }
}
