import Foundation
import Models
import SharedUI
import SwiftUI

/// The walk-time page's question, `walk_time`: when the reader can usually walk. Asked straight
/// after the Health page, whichever way the reader left it, and it is what a walk reminder is
/// for: the time chosen here is the one the reader is reminded at, the reason the tour asks for
/// notifications at all, and the hour the plan and the trial reminder use.
///
/// **One answer, and a time with it.** Each row but the last suggests a time of day - 8:00
/// before work, 12:30 over lunch, 17:30 after work, 19:30 in the evening - shown under its label
/// in the reader's own 12- or 24-hour format. Choosing one of those rows puts a compact time
/// picker in its caption's place, set to that suggestion, for the reader to move if their time
/// is a different one. "It changes day to day" sets no time, and so no reminder.
///
/// **The option may leave the device; the time never does.** When somebody can walk is not data
/// about their body, and which part of the day is the common one is worth knowing, so the page
/// reports the option chosen (`OnboardingFeature.questionAnswered`). The time is the reader's own,
/// down to the minute, and stays in the answers.
extension OnboardingProfile.WalkTime.Option: OnboardingQuestion {

    static let questionID = "walk_time"
    static let mode = OnboardingQuestionMode.single
    static let answersLeaveTheDevice = true

    var symbol: String {
        switch self {
        case .morning:   "sunrise.fill"
        case .lunch:     "fork.knife"
        case .afterWork: "briefcase.fill"
        case .evening:   "moon.fill"
        case .varies:    "shuffle"
        }
    }

    @MainActor var label: Text {
        switch self {
        case .morning:   Text("Onboarding.WalkTime.Option.Morning", bundle: .module)
        case .lunch:     Text("Onboarding.WalkTime.Option.Lunch", bundle: .module)
        case .afterWork: Text("Onboarding.WalkTime.Option.AfterWork", bundle: .module)
        case .evening:   Text("Onboarding.WalkTime.Option.Evening", bundle: .module)
        case .varies:    Text("Onboarding.WalkTime.Option.Varies", bundle: .module)
        }
    }

    /// The time the row suggests, or "No reminder" on the row that suggests none.
    ///
    /// **In the reader's own 12- or 24-hour format**, formatted through the environment's locale,
    /// which carries the device's 24-hour setting: "12:30 PM" in the US, "12:30" in most of the
    /// world. The row that is chosen draws its picker here instead, set to the time the reader
    /// keeps (`OnboardingWalkTimePicker`).
    @MainActor var caption: Text? {
        guard let time = OnboardingProfile.WalkTime.suggested(self).timeOfDay else {
            return Text("Onboarding.WalkTime.Option.Varies.Caption", bundle: .module)
        }
        return Text(OnboardingWalkTimeClock.date(hour: time.hour, minute: time.minute), format: .dateTime.hour().minute())
    }
}

extension OnboardingProfile.WalkTime {

    /// The answer a tap on `option`'s row gives: the option, at the time its row suggests - the
    /// time the picker under it opens on. "It changes day to day" suggests none, and sets no
    /// reminder.
    ///
    /// **Ordinary times for each part of the day** - before work, over lunch, after work, the
    /// evening - which the reader moves on the picker when theirs is another.
    static func suggested(_ option: Option) -> Self {
        switch option {
        case .morning:   Self(option: option, hour: 8, minute: 0)
        case .lunch:     Self(option: option, hour: 12, minute: 30)
        case .afterWork: Self(option: option, hour: 17, minute: 30)
        case .evening:   Self(option: option, hour: 19, minute: 30)
        case .varies:    Self(option: option)
        }
    }

    /// The time of day the answer holds: the time the reader is reminded at. `nil` for "It
    /// changes day to day", which holds none, and for an answer holding only half of one.
    var timeOfDay: (hour: Int, minute: Int)? {
        guard let hour, let minute else { return nil }
        return (hour, minute)
    }

    /// The same answer at another time of day: what the picker under the chosen row keeps.
    /// `nil` when the answer holds no time to move - "It changes day to day" draws no picker -
    /// or when the time is not one a clock shows.
    func at(hour: Int, minute: Int) -> Self? {
        guard timeOfDay != nil, (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        return Self(option: option, hour: hour, minute: minute)
    }
}

/// The walk-time page's copy that is not an option's.
enum OnboardingWalkTimeCopy {

