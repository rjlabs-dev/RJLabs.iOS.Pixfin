#if os(iOS)
import Foundation
import Testing

@testable import AppDependencies

/// Pins which DEBUG captures read the HealthKit mock's curated history rather than its honest
/// one-day series (`MockHealthKitService.usesCuratedHistory(requested:defaults:)`). Every capture
/// that draws a running tank needs it, or today's walk under the tank reads the mock's whole
/// count as today: "Today 48,000 / 5,000" in a listing image.
///
/// Each test reads a defaults suite of its own and passes the request in, so none of them asks for
/// the history process-wide (`useCuratedHistory()` cannot be taken back) or reads the process's
/// own launch arguments.
struct CuratedHistorySwitchTests {

    private func freshDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "CuratedHistorySwitchTests.\(UUID().uuidString)"))
    }

    @Test("an ordinary run reads the honest series")
    func ordinaryRunReadsHonestSeries() throws {
        let defaults = try freshDefaults()
        #expect(!MockHealthKitService.usesCuratedHistory(requested: false, defaults: defaults))
    }

    /// 02_Grow: this target doesn't read its flag, so its seed asks for the history instead.
    @Test("a seed's request reads the curated history with nothing in defaults")
    func requestReadsCuratedHistory() throws {
        let defaults = try freshDefaults()
        #expect(MockHealthKitService.usesCuratedHistory(requested: true, defaults: defaults))
    }

    /// 03_Plan, the Progress tab: every card on it is a slice of the curated history.
    @Test("the Progress frame's flag reads the curated history")
    func progressFrameReadsCuratedHistory() throws {
        let defaults = try freshDefaults()
        defaults.set(true, forKey: "uitest-screenshot-progress")
        #expect(MockHealthKitService.usesCuratedHistory(requested: false, defaults: defaults))
    }

    /// The glance showcase draws a fixture rather than the tank, so its flag asks for nothing.
    @Test("the glance showcase's flag reads the honest series")
    func glanceShowcaseReadsHonestSeries() throws {
        let defaults = try freshDefaults()
        defaults.set(true, forKey: "uitest-screenshot-glances")
        #expect(!MockHealthKitService.usesCuratedHistory(requested: false, defaults: defaults))
    }

    /// 03_Plan catches today's ring mid-walk: today is three quarters of its 6,400-step goal,
    /// and every day before it is the history it always was.
    @Test("today part walked is three quarters of today's goal, and leaves the days before it")
    func todayPartWalked() throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 18)))
        let today = calendar.startOfDay(for: now)
        let from = try #require(calendar.date(byAdding: .day, value: -7, to: today))
        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: today))
        let walked = MockHealthKitService.curatedStepsSeries(from: from, to: tomorrow, calendar: calendar, now: now, todayPartWalked: true)
        let met = MockHealthKitService.curatedStepsSeries(from: from, to: tomorrow, calendar: calendar, now: now, todayPartWalked: false)
        #expect(walked.last?.count == 4_800)
        #expect((met.last?.count ?? 0) > 6_400)
        #expect(Array(walked.dropLast()) == Array(met.dropLast()))
    }
}
#endif
