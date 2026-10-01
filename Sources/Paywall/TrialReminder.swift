import AppDependencies
import Foundation
import Models

/// The reminder a free trial's purchase queues: "Your free week ends in 2 days", at the reader's
/// walk time on the trial's fifth day. The prices page's timeline promises it ("In 5 days - We
/// remind you", `PaywallPlansTimeline`) while notifications are on; this is the promise kept.
///
/// **The special offer's three free days get one too** (`Trial.threeDays`), which nothing on
/// the offer promises: three days is the shortest window there is to forget a trial in. It
/// comes a day and a half before they end rather than two days, which on a trial that short
/// would be its first hours, and says "free trial" where the week's says "free week".
///
/// **Why this push can keep its promise when the tank-completion push could not.** That one had
/// to fire from a process iOS relaunched in the background, which is the thing iOS is least
/// willing to do, and it was removed rather than left promising what it could not deliver. This
/// one is a scheduled local notification: the notification daemon owns it once it is added, so
/// nothing has to be running when it comes due.
///
/// **When it comes.** At the reader's walk time (10:00 without one), on the latest day that
/// still leaves two days before the free week ends. That is the trial's fifth day - the "In 5
/// days" on the prices page's timeline - whatever time of day the week began, and it always
/// leaves at least 23 hours before the deadline it states.
///
/// **The deadline is a day before the week ends, rounded down to the hour.** Apple charges for
/// a renewal within the last 24 hours of a period, and a cancellation only avoids the charge
/// made at least 24 hours before the end - which is why the prices page's timeline, with
/// notifications off, names the sixth day as the last free one. So a reminder naming the end
/// itself would promise a cancellation that could already be too late, and nothing is charged
/// before the deadline it names, which is what "Nothing is charged until then" claims. Rounded down so it reads "3:00 PM" rather than the
/// minute the purchase happened to land on, and rounding down only ever makes it earlier.
///
/// **Its copy is resolved here, in the app's language, and baked into the request** - the walk
/// reminders' rule (`WalkRemindersFeature.notificationTitle`), for their reason: iOS resolves a
/// deferred key against the system language, not Pixfin's own. Unlike theirs, it is not
/// re-queued at launch, so a reader who switches the app's language during the week gets the
/// reminder in the old one.
public struct TrialReminder: Equatable, Sendable {

    /// Which free trial the reminder is for, which decides how early it comes and what its
    /// title calls the trial.
    public enum Trial: Equatable, Sendable {
        /// The yearly plan's free week.
        case week
        /// The special offer's three free days.
        case threeDays

        /// How long before the charge the reminder comes, at the latest.
        ///
        /// Two days for the week. A day and a half for the three days: two would put it in
        /// the trial's first hours - a reminder minutes after the purchase, where the walk time
        /// falls just after it - and the latest walk time a day and a half out still leaves
        /// more than half a day before the deadline it states. Either way the end is between
        /// one and a half and three days off when it comes, which the title's "in 2 days" says
        /// to the nearest day.
        var leadTime: TimeInterval {
            switch self {
            case .week:      2 * 24 * 60 * 60
            case .threeDays: 36 * 60 * 60
            }
        }
    }

    /// When it comes due.
    public let fireDate: Date
    /// The last moment a cancellation costs nothing, as the reminder states it.
    public let deadline: Date
    /// The name of the companion whose tank the free week starts, when the reader gave it one.
    /// Without it the reminder says "your companion": a species name is a common noun, which
    /// needs an article that agrees with it in five languages.
    public let name: String?
    /// Which free trial it is about: the week, or the special offer's three days.
    public let trial: Trial
    /// The zone `deadline` is written in: the calendar's that worked it out, so the time the
    /// reminder states is the one the arithmetic meant.
    let timeZone: TimeZone

    /// Where the reminder falls without a walk time - the tour's "It changes day to day", or a
    /// reader it never asked: mid-morning, when a phone is more likely to be looked at than not.
    static let fallbackHour = 10
    static let fallbackMinute = 0

    /// How long before the end of the free trial a cancellation has to be made.
    static let cancellationWindow: TimeInterval = 24 * 60 * 60

    /// The reminder for a free trial ending at `trialEnd`, or `nil` when it would come due before
    /// `now`: a trial too short to leave it anywhere but the past, which is what the sandbox's
    /// accelerated renewals make of a week.
    ///
    /// `walkTime` is the tour's answer: its time of day when it set one.
    public init?(
        trialEnd: Date,
        walkTime: OnboardingProfile.WalkTime?,
        name: String?,
        trial: Trial = .week,
        now: Date,
        calendar: Calendar
    ) {
        let (hour, minute): (Int, Int) = {
            guard let hour = walkTime?.hour, let minute = walkTime?.minute else {
                return (Self.fallbackHour, Self.fallbackMinute)
            }
            return (hour, minute)
        }()

        // The walk time on the day the lead time before the charge, or on the day before that
        // when the walk time is later in the day than the trial began. Seconds rather than
        // calendar days: the lead is about the charge, which a clock change does not move.
        let latest = trialEnd.addingTimeInterval(-trial.leadTime)
        guard let onThatDay = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: latest) else {
            return nil
        }
        let fireDate = onThatDay <= latest
            ? onThatDay
            : calendar.date(byAdding: .day, value: -1, to: onThatDay)
        guard let fireDate, fireDate > now else { return nil }

        let lastMoment = trialEnd.addingTimeInterval(-Self.cancellationWindow)
        self.fireDate = fireDate
        self.deadline = calendar.dateInterval(of: .hour, for: lastMoment)?.start ?? lastMoment
        self.name = name
        self.trial = trial
        self.timeZone = calendar.timeZone
    }

    /// "Your free week ends in 2 days", or "Your free trial ends in 2 days" for the special
    /// offer's three days. Two, because the reminder comes between one and a half and three days
    /// before the trial ends (`Trial.leadTime`).
    public var title: String {
        switch trial {
        case .week:
            String(localized: "Paywall.TrialReminder.Notification.Title", bundle: .module)
        case .threeDays:
            String(localized: "Paywall.TrialReminder.Notification.Title.ThreeDays", bundle: .module)
        }
    }

    /// "Keep walking with Pip, or cancel in Settings before Sunday, October 4 at 3:00 PM.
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
    /// leaves it where it is: a reminder about a week the reader has already cancelled costs a
    /// moment's reading, and one missing from a week they have not costs the charge.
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
