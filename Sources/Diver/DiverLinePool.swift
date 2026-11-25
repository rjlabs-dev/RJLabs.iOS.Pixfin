import Foundation
import Models

// MARK: - The context

/// What the diver knows about the moment it speaks in, which decides the lines it may say and
/// fills their heroes. Every number in it comes from the app; a line that needs a value the
/// context does not have is never picked.
public struct DiverLineContext: Equatable, Sendable {

    /// The companion's name.
    public var name: String
    /// The display name of the companion's current growth stage, already localized, or `nil`
    /// where there is none to name.
    public var stageName: String?
    /// The weather where the reader is, or `nil` without a forecast.
    public var weather: Weather?
    /// The part of the day it is, or `nil` outside the four the diver reacts to.
    public var timeOfDay: TimeOfDay?
    /// Whether the companion's next stage is close; the caller decides how close is close.
    public var stageUpIsClose: Bool
    /// Today's steps, for the walk-goal lines that name them.
    public var stepsToday: Int?
    /// How many days the tank has run, for the completion line that names them.
    public var daysTogether: Int?
    /// The theme the companion lives in, for the lines about its home.
    public var habitat: SpeciesTheme?
    /// The display name of the companion's species, already localized, or `nil` where there
    /// is none to name.
    public var speciesName: String?
    /// The companion's species id, for the facts about it, or `nil` where there is none.
    public var speciesID: String?
    /// How far the steps bar is drawn on a running tank, where it is somewhere the diver has
    /// lines for.
    public var barProgress: BarProgress?

    public init(
        name: String,
        stageName: String? = nil,
        weather: Weather? = nil,
        timeOfDay: TimeOfDay? = nil,
        stageUpIsClose: Bool = false,
        stepsToday: Int? = nil,
        daysTogether: Int? = nil,
        habitat: SpeciesTheme? = nil,
        speciesName: String? = nil,
        speciesID: String? = nil,
        barProgress: BarProgress? = nil
    ) {
        self.name = name
        self.stageName = stageName
        self.weather = weather
        self.timeOfDay = timeOfDay
        self.stageUpIsClose = stageUpIsClose
        self.stepsToday = stepsToday
        self.daysTogether = daysTogether
        self.habitat = habitat
        self.speciesName = speciesName
        self.speciesID = speciesID
        self.barProgress = barProgress
    }

    /// The weather the diver has lines for.
    public enum Weather: String, CaseIterable, Sendable {
        case rain, sun, snow, wind, hot, cold, cloudy, night
    }

    /// The parts of the day the diver has lines for.
    public enum TimeOfDay: String, CaseIterable, Sendable {
        case earlyMorning, lunchtime, evening, lateNight

        /// The part of the day an hour (0 to 23) falls in, or `nil` for the hours between them:
        /// early morning 5 to 8, lunchtime 12 to 14, evening 18 to 22, late night 22 to 5.
        public init?(hour: Int) {
            switch hour {
            case 5..<8: self = .earlyMorning
            case 12..<14: self = .lunchtime
            case 18..<22: self = .evening
            case 22..<24, 0..<5: self = .lateNight
            default: return nil
            }
        }
    }

    /// The places along the steps bar the diver has lines for. Only honest ones: the start,
    /// past half, and the last fifth, never a count of what is left.
    public enum BarProgress: String, CaseIterable, Sendable {
        case justStarted, pastHalfway, nearlyDone

        /// Where `fraction` of the bar (0 to 1) falls, or `nil` between the places: just
        /// started under a tenth, past halfway from a half to four fifths, nearly done from
        /// there until full. A full bar is a completed tank, which has lines of its own.
        public init?(fraction: Double) {
            switch fraction {
            case 0..<0.1: self = .justStarted
            case 0.5..<0.8: self = .pastHalfway
            case 0.8..<1: self = .nearlyDone
            default: return nil
            }
        }
    }
}

