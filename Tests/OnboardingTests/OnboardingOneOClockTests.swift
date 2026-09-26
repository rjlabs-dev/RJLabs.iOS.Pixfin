import Foundation
import Testing

@testable import Onboarding

/// The one-o'clock words of the tour's three lines that put the reminder's time after an
/// article: the reminders page's title, the building page's reminder row and the plan page's.
/// Spanish, Italian and Portuguese agree that article with the hour, and one o'clock is the one
/// singular hour ("a la 1:30", "all’1:30", "à 1:30", against "a las", "alle", "às"), so each line
/// carries a second key for it, and `OnboardingWalkTimeClock.showsOneOClock` picks between the
/// two from the hour the reader's clock shows: from the clock as well as the time.
///
/// Every locale here forces its clock, as the device's 24-hour setting forces one on the
/// reader's own, so no test leans on the clock a region happens to default to.
struct OnboardingOneOClockTests {

    /// The languages whose one-o'clock words differ from the others.
    static let languages = ["es_ES", "it_IT", "pt_BR"]

    /// Foundation's four clocks: 12-hour counting 0 to 11 or 1 to 12, 24-hour counting 0 to 23
    /// or 1 to 24.
    static let clocks: [Locale.HourCycle] = [.zeroToEleven, .oneToTwelve, .zeroToTwentyThree, .oneToTwentyFour]

    /// `identifier`'s locale with `clock` forced on it.
    static func locale(_ identifier: String, clock: Locale.HourCycle) -> Locale {
        var components = Locale.Components(locale: Locale(identifier: identifier))
        components.hourCycle = clock
        return Locale(components: components)
    }

    /// Whether a reader in `identifier` on `clock` gets the one-o'clock words at `hour`.
    static func takesOneOClockWords(at hour: Int, in identifier: String, on clock: Locale.HourCycle) -> Bool {
        OnboardingWalkTimeClock.showsOneOClock(hour: hour, locale: locale(identifier, clock: clock))
    }

    // MARK: The words chosen

    @Test("1:xx takes the one-o'clock words on a 12-hour and a 24-hour clock alike")
    func oneAMTakesTheOneOClockWords() {
        for language in Self.languages {
            #expect(Self.takesOneOClockWords(at: 1, in: language, on: .oneToTwelve), "\(language)")
            #expect(Self.takesOneOClockWords(at: 1, in: language, on: .zeroToTwentyThree), "\(language)")
        }
    }

    /// A 12-hour clock draws 13:30 as 1:30 PM, so its article is the one-o'clock one: "a la 1:30
    /// p. m.". A 24-hour clock draws it as 13:30, which keeps the plural: "a las 13:30".
    @Test("13:xx takes the one-o'clock words on a 12-hour clock and the general ones on a 24-hour clock")
    func onePMFollowsTheClock() {
        for language in Self.languages {
            #expect(Self.takesOneOClockWords(at: 13, in: language, on: .oneToTwelve), "\(language)")
            #expect(!Self.takesOneOClockWords(at: 13, in: language, on: .zeroToTwentyThree), "\(language)")
        }
    }

    /// Midnight and noon are the hours a 12-hour clock renumbers, to 12 or to 0, and neither is
    /// ever drawn as 1.
    @Test("no other hour of the day takes the one-o'clock words, on any clock")
    func everyOtherHourTakesTheGeneralWords() {
        for clock in Self.clocks {
            let oneOClock = (0..<24).filter { Self.takesOneOClockWords(at: $0, in: "es_ES", on: clock) }
            let twelveHour = clock == .zeroToEleven || clock == .oneToTwelve
            #expect(oneOClock == (twelveHour ? [1, 13] : [1]), "\(clock)")
        }
    }

