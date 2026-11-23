import AppTesting
import Foundation
import Models
import Testing

@testable import Diver

/// Holds the diver's line picker to its rules: the story in order, no repeats within a pool's
/// round, the daily cap on taps and calls, and lines only for what the context has.
struct DiverLinePickerTests {

    private static let pip = DiverLineContext(name: "Pip")

    /// A run of distinct days, `0` the first.
    private static func day(_ index: Int) -> DayKey {
        DayKey(year: 2026 + index / 336, month: 1 + (index / 28) % 12, day: 1 + index % 28)
    }

    /// Picks in turn, carrying the history from one to the next.
    private struct Run {
        var history = DiverLineHistory.fresh
        var seeds = LCRNG(seed: 42)

        mutating func pick(
            _ moment: DiverMoment,
            _ context: DiverLineContext = DiverLinePickerTests.pip,
            on today: DayKey = DiverLinePickerTests.day(0)
        ) -> String {
            let pick = DiverLinePicker.pick(moment, context: context, history: history, today: today, seed: seeds.next())
            history = pick.history
            return Self.key(pick.line)
        }

        static func key(_ line: DiverLine) -> String {
            guard case let .pooled(pooled) = line else { return "" }
            return pooled.key
        }
    }

    private static func keys(in pool: DiverLineEntry.Pool) -> Set<String> {
        Set(DiverLineEntry.all.filter { $0.pool == pool }.map(\.key))
    }

    // MARK: Hellos

    @Test("the story plays in order, one part per hello, across days apart")
    func storyInOrder() {
        var run = Run()
        let told = (0..<14).map { run.pick(.hello, on: Self.day($0 * 3)) }
        #expect(told == DiverLineEntry.story.map(\.key))
        #expect(run.history.storyPartsTold == 14)
    }

    @Test("other moments between hellos never move the story on")
    func storyIgnoresOtherMoments() {
        var run = Run()
        #expect(run.pick(.hello) == "Diver.Line.Story.01")
        _ = run.pick(.tapped)
        _ = run.pick(.goalMet)
        _ = run.pick(.stageUp, DiverLineContext(name: "Pip", stageName: "Fry"))
        #expect(run.pick(.hello, on: Self.day(5)) == "Diver.Line.Story.02")
    }

    @Test("after the story, hellos come from the greetings")
    func greetingsAfterStory() {
        var run = Run(history: DiverLineHistory(storyPartsTold: 14))
        let greetings = Self.keys(in: .greeting)
        for index in 0..<30 {
            #expect(greetings.contains(run.pick(.hello, on: Self.day(index))))
        }
    }

    @Test("every third hello after the story reacts to the weather or the time of day, where the context has one")
    func helloReactions() {
        var run = Run(history: DiverLineHistory(storyPartsTold: 14))
        let context = DiverLineContext(name: "Pip", weather: .rain, timeOfDay: .evening)
        let reactions = Self.keys(in: .weather(.rain)).union(Self.keys(in: .timeOfDay(.evening)))
        for index in 0..<12 {
            let key = run.pick(.hello, context, on: Self.day(index))
            if index % 3 == 2 {
                #expect(reactions.contains(key), "hello \(index): \(key)")
            } else {
                #expect(Self.keys(in: .greeting).contains(key), "hello \(index): \(key)")
            }
        }
    }

    // MARK: No repeats

    @Test("a pool's lines do not repeat until all are used, nor open a new round with the last one", arguments: [
        DiverMoment.goalMet, .stageUp, .completed,
    ])
    func noRepeatsInMilestonePools(moment: DiverMoment) {
        let context = DiverLineContext(name: "Pip", stageName: "Juvenile", stepsToday: 8_000, daysTogether: 21)
        let pool: DiverLineEntry.Pool = switch moment {
        case .goalMet: .goalMet
        case .stageUp: .stageUp
        default: .completed
        }
        let all = Self.keys(in: pool)
        for seed in [UInt64(1), 7, 99] {
            var run = Run(seeds: LCRNG(seed: seed))
            let round = (0..<all.count).map { _ in run.pick(moment, context) }
            #expect(Set(round) == all, "seed \(seed)")
            let next = run.pick(moment, context)
            #expect(next != round.last, "seed \(seed)")
            #expect(all.contains(next))
        }
    }