// MARK: - A pooled line

/// A line from the tank visits' pool with its hero filled in, as the picker hands it over and
/// `DiverLine.pooled` draws it.
public struct DiverPooledLine: Hashable, Sendable {

    /// The line's frozen key, `Diver.Line.Joke.07`.
    let key: String
    /// The line's hero, or `nil` for a line without one.
    let hero: Hero?

    enum Hero: Hashable, Sendable {
        /// The companion's name, or the stage's display name: drawn as given.
        case text(String)
        /// A count, formatted in the line's locale.
        case number(Int)
    }

    /// The line in `locale`, its hero in the accent. A line with a hero is catalogued under its
    /// key and a `%@` for the hero, `Diver.Line.Story.01 %@`.
    func text(locale: Locale) -> AttributedString {
        guard let hero else {
            return DiverLine.localized(String.LocalizationValue(key), locale: locale)
        }
        let shown = switch hero {
        case let .text(text): text
        case let .number(number): number.formatted(.number.locale(locale))
        }
        var value = String.LocalizationValue.StringInterpolation(literalCapacity: key.count + 1, interpolationCount: 1)
        value.appendLiteral(key + " ")
        value.appendInterpolation(DiverLine.highlight(shown))
        return DiverLine.localized(String.LocalizationValue(stringInterpolation: value), locale: locale)
    }
}

// MARK: - The pool

/// One line in the pool: its frozen key, the pool it belongs to and the hero it names.
struct DiverLineEntry: Hashable, Sendable {

    let key: String
    let pool: Pool
    let hero: HeroKind

    init(_ key: String, _ pool: Pool, hero: HeroKind) {
        self.key = key
        self.pool = pool
        self.hero = hero
    }

    enum Pool: Hashable, Sendable {
        /// The hello story, told in order.
        case story
        /// Hellos once the story is over.
        case greeting
        case goalMet
        case stageUp
        case completed
        case joke
        case weather(DiverLineContext.Weather)
        case timeOfDay(DiverLineContext.TimeOfDay)
        /// About the companion's home, for its theme.
        case habitat(SpeciesTheme)
        /// About the companion's species, naming it.
        case species
        /// A real fact about one species, retold from its Encyclopedia entry, for the species
        /// id it is about.
        case fact(String)
        /// About how far the steps bar has come.
        case progress(DiverLineContext.BarProgress)
        case tease

        /// The name a pool's round is kept under in the history. The weather lines are one
        /// pool and the time-of-day lines another, whatever the condition.
        var id: String {
            switch self {
            case .story: "story"
            case .greeting: "greeting"
            case .goalMet: "goalMet"
            case .stageUp: "stageUp"
            case .completed: "completed"
            case .joke: "joke"
            case .weather: "weather"
            case .timeOfDay: "timeOfDay"
            case .habitat: "habitat"
            case .species: "species"
            case .fact: "fact"
            case .progress: "progress"
            case .tease: "tease"
            }
        }
    }

    enum HeroKind: Hashable, Sendable {
        case none, name, stage, steps, days, species
    }

    /// The line with its hero from `context`, or `nil` where the context lacks what the line
    /// names or the moment it reacts to.
    func line(in context: DiverLineContext) -> DiverPooledLine? {
        switch pool {
        case let .weather(weather) where weather != context.weather: return nil
        case let .timeOfDay(timeOfDay) where timeOfDay != context.timeOfDay: return nil
        case let .habitat(habitat) where habitat != context.habitat: return nil
        case let .progress(progress) where progress != context.barProgress: return nil
        case let .fact(species) where species != context.speciesID: return nil
        default: break
        }
        let hero: DiverPooledLine.Hero?
        switch self.hero {
        case .none:
            hero = nil
        case .name:
            hero = .text(context.name)
        case .stage:
            guard let stage = context.stageName, !stage.isEmpty else { return nil }
            hero = .text(stage)
        case .steps:
            guard let steps = context.stepsToday, steps > 0 else { return nil }
            hero = .number(steps)
        case .days:
            guard let days = context.daysTogether, days > 0 else { return nil }
            hero = .number(days)
        case .species:
            guard let species = context.speciesName, !species.isEmpty else { return nil }
            hero = .text(species)
        }
        return DiverPooledLine(key: key, hero: hero)
    }
}

