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
}
