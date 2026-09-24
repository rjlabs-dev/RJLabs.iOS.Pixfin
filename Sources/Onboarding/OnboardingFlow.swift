import Foundation

/// The tour's pages, and the path each reader walks through them, declared in one place.
///
/// **A page not built yet is not in `pages`**, so every build in between ships a whole
/// tour. Adding a page is adding its case to `OnboardingFeature.Step` and to `pages`, at
/// its place in the tour.
///
/// **The path is this reader's own**: the built pages, less any whose condition does not
/// hold for them. Two conditions so far: the Settings replay, and a returning subscriber. A
/// page shown only after an answer - a follow-up question after a yes, a reminder page after
/// a time - joins the path once the answer is given, and that is what keeps the progress bar
/// from jumping backwards. The bar fills to the reader's place over the path's length, and a
/// page joining just ahead adds one to each as the reader moves on to it, which can only fill
/// the bar further.
enum OnboardingFlow {

    typealias Step = OnboardingFeature.Step

    /// Every built page, in tour order. `Step.allCases` holds the same pages in the same
    /// order, which an arrival's `direction` is read from; `OnboardingFlowTests` pins the
    /// two together.
    static let pages: [Step] = [.concept, .companion, .naming, .meet, .goal, .activity, .obstacles, .surface, .healthKit, .pace]

    /// The Settings replay's pages: the hook, Apple's Health sheet for someone who never
    /// saw it, and the plan. It asks no questions and never writes the profile, so the
    /// companion, naming and meet pages are not among them, nor any question page, and
    /// neither is the widget page - the replay is there to reach Health and re-read the plan,
    /// not to pitch the app to somebody already using it.
    static let replayPages: Set<Step> = [.concept, .healthKit, .pace]

    /// The returning subscriber's pages: the first, and Apple's Health sheet for someone whose
    /// steps it cannot read yet. A reinstalling subscriber runs the tour like anyone else, and
    /// all of it is for somebody deciding whether to pay, so they get out in three taps - the
    /// first page's restore or skip-ahead link, Health's Continue and Apple's sheet - with no
    /// questions, no companion and no plan. No paywall follows either: premium passes the gate.
    ///
    /// **Health is its last page**, so leaving it by any route finishes the tour
    /// (`OnboardingFeature.State.healthKitEndsTheTour`). A reader whose steps are already
    /// readable never reaches it at all: the first page finishes the tour itself.
    static let returningPages: Set<Step> = [.concept, .healthKit]

    /// The pages this reader walks, in order. A returning subscriber is never a replay - the
    /// replay draws neither of the first page's links - so the two never meet.
    static func path(isReplay: Bool, isReturningSubscriber: Bool = false) -> [Step] {
        if isReplay { return pages.filter(replayPages.contains) }
        if isReturningSubscriber { return pages.filter(returningPages.contains) }
        return pages
    }

    /// The page after `step` on `path`, or `nil` on its last page or off it.
    static func page(after step: Step, on path: [Step]) -> Step? {
        guard let index = path.firstIndex(of: step) else { return nil }
        let next = path.index(after: index)
        return next < path.endIndex ? path[next] : nil
    }

    /// The page before `step` on `path`, or `nil` on its first page or off it.
    static func page(before step: Step, on path: [Step]) -> Step? {
        guard let index = path.firstIndex(of: step), index > path.startIndex else { return nil }
        return path[path.index(before: index)]
    }

    /// Where `step` sits on `path`: its place counting from 1, and the path's length. The
    /// progress bar fills to the one over the other and reads them out ("Step 2 of 4").
    /// `nil` off the path.
    static func progress(of step: Step, on path: [Step]) -> (position: Int, count: Int)? {
        guard let index = path.firstIndex(of: step) else { return nil }
        return (index + 1, path.count)
    }

    /// Whether a page draws the shell's top chrome: the back arrow and the progress bar.
    ///
    /// **Neither is drawn on the tour's first page or on its last**, which is how the
    /// reference app's own first screen and its results page look. Nothing is behind the
    /// first. The pace page is the tour's plan page, and once the loader ships, the loader
    /// will be behind it; until then the Health page is, and it has nothing to offer a
    /// reader who went back - whatever it would show once Health has answered, the pace
    /// page shows as well. Both still count in "Step 2 of 4", so the bar's numbers match
    /// the tour's.
    ///
    /// The band the chrome sits in is kept on every page, drawn or not
    /// (`OnboardingTopBar`), so no page moves when the chrome appears.
    static func showsTopChrome(on step: Step) -> Bool {
        switch step {
        case .concept, .pace: false
        case .companion, .naming, .meet, .goal, .activity, .obstacles, .surface, .healthKit: true
        }
    }
}