extension DiverLineEntry {

    /// Every line, in catalog order. **Keys are frozen once shipped**: the history stores them,
    /// so a line may be added or retired but never renumbered. The English is in the Diver
    /// catalog.
    static let all: [DiverLineEntry] = [
        DiverLineEntry("Diver.Line.Story.01", .story, hero: .name),
        DiverLineEntry("Diver.Line.Story.02", .story, hero: .name),
        DiverLineEntry("Diver.Line.Story.03", .story, hero: .name),
        DiverLineEntry("Diver.Line.Story.04", .story, hero: .name),
        DiverLineEntry("Diver.Line.Story.05", .story, hero: .name),
        DiverLineEntry("Diver.Line.Story.06", .story, hero: .name),
        DiverLineEntry("Diver.Line.Story.07", .story, hero: .name),
        DiverLineEntry("Diver.Line.Story.08", .story, hero: .name),
        DiverLineEntry("Diver.Line.Story.09", .story, hero: .name),
        DiverLineEntry("Diver.Line.Story.10", .story, hero: .name),
        DiverLineEntry("Diver.Line.Story.11", .story, hero: .name),
        DiverLineEntry("Diver.Line.Story.12", .story, hero: .name),
        DiverLineEntry("Diver.Line.Story.13", .story, hero: .name),
        DiverLineEntry("Diver.Line.Story.14", .story, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.01", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.02", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.03", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.04", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.05", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.06", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.07", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.08", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.09", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.10", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.11", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.12", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.13", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.14", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.15", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.16", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.17", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.18", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.19", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.20", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.21", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.22", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.23", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.24", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.25", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.26", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.27", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.28", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.29", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.Greeting.30", .greeting, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.01", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.02", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.03", .goalMet, hero: .steps),
        DiverLineEntry("Diver.Line.GoalMet.04", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.05", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.06", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.07", .goalMet, hero: .steps),
        DiverLineEntry("Diver.Line.GoalMet.08", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.09", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.10", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.11", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.12", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.13", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.14", .goalMet, hero: .steps),
        DiverLineEntry("Diver.Line.GoalMet.15", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.16", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.17", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.18", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.19", .goalMet, hero: .name),
        DiverLineEntry("Diver.Line.GoalMet.20", .goalMet, hero: .steps),
        DiverLineEntry("Diver.Line.StageUp.01", .stageUp, hero: .name),
        DiverLineEntry("Diver.Line.StageUp.02", .stageUp, hero: .stage),
        DiverLineEntry("Diver.Line.StageUp.03", .stageUp, hero: .name),
        DiverLineEntry("Diver.Line.StageUp.04", .stageUp, hero: .stage),
        DiverLineEntry("Diver.Line.StageUp.05", .stageUp, hero: .name),
        DiverLineEntry("Diver.Line.StageUp.06", .stageUp, hero: .stage),
        DiverLineEntry("Diver.Line.StageUp.07", .stageUp, hero: .name),
        DiverLineEntry("Diver.Line.StageUp.08", .stageUp, hero: .name),
        DiverLineEntry("Diver.Line.StageUp.09", .stageUp, hero: .stage),
        DiverLineEntry("Diver.Line.StageUp.10", .stageUp, hero: .name),
        DiverLineEntry("Diver.Line.StageUp.11", .stageUp, hero: .name),
        DiverLineEntry("Diver.Line.StageUp.12", .stageUp, hero: .stage),
        DiverLineEntry("Diver.Line.StageUp.13", .stageUp, hero: .name),
        DiverLineEntry("Diver.Line.StageUp.14", .stageUp, hero: .stage),
        DiverLineEntry("Diver.Line.StageUp.15", .stageUp, hero: .name),
        DiverLineEntry("Diver.Line.StageUp.16", .stageUp, hero: .stage),
        DiverLineEntry("Diver.Line.StageUp.17", .stageUp, hero: .name),
        DiverLineEntry("Diver.Line.StageUp.18", .stageUp, hero: .name),
        DiverLineEntry("Diver.Line.Completed.01", .completed, hero: .name),
        DiverLineEntry("Diver.Line.Completed.02", .completed, hero: .name),
        DiverLineEntry("Diver.Line.Completed.03", .completed, hero: .days),
        DiverLineEntry("Diver.Line.Completed.04", .completed, hero: .name),
        DiverLineEntry("Diver.Line.Completed.05", .completed, hero: .name),
        DiverLineEntry("Diver.Line.Completed.06", .completed, hero: .name),
        DiverLineEntry("Diver.Line.Joke.01", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.02", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.03", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.04", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.05", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.06", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.07", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.08", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.09", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.10", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.11", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.12", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.13", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.14", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.15", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.16", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.17", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.18", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.19", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.20", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.21", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.22", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.23", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.24", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.25", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.26", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.27", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.28", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.29", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.30", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.31", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.32", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.33", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.34", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.35", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.36", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.37", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.38", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.39", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.40", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.41", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.42", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.43", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.44", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.45", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.46", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.47", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.48", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.49", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.50", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.51", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.52", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.53", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.54", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.55", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.56", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.57", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.58", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.59", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.60", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.61", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.62", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.63", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.64", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.65", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.66", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.67", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.68", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.69", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.70", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.71", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.72", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.73", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.74", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.75", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.76", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.77", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.78", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.79", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.80", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.81", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.82", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.83", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.84", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.85", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.86", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.87", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.88", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.89", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Joke.90", .joke, hero: .none),
        DiverLineEntry("Diver.Line.Weather.Rain.01", .weather(.rain), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Rain.02", .weather(.rain), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Rain.03", .weather(.rain), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Rain.04", .weather(.rain), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Sun.01", .weather(.sun), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Sun.02", .weather(.sun), hero: .none),
        DiverLineEntry("Diver.Line.Weather.Sun.03", .weather(.sun), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Sun.04", .weather(.sun), hero: .none),
        DiverLineEntry("Diver.Line.Weather.Snow.01", .weather(.snow), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Snow.02", .weather(.snow), hero: .none),
        DiverLineEntry("Diver.Line.Weather.Snow.03", .weather(.snow), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Snow.04", .weather(.snow), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Wind.01", .weather(.wind), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Wind.02", .weather(.wind), hero: .none),
        DiverLineEntry("Diver.Line.Weather.Wind.03", .weather(.wind), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Wind.04", .weather(.wind), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Hot.01", .weather(.hot), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Hot.02", .weather(.hot), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Hot.03", .weather(.hot), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Hot.04", .weather(.hot), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Cold.01", .weather(.cold), hero: .none),
        DiverLineEntry("Diver.Line.Weather.Cold.02", .weather(.cold), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Cold.03", .weather(.cold), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Cold.04", .weather(.cold), hero: .none),
        DiverLineEntry("Diver.Line.Weather.Cloudy.01", .weather(.cloudy), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Cloudy.02", .weather(.cloudy), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Cloudy.03", .weather(.cloudy), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Cloudy.04", .weather(.cloudy), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Night.01", .weather(.night), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Night.02", .weather(.night), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Night.03", .weather(.night), hero: .name),
        DiverLineEntry("Diver.Line.Weather.Night.04", .weather(.night), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.EarlyMorning.01", .timeOfDay(.earlyMorning), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.EarlyMorning.02", .timeOfDay(.earlyMorning), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.EarlyMorning.03", .timeOfDay(.earlyMorning), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.EarlyMorning.04", .timeOfDay(.earlyMorning), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.EarlyMorning.05", .timeOfDay(.earlyMorning), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.Lunchtime.01", .timeOfDay(.lunchtime), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.Lunchtime.02", .timeOfDay(.lunchtime), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.Lunchtime.03", .timeOfDay(.lunchtime), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.Lunchtime.04", .timeOfDay(.lunchtime), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.Lunchtime.05", .timeOfDay(.lunchtime), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.Evening.01", .timeOfDay(.evening), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.Evening.02", .timeOfDay(.evening), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.Evening.03", .timeOfDay(.evening), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.Evening.04", .timeOfDay(.evening), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.Evening.05", .timeOfDay(.evening), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.LateNight.01", .timeOfDay(.lateNight), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.LateNight.02", .timeOfDay(.lateNight), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.LateNight.03", .timeOfDay(.lateNight), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.LateNight.04", .timeOfDay(.lateNight), hero: .name),
        DiverLineEntry("Diver.Line.TimeOfDay.LateNight.05", .timeOfDay(.lateNight), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Freshwater.01", .habitat(.freshwater), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Freshwater.02", .habitat(.freshwater), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Freshwater.03", .habitat(.freshwater), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Freshwater.04", .habitat(.freshwater), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Freshwater.05", .habitat(.freshwater), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Amazon.01", .habitat(.amazon), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Amazon.02", .habitat(.amazon), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Amazon.03", .habitat(.amazon), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Amazon.04", .habitat(.amazon), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Amazon.05", .habitat(.amazon), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.TropicalReef.01", .habitat(.tropicalReef), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.TropicalReef.02", .habitat(.tropicalReef), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.TropicalReef.03", .habitat(.tropicalReef), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.TropicalReef.04", .habitat(.tropicalReef), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.TropicalReef.05", .habitat(.tropicalReef), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Satoyama.01", .habitat(.satoyama), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Satoyama.02", .habitat(.satoyama), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Satoyama.03", .habitat(.satoyama), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Satoyama.04", .habitat(.satoyama), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.Satoyama.05", .habitat(.satoyama), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.DeepSea.01", .habitat(.deepSea), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.DeepSea.02", .habitat(.deepSea), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.DeepSea.03", .habitat(.deepSea), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.DeepSea.04", .habitat(.deepSea), hero: .name),
        DiverLineEntry("Diver.Line.Habitat.DeepSea.05", .habitat(.deepSea), hero: .name),
        DiverLineEntry("Diver.Line.Species.01", .species, hero: .species),
        DiverLineEntry("Diver.Line.Species.02", .species, hero: .species),
        DiverLineEntry("Diver.Line.Species.03", .species, hero: .species),
        DiverLineEntry("Diver.Line.Species.04", .species, hero: .species),
        DiverLineEntry("Diver.Line.Species.05", .species, hero: .species),
        DiverLineEntry("Diver.Line.Species.06", .species, hero: .species),
        DiverLineEntry("Diver.Line.Species.07", .species, hero: .species),
        DiverLineEntry("Diver.Line.Species.08", .species, hero: .species),
        DiverLineEntry("Diver.Line.Species.09", .species, hero: .species),
        DiverLineEntry("Diver.Line.Species.10", .species, hero: .species),
        DiverLineEntry("Diver.Line.Species.11", .species, hero: .species),
        DiverLineEntry("Diver.Line.Species.12", .species, hero: .species),
        DiverLineEntry("Diver.Line.Fact.goldfish.01", .fact("goldfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.goldfish.02", .fact("goldfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.goldfish.03", .fact("goldfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.betta.01", .fact("betta"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.betta.02", .fact("betta"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.betta.03", .fact("betta"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.guppy.01", .fact("guppy"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.guppy.02", .fact("guppy"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.guppy.03", .fact("guppy"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.clownfish.01", .fact("clownfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.clownfish.02", .fact("clownfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.clownfish.03", .fact("clownfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.blue-tang.01", .fact("blue-tang"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.blue-tang.02", .fact("blue-tang"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.blue-tang.03", .fact("blue-tang"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.seahorse.01", .fact("seahorse"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.seahorse.02", .fact("seahorse"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.seahorse.03", .fact("seahorse"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.octopus.01", .fact("octopus"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.octopus.02", .fact("octopus"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.octopus.03", .fact("octopus"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.snowflake-moray.01", .fact("snowflake-moray"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.snowflake-moray.02", .fact("snowflake-moray"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.snowflake-moray.03", .fact("snowflake-moray"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.mantis-shrimp.01", .fact("mantis-shrimp"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.mantis-shrimp.02", .fact("mantis-shrimp"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.mantis-shrimp.03", .fact("mantis-shrimp"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.blacktip-reef-shark.01", .fact("blacktip-reef-shark"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.blacktip-reef-shark.02", .fact("blacktip-reef-shark"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.blacktip-reef-shark.03", .fact("blacktip-reef-shark"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.anglerfish.01", .fact("anglerfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.anglerfish.02", .fact("anglerfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.anglerfish.03", .fact("anglerfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.viperfish.01", .fact("viperfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.viperfish.02", .fact("viperfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.viperfish.03", .fact("viperfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.gulper-eel.01", .fact("gulper-eel"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.gulper-eel.02", .fact("gulper-eel"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.gulper-eel.03", .fact("gulper-eel"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.jellyfish.01", .fact("jellyfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.jellyfish.02", .fact("jellyfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.jellyfish.03", .fact("jellyfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.giant-squid.01", .fact("giant-squid"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.giant-squid.02", .fact("giant-squid"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.giant-squid.03", .fact("giant-squid"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.sea-pig.01", .fact("sea-pig"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.sea-pig.02", .fact("sea-pig"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.sea-pig.03", .fact("sea-pig"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.blobfish.01", .fact("blobfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.blobfish.02", .fact("blobfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.blobfish.03", .fact("blobfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.freshwater-crab.01", .fact("freshwater-crab"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.freshwater-crab.02", .fact("freshwater-crab"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.freshwater-crab.03", .fact("freshwater-crab"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.medaka.01", .fact("medaka"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.medaka.02", .fact("medaka"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.medaka.03", .fact("medaka"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.japanese-pond-turtle.01", .fact("japanese-pond-turtle"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.japanese-pond-turtle.02", .fact("japanese-pond-turtle"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.japanese-pond-turtle.03", .fact("japanese-pond-turtle"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.rosy-bitterling.01", .fact("rosy-bitterling"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.rosy-bitterling.02", .fact("rosy-bitterling"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.rosy-bitterling.03", .fact("rosy-bitterling"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.koi.01", .fact("koi"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.koi.02", .fact("koi"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.koi.03", .fact("koi"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.genji-firefly.01", .fact("genji-firefly"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.genji-firefly.02", .fact("genji-firefly"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.genji-firefly.03", .fact("genji-firefly"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.giant-salamander.01", .fact("giant-salamander"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.giant-salamander.02", .fact("giant-salamander"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.giant-salamander.03", .fact("giant-salamander"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.angelfish.01", .fact("angelfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.angelfish.02", .fact("angelfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.angelfish.03", .fact("angelfish"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.river-stingray.01", .fact("river-stingray"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.river-stingray.02", .fact("river-stingray"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.river-stingray.03", .fact("river-stingray"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.river-dolphin.01", .fact("river-dolphin"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.river-dolphin.02", .fact("river-dolphin"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.river-dolphin.03", .fact("river-dolphin"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.piranha.01", .fact("piranha"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.piranha.02", .fact("piranha"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.piranha.03", .fact("piranha"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.electric-eel.01", .fact("electric-eel"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.electric-eel.02", .fact("electric-eel"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.electric-eel.03", .fact("electric-eel"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.silver-arowana.01", .fact("silver-arowana"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.silver-arowana.02", .fact("silver-arowana"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.silver-arowana.03", .fact("silver-arowana"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.arapaima.01", .fact("arapaima"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.arapaima.02", .fact("arapaima"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.arapaima.03", .fact("arapaima"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.poison-frog.01", .fact("poison-frog"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.poison-frog.02", .fact("poison-frog"), hero: .name),
        DiverLineEntry("Diver.Line.Fact.poison-frog.03", .fact("poison-frog"), hero: .name),
        DiverLineEntry("Diver.Line.Progress.JustStarted.01", .progress(.justStarted), hero: .name),
        DiverLineEntry("Diver.Line.Progress.JustStarted.02", .progress(.justStarted), hero: .name),
        DiverLineEntry("Diver.Line.Progress.JustStarted.03", .progress(.justStarted), hero: .name),
        DiverLineEntry("Diver.Line.Progress.JustStarted.04", .progress(.justStarted), hero: .name),
        DiverLineEntry("Diver.Line.Progress.JustStarted.05", .progress(.justStarted), hero: .name),
        DiverLineEntry("Diver.Line.Progress.PastHalfway.01", .progress(.pastHalfway), hero: .name),
        DiverLineEntry("Diver.Line.Progress.PastHalfway.02", .progress(.pastHalfway), hero: .name),
        DiverLineEntry("Diver.Line.Progress.PastHalfway.03", .progress(.pastHalfway), hero: .name),
        DiverLineEntry("Diver.Line.Progress.PastHalfway.04", .progress(.pastHalfway), hero: .name),
        DiverLineEntry("Diver.Line.Progress.PastHalfway.05", .progress(.pastHalfway), hero: .name),
        DiverLineEntry("Diver.Line.Progress.NearlyDone.01", .progress(.nearlyDone), hero: .name),
        DiverLineEntry("Diver.Line.Progress.NearlyDone.02", .progress(.nearlyDone), hero: .name),
        DiverLineEntry("Diver.Line.Progress.NearlyDone.03", .progress(.nearlyDone), hero: .name),
        DiverLineEntry("Diver.Line.Progress.NearlyDone.04", .progress(.nearlyDone), hero: .name),
        DiverLineEntry("Diver.Line.Progress.NearlyDone.05", .progress(.nearlyDone), hero: .name),
        DiverLineEntry("Diver.Line.Tease.01", .tease, hero: .name),
        DiverLineEntry("Diver.Line.Tease.02", .tease, hero: .name),
        DiverLineEntry("Diver.Line.Tease.03", .tease, hero: .name),
        DiverLineEntry("Diver.Line.Tease.04", .tease, hero: .name),
        DiverLineEntry("Diver.Line.Tease.05", .tease, hero: .name),
        DiverLineEntry("Diver.Line.Tease.06", .tease, hero: .name),
        DiverLineEntry("Diver.Line.Tease.07", .tease, hero: .name),
        DiverLineEntry("Diver.Line.Tease.08", .tease, hero: .name),
        DiverLineEntry("Diver.Line.Tease.09", .tease, hero: .name),
        DiverLineEntry("Diver.Line.Tease.10", .tease, hero: .name),
        DiverLineEntry("Diver.Line.Tease.11", .tease, hero: .name),
        DiverLineEntry("Diver.Line.Tease.12", .tease, hero: .name),
    ]

    /// The hello story's parts, in the order they are told.
    static let story = all.filter { $0.pool == .story }

    /// The species the diver knows facts about, by id.
    static let factSpecies: Set<String> = Set(all.compactMap { entry -> String? in
        guard case let .fact(species) = entry.pool else { return nil }
        return species
    })
}