    @Test("jokes do not repeat until every joke has been told, nor open a new round with the last one")
    func noRepeatedJokes() {
        let jokes = Self.keys(in: .joke)
        for seed in [UInt64(3), 11] {
            var run = Run(seeds: LCRNG(seed: seed))
            // Eight a day stays under the cap, and without weather, time or a tease every tap
            // is a joke.
            let told = (0..<jokes.count).map { run.pick(.tapped, on: Self.day($0 / DiverLinePicker.dailyCap)) }
            #expect(Set(told) == jokes, "seed \(seed)")
            let next = run.pick(.tapped, on: Self.day(jokes.count / DiverLinePicker.dailyCap + 1))
            #expect(next != told.last, "seed \(seed)")
            #expect(jokes.contains(next))
        }
    }

    @Test("a line that needs the stage name is never drawn without one")
    func stageLinesNeedTheStage() {
        var run = Run()
        let stageLines = Set(DiverLineEntry.all.filter { $0.hero == .stage }.map(\.key))
        for _ in 0..<40 {
            #expect(!stageLines.contains(run.pick(.stageUp)))
        }
    }

    // MARK: The daily cap

    @Test("after eight taps and calls, an out-of-lines line, then the day's lines again in order")
    func dailyCap() {
        var run = Run()
        let fresh = (0..<DiverLinePicker.dailyCap).map { index in
            run.pick(index.isMultiple(of: 2) ? .tapped : .called)
        }
        #expect(Set(fresh).count == fresh.count)
        #expect(Self.keys(in: .outOfLines).contains(run.pick(.tapped)))
        let repeats = (0..<10).map { _ in run.pick(.called) }
        #expect(repeats == (0..<10).map { fresh[$0 % fresh.count] })
    }

    @Test("a new day brings new lines")
    func capResetsOnANewDay() {
        var run = Run()
        let first = (0...DiverLinePicker.dailyCap + 2).map { _ in run.pick(.tapped) }
        let next = run.pick(.tapped, on: Self.day(1))
        #expect(Self.keys(in: .joke).contains(next))
        #expect(!first.contains(next))
        #expect(run.history.day == Self.day(1))
        #expect(run.history.linesToday == 1)
    }

    @Test("milestones are never capped and never count toward the cap")
    func milestonesIgnoreTheCap() {
        var run = Run()
        for _ in 0...DiverLinePicker.dailyCap { _ = run.pick(.tapped) }
        let linesToday = run.history.linesToday
        let context = DiverLineContext(name: "Pip", stageName: "Fry", daysTogether: 9)
        #expect(Self.keys(in: .goalMet).contains(run.pick(.goalMet, context)))
        #expect(Self.keys(in: .stageUp).contains(run.pick(.stageUp, context)))
        #expect(Self.keys(in: .completed).contains(run.pick(.completed, context)))
        #expect(Self.keys(in: .greeting).union(Self.keys(in: .story)).contains(run.pick(.hello, context)))
        #expect(run.history.linesToday == linesToday)
    }

    // MARK: What the context has

    @Test("without weather, a time of day or a close stage, taps draw only jokes")
    func tapsWithoutContext() {
        var run = Run()
        let jokes = Self.keys(in: .joke)
        for index in 0..<60 {
            #expect(jokes.contains(run.pick(.tapped, on: Self.day(index / DiverLinePicker.dailyCap))))
        }
    }

