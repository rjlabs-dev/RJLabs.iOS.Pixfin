#if os(iOS)
import Foundation
import Testing

@testable import SharedUI

/// Covers the plan's words that two surfaces say one way: the day the plan reaches its target, as
/// onboarding's plan page and the Progress tab's Your plan card both write it, the strings they and
/// the tank share (`WalkPlanWords`, `WalkPlanHowWeSetIt`, `DailyWalkStatusText`, `DailyWalkWords`),
/// and the ones the Progress tab's share card posts in the tab's own words.
struct WalkPlanWordsTests {

    // MARK: - The day the plan arrives

    /// Counted from the day it is read, in the caller's calendar: 45 days after Thursday,
    /// 24 September 2026 is Sunday, 8 November. A plan already there has no day.
    @Test("the day a plan arrives is counted from the day it is read, and there is none once it has")
    func arrivalIsCountedFromToday() {
        let today = Date(timeIntervalSince1970: 1_790_251_200)
        #expect(WalkPlanWords.arrival(daysToTarget: 45, from: today, calendar: Self.utc)
                == Date(timeIntervalSince1970: 1_794_139_200))
        #expect(WalkPlanWords.arrival(daysToTarget: 0, from: today, calendar: Self.utc) == today)
        #expect(WalkPlanWords.arrival(daysToTarget: nil, from: today, calendar: Self.utc) == nil)
    }

    /// The day the plan reaches its target keeps its day with its month wherever a line wraps -
    /// "November 8", "8. November", "8 de noviembre", "8 novembre" - and leaves the space after
    /// the weekday free, so the weekday can end one line and the date begin the next. Japanese
    /// writes the day and the month with no space to tie.
    @Test("the target day ties its day to its month, and nothing else")
    func arrivalDayTiesTheDayToItsMonth() {
        // Sunday, 8 November 2026, at noon UTC: 45 days after the plan page's baseline day.
        let arrival = Date(timeIntervalSince1970: 1_794_139_200)
        func day(_ locale: String) -> String {
            WalkPlanWords.arrivalDay(arrival, locale: Locale(identifier: locale), calendar: Self.utc)
        }
        let tie = "\u{00A0}"
        #expect(day("en_US") == "Sunday, November\(tie)8")
        #expect(day("de") == "Sonntag, 8.\(tie)November")
        #expect(day("es") == "domingo, 8\(tie)de\(tie)noviembre")
        #expect(day("fr") == "dimanche 8\(tie)novembre")
        #expect(!day("ja").contains(tie))
    }

    // MARK: - The shared strings

    /// The strings that moved into SharedUI when a second surface began saying them: the plan
    /// page's sentence and its "How we set it", and the tank's "Goal met" and time left, when the
    /// Progress tab did; the tab's daily goal, the ends of its bar and its goals met, when its
    /// share card did; the plan's own label on the scale a plan past its target is drawn on, which
    /// all three draw; and the tank's "Today 2,900 / 4,800", so the glance surfaces can say it
    /// too, with its short form for the one-line ones. Every one must say itself in all nine
    /// localizations, since a missing key draws itself on screen - and on the plan page it would
    /// do so over the water, before the price.
    @Test("the plan's shared words resolve in all nine localizations")
    func sharedWordsResolveEverywhere() throws {
        let keys = [
            "WalkPlan.Target.Date %@ %@",
            "WalkPlan.Target.Above %@",
            "WalkPlan.Target.At %@",
            "WalkPlan.HowWeSetIt",
            "WalkPlan.HowWeSetIt.Goal %lld",
            "WalkPlan.HowWeSetIt.Target %@",
            "WalkPlan.DailyGoal %@",
            "WalkPlan.Bar.Start %@",
            "WalkPlan.Bar.Target %@",
            "WalkPlan.Bar.Plan %@",
            "WalkPlan.GoalsMet %lld",
            "DailyWalk.GoalMet",
            "DailyWalk.TimeLeft %@",
            "DailyWalk.Today %@ %@",
            "DailyWalk.Today.Short %@ %@",
            "DailyWalk.Today.Accessibility %@ %@",
        ]
        for localization in Self.localizations {
            let bundle = try Self.localizedBundle(localization)
            for key in keys {
                #expect(Self.resolves(key, in: bundle), "\(key) is missing from \(localization)")
            }
        }
    }

    /// The share card's own words - "My plan", the rise since the plan started, and the caption that
    /// names the plan - in all nine localizations: a missing one would be posted as a raw key, in the
    /// reader's name.
    @Test("the share card's words resolve in all nine localizations")
    func shareCardWordsResolveEverywhere() throws {
        let keys = [
            "Share.ProgressSummary.MyPlan",
            "Share.ProgressSummary.Rise %@",
            "Share.Caption.Plan %@",
        ]
        for localization in Self.localizations {
            let bundle = try Self.localizedBundle(localization)
            for key in keys {
                #expect(Self.resolves(key, in: bundle), "\(key) is missing from \(localization)")
            }
        }
    }

    /// The probe has to be able to fail, or the test above would keep passing after a refactor
    /// broke the lookup - or after a key moved back out of this bundle.
    @Test("the probe reports a key this bundle does not hold as missing")
    func probeDetectsAMissingKey() throws {
        let bundle = try Self.localizedBundle("de")
        #expect(!Self.resolves("Onboarding.Plan.Where.Reached %@", in: bundle))
        #expect(Self.resolves("WalkPlan.Target.Above %@", in: bundle))
    }

    // MARK: - Fixtures

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }()

    /// The nine shipped localizations, mirroring `GrowthStageNameTests`.
    private static let localizations = [
        "en", "de", "es", "fr", "it", "ja", "pt", "zh-Hans", "zh-Hant",
    ]

    /// Not a plausible string: `localizedString(forKey:value:table:)` hands it straight back when
    /// the key is absent, which is the only signal it gives.
    private static let sentinel = "\u{1}pixfin.missing"

    private static func localizedBundle(_ localization: String) throws -> Bundle {
        let path = try #require(
            Bundle.sharedUI.path(forResource: localization, ofType: "lproj"),
            "\(localization).lproj is not in the SharedUI bundle: the localization did not ship"
        )
        return try #require(Bundle(path: path))
    }

    /// Key-echo and empty both count as absent: each renders as the raw key or as nothing, which
    /// is the defect either way.
    private static func resolves(_ key: String, in bundle: Bundle) -> Bool {
        let value = bundle.localizedString(forKey: key, value: sentinel, table: nil)
        return value != sentinel && value != key && !value.isEmpty
    }
}
#endif
