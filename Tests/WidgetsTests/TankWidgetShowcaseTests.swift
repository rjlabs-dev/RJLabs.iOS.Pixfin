import Foundation
import Models
import Testing

@testable import Widgets

/// The walk the widget's two mounts outside WidgetKit draw - the App Store frame and
/// onboarding's placement page - and the choice behind it that no snapshot baseline would
/// notice being undone: an open ring, not a closed one.
struct TankWidgetShowcaseTests {

    /// The frame and the page picture a ring partway round, with time left beside it, which
    /// is what a ring you can close is about; a met goal would draw a check and leave nothing
    /// to do. It is for the day it is drawn on, so the snapshot keeps it as that day's walk.
    @Test("the showcases' walk is three quarters of the way to its goal, on the day it is drawn")
    func illustrativeWalkIsAnOpenRing() {
        let day = DayKey(year: 2026, month: 9, day: 27)
        let walk = TankWidgetShowcase.illustrativeWalk(on: day)

        #expect(walk.day == day)
        #expect(!walk.isMet)
        #expect(walk.fraction == 0.75)
        #expect(walk.minutesLeft > 0)
    }

    /// The paywall's showcase draws every widget under a made-up sunny day, whatever the hour:
    /// a clear sky in daylight, bright enough for the sky's dark ink, and marked as a picture so
    /// the large tile shows its readout without the Apple Weather mark it has none of.
    @Test("the illustrative entry is a sunny day at any hour")
    func illustrativeEntryIsSunny() throws {
        for hour in [3, 12, 22] {
            let date = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: hour)))
            let entry = TankWidgetEntry.illustrativeSunny(date: date, snapshot: .empty)
            guard case let .current(weather) = entry.weather else {
                Issue.record("no weather at \(hour):00")
                continue
            }
            let forecast = weather.forecast(at: date)
            #expect(weather.isIllustrative)
            #expect(forecast.condition == .clear)
            #expect(forecast.daylight(at: date) == .day, "\(hour):00")
            #expect(forecast.skyIsBright(at: date))
        }
    }
}