    /// The building page's row and the plan page's are handed the reminder as the date the
    /// walk-time clock drew it on, and read its hour back off it.
    @Test("a reminder handed over as a date takes the words its hour does, at every hour on every clock")
    func aReminderDateTakesItsHoursWords() {
        for clock in Self.clocks {
            let locale = Self.locale("es_ES", clock: clock)
            for hour in 0..<24 {
                let reminder = OnboardingWalkTimeClock.date(hour: hour, minute: 30)
                #expect(
                    OnboardingWalkTimeClock.showsOneOClock(at: reminder, locale: locale)
                        == OnboardingWalkTimeClock.showsOneOClock(hour: hour, locale: locale),
                    "\(clock) at \(hour):30"
                )
            }
        }
    }

    /// Each line's time is formatted by the same locale that picks its words, so the two agree as
    /// long as the rule agrees with Foundation's clock. Checked against the time as the lines
    /// draw it, whose hour leads in all three languages: "1:30 p. m.", "01:30", "24:30".
    @Test("the words follow the hour the time is drawn with, for every hour on every clock")
    func wordsFollowTheDrawnHour() throws {
        for language in Self.languages {
            for clock in Self.clocks {
                let locale = Self.locale(language, clock: clock)
                for hour in 0..<24 {
                    let drawn = OnboardingWalkTimeClock.date(hour: hour, minute: 30)
                        .formatted(.dateTime.hour().minute().locale(locale))
                    let drawnHour = try #require(
                        Int(String(drawn.prefix(while: \.isNumber))),
                        "\(language) on \(clock) draws \(hour):30 as \(drawn), which does not lead with its hour"
                    )
                    #expect(
                        OnboardingWalkTimeClock.showsOneOClock(hour: hour, locale: locale) == (drawnHour == 1),
                        "\(language) on \(clock) draws \(hour):30 as \(drawn)"
                    )
                }
            }
        }
    }

    // MARK: The catalog

    /// One line's key, its one-o'clock twin, and the article before the time in each language
    /// that changes it: the one before any other hour, and the one before one o'clock.
    struct Line: Sendable {
        let general: String
        let oneOClock: String
        let articles: [String: (plural: String, singular: String)]
    }

    /// The tour's lines that put the reminder's time after an article. The no-break space keeps
    /// the article and the time on one line; Italian elides the singular into the time, so
    /// nothing is left between them to break.
    static let lines = [
        Line(
            general: "Onboarding.Reminders.Title %@ %@",
            oneOClock: "Onboarding.Reminders.Title.OneOClock %@ %@",
            articles: [
                "es": (plural: "a\u{A0}las\u{A0}", singular: "a\u{A0}la\u{A0}"),
                "it": (plural: "alle\u{A0}", singular: "all\u{2019}"),
                "pt": (plural: "às\u{A0}", singular: "à\u{A0}"),
            ]
        ),
        Line(
            general: "Onboarding.Reminders.Title.NoName %@",
            oneOClock: "Onboarding.Reminders.Title.NoName.OneOClock %@",
            articles: [
                "es": (plural: "a\u{A0}las\u{A0}", singular: "a\u{A0}la\u{A0}"),
                "it": (plural: "alle\u{A0}", singular: "all\u{2019}"),
                "pt": (plural: "às\u{A0}", singular: "à\u{A0}"),
            ]
        ),
        Line(
            general: "Onboarding.Building.Row.Reminder %@",
            oneOClock: "Onboarding.Building.Row.Reminder.OneOClock %@",
            articles: [
                "es": (plural: "de las\u{A0}", singular: "de la\u{A0}"),
                "it": (plural: "delle\u{A0}", singular: "dell\u{2019}"),
                "pt": (plural: "das\u{A0}", singular: "da\u{A0}"),
            ]
        ),
        Line(
            general: "Onboarding.Plan.Reminder %@",
            oneOClock: "Onboarding.Plan.Reminder.OneOClock %@",
            articles: [
                "es": (plural: "a las\u{A0}", singular: "a la\u{A0}"),
                "it": (plural: "alle\u{A0}", singular: "all\u{2019}"),
                "pt": (plural: "às\u{A0}", singular: "à\u{A0}"),
            ]
        ),
    ]

    /// The nine shipped localizations.
    static let localizations = ["en", "de", "es", "fr", "it", "ja", "pt", "zh-Hans", "zh-Hant"]

    /// Not a plausible string: `localizedString(forKey:value:table:)` hands it straight back when
    /// the key is absent, which is the only signal it gives.
    static let sentinel = "\u{1}pixfin.missing"

    /// `key` in `localization`'s catalog, failing the test when it is absent: a missing key draws
    /// itself, so the line would read as its key at 1:30 alone, the time nobody checks.
    static func string(_ key: String, in localization: String) throws -> String {
        let path = try #require(
            Bundle.module.path(forResource: localization, ofType: "lproj"),
            "\(localization).lproj is not in the Onboarding bundle: the localization did not ship"
        )
        let bundle = try #require(Bundle(path: path))
        let value = bundle.localizedString(forKey: key, value: sentinel, table: nil)
        try #require(value != sentinel && value != key && !value.isEmpty, "\(key) is missing from \(localization)")
        return value
    }

    /// The twins are copies, so an edit to one line that leaves the other behind would change the
    /// words at 1:30 alone. Where the article agrees with the hour, the twin is the line with the
    /// singular in place of the plural; everywhere else it is the same text.
    @Test("each one-o'clock line is its general line with the singular article, and the same text in every other language")
    func oneOClockLinesTrackTheGeneralOnes() throws {
        for line in Self.lines {
            for localization in Self.localizations {
                let general = try Self.string(line.general, in: localization)
                let oneOClock = try Self.string(line.oneOClock, in: localization)
                guard let article = line.articles[localization] else {
                    #expect(oneOClock == general, "\(line.oneOClock) in \(localization) is \(oneOClock), not \(general)")
                    continue
                }
                #expect(general.contains(article.plural), "\(line.general) in \(localization) is \(general)")
                #expect(
                    oneOClock == general.replacingOccurrences(of: article.plural, with: article.singular),
                    "\(line.oneOClock) in \(localization) is \(oneOClock), against \(general)"
                )
            }
        }
    }
}
