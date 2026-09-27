import Foundation
import Models
import Testing

@testable import SharedUI

/// Covers what the accessory families draw - the Lock Screen's widgets and the watch face's
/// complications, which share these views - without rendering them: which ring the circular
/// family shows and with which glyph, what the rectangular family's third line says, and the word
/// VoiceOver names the tank's progress with.
struct TankAccessoryViewsTests {

    private static let day = DayKey(year: 2026, month: 9, day: 27)

    // MARK: - The ring

    /// A walk under way is today's ring, however far the tank has come: the ring on the wrist
    /// should be one that closes today.
    @Test("with a walk under way the ring is today's, labelled with a walking figure")
    func ringIsTodaysWalk() {
        let walk = DailyWalk(day: Self.day, steps: 2_900, goal: 4_800)
        let face = TankAccessory.Ring.face(walk: walk, tankFraction: 0.3)
        #expect(face == .init(value: walk.fraction, symbol: "figure.walk"))
    }

    /// A met goal fills the ring and puts a check in it, as the tank's own ring turns into one.
    /// Past the goal is still one full ring, never more.
    @Test("a met goal fills the ring with a check")
    func metGoalIsAFullRingWithACheck() {
        let atGoal = DailyWalk(day: Self.day, steps: 4_800, goal: 4_800)
        let pastIt = DailyWalk(day: Self.day, steps: 6_200, goal: 4_800)
        #expect(TankAccessory.Ring.face(walk: atGoal, tankFraction: 0.3) == .init(value: 1, symbol: "checkmark"))
        #expect(TankAccessory.Ring.face(walk: pastIt, tankFraction: 0.3) == .init(value: 1, symbol: "checkmark"))
    }

    /// Midnight's walk - no steps yet against the last goal read - is an empty ring of today's,
    /// not the tank's ring: the day has started, and nothing on it has been walked.
    @Test("a walk with no steps yet is an empty ring, not the tank's")
    func walkWithNoStepsIsAnEmptyRing() {
        let midnight = DailyWalk(day: Self.day, steps: 0, goal: 4_800)
        #expect(TankAccessory.Ring.face(walk: midnight, tankFraction: 0.6) == .init(value: 0, symbol: "figure.walk"))
    }

    /// With no walk to draw - a finished tank, no step access, no read yet - the ring is the
    /// tank's steps, as it always was.
    @Test("with no walk the ring is the tank's steps")
    func ringFallsBackToTheTank() {
        #expect(TankAccessory.Ring.face(walk: nil, tankFraction: 0.45) == .init(value: 0.45, symbol: "figure.walk"))
    }

    // MARK: - The rectangular family's third line

    @Test("the third line is today's count until the goal is met, then Goal met")
    func thirdLineSaysGoalMetOnceMet() {
        #expect(TankAccessory.Rectangular.line(for: DailyWalk(day: Self.day, steps: 0, goal: 4_800)) == .today)
        #expect(TankAccessory.Rectangular.line(for: DailyWalk(day: Self.day, steps: 4_799, goal: 4_800)) == .today)
        #expect(TankAccessory.Rectangular.line(for: DailyWalk(day: Self.day, steps: 4_800, goal: 4_800)) == .goalMet)
        #expect(TankAccessory.Rectangular.line(for: DailyWalk(day: Self.day, steps: 9_000, goal: 4_800)) == .goalMet)
    }

    // MARK: - The glyphs

    /// The inline line takes the ring's glyph, so a watch face carrying both says a met goal the
    /// same way twice; the tank keeps its walking figure.
    @Test("today's glyph turns into a check once the goal is met; the tank's never does")
    func glyphs() {
        #expect(TankAccessory.Symbol.walk(isMet: false) == "figure.walk")
        #expect(TankAccessory.Symbol.walk(isMet: true) == "checkmark")
        #expect(TankAccessory.Symbol.tank == "figure.walk")
    }

    // MARK: - VoiceOver's word for the tank

    /// The tank's bar, and the ring when it is the tank, are read as "Tank, 30%": called "Steps"
    /// they would be heard as today's, which VoiceOver reads right after. The word is never drawn,
    /// so a missing translation would only ever be heard - as the raw key - which is why it is
    /// checked here rather than left to a baseline.
    @Test("VoiceOver's word for the tank resolves in all nine localizations")
    func tankWordResolvesEverywhere() throws {
        let key = "TankAccessory.Tank.Accessibility"
        for localization in ["en", "de", "es", "fr", "it", "ja", "pt", "zh-Hans", "zh-Hant"] {
            let path = try #require(
                Bundle.sharedUI.path(forResource: localization, ofType: "lproj"),
                "\(localization).lproj is not in the SharedUI bundle: the localization did not ship"
            )
            let bundle = try #require(Bundle(path: path))
            // Handed straight back when the key is absent, which is the only signal it gives.
            let missing = "\u{1}pixfin.missing"
            let value = bundle.localizedString(forKey: key, value: missing, table: nil)
            #expect(value != missing && value != key && !value.isEmpty, "\(key) is missing from \(localization)")
        }
    }
}
