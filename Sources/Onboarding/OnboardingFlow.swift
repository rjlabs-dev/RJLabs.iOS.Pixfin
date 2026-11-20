import Foundation
import Models

/// The tour's pages, and the path each reader walks through them, declared in one place.
///
/// **A page not built yet is not in `pages`**, so every build in between ships a whole
/// tour. Adding a page is adding its case to `OnboardingFeature.Step` and to `pages`, at
/// its place in the tour.
///
/// **The path is this reader's own**: the built pages, less any whose condition does not
/// hold for them. Three conditions so far: the Settings replay, a returning subscriber, and
/// the reader's own answers (`isOnPath`). A page shown only after an answer - the page that
/// answers the obstacles, the question asked after a yes on the other-apps page, and the
/// reminders page after a time on the walk-time page - joins the path once the answer is
/// kept, and that is what keeps the progress bar from jumping backwards. The bar fills to the
/// reader's place over the path's length, and a page joining just ahead adds one to each as
/// the reader moves on to it, which can only fill the bar further.
enum OnboardingFlow {

    typealias Step = OnboardingFeature.Step

    /// Every built page, in tour order. `Step.allCases` holds the same pages in the same
    /// order, which an arrival's `direction` is read from; `OnboardingFlowTests` pins the
    /// two together.
    static let pages: [Step] = [.concept, .companion, .naming, .meet, .companionShare, .diver, .goal, .activity, .obstacles, .howItHelps, .otherApps, .otherAppsReason, .different, .source, .placement, .healthKit, .walkTime, .weather, .reminders, .building, .plan, .commit]

    /// The Settings replay's pages: the hook, Apple's Health sheet for someone who never
    /// saw it, the weather page's location prompt for the same reason - the replay is the only
    /// way back to either prompt inside the app - and the plan. It asks no questions and never writes the profile, so the
    /// companion, naming and meet pages are not among them, nor any question page or the
    /// pages that hand the answers back - the placement page among them, since the replay is
    /// there to reach Health and re-read the plan, not to ask somebody already using the app
    /// where it should live, and the walk-time and reminders pages too, since their reminders
    /// are set in the app's own reminders sheet. Nor is the loader, which builds a plan out of
    /// the answers the replay does not ask for. So the plan follows the weather page here, and
    /// the week is read on the way to it.
    ///
    /// **Nor is the commit page**, whose tank is the one the paywall opens on, and whose last
    /// trick asks somebody who has enjoyed the tour for a rating before they meet a price: a
    /// reader in the replay meets no paywall, has already paid, and has had the tank's own ask for
    /// a rating. So the plan is the replay's last page, and its Continue closes it.
    ///
    /// **Nor is the diving buddy's page**: it introduces somebody deciding whether to pay to the
    /// diver who will celebrate their companion's milestones, and a reader in the replay already
    /// has a tank the diver visits.
    static let replayPages: Set<Step> = [.concept, .healthKit, .weather, .plan]

    /// The returning subscriber's pages: the first, and Apple's Health sheet for someone whose
    /// steps it cannot read yet. A reinstalling subscriber runs the tour like anyone else, and
    /// all of it is for somebody deciding whether to pay, so they get out in three taps - the
    /// first page's Skip ahead link, Health's Continue and Apple's sheet - with no
    /// questions, no companion and no plan. No paywall follows either: premium passes the gate.
    ///
    /// **Health is its last page**, so leaving it by any route finishes the tour
    /// (`OnboardingFeature.State.healthKitEndsTheTour`). A reader whose steps are already
    /// readable never reaches it at all: the first page finishes the tour itself. The diving buddy's page is not among them either: a subscriber
    /// is asked nothing and introduced to nothing on the way back to their tank.
    static let returningPages: Set<Step> = [.concept, .healthKit]

    /// The pages this reader walks, in order. A returning subscriber is never a replay - the
    /// replay omits the first page's Skip ahead link - so the two never meet.
    ///
    /// `includesCompanionShare` is kept on departure from meet, after a drag or a VoiceOver
    /// adjustment, so the introduction page joins ahead without moving progress mid-drag.
    /// `answers` are the ones the tour has kept (`OnboardingProfile`), which is what a page
    /// shown only after an answer waits for; none by default, which is a reader who has
    /// answered nothing yet. Neither the replay nor a returning subscriber asks a question, so
    /// neither path reads them.
    static func path(
        isReplay: Bool,
        isReturningSubscriber: Bool = false,
        answers: OnboardingProfile = OnboardingProfile(),
        includesCompanionShare: Bool = false
    ) -> [Step] {
        if isReplay { return pages.filter(replayPages.contains) }
        if isReturningSubscriber { return pages.filter(returningPages.contains) }
        return pages.filter { isOnPath($0, answers: answers, includesCompanionShare: includesCompanionShare) }
    }

