import CoreGraphics
import Foundation
import Models
import Progression
import Sharing
import Testing

@testable import Paywall

/// The walk page's rules that are not drawing: the week it reads, the goal it starts from without
/// one, whether it may say the plan came from the reader's answers, and how large an iPad draws it.
///
/// Every expected size is a typed `CGFloat` local: `#expect` type-checks its two sides apart, so a
/// bare integer literal beside a `CGFloat` compares false however equal the two are.
@MainActor
struct PaywallWalkPageTests {

    init() {
        // Without a week the plan starts from the tour's answers, which are persisted, so they
        // are cleared for each test.
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0 = OnboardingProfile() }
    }

    /// Six recorded days averaging 4,300 and one with nothing on it.
    private static let ordinaryCounts = [4_200, 4_400, 0, 4_300, 4_250, 4_350, 4_300]

    private static func isClose(_ value: CGFloat, _ expected: CGFloat) -> Bool {
        abs(value - expected) < 0.001
    }

    // MARK: The week

    @Test("a week keeps its days, the empty one included, and the pace they set")
    func weekKeepsItsDays() throws {
        let week = try #require(PaywallWeek(dailyCounts: stepWeek(Self.ordinaryCounts), stepsBudget: 40_000))
        #expect(week.counts == Self.ordinaryCounts)
        // A first tank's 40,000 steps at the 4,800 a day that 4,300 plans.
        #expect(week.pace == StepPace(dailyAverage: 4_300, daysToGrowUp: 8))
    }

    @Test("too few days make no week")
    func tooFewDaysMakeNoWeek() {
        #expect(PaywallWeek(dailyCounts: stepWeek([0, 0, 0, 0, 0, 6_000, 7_000]), stepsBudget: 40_000) == nil)
        #expect(PaywallWeek(dailyCounts: [], stepsBudget: 40_000) == nil)
    }

    // MARK: The starting goal

    /// Read when the paywall is presented, from how active the reader said their days are. Not
    /// parameterized: the answers are persisted, and the cases of one parameterized test share them.
    @Test("without a week the plan starts from the tour's activity answer, or 5,000 unasked")
    func starterGoalReadsTheTour() {
        #expect(PaywallFeature.State(entryPoint: .launchGate, presentation: .guided).starterGoal == 5_000)

        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0.activity = .sitting }
        #expect(PaywallFeature.State(entryPoint: .launchGate, presentation: .guided).starterGoal == 3_500)

        $profile.withLock { $0.activity = .very }
        #expect(PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided).starterGoal == 10_000)
    }

    // MARK: Based on your answers

    /// Every guided paywall draws this page, including for a reader the tour never asked.
    @Test("the page only claims to be based on answers the reader gave")
    func basedOnAnswersNeedsAnswers() {
        #expect(!PaywallWalkPage.isBasedOnAnswers(OnboardingProfile()))
        #expect(PaywallWalkPage.isBasedOnAnswers(OnboardingProfile(activity: .sitting)))
        #expect(PaywallWalkPage.isBasedOnAnswers(OnboardingProfile(obstacles: [.weather])))
    }

    // MARK: Drawn larger on an iPad

    @Test("every phone draws the page at its own size, however tall")
    func phonesDrawThePageAtItsOwnSize() {
        let own: CGFloat = 1
        let phones: [(width: CGFloat, room: CGFloat)] = [(375, 652), (402, 702), (440, 784), (375, 535)]
        for phone in phones {
            #expect(Self.isClose(PaywallWalkPage.pageScale(width: phone.width, room: phone.room, textGrowth: 1), own))
        }
    }

    @Test("an iPad draws it as large as its width and height allow, up to half as large again")
    func iPadsDrawThePageLarger() {
        let most: CGFloat = 1.5
        #expect(Self.isClose(PaywallWalkPage.pageScale(width: 1032, room: 1240, textGrowth: 1), most))

        // On its side a 13-inch iPad's height decides.
        let byHeight: CGFloat = 898.0 / 780.0
        #expect(Self.isClose(PaywallWalkPage.pageScale(width: 1376, room: 898, textGrowth: 1), byHeight))
    }

    @Test("at the larger accessibility sizes the page does not grow")
    func accessibilitySizesDoNotGrowThePage() {
        // The third accessibility size sets body text at 40 pt.
        let own: CGFloat = 1
        #expect(Self.isClose(PaywallWalkPage.pageScale(width: 1032, room: 1240, textGrowth: 40.0 / 17.0), own))
    }

    // MARK: The languages

    /// The walk page's words are English keys, so a string nobody translated still draws, in
    /// English, inside a German or Japanese paywall. Every language's table has to hold every key
    /// English has, the regional ones included, since iOS does not fall back from them key by key.
    @Test("every paywall string is in every shipped language")
    func everyStringIsTranslated() throws {
        func table(_ localization: String) -> [String: Any]? {
            guard let path = Bundle.module.path(
                forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: localization
            ) else { return nil }
            return NSDictionary(contentsOfFile: path) as? [String: Any]
        }
        let english = try #require(table("en"))
        for localization in ["de", "es", "fr", "fr-CA", "it", "ja", "pt", "zh-Hans", "zh-Hant", "en-GB", "en-AU", "en-CA", "en-NZ"] {
            let keys = try #require(table(localization), "\(localization) has no table").keys
            let missing = Set(english.keys).subtracting(keys)
            #expect(missing.isEmpty, "\(localization) is missing \(missing.sorted())")
        }
    }

    // MARK: The weather card's forecast

    private static func forecast(fetchedAt: Date) -> TankForecast {
        TankForecast(
            fetchedAt: fetchedAt,
            condition: .clear,
            temperature: .init(value: 15, unit: .celsius),
            sunrise: nil,
            sunset: nil,
            isDaylight: true,
            hours: [],
            attribution: .init(legalURL: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!)
        )
    }

    /// The card drops a stale forecast's window, so a page left open would otherwise fall back
    /// for good: before this, a paywall open past midnight lost its "Find your window" panel.
    @Test("the page fetches again when its forecast goes stale, at half an hour or at midnight")
    func forecastRefetchesWhenStale() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Vilnius"))
        let noon = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 7, hour: 12)))
        let halfHour: TimeInterval = 30 * 60
        #expect(PaywallWalkPage.forecastRefreshDelay(after: Self.forecast(fetchedAt: noon), now: noon, calendar: calendar) == halfHour)

        // Fetched at 23:50, it goes stale at midnight, ten minutes on.
        let late = noon.addingTimeInterval(11 * 3600 + 50 * 60)
        let tenMinutes: TimeInterval = 10 * 60
        #expect(PaywallWalkPage.forecastRefreshDelay(after: Self.forecast(fetchedAt: late), now: late, calendar: calendar) == tenMinutes)

        // A fetch that brought nothing back is tried again in five minutes.
        let fiveMinutes: TimeInterval = 5 * 60
        #expect(PaywallWalkPage.forecastRefreshDelay(after: nil, now: noon, calendar: calendar) == fiveMinutes)
    }

    /// The panel used to print full dates ("07/11/2026, 22:00 – 08/11/2026, 22:00").
    @Test("the dry window reads as times, with weekdays only when it runs into tomorrow")
    func windowReadsAsTimes() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Vilnius"))
        let locale = Locale(identifier: "en_GB")
        func at(_ day: Int, _ hour: Int) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour)))
        }

        let evening = PaywallWalkPage.windowText(DateInterval(start: try at(7, 18), end: try at(7, 21)), calendar: calendar, locale: locale)
        #expect(evening.contains("18:00") && evening.contains("21:00"))
        #expect(!evening.contains("2026") && !evening.contains("Sat"))

        let toMidnight = PaywallWalkPage.windowText(DateInterval(start: try at(7, 22), end: try at(8, 0)), calendar: calendar, locale: locale)
        #expect(toMidnight == "22:00 – 00:00")

        let overnight = PaywallWalkPage.windowText(DateInterval(start: try at(7, 22), end: try at(8, 6)), calendar: calendar, locale: locale)
        #expect(overnight.contains("Sat") && overnight.contains("Sun"))
        #expect(overnight.contains("22:00") && overnight.contains("06:00"))
        #expect(!overnight.contains("2026") && !overnight.contains("/"))
    }

    // MARK: The goals

    @Test("without goals the evidence cards keep their order and name no goal")
    func noGoalsKeepTheOrder() {
        let stories = WalkStories(obstacles: [.weather], prior: [])
        #expect(stories.cards == [.weather, .growth([]), .mind, .longevity, .outdoors])
        #expect(WalkStories.evidence.allSatisfy { stories.goal(answering: $0) == nil })
    }

    @Test("a card answering a ticked goal moves ahead and names it")
    func goalsOrderTheCards() {
        let outside = WalkStories(obstacles: [.weather], prior: [], goals: [.outside])
        #expect(outside.cards == [.weather, .growth([]), .outdoors, .mind, .longevity])
        #expect(outside.goal(answering: .outdoors) == .outside)
        #expect(outside.goal(answering: .mind) == nil)

        let habitAndFitness = WalkStories(obstacles: [.weather], prior: [], goals: [.habit, .fitness])
        // Get fitter comes before a daily habit on the goal page, so its card leads.
        #expect(habitAndFitness.cards == [.weather, .growth([]), .outdoors, .longevity, .mind])
    }

    @Test("with every goal ticked each card names the first goal it answers")
    func everyGoalNamesTheFirst() {
        let stories = WalkStories(obstacles: [], prior: [], goals: Set(OnboardingProfile.Goal.allCases))
        #expect(stories.cards == [.flexible, .growth([]), .mind, .outdoors, .longevity])
        #expect(stories.goal(answering: .mind) == .energy)
        #expect(stories.goal(answering: .outdoors) == .weight)
        #expect(stories.goal(answering: .longevity) == .habit)
        #expect(stories.goal(answering: .flexible) == nil)
    }
}

/// A week of step counts, oldest first, ending just before a fixed moment. Only the counts
/// matter here; the days are there because `DayCount` carries one.
private func stepWeek(_ counts: [Int]) -> [DayCount] {
    let end = Date(timeIntervalSince1970: 1_789_000_000)
    return counts.enumerated().map { offset, count in
        let day = end.addingTimeInterval(Double(offset - counts.count) * 86_400)
        return DayCount(day: DayKey(day), count: count)
    }
}
