import CreatureSimulation
import Foundation
import Models
import Progression

// MARK: - The week

/// The reader's last week of steps, as the showcase's plan reads it: each day's steps, and what
/// they add up to - the plan they set, and how soon that plan grows a companion (`StepPace`).
///
/// **Only a week with something honest to say.** A read with too few recorded days makes none, and
/// the showcase starts the plan from the tour's answers instead, as the tour's plan page does.
///
/// **Never reported.** Every number here is a HealthKit-derived measurement of the reader.
public struct PaywallWeek: Hashable, Sendable {

    /// The days read, oldest first: the seven before today.
    public let counts: [Int]
    /// The plan the days set, and what it means for the next companion.
    public let pace: StepPace

    public init(counts: [Int], pace: StepPace) {
        self.counts = counts
        self.pace = pace
    }

    /// The week `dailyCounts` makes, projected onto a tank of `stepsBudget` steps, or `nil` when
    /// there is nothing honest to say.
    public init?(dailyCounts: [DayCount], stepsBudget: Int) {
        guard let pace = StepPace(dailyCounts: dailyCounts, stepsBudget: stepsBudget) else { return nil }
        self.init(counts: dailyCounts.suffix(StepPace.windowDays).map(\.count), pace: pace)
    }
}

// MARK: - The obstacles

/// What the showcase's sentences answer from the tour's answers: the reader's biggest obstacle
/// to walking, and whether forgetting is among their reasons. Multi-select answers carry no
/// rank, so the first is picked in a fixed order, the most specific current barriers first:
/// weather, busy days, where to start, forgetting (an obstacle, or why another app stopped
/// working), scrolling, effort (why another app stopped working).
///
/// It ordered five story cards on the walk page until the walk page was folded into the
/// showcase (2026-11-14); the sentences keep only the obstacle.
struct WalkObstacles: Equatable {
    enum Obstacle: Hashable {
        case weather, busy, start, forgetting, scrolling, effort, other
    }

    let first: Obstacle
    let forgets: Bool

    init(
        obstacles: Set<OnboardingProfile.Obstacle>,
        prior: Set<OnboardingProfile.OtherAppsReason>
    ) {
        forgets = obstacles.contains(.forget) || prior.contains(.forgot)
        first = if obstacles.contains(.weather) { .weather }
        else if obstacles.contains(.busy) { .busy }
        else if obstacles.contains(.start) { .start }
        else if forgets { .forgetting }
        else if obstacles.contains(.scrolling) { .scrolling }
        else if prior.contains(.effort) { .effort }
        else { .other }
    }
}

// MARK: - The captions

/// The one sentence a scene of the showcase says over its picture: what the moment playing means
/// for the reader, as a narrated reel would say it, with their own numbers and companion in it.
/// Beats that share a sentence make one scene (`PaywallShowcaseScene`).
///
/// - `teaser` over the opening: the companion grown, the payoff before the story.
/// - `growsWithSteps` over Day 1 and the first walk, worded for the reader's
///   biggest obstacle where it has words of its own (`Lead`).
/// - `dailyGoal` over the zoom into today's ring: the goal their week, or their answers, set.
/// - `planTarget` over the tank days later: where the plan rises to, and by when.
/// - `sky` over the push into the tank's sunny sky, for a reader whose obstacle is the weather.
/// - `homeScreen` over the widgets, `wrist` over the watch.
/// - `reminder` over the reminder landing, worded for forgetting where that is the reader's.
/// - `outcome` last, the reader's plan drawn as a line: where they will be, and what for -
///   the goal they ticked on the tour. The grown creature lands at its end, comes out of it,
///   wiggles and fades into the free trial's offer.
///
/// A `grownUp` scene before the end, the tank turning into its completed screen where the
/// creature grew and spun (`grown_up`), was cut on 2026-11-14: the opening plays that same
/// celebration, and the video showed it twice.
///
/// It replaced a card of three lines per beat (2026-11-14), which was too much to read while
/// the picture moved; one large sentence across the top is read at a glance.
enum PaywallShowcaseCaption: Hashable {
    /// The opening: "This is {name}, all grown up."
    case teaser
    case growsWithSteps(Lead)
    case dailyGoal
    case planTarget
    case sky
    case homeScreen
    case wrist
    /// `forgetting` is whether forgetting is one of the reader's reasons, which the line answers.
    case reminder(forgetting: Bool)
    /// The end: the reader's outcome, from today's goal to the plan's, for the goal they ticked.
    /// Never drawn: the picture says it without words (`showsWords`). VoiceOver reads it.
    case outcome

    /// Whether the scene draws its sentence over its picture. The end does not: its picture -
    /// the plan's line, the creature riding it and growing, the numbers counting up - is clear
    /// without reading, and takes the whole stage.
    var showsWords: Bool { self != .outcome }

