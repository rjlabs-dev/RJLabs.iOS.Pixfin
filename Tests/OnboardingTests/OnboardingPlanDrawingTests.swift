import Foundation
import Progression
import Testing

@testable import Onboarding

/// The line on the plan page drawing itself in (`OnboardingPlanDrawing`): the start popping in
/// with its label as the line leaves it, the line climbing to the end in a second and a half, the
/// end popping and sending out a ring as the line gets there, and the words under the chart fading
/// in a line at a time once the end has popped. Only on the way forward, and never under Reduce
/// Motion.
///
/// The drawing itself runs on the page's view against the clock, and what the finished chart looks
/// like is the snapshot suite's, which draws it under Reduce Motion. What neither can say is when
/// each part lands, that nothing goes back, or that the line drawn so far lies on the plan's own.
/// Those are the assertions here.
struct OnboardingPlanDrawingTests {

    typealias Drawing = OnboardingPlanDrawing

    /// Every hundredth of a second of a drawing, and a little past its end.
    static let moments: [TimeInterval] = Array(stride(from: 0, through: Drawing.duration + 0.2, by: 0.01))

    // MARK: When it draws

    @Test("the line draws itself in only on the way forward, and never under Reduce Motion")
    func drawsOnlyOnTheWayForward() {
        #expect(Drawing.drawsOnArrival(direction: .forward, reduceMotion: false))
        #expect(!Drawing.drawsOnArrival(direction: .back, reduceMotion: false))
        #expect(!Drawing.drawsOnArrival(direction: .forward, reduceMotion: true))
        #expect(!Drawing.drawsOnArrival(direction: .back, reduceMotion: true))
    }

    @Test("the drawing waits for the push onto the page to land")
    func waitsForThePush() {
        #expect(Drawing.leadIn > .seconds(OnboardingScreenContent.moveDuration))
    }

    @Test("the reference's pace: the line in a second and a half, a point in a third, the words a line every quarter second")
    func keepsTheReferencesPace() {
        #expect(Drawing.lineSeconds == 1.5)
        #expect(Drawing.popSeconds == 0.35)
        #expect(Drawing.wordsLineSeconds == 0.2)
        #expect(Drawing.wordsLineStagger == 0.25)
        // The words wait for the end to pop, as the reference's caption waited for its badge.
        #expect(Drawing.wordsDelay >= Drawing.popSeconds)
        // And the drawing lasts until the last of its parts has landed.
        #expect(Drawing.duration >= Drawing.lineSeconds + Drawing.ringSeconds)
        #expect(Drawing.duration >= Drawing.lineSeconds + Drawing.wordsDelay + Drawing.wordsSeconds)
    }

    // MARK: Its states

    @Test("waiting, only what the line climbs to is drawn, and once drawn all of it, whatever the time")
    func waitingAndDrawnIgnoreTheClock() {
        for seconds in [-5.0, 0, 1, 100] {
            let date = Date(timeIntervalSinceReferenceDate: seconds)
            #expect(Drawing.waiting.frame(at: date) == .blank)
            #expect(Drawing.drawn.frame(at: date) == .drawn)
        }
        #expect(Drawing.Frame.blank == .init(line: 0, start: 0, startLabel: 0, end: 0, ring: nil, words: 0))
        #expect(Drawing.Frame.drawn == .init(line: 1, start: 1, startLabel: 1, end: 1, ring: nil, words: Drawing.wordsSeconds))
    }

    @Test("a drawing starts only from waiting, says how long it has left, and settles drawn")
    func startsOnceAndSettles() throws {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        var drawing = Drawing.waiting
        #expect(drawing.isWaiting && !drawing.isDrawing)
        #expect(drawing.secondsToDrawn(from: start) == nil)

        drawing.start(at: start)
        #expect(!drawing.isWaiting && drawing.isDrawing)
        #expect(drawing.secondsToDrawn(from: start) == Drawing.duration)
        let aSecondIn = try #require(drawing.secondsToDrawn(from: start.addingTimeInterval(1)))
        #expect(abs(aSecondIn - (Drawing.duration - 1)) < 1e-9)
        #expect(drawing.secondsToDrawn(from: start.addingTimeInterval(60)) == 0)
        #expect(drawing.frame(at: start.addingTimeInterval(1)) == Drawing.frame(elapsed: 1))

        // A second start leaves the first where it was.
        drawing.start(at: start.addingTimeInterval(1))
        #expect(drawing.frame(at: start.addingTimeInterval(1)) == Drawing.frame(elapsed: 1))

        drawing.settle()
        #expect(drawing == .drawn)
        #expect(!drawing.isDrawing)
        #expect(drawing.secondsToDrawn(from: start) == nil)

        // Nor does a drawn one start again.
        drawing.start(at: start)
        #expect(drawing == .drawn)
    }