    /// The line under the title: "Pip will nudge you then.", in the name the tour kept, or "We'll
    /// nudge you then." without one. The name is the reader's own text, so it goes in as an
    /// argument, never as part of a key.
    @MainActor static func subtitle(name: String?) -> Text {
        guard let name else { return Text("Onboarding.WalkTime.Subtitle.NoName", bundle: .module) }
        return Text("Onboarding.WalkTime.Subtitle \(name)", bundle: .module)
    }
}

/// A time of day as a date the walk-time page can draw - its row captions and its picker - and
/// back again.
///
/// **On a fixed day, in a Gregorian calendar in the reader's time zone.** Only the hour and the
/// minute are ever drawn or read back, so the day is arbitrary. A fixed one keeps a time off a
/// night the clocks change, where an hour can be skipped, and a Gregorian calendar keeps the day
/// a modern one whichever calendar the reader uses, since a date centuries back is drawn in its
/// time zone's old local offsets. The watch showcase's pinned clock is built the same way.
enum OnboardingWalkTimeClock {

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// `hour`:`minute` on the fixed day.
    static func date(hour: Int, minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: hour, minute: minute)) ?? Date()
    }

    /// The hour and the minute of `date`, in the calendar `date(hour:minute:)` builds with.
    static func time(of date: Date) -> (hour: Int, minute: Int) {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0, components.minute ?? 0)
    }

    /// Whether the reader's clock shows `hour`, 0 to 23, as 1: from 1:00 to 1:59 on every clock,
    /// and on a 12-hour clock from 13:00 to 13:59 as well, which it draws as 1:00 PM to 1:59 PM.
    /// The clock is `locale`'s, the one the time is drawn in, which in the app carries the
    /// device's 24-hour setting.
    ///
    /// **It picks a line's one-o'clock words.** Spanish, Italian and Portuguese put an article
    /// before a time that agrees with the hour, and one o'clock is the one singular hour: "a la
    /// 1:30", "all’1:30", "à 1:30", where every other hour takes "a las", "alle", "às". So a line
    /// that puts a time after such an article carries a second, one-o'clock key, the same text
    /// in every other language, and this picks between the two. It has to be the hour the reader
    /// sees rather than the hour of the day: 13:30 is "a la 1:30 p. m." on a 12-hour clock and "a
    /// las 13:30" on a 24-hour one.
    static func showsOneOClock(hour: Int, locale: Locale) -> Bool {
        switch locale.hourCycle {
        // Both 12-hour clocks draw 13 as 1, whether they count 1 to 12 or 0 to 11.
        case .zeroToEleven, .oneToTwelve:
            return hour % 12 == 1
        case .zeroToTwentyThree, .oneToTwentyFour:
            return hour == 1
        @unknown default:
            return hour == 1
        }
    }

    /// `showsOneOClock(hour:locale:)` for a time of day `date(hour:minute:)` drew, as the
    /// building page's reminder row and the plan page's are handed it.
    static func showsOneOClock(at date: Date, locale: Locale) -> Bool {
        showsOneOClock(hour: time(of: date).hour, locale: locale)
    }
}

/// The walk-time page's time picker: the reminders sheet's compact picker, drawn in the chosen
/// row's caption place and set to the time the reader keeps, which starts at the row's
/// suggestion. Moving it sends the new time, which the page holds until its Continue.
///
/// **Only the chosen row draws one, and only a row with a time** (`init(row:answer:onChange:)`
/// fails everywhere else), so the page never shows two pickers, nor one on "It changes day to
/// day".
///
/// **Its label is for VoiceOver alone**, the reminders sheet's "Reminder time": the picker takes
/// the place of a caption that showed a time, and the line under the title says what the time is
/// for. `labelsHidden()` strips the name VoiceOver would read as well, so it is given back.
struct OnboardingWalkTimePicker: View {

    let hour: Int
    let minute: Int
    let onChange: (Int, Int) -> Void

    /// The picker for `row` when it is the chosen row and the answer holds a time; `nil` for every
    /// other row, which draws its caption instead.
    init?(
        row: OnboardingProfile.WalkTime.Option,
        answer: OnboardingProfile.WalkTime?,
        onChange: @escaping (Int, Int) -> Void
    ) {
        guard let answer, answer.option == row, let time = answer.timeOfDay else { return nil }
        self.hour = time.hour
        self.minute = time.minute
        self.onChange = onChange
    }

    var body: some View {
        // A binding that turns the picker's date into an hour and a minute and hands them on, the
        // reminders sheet's own: the answer is kept as a time of day rather than a date.
        DatePicker(
            selection: Binding(
                get: { OnboardingWalkTimeClock.date(hour: hour, minute: minute) },
                set: { date in
                    let time = OnboardingWalkTimeClock.time(of: date)
                    onChange(time.hour, time.minute)
                }
            ),
            displayedComponents: .hourAndMinute
        ) {
            Text("Onboarding.WalkTime.Picker", bundle: .module)
        }
        .datePickerStyle(.compact)
        .labelsHidden()
        .accessibilityLabel(Text("Onboarding.WalkTime.Picker", bundle: .module))
        .accessibilityIdentifier(AccessibilityID.Onboarding.walkTimePicker)
    }
}
