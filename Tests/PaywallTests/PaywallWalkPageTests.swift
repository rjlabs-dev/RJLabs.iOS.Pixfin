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