    @Test("Reduce Motion coming on partway draws everything at once")
    func settlingPartwayDrawsEverything() {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        var drawing = Drawing.waiting
        drawing.start(at: start)
        drawing.settle()
        #expect(drawing.frame(at: start.addingTimeInterval(0.5)) == .drawn)

        var waiting = Drawing.waiting
        waiting.settle()
        #expect(waiting == .drawn)
    }

    // MARK: Its frames

    @Test("a drawing opens on nothing but the target, and a moment before it started reads as its start")
    func opensOnTheTarget() {
        #expect(Drawing.frame(elapsed: 0) == .blank)
        #expect(Drawing.frame(elapsed: -1) == .blank)
    }

    @Test("a drawing past its time is drawn, and its last moment is all but that")
    func endsDrawn() {
        #expect(Drawing.frame(elapsed: Drawing.duration) == .drawn)
        #expect(Drawing.frame(elapsed: 100) == .drawn)

        let last = Drawing.frame(elapsed: Drawing.duration - 1e-6)
        #expect(last.line == 1 && last.start == 1 && last.startLabel == 1 && last.end == 1)
        #expect(last.ring == nil)
        #expect(abs(last.words - Drawing.wordsSeconds) < 1e-5)
    }

    @Test("the start pops in with its label first: past its size, then at it, as the line leaves it")
    func startPopsFirst() {
        let early = Drawing.frame(elapsed: 0.05)
        #expect(early.start > 0 && early.startLabel > 0)
        #expect(early.line < 0.01, "The line has barely left the start")

        let peak = Drawing.frame(elapsed: Drawing.popSeconds / 2)
        #expect(abs(peak.start - 1.25) < 1e-9, "Half way through its pop a point is a quarter past its size")

        let popped = Drawing.frame(elapsed: Drawing.popSeconds)
        #expect(popped.start == 1)
        #expect(Drawing.frame(elapsed: Drawing.labelSeconds).startLabel == 1)
    }

    @Test("the line eases from the start to the end in a second and a half, never going back")
    func lineClimbs() {
        var previous = 0.0
        for seconds in Self.moments {
            let line = Drawing.frame(elapsed: seconds).line
            #expect(line >= previous, "The line went back at \(seconds) s")
            if seconds < Drawing.lineSeconds {
                #expect(line < 1, "The line reached the end early, at \(seconds) s")
            } else {
                #expect(line == 1)
            }
            previous = line
        }
        // Slow to leave, half way along at half the time, and slow to arrive.
        #expect(Drawing.frame(elapsed: Drawing.lineSeconds * 0.1).line < 0.1)
        #expect(abs(Drawing.frame(elapsed: Drawing.lineSeconds / 2).line - 0.5) < 0.02)
        #expect(Drawing.frame(elapsed: Drawing.lineSeconds * 0.9).line > 0.9)
    }

    @Test("nothing of the end before the line gets there, then it pops past its size and settles at it")
    func endPopsAsTheLineArrives() {
        for seconds in Self.moments where seconds < Drawing.lineSeconds {
            #expect(Drawing.frame(elapsed: seconds).end == 0, "The end showed at \(seconds) s")
        }
        let peak = Drawing.frame(elapsed: Drawing.lineSeconds + Drawing.popSeconds / 2)
        #expect(abs(peak.end - 1.25) < 1e-6)
        #expect(Drawing.frame(elapsed: Drawing.lineSeconds + Drawing.popSeconds).end == 1)
    }