    @Test("taps react only to the weather and time of day the context has", arguments: DiverLineContext.Weather.allCases)
    func tapsMatchTheContext(weather: DiverLineContext.Weather) {
        var run = Run()
        let context = DiverLineContext(name: "Pip", weather: weather, timeOfDay: .earlyMorning)
        let allowed = Self.keys(in: .joke)
            .union(Self.keys(in: .weather(weather)))
            .union(Self.keys(in: .timeOfDay(.earlyMorning)))
        var reacted = false
        for index in 0..<80 {
            let key = run.pick(.tapped, context, on: Self.day(index / DiverLinePicker.dailyCap))
            #expect(allowed.contains(key), "\(key)")
            reacted = reacted || !Self.keys(in: .joke).contains(key)
        }
        #expect(reacted)
    }

    @Test("teases come only while the next stage is close")
    func teasesOnlyWhenClose() {
        let teases = Self.keys(in: .tease)
        var far = Run()
        for index in 0..<60 {
            #expect(!teases.contains(far.pick(.tapped, on: Self.day(index / DiverLinePicker.dailyCap))))
        }
        var close = Run()
        let context = DiverLineContext(name: "Pip", stageUpIsClose: true)
        let drawn = (0..<60).map { close.pick(.tapped, context, on: Self.day($0 / DiverLinePicker.dailyCap)) }
        #expect(drawn.contains(where: teases.contains))
    }

    @Test("taps talk about the companion's own home, its species and the bar, as far as the context has them", arguments: SpeciesTheme.allCases)
    func tapsMatchTheTank(habitat: SpeciesTheme) {
        var run = Run()
        let context = DiverLineContext(name: "Pip", habitat: habitat, speciesName: "Anglerfish", barProgress: .pastHalfway)
        let home = Self.keys(in: .habitat(habitat))
        let species = Self.keys(in: .species)
        let progress = Self.keys(in: .progress(.pastHalfway))
        let allowed = Self.keys(in: .joke).union(home).union(species).union(progress)
        let drawn = (0..<120).map { run.pick(.tapped, context, on: Self.day($0 / DiverLinePicker.dailyCap)) }
        for key in drawn {
            #expect(allowed.contains(key), "\(key)")
        }
        #expect(drawn.contains(where: home.contains), "the home")
        #expect(drawn.contains(where: species.contains), "the species")
        #expect(drawn.contains(where: progress.contains), "the bar")
    }

    @Test("a species line is never drawn without the species' name")
    func speciesNeedsItsName() {
        var run = Run()
        let context = DiverLineContext(name: "Pip", habitat: .freshwater, speciesName: "")
        let species = Self.keys(in: .species)
        for index in 0..<80 {
            #expect(!species.contains(run.pick(.tapped, context, on: Self.day(index / DiverLinePicker.dailyCap))))
        }
    }

    @Test("taps tell facts about the companion's own species, and no other's")
    func tapsTellTheSpeciesFacts() {
        var run = Run()
        let context = DiverLineContext(name: "Pip", speciesID: "goldfish")
        let facts = Self.keys(in: .fact("goldfish"))
        let otherFacts = DiverLineEntry.all.filter {
            if case let .fact(species) = $0.pool { species != "goldfish" } else { false }
        }.map(\.key)
        let drawn = (0..<120).map { run.pick(.tapped, context, on: Self.day($0 / DiverLinePicker.dailyCap)) }
        #expect(drawn.contains(where: facts.contains))
        #expect(!drawn.contains(where: otherFacts.contains))
        for key in drawn {
            #expect(Self.keys(in: .joke).union(facts).contains(key), "\(key)")
        }
    }

    @Test("a species without facts, or none at all, draws only jokes on a tap")
    func noFactsWithoutTheSpecies() {
        for speciesID in ["not-a-species", nil] as [String?] {
            var run = Run()
            let context = DiverLineContext(name: "Pip", speciesID: speciesID)
            let jokes = Self.keys(in: .joke)
            for index in 0..<80 {
                let key = run.pick(.tapped, context, on: Self.day(index / DiverLinePicker.dailyCap))
                #expect(jokes.contains(key), "\(key) for \(String(describing: speciesID))")
            }
        }
    }

