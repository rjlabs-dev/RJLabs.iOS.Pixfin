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

    /// The hand-captured home-screen widget: its flag is typed as a lone token, which leaves nothing
    /// in `UserDefaults`, so the widget seed asks for the history instead.
    @Test("a seed's request reads the curated history with nothing in defaults")
    func requestReadsCuratedHistory() throws {
        let defaults = try freshDefaults()
        #expect(MockHealthKitService.usesCuratedHistory(requested: true, defaults: defaults))
    }

    @Test(
        "the captured frames that draw a running tank read the curated history",
        arguments: ["uitest-screenshot-progress", "uitest-screenshot-home", "uitest-screenshot-flooded-forest"]
    )
    func capturedFramesReadCuratedHistory(key: String) throws {
        let defaults = try freshDefaults()
        defaults.set(true, forKey: key)
        #expect(MockHealthKitService.usesCuratedHistory(requested: false, defaults: defaults))
    }

    /// The video takes carry a value rather than a flag: which shot.
    @Test("a video take reads the curated history")
    func videoTakeReadsCuratedHistory() throws {
        let defaults = try freshDefaults()
        defaults.set("steps-completion", forKey: "uitest-video-shot")
        #expect(MockHealthKitService.usesCuratedHistory(requested: false, defaults: defaults))
    }

    /// The one take that meets today's goal on camera dates its own week, with today under the
    /// goal; the curated week's today is over it from the start.
    @Test("the goal-meeting video take reads its own dated week")
    func goalTakeReadsItsOwnWeek() throws {
        let defaults = try freshDefaults()
        defaults.set("steps-goal", forKey: "uitest-video-shot")
        #expect(!MockHealthKitService.usesCuratedHistory(requested: false, defaults: defaults))
    }

    /// The glance showcase draws a fixture rather than the tank, so its flag asks for nothing.
    @Test("the glance showcase's flag reads the honest series")
    func glanceShowcaseReadsHonestSeries() throws {
        let defaults = try freshDefaults()
        defaults.set(true, forKey: "uitest-screenshot-glances")
        #expect(!MockHealthKitService.usesCuratedHistory(requested: false, defaults: defaults))
    }
}
#endif