    /// Whether a page is on the path of a reader who has kept `answers`. True of every page
    /// but the ones shown only after an answer.
    ///
    /// **The how-it-helps page waits for the obstacles.** It hands each obstacle the reader
    /// ticked back with what Pixfin does about it, so with none kept it would have nothing to
    /// say. The obstacles page's Continue waits for a tick and keeps it before it moves on, so
    /// the page joins the path just as that Continue leads to it, and the bar's count gains
    /// the page as the reader arrives on it.
    ///
    /// **The other-apps-reason page waits for a yes.** It asks what made the reader stop using
    /// the other apps they tried, which a reader who has tried none has no answer to. The
    /// other-apps page's Continue keeps the answer before it moves on, so a yes puts the page
    /// just ahead of the reader - "Step 9 of 18" while they choose, "Step 10 of 19" on the page
    /// it leads to - and a no leaves it off, the different page following at "Step 10 of 18". A
    /// reader who comes back and changes their answer either way still only moves the bar on.
    ///
    /// **The different page waits for nothing.** It answers a reason when the reader gave one
    /// and leads with the page's first three when they did not, so every new reader walks it,
    /// after a yes and after a no alike. **Nor does the source page**, which asks every new
    /// reader where they heard about Pixfin whatever they answered before it, **or the
    /// placement page**, which asks every new reader where their companion should live, **or
    /// the walk-time page**, which asks every new reader when they can walk, whatever Health
    /// answered on the page before it.
    ///
    /// **The weather page waits for nothing**: it asks every new reader for location, after a time
    /// and after "It changes day to day" alike, since the forecast is worth having either way.
    ///
    /// **The reminders page waits for a time.** It asks for notifications so the walk reminder
    /// set on the walk-time page can reach the reader, so it is on the path once that page's
    /// Continue has kept a time of day, and "It changes day to day", which sets none, leaves it
    /// off: "Step 15 of 19" while the reader chooses, then "Step 16 of 20" on the weather page
    /// and "Step 17 of 20" on the reminders page after a time, and the loader straight after the
    /// weather page after "It changes day to day".
    ///
    /// **The loader waits for nothing**: every new reader's plan is built, whatever they
    /// answered, from their week or from what they told the tour. **Nor does the plan page**,
    /// which every reader but a returning subscriber walks, the Settings replay's included:
    /// without a week it sets the plan from the reader's answers. **Nor does the commit page
    /// after it**, where every new reader holds for their companion's tricks and is asked for a
    /// rating, whatever they answered; the replay and a returning subscriber never meet it, which
    /// their own sets of pages decide.
    ///
    /// **Kept answers, never the ticks on a page still up.** A page that joined as the reader
    /// ticked would lengthen the path under them, and the bar would empty a little on the page
    /// they are on.
    ///
    /// The sharing page joins only when Let's go keeps an explored growth preview. It never
    /// changes the path while the slider is being dragged, and neither shorter tour includes it.
    ///
    /// **The diving buddy's page waits for nothing**: every new reader meets the diver right after
    /// meeting their companion, after the sharing page when that joined and straight after the
    /// meet page when it did not. The replay and a returning subscriber never meet it, which their
    /// own sets of pages decide.
    ///
    /// A switch rather than a set, so a page added later has to say which it is.
    static func isOnPath(_ step: Step, answers: OnboardingProfile, includesCompanionShare: Bool = false) -> Bool {
        switch step {
        case .companionShare:
            includesCompanionShare
        case .howItHelps:
            !(answers.obstacles ?? []).isEmpty
        case .otherAppsReason:
            answers.triedOtherApps == .yes
        case .reminders:
            answers.walkTime?.timeOfDay != nil
        case .concept, .companion, .naming, .meet, .diver, .goal, .activity, .obstacles, .otherApps, .different, .source, .placement,
             .healthKit, .walkTime, .weather, .building, .plan, .commit:
            true
        }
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
    /// **Neither is drawn on the tour's first page, on the loader, on the plan, or on the commit
    /// page**, which is how the reference app's own first screen, its loader and its results page
    /// look. Nothing is behind the first. The loader moves on by itself, so an arrow
    /// there could only take the reader away from the read its last row waits for, and its own bar
    /// says how far it has got. The loader is behind the plan page, which nobody goes back to; in
    /// the Settings replay the Health page is, and the arrow stays off there too. The commit page
    /// follows the plan, the tour's payoff, with no way back to it either, on the way to the
    /// price, as the second reference app's own last page does. All four still count in "Step 2
    /// of 4", so the bar's numbers match the tour's.
    ///
    /// The band the chrome sits in is kept on every page, drawn or not
    /// (`OnboardingTopBar`), so no page moves when the chrome appears.
    static func showsTopChrome(on step: Step) -> Bool {
        switch step {
        case .concept, .building, .plan, .commit: false
        case .companion, .naming, .meet, .companionShare, .diver, .goal, .activity, .obstacles, .howItHelps, .otherApps, .otherAppsReason, .different,
             .source, .placement, .healthKit, .walkTime, .weather, .reminders:
            true
        }
    }

    /// Whether a page draws the companion's disc at the end of the shell's top band, right of
    /// the progress bar: the reader's named companion, keeping them company while they answer,
    /// so the questions read as planning walks together. It hops at every answer that changes
    /// (`OnboardingFeature.State.companionNudge`), as the second reference app's mascot takes
    /// notes at the end of its own bar.
    ///
    /// **The questions only**: the goal, activity, obstacles, other-apps, other-apps-reason,
    /// source and walk-time pages. **Not the placement page**, whose picture already is the
    /// companion, on the widget and the watch; nor any page that shows something rather than
    /// asking for it, the Health, weather and reminders pages' permissions, the loader, or the pages
    /// before the questions, where the companion is chosen, named and met at full size, and the
    /// diving buddy introduced. Every
    /// page that draws it draws the top chrome too, which `OnboardingFlowTests` holds.
    ///
    /// A switch rather than a set, so a page added later has to say which it is.
    static func showsCompanionBadge(on step: Step) -> Bool {
        switch step {
        case .goal, .activity, .obstacles, .otherApps, .otherAppsReason, .source, .walkTime:
            true
        case .concept, .companion, .naming, .meet, .companionShare, .diver, .howItHelps, .different, .placement, .healthKit, .weather, .reminders, .building,
             .plan, .commit:
            false
        }
    }
}