    /// The scene's id on `paywall_showcase_scene_viewed`. Frozen once shipped: the obstacle's
    /// wording of the first sentence and the reminder's are one scene each. `grown_up`, the
    /// completed-screen scene cut on 2026-11-14, is retired and never reused.
    var analyticsID: String {
        switch self {
        case .teaser:         "teaser"
        case .growsWithSteps: "grows_with_steps"
        case .dailyGoal:      "daily_goal"
        case .planTarget:     "plan_target"
        case .sky:            "sky"
        case .homeScreen:     "home_screen"
        case .wrist:          "wrist"
        case .reminder:       "reminder"
        case .outcome:        "outcome"
        }
    }

    /// How the first line is worded: for the reader's obstacle where it has a wording of its
    /// own, and plainly otherwise. The weather and forgetting have whole beats of their own.
    enum Lead: Hashable {
        case plain, busy, start, scrolling, effort
    }

    static func caption(for beat: PaywallShowcaseBeat, obstacles: WalkObstacles) -> Self {
        switch beat {
        case .offstage, .teaser, .teaserArriving, .teaserGrown:
            return .teaser
        case .arrive, .walk:
            let lead: Lead = switch obstacles.first {
            case .busy: .busy
            case .start: .start
            case .scrolling: .scrolling
            case .effort: .effort
            default: .plain
            }
            return .growsWithSteps(lead)
        case .zoomGoal:
            return .dailyGoal
        case .daysLater:
            return .planTarget
        case .zoomSky:
            return .sky
        case .zoomWidget, .widgetLarge, .widgetExtraLarge:
            return .homeScreen
        case .watch:
            return .wrist
        case .reminder:
            return .reminder(forgetting: obstacles.forgets)
        case .outcome, .release, .wiggle, .offer:
            return .outcome
        }
    }
}

// MARK: - The sounds

/// A beat of the showcase as it stands, whether its picture is in sight (not in the snapshot
/// suites, which do not play), and whether its reaction has started: the haptics and the sounds
/// follow this, so one on a scene's first beat plays as the cut lands on it, and a reaction's
/// with the reaction, which starts a moment into its beat (`PaywallShowcaseBeat.reactionDelay`).
struct PaywallShowcaseMoment: Hashable {
    let beat: PaywallShowcaseBeat
    let inSight: Bool
    let reacting: Bool
}

/// The showcase's sounds, the tank's own: the stage-up's flourish whenever the creature grows in
/// sight - its first stage-up on the first walk, and its last on the completed screen - and each
/// reaction's as the creature plays it: the bubbles on the tank days later, the spin after the
/// completed screen's rings settle (none under Reduce Motion, where no reaction plays). Played by
/// `PaywallFeature` through the app's sound-effect service, which keeps to the device's silent
/// switch.
public enum PaywallShowcaseSound: Hashable, Sendable {
    case stageUp
    case reaction(Reaction)
    /// The walk reminder landing on the phone, as a notification arrives.
    case notification
    /// The cut between scenes: the curtain of bubbles rising through the stage. None under
    /// Reduce Motion, where the cut is a cross-fade with no bubbles to hear.
    case bubbleCurtain

    /// The reaction sound the showcase plays as it goes from `old` to `new`, or `nil`: a
    /// reaction's as its reaction starts. The stage-up's is not here: the scene player sends it
    /// a moment ahead of its growth (`PaywallShowcaseBeat.stageUpSoundLead`).
    init?(from old: PaywallShowcaseMoment, to new: PaywallShowcaseMoment, reduceMotion: Bool) {
        guard new.reacting, !old.reacting, let reaction = new.beat.reaction(reduceMotion: reduceMotion) else {
            return nil
        }
        self = .reaction(reaction)
    }
}

// MARK: - The arrivals

/// A scene of the showcase starting, as `PaywallFeature` reports it
/// (`paywall_showcase_scene_viewed`): which scene, where it sits in the reader's run, which way
/// the reader moved, and what moved them.
public struct PaywallShowcaseSceneArrival: Equatable, Sendable {
    /// The scene's frozen analytics id (`PaywallShowcaseCaption.analyticsID`).
    public let scene: String
    /// Its 1-based place in this reader's run of scenes.
    public let position: Int
    public let direction: Direction
    public let trigger: Trigger

    /// Raw values are the analytics `direction` property, the guided flow's own words.
    public enum Direction: String, Sendable {
        case forward, back
    }

    /// Raw values are the analytics `trigger` property.
    public enum Trigger: String, Sendable {
        case autoplay, tap
    }

    public init(scene: String, position: Int, direction: Direction, trigger: Trigger) {
        self.scene = scene
        self.position = position
        self.direction = direction
        self.trigger = trigger
    }
}