    @Test("the ring goes out once, as the line arrives, and is gone well before the drawing ends")
    func ringGoesOutOnce() {
        #expect(Drawing.frame(elapsed: Drawing.lineSeconds - 0.01).ring == nil)
        #expect(Drawing.frame(elapsed: Drawing.lineSeconds).ring == 0)
        let halfway = Drawing.frame(elapsed: Drawing.lineSeconds + Drawing.ringSeconds / 2).ring
        #expect(halfway.map { abs($0 - 0.5) < 1e-9 } == true)
        #expect(Drawing.frame(elapsed: Drawing.lineSeconds + Drawing.ringSeconds + 0.001).ring == nil)

        // Once: never back after it has gone.
        var gone = false
        for seconds in Self.moments where seconds > Drawing.lineSeconds {
            let ring = Drawing.frame(elapsed: seconds).ring
            if gone { #expect(ring == nil, "The ring came back at \(seconds) s") }
            if ring == nil { gone = true }
        }
    }

    @Test("the words wait for the end to pop, then fade in, and are all there as the drawing ends")
    func wordsWaitForTheEnd() {
        let wordsStart = Drawing.lineSeconds + Drawing.wordsDelay
        var previous = 0.0
        for seconds in Self.moments {
            let words = Drawing.frame(elapsed: seconds).words
            // Short of the start by more than rounding, which could put a moment on it either side.
            if seconds < wordsStart - 1e-6 {
                #expect(words == 0, "The words showed at \(seconds) s")
            }
            #expect(words >= previous)
            previous = words
        }
        #expect(abs(Drawing.frame(elapsed: wordsStart + 0.3).words - 0.3) < 1e-9)
    }

    // MARK: The words

    @Test("the words fade in a line at a time, a quarter of a second apart, each over a fifth")
    func wordsFadeInALineAtATime() {
        #expect(Drawing.wordsOpacity(line: 0, of: 2, after: 0) == 0)
        #expect(abs(Drawing.wordsOpacity(line: 0, of: 2, after: 0.1) - 0.5) < 1e-9)
        #expect(Drawing.wordsOpacity(line: 0, of: 2, after: 0.2) == 1)
        #expect(Drawing.wordsOpacity(line: 1, of: 2, after: 0.2) == 0)
        #expect(abs(Drawing.wordsOpacity(line: 1, of: 2, after: 0.35) - 0.5) < 1e-9)
        #expect(Drawing.wordsOpacity(line: 1, of: 2, after: 0.45) == 1)
        // One line fades in by itself.
        #expect(abs(Drawing.wordsOpacity(line: 0, of: 1, after: 0.1) - 0.5) < 1e-9)
    }

    @Test("however many lines the words run to, they are all there in time, and no line is ahead of the one above")
    func wordsAreAllThereInTime() {
        for count in 1...8 {
            for index in 0..<count {
                #expect(Drawing.wordsOpacity(line: index, of: count, after: Drawing.wordsSeconds) == 1)
                // The last of them is all but there a moment before, so the renderer going away
                // at the end changes nothing anybody can see.
                #expect(Drawing.wordsOpacity(line: index, of: count, after: Drawing.wordsSeconds - 1e-9) > 0.99)
            }
            for elapsed in stride(from: 0.0, through: Drawing.wordsSeconds, by: 0.01) {
                for index in 1..<max(1, count) {
                    let above = Drawing.wordsOpacity(line: index - 1, of: count, after: elapsed)
                    let line = Drawing.wordsOpacity(line: index, of: count, after: elapsed)
                    #expect(line <= above, "Line \(index) of \(count) was ahead at \(elapsed) s")
                }
            }
        }
    }

    // MARK: The pop

    @Test("a point pops from nothing to a quarter past its size halfway, and back to it, never below nothing")
    func popOvershootsAndSettles() {
        #expect(Drawing.pop(0) == 0)
        #expect(Drawing.pop(-1) == 0)
        #expect(Drawing.pop(1) == 1)
        #expect(Drawing.pop(2) == 1)
        #expect(Drawing.pop(0.5) == 1.25)
        for progress in stride(from: 0.0, through: 1.0, by: 0.01) {
            let size = Drawing.pop(progress)
            #expect(size >= 0 && size <= 1.25 + 1e-12, "\(size) at \(progress)")
        }
    }

    // MARK: The line so far

    @Test("5,000 a day climbs straight to 8,000 in six weeks, a point a week")
    func fiveThousandIsAStraightLine() {
        let points = WalkPlanProjection.curve(startingAt: 5_000)
        #expect(points.map(\.day) == [0, 7, 14, 21, 28, 35, 42])
        #expect(points.map(\.steps) == [5_000, 5_500, 6_000, 6_500, 7_000, 7_500, 8_000])
    }

    @Test("nothing of the line at the start, and the plan's own points at the end")
    func lineAtItsEnds() {
        let points = WalkPlanProjection.curve(startingAt: 4_800)
        #expect(Drawing.line(of: points, drawnTo: 0).isEmpty)
        #expect(Drawing.line(of: points, drawnTo: -1).isEmpty)

        let whole = Drawing.line(of: points, drawnTo: 1)
        #expect(whole.map(\.day) == points.map { Double($0.day) })
        #expect(whole.map(\.steps) == points.map { Double($0.steps) })
        #expect(Drawing.line(of: points, drawnTo: 2) == whole)
    }

    @Test("a quarter of the way along is the plan's points before the tip, then the tip on its segment")
    func lineAQuarterOfTheWay() throws {
        // 42 days to 8,000, so a quarter of the way is ten and a half days in.
        let line = Drawing.line(of: WalkPlanProjection.curve(startingAt: 5_000), drawnTo: 0.25)
        #expect(line.map(\.day) == [0, 7, 10.5])
        let tip = try #require(line.last)
        #expect(abs(tip.steps - 5_750) < 1e-9)
    }

    @Test("a tip landing on one of the plan's points takes its place rather than joining it")
    func tipOnAPointTakesItsPlace() {
        // Half of 42 days is the third week's point.
        let line = Drawing.line(of: WalkPlanProjection.curve(startingAt: 5_000), drawnTo: 0.5)
        #expect(line.map(\.day) == [0, 7, 14, 21])
        #expect(line.map(\.steps) == [5_000, 5_500, 6_000, 6_500])
    }

    @Test("wherever the tip has got to, the line so far lies on the plan's, its days in order")
    func lineSoFarLiesOnThePlans() throws {
        let points = WalkPlanProjection.curve(startingAt: 4_800)
        let whole = points.map { Drawing.LinePoint(day: Double($0.day), steps: Double($0.steps)) }
        for fraction in stride(from: 0.01, to: 1, by: 0.01) {
            let line = Drawing.line(of: points, drawnTo: fraction)
            let tip = try #require(line.last)
            #expect(abs(tip.day - 45 * fraction) < 1e-9)
            // Every point but the tip is one of the plan's own.
            #expect(line.dropLast().allSatisfy { whole.contains($0) })
            // No two on one day, and in order.
            #expect(zip(line, line.dropFirst()).allSatisfy { $0.day < $1.day })
            // The tip on the segment it has reached.
            let before = try #require(whole.last { $0.day < tip.day })
            let after = try #require(whole.first { $0.day >= tip.day })
            let onSegment = before.steps + (after.steps - before.steps) * (tip.day - before.day) / (after.day - before.day)
            #expect(abs(tip.steps - onSegment) < 1e-9)
        }
    }

    // MARK: The fill

    @Test("the fill is as strong at the tip as the finished fill is at that height, and whole at the top")
    func fillKeepsItsStrength() {
        // 5,000 a day: the chart's floor at 4,250, the line's top at the target.
        #expect(Drawing.fillStrength(atTop: 8_000, of: 8_000, over: 4_250) == 1)
        #expect(abs(Drawing.fillStrength(atTop: 5_000, of: 8_000, over: 4_250) - 0.2) < 1e-12)
        #expect(Drawing.fillStrength(atTop: 4_250, of: 8_000, over: 4_250) == 0)
        // Nothing past its ends.
        #expect(Drawing.fillStrength(atTop: 9_000, of: 8_000, over: 4_250) == 1)
        #expect(Drawing.fillStrength(atTop: 4_000, of: 8_000, over: 4_250) == 0)
        // A line with no height over the floor is simply whole.
        #expect(Drawing.fillStrength(atTop: 4_250, of: 4_250, over: 4_250) == 1)
    }

    @Test("the fill grows stronger at its top as the line climbs, and is whole once the line is")
    func fillGrowsWithTheLine() throws {
        let points = WalkPlanProjection.curve(startingAt: 5_000)
        let wholeTop = try #require(points.map { Double($0.steps) }.max())
        var previous = 0.0
        for fraction in stride(from: 0.01, through: 1, by: 0.01) {
            let top = try #require(Drawing.line(of: points, drawnTo: fraction).map(\.steps).max())
            let strength = Drawing.fillStrength(atTop: top, of: wholeTop, over: 4_250)
            #expect(strength >= previous)
            previous = strength
        }
        #expect(Drawing.fillStrength(atTop: wholeTop, of: wholeTop, over: 4_250) == 1)
    }
}