    @Test("every third hello after the story can be about the companion's home or the bar")
    func helloReactsToTheTank() {
        var run = Run(history: DiverLineHistory(storyPartsTold: 14))
        let context = DiverLineContext(name: "Pip", habitat: .satoyama, barProgress: .nearlyDone)
        let reactions = Self.keys(in: .habitat(.satoyama)).union(Self.keys(in: .progress(.nearlyDone)))
        for index in 0..<12 {
            let key = run.pick(.hello, context, on: Self.day(index))
            if index % 3 == 2 {
                #expect(reactions.contains(key), "hello \(index): \(key)")
            } else {
                #expect(Self.keys(in: .greeting).contains(key), "hello \(index): \(key)")
            }
        }
    }

    @Test("the bar's places follow its fill: the start, past half and the last fifth, nothing between or at full")
    func barProgressPlaces() {
        #expect(DiverLineContext.BarProgress(fraction: 0) == .justStarted)
        #expect(DiverLineContext.BarProgress(fraction: 0.09) == .justStarted)
        #expect(DiverLineContext.BarProgress(fraction: 0.1) == nil)
        #expect(DiverLineContext.BarProgress(fraction: 0.49) == nil)
        #expect(DiverLineContext.BarProgress(fraction: 0.5) == .pastHalfway)
        #expect(DiverLineContext.BarProgress(fraction: 0.79) == .pastHalfway)
        #expect(DiverLineContext.BarProgress(fraction: 0.8) == .nearlyDone)
        #expect(DiverLineContext.BarProgress(fraction: 0.99) == .nearlyDone)
        #expect(DiverLineContext.BarProgress(fraction: 1) == nil)
        #expect(DiverLineContext.BarProgress(fraction: -0.1) == nil)
    }

    @Test("the same history and seed give the same line")
    func deterministic() {
        let context = DiverLineContext(name: "Pip", weather: .sun, timeOfDay: .lunchtime, stageUpIsClose: true)
        let history = DiverLineHistory(storyPartsTold: 14, hellosAfterStory: 5, shown: ["Diver.Line.Joke.01"])
        for moment in [DiverMoment.hello, .goalMet, .stageUp, .completed, .tapped, .called] {
            let first = DiverLinePicker.pick(moment, context: context, history: history, today: Self.day(0), seed: 5)
            let second = DiverLinePicker.pick(moment, context: context, history: history, today: Self.day(0), seed: 5)
            #expect(first == second, "\(moment)")
        }
    }

    @Test("time-of-day buckets follow the hour")
    func timeOfDayBuckets() {
        #expect(DiverLineContext.TimeOfDay(hour: 6) == .earlyMorning)
        #expect(DiverLineContext.TimeOfDay(hour: 12) == .lunchtime)
        #expect(DiverLineContext.TimeOfDay(hour: 19) == .evening)
        #expect(DiverLineContext.TimeOfDay(hour: 23) == .lateNight)
        #expect(DiverLineContext.TimeOfDay(hour: 2) == .lateNight)
        #expect(DiverLineContext.TimeOfDay(hour: 10) == nil)
        #expect(DiverLineContext.TimeOfDay(hour: 16) == nil)
    }

    // MARK: The history

    @Test("the history round-trips through Codable")
    func historyRoundTrips() throws {
        var run = Run()
        for index in 0..<20 { _ = run.pick(index.isMultiple(of: 3) ? .hello : .tapped) }
        _ = run.pick(.goalMet)
        let data = try JSONEncoder().encode(run.history)
        #expect(try JSONDecoder().decode(DiverLineHistory.self, from: data) == run.history)
    }

    @Test("a stored history missing fields reads them as fresh")
    func historyDecodesMissingFields() throws {
        let decoded = try JSONDecoder().decode(DiverLineHistory.self, from: Data(#"{"storyPartsTold":3}"#.utf8))
        #expect(decoded == DiverLineHistory(storyPartsTold: 3))
    }
}
