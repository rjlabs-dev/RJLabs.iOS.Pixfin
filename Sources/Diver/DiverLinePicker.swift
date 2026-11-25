import Foundation
import Models

/// When the diver speaks.
public enum DiverMoment: Hashable, Sendable {
    /// The first visit after a launch or a return from the background, after its progress
    /// update.
    case hello
    /// Today's walk goal is met.
    case goalMet
    /// The companion has grown into its next stage.
    case stageUp
    /// The companion is fully grown, for its graduation picture.
    case completed
    /// The reader tapped the diver.
    case tapped
    /// The reader called the diver in, or the tank came into view with the app already open.
    case called
}

/// A line the picker chose and the history to keep after it.
public struct DiverPick: Equatable, Sendable {
    public let line: DiverLine
    public let history: DiverLineHistory
}

/// Picks what the diver says. Pure: it reads no clock and no randomness of its own, so the
/// same moment, context, history, day and seed always give the same line.
///
/// - The hello tells the story one part per hello, in order, then draws from the greetings;
///   every third hello after the story is a reaction where the context has one: the weather,
///   the time of day, the companion's home or how far the bar has come.
/// - The goal, stage and completion moments draw from their own pools.
/// - Taps and calls draw a mix of jokes, the reactions, lines about the companion's species,
///   real facts about it, and a tease while the next stage is close, as many as the reader
///   asks for.
/// - A draw from several pools takes only from pools with lines still unused, so no line comes
///   back until every line those pools have for the moment has been said once: a pool of two
///   weather lines waits for the ninety jokes instead of taking turns with itself. A new round
///   never opens a pool with the line it last closed on.
public enum DiverLinePicker {

    /// The line for `moment` in `context`, given `history`. `seed` is the only source of
    /// chance, for choosing among the lines still unused.
    public static func pick(
        _ moment: DiverMoment,
        context: DiverLineContext,
        history: DiverLineHistory,
        seed: UInt64
    ) -> DiverPick {
        var history = history
        var random = SeededRandom(seed: seed)
        let line: DiverPooledLine
        switch moment {
        case .hello:
            line = hello(context: context, history: &history, random: &random)
        case .goalMet:
            line = draw(from: [.goalMet], context: context, history: &history, random: &random)
        case .stageUp:
            line = draw(from: [.stageUp], context: context, history: &history, random: &random)
        case .completed:
            line = draw(from: [.completed], context: context, history: &history, random: &random)
        case .tapped, .called:
            line = draw(from: tapPools(in: context), context: context, history: &history, random: &random)
        }
        return DiverPick(line: .pooled(line), history: history)
    }

    // MARK: The moments

    private static func hello(
        context: DiverLineContext,
        history: inout DiverLineHistory,
        random: inout SeededRandom
    ) -> DiverPooledLine {
        let story = DiverLineEntry.story
        let told = max(0, history.storyPartsTold)
        if told < story.count, let part = story[told].line(in: context) {
            history.storyPartsTold = told + 1
            return part
        }
        let after = history.hellosAfterStory
        history.hellosAfterStory = after + 1
        if after % 3 == 2 {
            let reactions = reactionPools(in: context)
            if !reactions.isEmpty {
                return draw(from: reactions, context: context, history: &history, random: &random)
            }
        }
        return draw(from: [.greeting], context: context, history: &history, random: &random)
    }

    // MARK: Pools

    /// The reactions `context` has lines for: its weather, its part of the day, the
    /// companion's home and how far the bar has come.
    private static func reactionPools(in context: DiverLineContext) -> [DiverLineEntry.Pool] {
        var pools: [DiverLineEntry.Pool] = []
        if let weather = context.weather { pools.append(.weather(weather)) }
        if let timeOfDay = context.timeOfDay { pools.append(.timeOfDay(timeOfDay)) }
        if let habitat = context.habitat { pools.append(.habitat(habitat)) }
        if let progress = context.barProgress { pools.append(.progress(progress)) }
        return pools
    }

    /// The pools a tap or call chooses among, weighted by repetition: mostly jokes, then the
    /// reactions, the species and its facts, and a tease while the next stage is close.
    private static func tapPools(in context: DiverLineContext) -> [DiverLineEntry.Pool] {
        var pools: [DiverLineEntry.Pool] = Array(repeating: .joke, count: 5)
        if let weather = context.weather { pools += Array(repeating: .weather(weather), count: 2) }
        if let timeOfDay = context.timeOfDay { pools.append(.timeOfDay(timeOfDay)) }
        if let habitat = context.habitat { pools.append(.habitat(habitat)) }
        if let species = context.speciesName, !species.isEmpty { pools.append(.species) }
        // Only a species with facts of its own, or the draw would come up empty.
        if let species = context.speciesID, DiverLineEntry.factSpecies.contains(species) { pools.append(.fact(species)) }
        if let progress = context.barProgress { pools.append(.progress(progress)) }
        if context.stageUpIsClose { pools += Array(repeating: .tease, count: 2) }
        return pools
    }

    /// A line from one of `pools` (repeated to weigh them), chosen by `random`, from a pool that
    /// still has lines unused in the current round. Once none has, every one of them starts a
    /// new round together.
    private static func draw(
        from pools: [DiverLineEntry.Pool],
        context: DiverLineContext,
        history: inout DiverLineHistory,
        random: inout SeededRandom
    ) -> DiverPooledLine {
        var eligible: [DiverLineEntry.Pool: [DiverPooledLine]] = [:]
        for pool in Set(pools) {
            eligible[pool] = DiverLineEntry.all.compactMap { entry in
                entry.pool == pool ? entry.line(in: context) : nil
            }
        }
        let speakable = pools.filter { !(eligible[$0] ?? []).isEmpty }
        // Every pool has lines that name nothing but the companion, so one is always eligible.
        guard !speakable.isEmpty else {
            return DiverPooledLine(key: DiverLineEntry.all[0].key, hero: .text(context.name))
        }
        func unused(_ pool: DiverLineEntry.Pool) -> [DiverPooledLine] {
            (eligible[pool] ?? []).filter { !history.shown.contains($0.key) }
        }
        var open = speakable.filter { !unused($0).isEmpty }
        if open.isEmpty {
            // A new round: every line these pools have comes back.
            for pool in Set(speakable) {
                history.shown.subtract((eligible[pool] ?? []).map(\.key))
            }
            open = speakable
        }
        let pool = open[Int(random.next() % UInt64(open.count))]
        var lines = unused(pool)
        // Never open a round with the line the pool last closed on.
        let fresh = lines.filter { $0.key != history.lastShown[pool.id] }
        if !fresh.isEmpty { lines = fresh }
        let line = lines[Int(random.next() % UInt64(lines.count))]
        history.shown.insert(line.key)
        history.lastShown[pool.id] = line.key
        return line
    }
}

/// SplitMix64: a small, fast generator whose sequence is fixed by its seed.
struct SeededRandom: RandomNumberGenerator {

    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
