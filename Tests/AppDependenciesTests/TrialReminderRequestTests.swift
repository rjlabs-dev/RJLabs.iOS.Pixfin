import Foundation
import Testing

@testable import AppDependencies

/// Which pending requests each clean-up takes down: the walk reminders' re-schedule, and the
/// launch-time withdrawal of a trial reminder an older build queued. The live service goes
/// through `UNUserNotificationCenter.current()`, which needs an app around it, and these tests
/// run without one, so they drive the filters the service is built from.
///
/// TODO: Remove with `TrialReminder` once no reminder an older build queued can still be pending.
struct TrialReminderRequestTests {

    /// The walk reminders are re-queued on every launch with reminders set, and on every
    /// change to what they say. If that took the trial reminder down with them, it would be
    /// gone days before it was due.
    @Test("a walk-reminder re-schedule leaves the trial reminder, and the trial reminder's clean-up leaves the walk reminders")
    func cleanUpsKeepToTheirOwn() {
        let trial = NotificationsServiceImpl.trialReminderIdentifierPrefix + "yearly"
        let walk = NotificationsServiceImpl.reminderIdentifierPrefix + "\(UUID().uuidString).2026-10-10"
        let water = NotificationsServiceImpl.legacyReminderIdentifierPrefixes.map { $0 + UUID().uuidString }
        let pending = [walk, trial, "something.else"] + water

        #expect(NotificationsServiceImpl.walkReminderIdentifiers(among: pending) == [walk] + water)
        #expect(NotificationsServiceImpl.trialReminderIdentifiers(among: pending) == [trial])
        // And a tap on it is counted as what it is.
        #expect(PushNotificationKind(identifier: trial) == .trialReminder)
    }
}
